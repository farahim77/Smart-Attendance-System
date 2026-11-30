import uuid
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
Code = Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=20,
                                        pattern=r"^[A-Za-z0-9][A-Za-z0-9_-]*$")]


class _Out(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ------------------------------------------------------------ Department --

class DepartmentIn(BaseModel):
    code: Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=10,
                                           pattern=r"^[A-Za-z0-9][A-Za-z0-9_-]*$")]
    name: Name


class DepartmentUpdate(BaseModel):
    code: Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=10,
                                           pattern=r"^[A-Za-z0-9][A-Za-z0-9_-]*$")] | None = None
    name: Name | None = None
    is_active: bool | None = None


class DepartmentOut(_Out):
    id: uuid.UUID
    code: str
    name: str
    is_active: bool


# ---------------------------------------------------------------- Course --

class CourseIn(BaseModel):
    department_id: uuid.UUID
    code: Code
    name: Name
    duration_years: int = Field(ge=1, le=6)
    total_semesters: int = Field(ge=1, le=12)


class CourseUpdate(BaseModel):
    code: Code | None = None
    name: Name | None = None
    duration_years: int | None = Field(default=None, ge=1, le=6)
    total_semesters: int | None = Field(default=None, ge=1, le=12)
    is_active: bool | None = None


class CourseOut(_Out):
    id: uuid.UUID
    department_id: uuid.UUID
    code: str
    name: str
    duration_years: int
    total_semesters: int
    is_active: bool


# --------------------------------------------------------------- Subject --

class SubjectIn(BaseModel):
    course_id: uuid.UUID
    code: Code
    name: Name
    semester: int = Field(ge=1, le=12)
    credits: int | None = Field(default=None, ge=0, le=30)


class SubjectUpdate(BaseModel):
    code: Code | None = None
    name: Name | None = None
    semester: int | None = Field(default=None, ge=1, le=12)
    credits: int | None = Field(default=None, ge=0, le=30)
    is_active: bool | None = None


class SubjectOut(_Out):
    id: uuid.UUID
    course_id: uuid.UUID
    code: str
    name: str
    semester: int
    credits: int | None
    is_active: bool


# ----------------------------------------------------------------- Class --

AcademicYear = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^\d{4}-\d{2}$")]


class ClassIn(BaseModel):
    course_id: uuid.UUID
    academic_year: AcademicYear
    semester: int = Field(ge=1, le=12)
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]


class ClassUpdate(BaseModel):
    academic_year: AcademicYear | None = None
    semester: int | None = Field(default=None, ge=1, le=12)
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)] | None = None
    is_active: bool | None = None


class ClassOut(_Out):
    id: uuid.UUID
    course_id: uuid.UUID
    academic_year: str
    semester: int
    name: str
    is_active: bool


# --------------------------------------------------------------- Section --

SectionName = Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=10)]


class SectionIn(BaseModel):
    class_id: uuid.UUID
    name: SectionName
    room: Annotated[str, StringConstraints(strip_whitespace=True, max_length=30)] | None = None


class SectionUpdate(BaseModel):
    name: SectionName | None = None
    room: Annotated[str, StringConstraints(strip_whitespace=True, max_length=30)] | None = None
    geo_lat: float | None = Field(default=None, ge=-90, le=90)
    geo_lng: float | None = Field(default=None, ge=-180, le=180)
    geo_radius_m: int | None = Field(default=None, ge=10, le=2000)


class SectionOut(BaseModel):
    id: uuid.UUID
    class_id: uuid.UUID
    name: str
    label: str
    room: str | None
    geo_lat: float | None
    geo_lng: float | None
    geo_radius_m: int | None
    student_count: int


# --------------------------------------------- Assignments & enrollments --

class AssignmentIn(BaseModel):
    faculty_id: uuid.UUID
    subject_id: uuid.UUID
    section_id: uuid.UUID


class AssignmentOut(BaseModel):
    id: uuid.UUID
    faculty_id: uuid.UUID
    faculty_name: str
    subject_id: uuid.UUID
    subject_code: str
    subject_name: str
    section_id: uuid.UUID
    section_label: str
    is_active: bool


class EnrollmentIn(BaseModel):
    student_id: uuid.UUID
    section_id: uuid.UUID


class EnrollmentOut(BaseModel):
    id: uuid.UUID
    student_id: uuid.UUID
    section_id: uuid.UUID
    section_label: str
    status: str


class SectionStudentOut(BaseModel):
    student_id: uuid.UUID
    user_id: uuid.UUID
    enrollment_id: uuid.UUID
    full_name: str
    email: str
    roll_number: str
    is_active: bool
    # Filled for faculty views: attendance in that faculty's subject(s).
    conducted: int | None = None
    present: int | None = None
    percent: float | None = None
