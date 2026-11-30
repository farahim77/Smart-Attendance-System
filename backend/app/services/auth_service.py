"""Login, token refresh/rotation, logout, password change and reset."""

import secrets
import uuid
from datetime import UTC, datetime, timedelta

from fastapi import Request
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import AppError, unauthorized
from app.core.security import (
    create_access_token,
    hash_password,
    hash_token,
    needs_rehash,
    new_opaque_token,
    password_problem,
    verify_password,
)
from app.models import PasswordResetToken, RefreshToken, User
from app.schemas.auth import TokenResponse, UserOut
from app.services import audit_service, email_service

LOCK_THRESHOLD = 5
LOCK_MINUTES = 15
RESET_CODE_MINUTES = 30
_RESET_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # no 0/O/1/I confusion

SESSION_EXPIRED = "Your session has expired. Please sign in again."


def _now() -> datetime:
    return datetime.now(UTC)


def _user_agent(request: Request | None) -> str | None:
    return request.headers.get("user-agent") if request else None


def _issue_tokens(
    db: Session, user: User, *, family_id: uuid.UUID, request: Request | None
) -> tuple[TokenResponse, RefreshToken]:
    access, expires_in = create_access_token(
        user_id=user.id, role=user.role.value, token_version=user.token_version
    )
    refresh = new_opaque_token()
    row = RefreshToken(
        id=uuid.uuid4(),
        user_id=user.id,
        token_hash=hash_token(refresh),
        family_id=family_id,
        expires_at=_now() + timedelta(days=get_settings().refresh_token_days),
        user_agent=_user_agent(request),
    )
    db.add(row)
    response = TokenResponse(
        access_token=access,
        refresh_token=refresh,
        expires_in=expires_in,
        user=UserOut.model_validate(user),
    )
    return response, row


def _revoke_all_refresh_tokens(db: Session, user_id: uuid.UUID) -> None:
    db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=_now())
    )


def login(db: Session, email: str, password: str, request: Request | None) -> TokenResponse:
    now = _now()
    user = db.scalar(select(User).where(User.email == email).with_for_update())

    if user is not None and user.locked_until is not None and user.locked_until > now:
        audit_service.record(
            db, action="auth.login_locked", actor_user_id=user.id, entity_type="user",
            entity_id=user.id, request=request,
        )
        db.commit()
        raise AppError(
            423,
            "account_locked",
            f"Too many failed attempts. Try again in {LOCK_MINUTES} minutes "
            "or ask your administrator.",
        )

    # verify_password does the same amount of work when the user doesn't exist.
    if not verify_password(user.password_hash if user else None, password):
        if user is not None:
            user.failed_login_count += 1
            if user.failed_login_count >= LOCK_THRESHOLD:
                user.locked_until = now + timedelta(minutes=LOCK_MINUTES)
                user.failed_login_count = 0
        audit_service.record(
            db, action="auth.login_failed", actor_user_id=user.id if user else None,
            entity_type="user", entity_id=user.id if user else None,
            new_values={"email": email}, request=request,
        )
        db.commit()
        raise AppError(401, "invalid_credentials", "Incorrect email or password.")

    assert user is not None
    if not user.is_active:
        audit_service.record(
            db, action="auth.login_disabled", actor_user_id=user.id, entity_type="user",
            entity_id=user.id, request=request,
        )
        db.commit()
        raise AppError(
            403,
            "account_disabled",
            "This account has been deactivated. Please contact your administrator.",
        )

    user.failed_login_count = 0
    user.locked_until = None
    user.last_login_at = now
    if needs_rehash(user.password_hash):
        user.password_hash = hash_password(password)

    response, _ = _issue_tokens(db, user, family_id=uuid.uuid4(), request=request)
    audit_service.record(
        db, action="auth.login", actor_user_id=user.id, entity_type="user",
        entity_id=user.id, request=request,
    )
    db.commit()
    return response


def refresh(db: Session, refresh_token: str, request: Request | None) -> TokenResponse:
    now = _now()
    row = db.scalar(
        select(RefreshToken)
        .where(RefreshToken.token_hash == hash_token(refresh_token))
        .with_for_update()
    )
    if row is None:
        raise unauthorized(SESSION_EXPIRED)

    if row.revoked_at is not None:
        # An old token was used again: it may have been stolen. Kill the
        # whole chain so neither the thief nor the victim can continue.
        db.execute(
            update(RefreshToken)
            .where(RefreshToken.family_id == row.family_id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=now)
        )
        audit_service.record(
            db, action="auth.refresh_reuse_detected", actor_user_id=row.user_id,
            entity_type="refresh_token_family", entity_id=row.family_id, request=request,
        )
        db.commit()
        raise unauthorized(SESSION_EXPIRED)

    if row.expires_at <= now:
        raise unauthorized(SESSION_EXPIRED)

    user = db.get(User, row.user_id)
    if user is None or not user.is_active:
        raise unauthorized(SESSION_EXPIRED)

    row.revoked_at = now
    response, new_row = _issue_tokens(db, user, family_id=row.family_id, request=request)
    row.replaced_by_id = new_row.id
    db.commit()
    return response


