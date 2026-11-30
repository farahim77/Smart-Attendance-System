"""Departments, courses, subjects, classes and sections (admin only).

"Deleting" departments/courses/subjects/classes deactivates them (is_active =
false) so past attendance stays intact. Sections can be deleted only while
nothing refers to them.
"""

import uuid

from fastapi import Request
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.models import (
    AttendanceSession,
    Class,
    Course,
    Department,
    EnrollmentStatus,
    FacultySubjectAssignment,
    Section,
    StudentEnrollment,
    Subject,
    User,
)
from app.schemas import academic as s
from app.services import audit_service
from app.services.db_utils import changes, commit_or_conflict, get_or_404, unique_conflict


def _audit(db: Session, actor: User, action: str, entity: str, id_: uuid.UUID,
           old: dict | None, new: dict | None, request: Request | None) -> None:
    audit_service.record(db, action=action, actor_user_id=actor.id, entity_type=entity,
                         entity_id=id_, old_values=old, new_values=new, request=request)


def _create(db: Session, actor: User, obj, entity: str, conflict: str, request: Request | None):
    with unique_conflict(db, conflict):
        db.add(obj)
        db.flush()
    _audit(db, actor, f"{entity}.create", entity, obj.id, None,
           {k: str(v) for k, v in obj.__dict__.items() if not k.startswith("_")}, request)
    commit_or_conflict(db, conflict)
    db.refresh(obj)
    return obj


def _update(db: Session, actor: User, obj, data: dict, entity: str, conflict: str, request: Request | None):
    old, new = changes(obj, data)
    if new:
        _audit(db, actor, f"{entity}.update", entity, obj.id, old, new, request)
        commit_or_conflict(db, conflict)
        db.refresh(obj)
    return obj


# ------------------------------------------------------------ Departments --

def list_departments(db: Session, include_inactive: bool) -> list[Department]:
    q = select(Department).order_by(Department.name)
    if not include_inactive:
        q = q.where(Department.is_active.is_(True))
    return list(db.scalars(q))


def create_department(db, actor, body: s.DepartmentIn, request):
    return _create(db, actor, Department(code=body.code, name=body.name), "department",
                   "A department with that code or name already exists.", request)


def update_department(db, actor, id_, body: s.DepartmentUpdate, request):
    obj = get_or_404(db, Department, id_, "Department")
    return _update(db, actor, obj, body.model_dump(exclude_unset=True, exclude_none=True), "department",
                   "A department with that code or name already exists.", request)


# ---------------------------------------------------------------- Courses --

def list_courses(db: Session, department_id: uuid.UUID | None, include_inactive: bool) -> list[Course]:
    q = select(Course).order_by(Course.name)
    if department_id:
        q = q.where(Course.department_id == department_id)
    if not include_inactive:
        q = q.where(Course.is_active.is_(True))
    return list(db.scalars(q))


def create_course(db, actor, body: s.CourseIn, request):
    get_or_404(db, Department, body.department_id, "Department")
    return _create(db, actor, Course(**body.model_dump()), "course",
                   "A course with that code already exists.", request)


def update_course(db, actor, id_, body: s.CourseUpdate, request):
    obj = get_or_404(db, Course, id_, "Course")
    return _update(db, actor, obj, body.model_dump(exclude_unset=True, exclude_none=True), "course",
                   "A course with that code already exists.", request)


# --------------------------------------------------------------- Subjects --

def list_subjects(db: Session, course_id: uuid.UUID | None, include_inactive: bool) -> list[Subject]:
    q = select(Subject).order_by(Subject.semester, Subject.code)
    if course_id:
        q = q.where(Subject.course_id == course_id)
    if not include_inactive:
        q = q.where(Subject.is_active.is_(True))
    return list(db.scalars(q))


def create_subject(db, actor, body: s.SubjectIn, request):
    get_or_404(db, Course, body.course_id, "Course")
    return _create(db, actor, Subject(**body.model_dump()), "subject",
                   "This course already has a subject with that code.", request)


