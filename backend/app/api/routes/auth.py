from fastapi import APIRouter, Depends, Request, Response, status
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.core.rate_limit import limiter
from app.database.session import get_db
from app.models import User
from app.schemas.auth import (
    ChangePasswordRequest,
    ForgotPasswordRequest,
    LoginRequest,
    MessageResponse,
    RefreshRequest,
    ResetPasswordRequest,
    TokenResponse,
    UserOut,
)
from app.services import auth_service

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/login", response_model=TokenResponse)
@limiter.limit("5/minute")
def login(request: Request, body: LoginRequest, db: Session = Depends(get_db)) -> TokenResponse:
    """Sign in. The role in the response comes from the database."""
    return auth_service.login(db, body.email, body.password, request)


@router.post("/refresh", response_model=TokenResponse)
@limiter.limit("30/minute")
def refresh(request: Request, body: RefreshRequest, db: Session = Depends(get_db)) -> TokenResponse:
    """Exchange a refresh token for new tokens. The old refresh token stops working."""
    return auth_service.refresh(db, body.refresh_token, request)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(request: Request, body: RefreshRequest, db: Session = Depends(get_db)) -> Response:
    """Revokes the given refresh token. Always succeeds (idempotent)."""
    auth_service.logout(db, body.refresh_token, request)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)) -> User:
    return user


@router.post("/change-password", response_model=TokenResponse)
@limiter.limit("5/minute")
def change_password(
    request: Request,
    body: ChangePasswordRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> TokenResponse:
    """Changes the password, signs out all other devices, returns new tokens."""
    # Re-load inside this session for a consistent write.
    db_user = db.get(User, user.id, with_for_update=True)
    assert db_user is not None
    return auth_service.change_password(db, db_user, body.current_password, body.new_password, request)


@router.post("/forgot-password", response_model=MessageResponse, status_code=status.HTTP_202_ACCEPTED)
@limiter.limit("3/minute")
def forgot_password(
    request: Request, body: ForgotPasswordRequest, db: Session = Depends(get_db)
) -> MessageResponse:
    return MessageResponse(message=auth_service.forgot_password(db, body.email, request))


@router.post("/reset-password", status_code=status.HTTP_204_NO_CONTENT)
@limiter.limit("5/minute")
def reset_password(
    request: Request, body: ResetPasswordRequest, db: Session = Depends(get_db)
) -> Response:
    auth_service.reset_password(db, body.email, body.code, body.new_password, request)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
