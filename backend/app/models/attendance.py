import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    LargeBinary,
    Numeric,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base, Timestamps, UUIDPrimaryKey
from app.models.enums import (
    AttemptStatus,
    AttendanceMethod,
    AttendanceStatus,
    SessionStatus,
    pg_enum,
)


class AttendanceSession(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "attendance_sessions"

    assignment_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("faculty_subject_assignments.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    # Copied from the assignment when the session is created (never edited).
    subject_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("subjects.id", ondelete="RESTRICT"), nullable=False
    )
    section_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sections.id", ondelete="RESTRICT"), nullable=False
    )
    faculty_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("faculty.id", ondelete="RESTRICT"), nullable=False
    )
    session_date: Mapped[date] = mapped_column(Date, nullable=False)
    scheduled_start: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    scheduled_end: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    status: Mapped[SessionStatus] = mapped_column(
        pg_enum(SessionStatus, "session_status"),
        nullable=False,
        server_default="scheduled",
        default=SessionStatus.scheduled,
    )
    opened_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    closes_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    closed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    qr_secret: Mapped[bytes | None] = mapped_column(LargeBinary)
    qr_rotation_seconds: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="10")
    qr_grace_windows: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="1")
    require_face: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true")
    geofence_required: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false")
    cancel_reason: Mapped[str | None] = mapped_column(Text)
    created_by: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="RESTRICT"), nullable=False
    )

    __table_args__ = (
        CheckConstraint("scheduled_end > scheduled_start", name="end_after_start"),
        CheckConstraint("qr_rotation_seconds BETWEEN 5 AND 120", name="qr_rotation_range"),
        CheckConstraint(
            "status <> 'cancelled' OR cancel_reason IS NOT NULL", name="cancel_needs_reason"
        ),
        Index("ix_attendance_sessions_section_date", "section_id", "session_date"),
        Index("ix_attendance_sessions_faculty_date", "faculty_id", "session_date"),
        Index("ix_attendance_sessions_status", "status"),
        Index(
            "ix_attendance_sessions_open",
            "id",
            postgresql_where=text("status = 'open'"),
        ),
    )


class AttendanceAttempt(UUIDPrimaryKey, Timestamps, Base):
    """Short-lived ticket: QR scanned → face check → mark (Phase 5–7)."""

    __tablename__ = "attendance_attempts"

    session_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("attendance_sessions.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    student_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("students.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    qr_window: Mapped[int] = mapped_column(BigInteger, nullable=False)
    challenge: Mapped[list] = mapped_column(JSONB, nullable=False)
    status: Mapped[AttemptStatus] = mapped_column(
        pg_enum(AttemptStatus, "attempt_status"), nullable=False, server_default="qr_validated"
    )
    face_failures: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="0")
    best_similarity: Mapped[float | None] = mapped_column(Float)
    device_id: Mapped[str | None] = mapped_column(String(64))
    geo_lat: Mapped[float | None] = mapped_column(Numeric(9, 6))
    geo_lng: Mapped[float | None] = mapped_column(Numeric(9, 6))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)

    __table_args__ = (
        Index(
            "uq_attendance_attempts_one_active",
            "session_id",
            "student_id",
            unique=True,
            postgresql_where=text("status IN ('qr_validated', 'face_passed', 'face_failed')"),
        ),
    )


class AttendanceRecord(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "attendance_records"

    session_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("attendance_sessions.id", ondelete="RESTRICT"), nullable=False
    )
    student_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("students.id", ondelete="RESTRICT"), nullable=False
    )
    status: Mapped[AttendanceStatus] = mapped_column(
        pg_enum(AttendanceStatus, "attendance_status"), nullable=False
    )
    method: Mapped[AttendanceMethod] = mapped_column(
        pg_enum(AttendanceMethod, "attendance_method"), nullable=False
    )
    face_verified: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false", default=False)
    attempt_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("attendance_attempts.id", ondelete="SET NULL")
    )
    marked_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    marked_by: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="RESTRICT")
    )
    last_modified_by: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="RESTRICT")
    )
    modification_reason: Mapped[str | None] = mapped_column(Text)

    __table_args__ = (
        # The database itself makes duplicate attendance impossible.
        UniqueConstraint("session_id", "student_id"),
        Index("ix_attendance_records_student_status", "student_id", "status"),
    )
