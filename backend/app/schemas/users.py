import uuid
from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, EmailStr, Field, StringConstraints, field_validator

from app.models import UserRole

FullName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=120)]
Phone = Annotated[str, StringConstraints(strip_whitespace=True, max_length=20, pattern=r"^[0-9+()\- ]*$")]
RollNumber = Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=30)]
EmployeeCode = Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=30)]


class _EmailLower(BaseModel):
    @field_validator("email", mode="after", check_fields=False)
    @classmethod
    def _lower(cls, v: str | None) -> str | None:
        return v.lower() if v else v


class AdminCreate(_EmailLower):
    email: EmailStr
    full_name: FullName
    phone: Phone | None = None


class FacultyCreate(AdminCreate):
    employee_code: EmployeeCode
    department_id: uuid.UUID
    designation: Annotated[str, StringConstraints(strip_whitespace=True, max_length=60)] | None = None


class StudentCreate(AdminCreate):
    roll_number: RollNumber
    enrollment_number: Annotated[str, StringConstraints(strip_whitespace=True, max_length=40)] | None = None
    department_id: uuid.UUID
    course_id: uuid.UUID
    admission_year: int = Field(ge=2000, le=2100)
    section_id: uuid.UUID | None = None


class UserUpdate(_EmailLower):
    email: EmailStr | None = None
    full_name: FullName | None = None
    phone: Phone | None = None
    # Student-only
    roll_number: RollNumber | None = None
    enrollment_number: Annotated[str, StringConstraints(strip_whitespace=True, max_length=40)] | None = None
    admission_year: int | None = Field(default=None, ge=2000, le=2100)
    # Faculty-only
    employee_code: EmployeeCode | None = None
    designation: Annotated[str, StringConstraints(strip_whitespace=True, max_length=60)] | None = None
    # Both
    department_id: uuid.UUID | None = None


class StudentInfo(BaseModel):
    student_id: uuid.UUID
    roll_number: str
    enrollment_number: str | None
    department_id: uuid.UUID
    department_name: str
    course_id: uuid.UUID
    course_name: str
    admission_year: int
    enrollment_id: uuid.UUID | None
    section_id: uuid.UUID | None
    section_label: str | None


class FacultyInfo(BaseModel):
    faculty_id: uuid.UUID
    employee_code: str
    department_id: uuid.UUID
    department_name: str
    designation: str | None
    active_assignments: int


class UserListItem(BaseModel):
    id: uuid.UUID
    email: str
    full_name: str
    role: UserRole
    is_active: bool
    must_change_password: bool
    last_login_at: datetime | None
    identifier: str | None  # roll number or employee code
    subtitle: str | None  # section (students) / department (faculty)
    profile_id: uuid.UUID | None  # student id or faculty id (for assignments/enrollments)


class UserDetail(BaseModel):
    id: uuid.UUID
    email: str
    full_name: str
    phone: str | None
    role: UserRole
    is_active: bool
    must_change_password: bool
    last_login_at: datetime | None
    created_at: datetime
    student: StudentInfo | None = None
    faculty: FacultyInfo | None = None


class CreatedUser(BaseModel):
    user: UserDetail
    temporary_password: str


class TemporaryPassword(BaseModel):
    temporary_password: str


class ImportRequest(BaseModel):
    csv_text: str = Field(min_length=1, max_length=200_000)
    department_id: uuid.UUID
    course_id: uuid.UUID
    admission_year: int = Field(ge=2000, le=2100)
    section_id: uuid.UUID | None = None


class ImportedStudent(BaseModel):
    email: str
    full_name: str
    roll_number: str
    temporary_password: str


class ImportRowError(BaseModel):
    row: int
    message: str


class ImportResult(BaseModel):
    created: list[ImportedStudent]
    errors: list[ImportRowError]
