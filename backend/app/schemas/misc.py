import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel


class SettingsOut(BaseModel):
    values: dict[str, Any]


class SettingsUpdate(BaseModel):
    values: dict[str, Any]


class AuditLogOut(BaseModel):
    id: int
    created_at: datetime
    action: str
    actor_name: str | None
    entity_type: str | None
    entity_id: str | None
    old_values: dict[str, Any] | None
    new_values: dict[str, Any] | None
    reason: str | None
    ip_address: str | None


class FacultyClassOut(BaseModel):
    assignment_id: uuid.UUID
    subject_id: uuid.UUID
    subject_code: str
    subject_name: str
    section_id: uuid.UUID
    section_label: str
    student_count: int


class StudentProfileOut(BaseModel):
    full_name: str
    email: str
    phone: str | None
    roll_number: str
    enrollment_number: str | None
    department_name: str
    course_name: str
    admission_year: int
    section_label: str | None
    academic_year: str | None
    semester: int | None
