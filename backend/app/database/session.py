from collections.abc import Iterator

from sqlalchemy import create_engine
from sqlalchemy.orm import Session, sessionmaker

from app.core.config import get_settings

engine = create_engine(
    get_settings().database_url.get_secret_value(),
    pool_pre_ping=True,
)
SessionLocal = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db() -> Iterator[Session]:
    """FastAPI dependency: one database session per request.

    Services call `db.commit()` themselves; anything not committed is rolled
    back here, so a failed request never leaves half-written data.
    """
    db = SessionLocal()
    try:
        yield db
    finally:
        db.rollback()
        db.close()
