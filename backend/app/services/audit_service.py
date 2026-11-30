import ipaddress
import uuid
from typing import Any

from fastapi import Request
from sqlalchemy.orm import Session

from app.models import AuditLog

# Never written to audit logs, whatever a caller passes in.
_SENSITIVE_KEYS = {
    "password",
    "password_hash",
    "new_password",
    "current_password",
    "token",
    "refresh_token",
    "access_token",
    "code",
    "template_ciphertext",
    "template_nonce",
    "review_thumbnail_ciphertext",
    "embedding",
}


def _client_ip(request: Request | None) -> str | None:
    """Only a real IP address is stored (column type is INET)."""
    host = request.client.host if request and request.client else None
    if not host:
        return None
    try:
        return str(ipaddress.ip_address(host))
    except ValueError:
        return None


def _clean(values: dict[str, Any] | None) -> dict[str, Any] | None:
    if values is None:
        return None
    return {k: v for k, v in values.items() if k not in _SENSITIVE_KEYS}


def record(
    db: Session,
    *,
    action: str,
    actor_user_id: uuid.UUID | None = None,
    entity_type: str | None = None,
    entity_id: Any = None,
    old_values: dict[str, Any] | None = None,
    new_values: dict[str, Any] | None = None,
    reason: str | None = None,
    request: Request | None = None,
) -> None:
    """Adds an audit row to the current transaction (committed with it)."""
    db.add(
        AuditLog(
            actor_user_id=actor_user_id,
            action=action,
            entity_type=entity_type,
            entity_id=str(entity_id) if entity_id is not None else None,
            old_values=_clean(old_values),
            new_values=_clean(new_values),
            reason=reason,
            ip_address=_client_ip(request),
            user_agent=(request.headers.get("user-agent") or "")[:300] or None if request else None,
        )
    )
