import pytest
from cryptography.exceptions import InvalidTag

from app.core import crypto
from app.core.security import hash_password, hash_token, password_problem, verify_password


def test_password_hashing():
    h = hash_password("Secret123")
    assert h.startswith("$argon2id$")
    assert verify_password(h, "Secret123")
    assert not verify_password(h, "secret123")
    assert not verify_password(None, "Secret123")


@pytest.mark.parametrize(
    ("password", "ok"),
    [("short1", False), ("onlyletters", False), ("12345678", False), ("letters123", True)],
)
def test_password_rules(password, ok):
    assert (password_problem(password) is None) is ok


def test_token_hash_is_stable_and_not_the_token():
    assert hash_token("abc") == hash_token("abc")
    assert hash_token("abc") != "abc"
    assert len(hash_token("abc")) == 64


def test_template_encryption_round_trip_and_owner_binding():
    data = b"\x01\x02" * 64
    ct, nonce, version = crypto.encrypt(data, associated_data=b"student-1")
    assert ct != data
    assert crypto.decrypt(ct, nonce, version, associated_data=b"student-1") == data
    with pytest.raises(InvalidTag):  # copied onto another student → fails
        crypto.decrypt(ct, nonce, version, associated_data=b"student-2")