def logout(db: Session, refresh_token: str, request: Request | None) -> None:
    row = db.scalar(
        select(RefreshToken)
        .where(RefreshToken.token_hash == hash_token(refresh_token))
        .with_for_update()
    )
    if row is not None and row.revoked_at is None:
        row.revoked_at = _now()
        audit_service.record(
            db, action="auth.logout", actor_user_id=row.user_id, entity_type="user",
            entity_id=row.user_id, request=request,
        )
        db.commit()


def _set_new_password(db: Session, user: User, new_password: str) -> None:
    problem = password_problem(new_password)
    if problem:
        raise AppError(422, "validation_error", problem)
    user.password_hash = hash_password(new_password)
    user.must_change_password = False
    user.token_version += 1  # invalidates every existing access token
    user.failed_login_count = 0
    user.locked_until = None
    _revoke_all_refresh_tokens(db, user.id)


def change_password(
    db: Session, user: User, current_password: str, new_password: str, request: Request | None
) -> TokenResponse:
    """Signs out every other device and returns fresh tokens for this one."""
    if not verify_password(user.password_hash, current_password):
        raise AppError(400, "invalid_password", "Your current password is incorrect.")
    if new_password == current_password:
        raise AppError(422, "validation_error", "Choose a password different from the current one.")
    _set_new_password(db, user, new_password)
    response, _ = _issue_tokens(db, user, family_id=uuid.uuid4(), request=request)
    audit_service.record(
        db, action="auth.password_changed", actor_user_id=user.id, entity_type="user",
        entity_id=user.id, request=request,
    )
    db.commit()
    return response


GENERIC_RESET_MESSAGE = (
    "If that email belongs to an active account, a reset code has been sent. "
    f"It is valid for {RESET_CODE_MINUTES} minutes."
)


def forgot_password(db: Session, email: str, request: Request | None) -> str:
    if not get_settings().email_enabled:
        raise AppError(
            503,
            "email_not_configured",
            "Password reset by email isn't set up at your college yet. "
            "Please ask your administrator to reset your password.",
        )
    user = db.scalar(select(User).where(User.email == email))
    if user is None or not user.is_active:
        return GENERIC_RESET_MESSAGE

    db.execute(
        update(PasswordResetToken)
        .where(PasswordResetToken.user_id == user.id, PasswordResetToken.used_at.is_(None))
        .values(used_at=_now())
    )
    code = "".join(secrets.choice(_RESET_ALPHABET) for _ in range(8))
    db.add(
        PasswordResetToken(
            user_id=user.id,
            token_hash=hash_token(f"{user.id}:{code}"),
            expires_at=_now() + timedelta(minutes=RESET_CODE_MINUTES),
        )
    )
    try:
        email_service.send_email(
            user.email,
            "Your Smart Attendance password reset code",
            f"Hello {user.full_name},\n\n"
            f"Your password reset code is: {code}\n\n"
            f"It expires in {RESET_CODE_MINUTES} minutes. If you didn't ask for "
            "this, you can ignore this email.\n",
        )
    except email_service.EmailSendFailed as exc:
        db.rollback()
        raise AppError(
            502, "email_failed", "We couldn't send the email right now. Please try again later."
        ) from exc
    audit_service.record(
        db, action="auth.password_reset_requested", actor_user_id=user.id,
        entity_type="user", entity_id=user.id, request=request,
    )
    db.commit()
    return GENERIC_RESET_MESSAGE


def reset_password(
    db: Session, email: str, code: str, new_password: str, request: Request | None
) -> None:
    invalid = AppError(400, "invalid_code", "That code is invalid or has expired.")
    user = db.scalar(select(User).where(User.email == email).with_for_update())
    if user is None or not user.is_active:
        raise invalid
    row = db.scalar(
        select(PasswordResetToken).where(
            PasswordResetToken.token_hash == hash_token(f"{user.id}:{code}"),
            PasswordResetToken.used_at.is_(None),
            PasswordResetToken.expires_at > _now(),
        )
    )
    if row is None:
        raise invalid
    _set_new_password(db, user, new_password)
    row.used_at = _now()
    audit_service.record(
        db, action="auth.password_reset", actor_user_id=user.id, entity_type="user",
        entity_id=user.id, request=request,
    )
    db.commit()
