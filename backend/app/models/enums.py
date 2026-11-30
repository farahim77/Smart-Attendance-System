import enum

from sqlalchemy import Enum


class UserRole(str, enum.Enum):
    admin = "admin"
    faculty = "faculty"
    student = "student"


class EnrollmentStatus(str, enum.Enum):
    active = "active"
    withdrawn = "withdrawn"
    transferred = "transferred"


class SessionStatus(str, enum.Enum):
    scheduled = "scheduled"
    open = "open"
    closed = "closed"
    cancelled = "cancelled"


class AttendanceStatus(str, enum.Enum):
    present = "present"
    absent = "absent"
    pending_review = "pending_review"
    excused = "excused"


class AttendanceMethod(str, enum.Enum):
    qr_face = "qr_face"
    qr_only = "qr_only"
    manual = "manual"
    auto_absent = "auto_absent"


class AttemptStatus(str, enum.Enum):
    qr_validated = "qr_validated"
    face_passed = "face_passed"
    face_failed = "face_failed"
    completed = "completed"
    review_requested = "review_requested"
    expired = "expired"


ACTIVE_ATTEMPT_STATUSES = ("qr_validated", "face_passed", "face_failed")


class FaceStatus(str, enum.Enum):
    pending_approval = "pending_approval"
    approved = "approved"
    rejected = "rejected"
    reenrollment_required = "reenrollment_required"


class NotificationType(str, enum.Enum):
    attendance_marked = "attendance_marked"
    attendance_review = "attendance_review"
    attendance_corrected = "attendance_corrected"
    low_attendance = "low_attendance"
    session_opened = "session_opened"
    session_cancelled = "session_cancelled"
    face_enrollment = "face_enrollment"
    announcement = "announcement"


def pg_enum(enum_cls: type[enum.Enum], name: str) -> Enum:
    """Native PostgreSQL enum that stores the lowercase values."""
    return Enum(
        enum_cls,
        name=name,
        values_callable=lambda e: [m.value for m in e],
        validate_strings=True,
    )