def update_subject(db, actor, id_, body: s.SubjectUpdate, request):
    obj = get_or_404(db, Subject, id_, "Subject")
    data = body.model_dump(exclude_unset=True)
    data = {k: v for k, v in data.items() if v is not None or k == "credits"}
    return _update(db, actor, obj, data, "subject",
                   "This course already has a subject with that code.", request)


# ---------------------------------------------------------------- Classes --

def list_classes(db: Session, course_id: uuid.UUID | None, include_inactive: bool) -> list[Class]:
    q = select(Class).order_by(Class.academic_year.desc(), Class.semester, Class.name)
    if course_id:
        q = q.where(Class.course_id == course_id)
    if not include_inactive:
        q = q.where(Class.is_active.is_(True))
    return list(db.scalars(q))


def create_class(db, actor, body: s.ClassIn, request):
    get_or_404(db, Course, body.course_id, "Course")
    return _create(db, actor, Class(**body.model_dump()), "class",
                   "This course already has a class for that academic year and semester.", request)


def update_class(db, actor, id_, body: s.ClassUpdate, request):
    obj = get_or_404(db, Class, id_, "Class")
    return _update(db, actor, obj, body.model_dump(exclude_unset=True, exclude_none=True), "class",
                   "This course already has a class for that academic year and semester.", request)


# --------------------------------------------------------------- Sections --

def section_out(db: Session, section: Section) -> s.SectionOut:
    count = db.scalar(
        select(func.count()).select_from(StudentEnrollment).where(
            StudentEnrollment.section_id == section.id,
            StudentEnrollment.status == EnrollmentStatus.active,
        )
    ) or 0
    return s.SectionOut(
        id=section.id, class_id=section.class_id, name=section.name, label=section.label,
        room=section.room,
        geo_lat=float(section.geo_lat) if section.geo_lat is not None else None,
        geo_lng=float(section.geo_lng) if section.geo_lng is not None else None,
        geo_radius_m=section.geo_radius_m, student_count=count,
    )


def list_sections(db: Session, class_id: uuid.UUID | None) -> list[s.SectionOut]:
    q = select(Section).join(Class).order_by(Class.name, Section.name)
    if class_id:
        q = q.where(Section.class_id == class_id)
    return [section_out(db, sec) for sec in db.scalars(q)]


def create_section(db, actor, body: s.SectionIn, request) -> s.SectionOut:
    get_or_404(db, Class, body.class_id, "Class")
    sec = _create(db, actor, Section(**body.model_dump()), "section",
                  "This class already has a section with that name.", request)
    return section_out(db, sec)


def update_section(db, actor, id_, body: s.SectionUpdate, request) -> s.SectionOut:
    obj = get_or_404(db, Section, id_, "Section")
    data = body.model_dump(exclude_unset=True)
    geo = [data.get(k, getattr(obj, k)) for k in ("geo_lat", "geo_lng", "geo_radius_m")]
    if any(v is not None for v in geo) and not all(v is not None for v in geo):
        raise AppError(422, "validation_error",
                       "Set latitude, longitude and radius together (or clear all three).")
    if "name" in data and data["name"] is None:
        del data["name"]
    sec = _update(db, actor, obj, data, "section",
                  "This class already has a section with that name.", request)
    return section_out(db, sec)


def delete_section(db, actor, id_, request) -> None:
    obj = get_or_404(db, Section, id_, "Section")
    used = any(
        db.scalar(select(func.count()).select_from(model).where(model.section_id == obj.id))
        for model in (StudentEnrollment, FacultySubjectAssignment, AttendanceSession)
    )
    if used:
        raise AppError(409, "conflict",
                       "This section has students, assignments or attendance, so it can't be deleted.")
    _audit(db, actor, "section.delete", "section", obj.id, {"name": obj.name}, None, request)
    db.delete(obj)
    db.commit()
