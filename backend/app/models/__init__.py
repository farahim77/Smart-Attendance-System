"""Importing this package registers every table with Base.metadata."""

from app.models.academic import (
    Class,
    Course,
    Department,
    FacultySubjectAssignment,
    Section,
    StudentEnrollment,
    Subject,
)
from app.models.attendance import AttendanceAttempt, AttendanceRecord, AttendanceSession
from app.models.enums import (
    AttemptStatus,
    AttendanceMethod,
    AttendanceStatus,
    EnrollmentStatus,
    FaceStatus,
    NotificationType,
    SessionStatus,
    UserRole,
)
from app.models.face import FaceEnrollment
from app.models.misc import AuditLog, Notification, SystemSetting
from app.models.user import DeviceToken, Faculty, PasswordResetToken, RefreshToken, Student, User

__all__ = [
    "AttemptStatus",
    "AttendanceAttempt",
    "AttendanceMethod",
    "AttendanceRecord",
    "AttendanceSession",
    "AttendanceStatus",
    "AuditLog",
    "Class",
    "Course",
    "Department",
    "DeviceToken",
    "EnrollmentStatus",
    "FaceEnrollment",
    "FaceStatus",
    "Faculty",
    "FacultySubjectAssignment",
    "Notification",
    "NotificationType",
    "PasswordResetToken",
    "RefreshToken",
    "Section",
    "SessionStatus",
    "Student",
    "StudentEnrollment",
    "Subject",
    "SystemSetting",
    "User",
    "UserRole",
]
