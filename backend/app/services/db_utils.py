import uuid
from collections.abc import Iterator
from contextlib import contextmanager
from typing import TypeVar

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.errors import AppError, not_found

T = TypeVar("T")


def get_or_404(db: Session, model: type[T], id_: uuid.UUID, what: str) -> T:
    obj = db.get(model, id_)
    if obj is None:
        raise not_found(f"{what} not found.")
    return obj


@contextmanager
def unique_conflict(db: Session, message: str) -> Iterator[None]:
    """Turns a unique-constraint violation (at flush or commit) into a 409."""
    try:
        yield
    except IntegrityError as exc:
        db.rollback()
        if getattr(exc.orig, "sqlstate", None) == "23505":  # unique_violation
            raise AppError(409, "conflict", message) from exc
        raise


def commit_or_conflict(db: Session, message: str) -> None:
    with unique_conflict(db, message):
        db.commit()


def changes(obj: object, data: dict) -> tuple[dict, dict]:
    """Applies `data` to `obj`; returns (old, new) values of what changed."""
    old, new = {}, {}
    for key, value in data.items():
        current = getattr(obj, key)
        if current != value:
            old[key] = _jsonable(current)
            new[key] = _jsonable(value)
            setattr(obj, key, value)
    return old, new


def _jsonable(value: object) -> object:
    if isinstance(value, uuid.UUID):
        return str(value)
    if hasattr(value, "value"):  # enums
        return value.value  # type: ignore[attr-defined]
    if value is None or isinstance(value, str | int | float | bool):
        return value
    return str(value)
