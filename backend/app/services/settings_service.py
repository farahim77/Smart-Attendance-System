"""Admin-configurable attendance rules stored in `system_settings`.

Defaults here are also inserted by the initial migration. If a row is
missing, the default is used. Every change is validated and audited.
"""

from typing import Any

from fastapi import Request
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.models import SystemSetting, User

DEFAULT_SETTINGS: dict[str, Any] = {
    "min_attendance_percent": 75,
    "qr_rotation_seconds": 10,
    "qr_grace_windows": 1,
    "default_session_minutes": 10,
    "attempt_ttl_seconds": 120,
    "face_required_default": True,
    # Set in Phase 6 after measuring the chosen model; null = not configured.
    "face_similarity_threshold": None,
    "face_max_retries": 3,
    "faculty_can_approve_face": False,
    "geofence_enabled": False,
    # True: excused classes are removed from both numerator and denominator.
    "count_excused": True,
}

# key -> (type, min, max, nullable)
_RULES: dict[str, tuple[type, float | None, float | None, bool]] = {
    "min_attendance_percent": (int, 1, 100, False),
    "qr_rotation_seconds": (int, 5, 120, False),
    "qr_grace_windows": (int, 0, 3, False),
    "default_session_minutes": (int, 1, 180, False),
    "attempt_ttl_seconds": (int, 30, 600, False),
    "face_required_default": (bool, None, None, False),
    "face_similarity_threshold": (float, 0.0, 1.0, True),
    "face_max_retries": (int, 1, 10, False),
    "faculty_can_approve_face": (bool, None, None, False),
    "geofence_enabled": (bool, None, None, False),
    "count_excused": (bool, None, None, False),
}


def get_setting(db: Session, key: str) -> Any:
    if key not in DEFAULT_SETTINGS:
        raise KeyError(f"Unknown setting {key}")
    row = db.get(SystemSetting, key)
    return row.value if row is not None else DEFAULT_SETTINGS[key]


def min_attendance_percent(db: Session) -> float:
    return float(get_setting(db, "min_attendance_percent"))


def all_settings(db: Session) -> dict[str, Any]:
    return {key: get_setting(db, key) for key in DEFAULT_SETTINGS}


def _validate(key: str, value: Any) -> Any:
    if key not in _RULES:
        raise AppError(422, "validation_error", f"Unknown setting: {key}")
    kind, low, high, nullable = _RULES[key]
    if value is None:
        if nullable:
            return None
        raise AppError(422, "validation_error", f"{key} can't be empty.")
    if kind is bool:
        if not isinstance(value, bool):
            raise AppError(422, "validation_error", f"{key} must be true or false.")
        return value
    if isinstance(value, bool) or not isinstance(value, int | float):
        raise AppError(422, "validation_error", f"{key} must be a number.")
    if kind is int and float(value) != int(value):
        raise AppError(422, "validation_error", f"{key} must be a whole number.")
    value = kind(value)
    if (low is not None and value < low) or (high is not None and value > high):
        raise AppError(422, "validation_error", f"{key} must be between {low:g} and {high:g}.")
    return value


def update_settings(db: Session, actor: User, values: dict[str, Any], request: Request | None) -> dict[str, Any]:
    from app.services import audit_service  # local import avoids a cycle

    cleaned = {key: _validate(key, value) for key, value in values.items()}
    for key, value in cleaned.items():
        old = get_setting(db, key)
        if old == value:
            continue
        row = db.get(SystemSetting, key)
        if row is None:
            db.add(SystemSetting(key=key, value=value, updated_by=actor.id))
        else:
            row.value = value
            row.updated_by = actor.id
        audit_service.record(db, action="settings.update", actor_user_id=actor.id,
                             entity_type="setting", entity_id=key,
                             old_values={"value": old}, new_values={"value": value}, request=request)
    db.commit()
    return all_settings(db)
