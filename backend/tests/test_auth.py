from datetime import UTC, datetime, timedelta

import jwt
import pytest
from sqlalchemy import select, text
from sqlalchemy.exc import DBAPIError

from app.core.config import get_settings
from app.core.rate_limit import limiter
from app.models import AuditLog, UserRole
from app.services import email_service
from tests.conftest import PASSWORD, auth, login


def test_login_returns_tokens_and_role_from_database(client, factory):
    user = factory.user(UserRole.faculty, email="prof@college.edu")
    body = login(client, "  PROF@College.edu ")  # email is case/space-insensitive
    assert body["token_type"] == "bearer"
    assert body["user"]["role"] == "faculty"
    assert body["user"]["id"] == str(user.id)
    assert body["expires_in"] == get_settings().access_token_minutes * 60


def test_wrong_password_and_unknown_email_look_the_same(client, factory):
    factory.user(email="a@college.edu")
    r1 = client.post("/api/auth/login", json={"email": "a@college.edu", "password": "nope"})
    r2 = client.post("/api/auth/login", json={"email": "ghost@college.edu", "password": "nope"})
    assert r1.status_code == r2.status_code == 401
    assert r1.json() == r2.json() == {
        "error": {"code": "invalid_credentials", "message": "Incorrect email or password."}
    }


def test_account_locks_after_five_failures(client, factory):
    factory.user(email="a@college.edu")
    for _ in range(5):
        client.post("/api/auth/login", json={"email": "a@college.edu", "password": "bad"})
    res = client.post("/api/auth/login", json={"email": "a@college.edu", "password": PASSWORD})
    assert res.status_code == 423
    assert res.json()["error"]["code"] == "account_locked"


def test_deactivated_account_cannot_sign_in(client, factory):
    factory.user(email="gone@college.edu", active=False)
    res = client.post("/api/auth/login", json={"email": "gone@college.edu", "password": PASSWORD})
    assert res.status_code == 403
    assert res.json()["error"]["code"] == "account_disabled"


def test_me_requires_a_valid_token(client, factory):
    factory.user(email="s@college.edu")
    tokens = login(client, "s@college.edu")
    assert client.get("/api/auth/me", headers=auth(tokens)).json()["email"] == "s@college.edu"
    assert client.get("/api/auth/me").status_code == 401
    assert client.get("/api/auth/me", headers={"Authorization": "Bearer garbage"}).status_code == 401


def test_expired_and_forged_tokens_are_rejected(client, factory):
    user = factory.user()
    secret = get_settings().jwt_secret.get_secret_value()
    past = datetime.now(UTC) - timedelta(hours=1)
    expired = jwt.encode(
        {"sub": str(user.id), "role": "student", "tv": 0, "type": "access",
         "iat": past - timedelta(minutes=15), "exp": past},
        secret, algorithm="HS256",
    )
    forged = jwt.encode(
        {"sub": str(user.id), "role": "admin", "tv": 0, "type": "access",
         "iat": datetime.now(UTC), "exp": datetime.now(UTC) + timedelta(minutes=5)},
        "not-the-server-secret-" * 3, algorithm="HS256",
    )
    for token in (expired, forged):
        res = client.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
        assert res.status_code == 401


def test_role_claim_in_token_is_not_trusted(client, factory):
    """Even a validly signed token claiming 'admin' can't open admin APIs:
    the role is read from the database."""
    user = factory.user(UserRole.student)
    now = datetime.now(UTC)
    token = jwt.encode(
        {"sub": str(user.id), "role": "admin", "tv": 0, "type": "access",
         "iat": now, "exp": now + timedelta(minutes=5)},
        get_settings().jwt_secret.get_secret_value(), algorithm="HS256",
    )
    res = client.get("/api/admin/dashboard", headers={"Authorization": f"Bearer {token}"})
    assert res.status_code == 403


def test_refresh_rotates_and_reuse_kills_the_session(client, factory):
    factory.user(email="s@college.edu")
    first = login(client, "s@college.edu")

    second = client.post("/api/auth/refresh", json={"refresh_token": first["refresh_token"]})
    assert second.status_code == 200
    second = second.json()
    assert second["refresh_token"] != first["refresh_token"]

    # Re-using the old token = possible theft → whole chain revoked.
    reuse = client.post("/api/auth/refresh", json={"refresh_token": first["refresh_token"]})
    assert reuse.status_code == 401
    after = client.post("/api/auth/refresh", json={"refresh_token": second["refresh_token"]})
    assert after.status_code == 401


