"""FastAPI dependencies for authentication and role checks.

The role always comes from the database row loaded here, never from anything
the client sends. The JWT's `tv` (token version) must match the user's
current `token_version`, so deactivating a user or changing a password
invalidates all of their existing access tokens immediately.
"""

import uuid
from collections.abc import Callable

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.errors import AppError, forbidden, unauthorized
from app.core.security import decode_access_token
from app.database.session import get_db
from app.models import User, UserRole

_bearer = HTTPBearer(auto_error=False)


def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> User:
    """Any signed-in, active user (even one who must still change password)."""
    if creds is None or creds.scheme.lower() != "bearer":
        raise unauthorized()
    try:
        payload = decode_access_token(creds.credentials)
        user_id = uuid.UUID(payload["sub"])
    except jwt.ExpiredSignatureError as exc:
        raise unauthorized("Your session has expired. Please sign in again.") from exc
    except (jwt.PyJWTError, ValueError, KeyError) as exc:
        raise unauthorized() from exc

    user = db.get(User, user_id)
    if user is None or not user.is_active or user.token_version != payload["tv"]:
        raise unauthorized()
    return user


def require_roles(*roles: UserRole) -> Callable[..., User]:
    """Allows only the given roles, and only after any forced password change."""

    def dependency(user: User = Depends(get_current_user)) -> User:
        if user.must_change_password:
            raise AppError(
                403,
                "password_change_required",
                "Please change your temporary password first.",
            )
        if user.role not in roles:
            raise forbidden()
        return user

    return dependency


require_admin = require_roles(UserRole.admin)
require_faculty = require_roles(UserRole.faculty)
require_student = require_roles(UserRole.student)
