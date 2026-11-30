import uuid
from datetime import datetime

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, LargeBinary, SmallInteger, String, Text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base, Timestamps, UUIDPrimaryKey
from app.models.enums import FaceStatus, pg_enum


class FaceEnrollment(UUIDPrimaryKey, Timestamps, Base):
    """Encrypted face template (Phase 6).

    SECURITY: this model must never be returned by an API schema. Only the
    face service decrypts the template. "Not registered" = no row.
    """

    __tablename__ = "face_enrollments"

    student_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("students.id", ondelete="CASCADE"), nullable=False, unique=True
    )
    status: Mapped[FaceStatus] = mapped_column(pg_enum(FaceStatus, "face_status"), nullable=False)
    template_ciphertext: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    template_nonce: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    key_version: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    model_name: Mapped[str] = mapped_column(String(60), nullable=False)
    model_version: Mapped[str] = mapped_column(String(30), nullable=False)
    embedding_dim: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    sample_count: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    # Deleted automatically when the enrollment is approved or rejected.
    review_thumbnail_ciphertext: Mapped[bytes | None] = mapped_column(LargeBinary)
    review_thumbnail_nonce: Mapped[bytes | None] = mapped_column(LargeBinary)
    consent_given_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    consent_notice_version: Mapped[str] = mapped_column(String(20), nullable=False)
    reviewed_by: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL")
    )
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    rejection_reason: Mapped[str | None] = mapped_column(Text)

    __table_args__ = (CheckConstraint("sample_count >= 3", name="min_samples"),)