def test_logout_revokes_refresh_token(client, factory):
    factory.user(email="s@college.edu")
    tokens = login(client, "s@college.edu")
    res = client.post("/api/auth/logout", json={"refresh_token": tokens["refresh_token"]})
    assert res.status_code == 204
    res = client.post("/api/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert res.status_code == 401


def test_change_password_flow(client, factory):
    factory.user(email="s@college.edu")
    old = login(client, "s@college.edu")
    url = "/api/auth/change-password"

    wrong = client.post(url, headers=auth(old), json={"current_password": "nope", "new_password": "Better456"})
    assert wrong.status_code == 400 and wrong.json()["error"]["code"] == "invalid_password"

    weak = client.post(url, headers=auth(old), json={"current_password": PASSWORD, "new_password": "short"})
    assert weak.status_code == 422

    ok = client.post(url, headers=auth(old), json={"current_password": PASSWORD, "new_password": "Better456"})
    assert ok.status_code == 200
    new = ok.json()

    # Old access + refresh tokens stop working everywhere; new ones work.
    assert client.get("/api/auth/me", headers=auth(old)).status_code == 401
    assert client.post("/api/auth/refresh", json={"refresh_token": old["refresh_token"]}).status_code == 401
    assert client.get("/api/auth/me", headers=auth(new)).status_code == 200
    login(client, "s@college.edu", "Better456")


def test_temporary_password_must_be_changed_first(client, factory):
    factory.user(UserRole.admin, email="new@college.edu", must_change=True)
    tokens = login(client, "new@college.edu")
    assert tokens["user"]["must_change_password"] is True
    assert client.get("/api/auth/me", headers=auth(tokens)).status_code == 200
    blocked = client.get("/api/admin/dashboard", headers=auth(tokens))
    assert blocked.status_code == 403
    assert blocked.json()["error"]["code"] == "password_change_required"


def test_forgot_password_without_email_setup_says_so(client, factory):
    factory.user(email="s@college.edu")
    res = client.post("/api/auth/forgot-password", json={"email": "s@college.edu"})
    assert res.status_code == 503
    assert res.json()["error"]["code"] == "email_not_configured"


def test_forgot_and_reset_password_with_email(client, factory, monkeypatch):
    factory.user(email="s@college.edu")
    settings = get_settings()
    monkeypatch.setattr(settings, "smtp_host", "smtp.test")
    monkeypatch.setattr(settings, "smtp_from", "noreply@college.edu")
    sent = {}
    monkeypatch.setattr(
        email_service, "send_email", lambda to, subject, body: sent.update(to=to, body=body)
    )

    res = client.post("/api/auth/forgot-password", json={"email": "s@college.edu"})
    assert res.status_code == 202
    code = sent["body"].split("code is: ")[1][:8]

    # Unknown emails get the same answer and no email.
    sent.clear()
    assert client.post("/api/auth/forgot-password", json={"email": "x@college.edu"}).status_code == 202
    assert sent == {}

    body = {"email": "s@college.edu", "code": code, "new_password": "Reset789x"}
    assert client.post("/api/auth/reset-password", json=body).status_code == 204
    login(client, "s@college.edu", "Reset789x")
    # A code works once only.
    assert client.post("/api/auth/reset-password", json=body).status_code == 400


def test_login_is_rate_limited(client, factory):
    factory.user(email="s@college.edu")
    limiter.enabled = True
    codes = [
        client.post("/api/auth/login", json={"email": "s@college.edu", "password": "x"}).status_code
        for _ in range(6)
    ]
    assert codes[-1] == 429


def test_audit_log_is_append_only(client, factory, db):
    factory.user(email="s@college.edu")
    login(client, "s@college.edu")
    assert db.scalar(select(AuditLog).where(AuditLog.action == "auth.login")) is not None
    with pytest.raises(DBAPIError):
        db.execute(text("UPDATE audit_logs SET action = 'tampered'"))
    db.rollback()
    with pytest.raises(DBAPIError):
        db.execute(text("DELETE FROM audit_logs"))
    db.rollback()


def test_passwords_and_tokens_never_appear_in_audit_logs(client, factory, db):
    factory.user(email="s@college.edu")
    client.post("/api/auth/login", json={"email": "s@college.edu", "password": "WrongPass1"})
    tokens = login(client, "s@college.edu")
    dump = str([(a.old_values, a.new_values) for a in db.scalars(select(AuditLog))])
    assert "WrongPass1" not in dump and PASSWORD not in dump
    assert tokens["refresh_token"] not in dump


def test_errors_use_one_format(client):
    res = client.post("/api/auth/login", json={"email": "x"})
    assert res.status_code == 422
    assert set(res.json()["error"]) == {"code", "message"}
    assert client.get("/api/nope").json()["error"]["code"] == "not_found"
