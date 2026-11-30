"""Dashboard responses. Field names match docs/API_DOCUMENTATION.md and the
Flutter models in mobile_app/lib/models/dashboard.dart."""

import uuid
from datetime import datetime

from pydantic import BaseModel

from app.models import AttendanceStatus, SessionStatus


class SubjectAttendanceOut(BaseModel):
    subject_id: uuid.UUID
    code: str
    name: str
    conducted: int
    present: int
    percent: float | None


class RecentAttendanceOut(BaseModel):
    session_id: uuid.UUID
    subject_name: str
    starts_at: datetime
    status: AttendanceStatus


class StudentDashboardOut(BaseModel):
    overall_percent: float | None
    conducted: int
    present: int
    absent: int
    pending_review: int
    min_percent: float
    subjects: list[SubjectAttendanceOut]
    recent: list[RecentAttendanceOut]


class SessionSummaryOut(BaseModel):
    id: uuid.UUID
    subject_code: str
    subject_name: str
    section_label: str
    starts_at: datetime
    ends_at: datetime
    status: SessionStatus
    present_count: int
    total_students: int


class FacultyDashboardOut(BaseModel):
    assigned_subjects: int
    assigned_sections: int
    total_students: int
    average_percent: float | None
    min_percent: float
    today_sessions: list[SessionSummaryOut]
    recent_sessions: list[SessionSummaryOut]


class MonthPointOut(BaseModel):
    month: str  # "YYYY-MM"
    percent: float | None


class AdminDashboardOut(BaseModel):
    total_students: int
    total_faculty: int
    total_departments: int
    total_classes: int
    today_sessions: int
    today_present: int
    today_absent: int
    average_percent: float | None
    min_percent: float
    monthly_trend: list[MonthPointOut]
