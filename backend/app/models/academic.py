import uuid
from datetime import date

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    SmallInteger,
    String,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, Timestamps, UUIDPrimaryKey
from app.models.enums import EnrollmentStatus, pg_enum


class Department(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "departments"

    code: Mapped[str] = mapped_column(String(10), nullable=False, unique=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False, unique=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true", default=True)


class Course(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "courses"

    department_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("departments.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    code: Mapped[str] = mapped_column(String(20), nullable=False, unique=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    duration_years: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    total_semesters: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true", default=True)

    __table_args__ = (
        CheckConstraint("duration_years BETWEEN 1 AND 6", name="duration_years_range"),
        CheckConstraint("total_semesters BETWEEN 1 AND 12", name="total_semesters_range"),
    )


class Subject(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "subjects"

    course_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("courses.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    code: Mapped[str] = mapped_column(String(20), nullable=False)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    semester: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    credits: Mapped[int | None] = mapped_column(SmallInteger)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true", default=True)

    __table_args__ = (
        UniqueConstraint("course_id", "code"),
        CheckConstraint("semester BETWEEN 1 AND 12", name="semester_range"),
    )


class Class(UUIDPrimaryKey, Timestamps, Base):
    """A batch of a course in one academic year + semester, e.g. 'SE Comp 2026-27 Sem 3'."""

    __tablename__ = "classes"

    course_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("courses.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    academic_year: Mapped[str] = mapped_column(String(9), nullable=False)
    semester: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    name: Mapped[str] = mapped_column(String(80), nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true", default=True)

    sections: Mapped[list["Section"]] = relationship(back_populates="class_")

    __table_args__ = (
        UniqueConstraint("course_id", "academic_year", "semester"),
        CheckConstraint("academic_year ~ '^[0-9]{4}-[0-9]{2}$'", name="academic_year_format"),
        CheckConstraint("semester BETWEEN 1 AND 12", name="semester_range"),
    )


class Section(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "sections"

    class_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("classes.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(10), nullable=False)
    room: Mapped[str | None] = mapped_column(String(30))
    # Optional classroom geofence (off unless the admin enables it).
    geo_lat: Mapped[float | None] = mapped_column(Numeric(9, 6))
    geo_lng: Mapped[float | None] = mapped_column(Numeric(9, 6))
    geo_radius_m: Mapped[int | None] = mapped_column(Integer)

    class_: Mapped[Class] = relationship(back_populates="sections")

    __table_args__ = (
        UniqueConstraint("class_id", "name"),
        CheckConstraint("geo_radius_m IS NULL OR geo_radius_m BETWEEN 10 AND 2000", name="geo_radius_range"),
    )

    @property
    def label(self) -> str:
        return f"{self.class_.name} {self.name}"


class StudentEnrollment(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "student_enrollments"

    student_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("students.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    section_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sections.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    # Copied from the section so "one active section per class" can be a DB rule.
    class_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("classes.id", ondelete="RESTRICT"), nullable=False
    )
    status: Mapped[EnrollmentStatus] = mapped_column(
        pg_enum(EnrollmentStatus, "enrollment_status"),
        nullable=False,
        server_default="active",
        default=EnrollmentStatus.active,
    )
    enrolled_on: Mapped[date] = mapped_column(Date, nullable=False, server_default=text("CURRENT_DATE"))
    left_on: Mapped[date | None] = mapped_column(Date)

    __table_args__ = (
        UniqueConstraint("student_id", "section_id"),
        Index(
            "uq_student_enrollments_one_active_per_class",
            "student_id",
            "class_id",
            unique=True,
            postgresql_where=text("status = 'active'"),
        ),
    )


class FacultySubjectAssignment(UUIDPrimaryKey, Timestamps, Base):
    __tablename__ = "faculty_subject_assignments"

    faculty_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("faculty.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    subject_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("subjects.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    section_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sections.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true", default=True)

    __table_args__ = (UniqueConstraint("faculty_id", "subject_id", "section_id"),)
