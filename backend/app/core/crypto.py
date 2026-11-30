"""AES-256-GCM encryption for biometric templates (used from Phase 6).

The key comes from FACE_TEMPLATE_KEY in the environment and never touches the
database. `key_version` lets keys be rotated later.
"""

import base64
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from app.core.config import get_settings

CURRENT_KEY_VERSION = 1


def _key(version: int) -> bytes:
    if version != CURRENT_KEY_VERSION:
        raise ValueError(f"Unknown key version {version}")
    return base64.b64decode(get_settings().face_template_key.get_secret_value())


def encrypt(plaintext: bytes, *, associated_data: bytes) -> tuple[bytes, bytes, int]:
    """Returns (ciphertext, nonce, key_version).

    `associated_data` (e.g. the student id) binds the ciphertext to its owner,
    so a template copied onto another student's row fails to decrypt.
    """
    nonce = os.urandom(12)
    ciphertext = AESGCM(_key(CURRENT_KEY_VERSION)).encrypt(nonce, plaintext, associated_data)
    return ciphertext, nonce, CURRENT_KEY_VERSION


def decrypt(ciphertext: bytes, nonce: bytes, key_version: int, *, associated_data: bytes) -> bytes:
    """Raises cryptography.exceptions.InvalidTag if tampered with."""
    return AESGCM(_key(key_version)).decrypt(nonce, ciphertext, associated_data)
