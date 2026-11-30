"""Audit-log browsing (admin), faculty class list, student profile."""

from sqlalchemy import func, select
from sqlalchemy.orm import Session, aliased

from app.core.errors import AppError
from app.models import (
    AuditLog,
    Class,
    Course,
    Department,
    EnrollmentStatus,
    Faculty,
    FacultySubjectAssignment,
    Section,
    Student,
    StudentEnrollment,
    Subject,
    User,
)
from app.schemas.common import Page
from app.schemas.misc import AuditLogOut, FacultyClassOut, StudentProfileOut


def audit_logs(db: Session, *, action: str | None, page: int, page_size: int) -> Page[AuditLogOut]:
    actor = aliased(User)
    q = select(AuditLog, actor.full_name).outerjoin(actor, actor.id == AuditLog.actor_user_id)
    if action:
        q = q.where(AuditLog.action.like(f"{action}%"))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.execute(q.order_by(AuditLog.id.desc()).offset((page - 1) * page_size).limit(page_size)).all()
    return Page(
        items=[
            AuditLogOut(
                id=log.id, created_at=log.created_at, action=log.action, actor_name=name,
                entity_type=log.entity_type, entity_id=log.entity_id, old_values=log.old_values,
                new_values=log.new_values, reason=log.reason,
                ip_address=str(log.ip_address) if log.ip_address else None,
            )
            for log, name in rows
        ],
        total=total, page=page, page_size=page_size,
    )


def faculty_for(db: Session, user: User) -> Faculty:
    faculty = db.scalar(select(Faculty).where(Faculty.user_id == user.id))
    if faculty is None:
        raise AppError(404, "profile_missing",
                       "Your faculty profile hasn't been set up yet. Please contact your administrator.")
    return faculty


def faculty_classes(db: Session, faculty: Faculty) -> list[FacultyClassOut]:
    counts = (
        select(StudentEnrollment.section_id, func.count().label("n"))
        .where(StudentEnrollment.status == EnrollmentStatus.active)
        .group_by(StudentEnrollment.section_id)
        .subquery()
    )
    rows = db.execute(
        select(FacultySubjectAssignment.id, Subject.id, Subject.code, Subject.name,
               Section.id, Class.name, Section.name, func.coalesce(counts.c.n, 0))
        .join(Subject, Subject.id == FacultySubjectAssignment.subject_id)
        .join(Section, Section.id == FacultySubjectAssignment.section_id)
        .join(Class, Class.id == Section.class_id)
        .outerjoin(counts, counts.c.section_id == Section.id)
        .where(FacultySubjectAssignment.faculty_id == faculty.id,
               FacultySubjectAssignment.is_active.is_(True))
        .order_by(Class.name, Section.name, Subject.code)
    ).all()
    return [
        FacultyClassOut(assignment_id=a, subject_id=sid, subject_code=code, subject_name=name,
                        section_id=sec, section_label=f"{cname} {sname}", student_count=n)
        for a, sid, code, name, sec, cname, sname, n in rows
    ]


def student_profile(db: Session, user: User) -> StudentProfileOut:
    student = db.scalar(select(Student).where(Student.user_id == user.id))
    if student is None:
        raise AppError(404, "profile_missing",
                       "Your student profile hasn't been set up yet. Please contact your administrator.")
    enr = db.scalar(
        select(StudentEnrollment)
        .where(StudentEnrollment.student_id == student.id, StudentEnrollment.status == EnrollmentStatus.active)
        .order_by(StudentEnrollment.created_at.desc())
    )
    section = db.get(Section, enr.section_id) if enr else None
    klass = section.class_ if section else None
    return StudentProfileOut(
        full_name=user.full_name, email=user.email, phone=user.phone,
        roll_number=student.roll_number, enrollment_number=student.enrollment_number,
        department_name=db.get(Department, student.department_id).name,
        course_name=db.get(Course, student.course_id).name,
        admission_year=student.admission_year,
        section_label=section.label if section else None,
        academic_year=klass.academic_year if klass else None,
        semester=klass.semester if klass else None,
    )
