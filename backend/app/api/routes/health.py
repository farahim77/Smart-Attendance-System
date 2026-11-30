from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.database.session import get_db

router = APIRouter(tags=["health"])


@router.get("/health")
def health(db: Session = Depends(get_db)) -> dict:
    """Used by the app (and you) to check the server and database are up."""
    db.execute(text("SELECT 1"))
    return {"status": "ok", "environment": get_settings().environment}
