"""Faculty → subject + section assignments, and student → section enrollments."""

import uuid
from datetime import date

from fastapi import Request
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError, forbidden
from app.models import (
    AttendanceRecord,
    AttendanceSession,
    AttendanceStatus,
    EnrollmentStatus,
    Faculty,
    FacultySubjectAssignment,
    Section,
    SessionStatus,
    Student,
    StudentEnrollment,
    Subject,
    User,
)
from app.schemas import academic as s
from app.services import audit_service
from app.services.dashboard_service import Tally
from app.services.db_utils import commit_or_conflict, get_or_404
from app.services.settings_service import get_setting

# ------------------------------------------------------------ Assignments --


def _assignment_out(db: Session, a: FacultySubjectAssignment) -> s.AssignmentOut:
    faculty = db.get(Faculty, a.faculty_id)
    subject = db.get(Subject, a.subject_id)
    section = db.get(Section, a.section_id)
    return s.AssignmentOut(
        id=a.id, faculty_id=a.faculty_id, faculty_name=faculty.user.full_name,
        subject_id=a.subject_id, subject_code=subject.code, subject_name=subject.name,
        section_id=a.section_id, section_label=section.label, is_active=a.is_active,
    )


def list_assignments(db: Session, *, section_id: uuid.UUID | None, faculty_id: uuid.UUID | None,
                     subject_id: uuid.UUID | None) -> list[s.AssignmentOut]:
    q = select(FacultySubjectAssignment).where(FacultySubjectAssignment.is_active.is_(True))
    if section_id:
        q = q.where(FacultySubjectAssignment.section_id == section_id)
    if faculty_id:
        q = q.where(FacultySubjectAssignment.faculty_id == faculty_id)
    if subject_id:
        q = q.where(FacultySubjectAssignment.subject_id == subject_id)
    return sorted((_assignment_out(db, a) for a in db.scalars(q)),
                  key=lambda a: (a.section_label, a.subject_code))


def create_assignment(db: Session, actor: User, body: s.AssignmentIn, request: Request | None) -> s.AssignmentOut:
    faculty = get_or_404(db, Faculty, body.faculty_id, "Faculty member")
    subject = get_or_404(db, Subject, body.subject_id, "Subject")
    section = get_or_404(db, Section, body.section_id, "Section")
    if not faculty.user.is_active:
        raise AppError(422, "validation_error", "That faculty account is deactivated.")
    if subject.course_id != section.class_.course_id:
        raise AppError(422, "validation_error", "That subject isn't part of this section's course.")

    existing = db.scalar(select(FacultySubjectAssignment).where(
        FacultySubjectAssignment.faculty_id == faculty.id,
        FacultySubjectAssignment.subject_id == subject.id,
        FacultySubjectAssignment.section_id == section.id,
    ))
    if existing and existing.is_active:
        raise AppError(409, "conflict", "This faculty member already teaches that subject to this section.")
    if existing:
        existing.is_active = True
        assignment = existing
    else:
        assignment = FacultySubjectAssignment(faculty_id=faculty.id, subject_id=subject.id, section_id=section.id)
        db.add(assignment)
    db.flush()
    audit_service.record(db, action="assignment.create", actor_user_id=actor.id, entity_type="assignment",
                         entity_id=assignment.id, new_values=body.model_dump(mode="json"), request=request)
    commit_or_conflict(db, "That assignment already exists.")
    return _assignment_out(db, assignment)


def remove_assignment(db: Session, actor: User, id_: uuid.UUID, request: Request | None) -> None:
    a = get_or_404(db, FacultySubjectAssignment, id_, "Assignment")
    if a.is_active:
        a.is_active = False
        audit_service.record(db, action="assignment.remove", actor_user_id=actor.id,
                             entity_type="assignment", entity_id=a.id, request=request)
        db.commit()


# ------------------------------------------------------------ Enrollments --


def enroll(db: Session, actor: User, body: s.EnrollmentIn, request: Request | None) -> s.EnrollmentOut:
    """Puts a student in a section. If they're already in another section of
    the same class, that enrollment is marked 'transferred'."""
    student = get_or_404(db, Student, body.student_id, "Student")
    section = get_or_404(db, Section, body.section_id, "Section")
    if section.class_.course_id != student.course_id:
        raise AppError(422, "validation_error", "That section belongs to a different course than the student.")

    current = db.scalar(select(StudentEnrollment).where(
        StudentEnrollment.student_id == student.id,
        StudentEnrollment.class_id == section.class_id,
        StudentEnrollment.status == EnrollmentStatus.active,
    ).with_for_update())
    if current and current.section_id == section.id:
        raise AppError(409, "conflict", "The student is already in this section.")
    if current:
        current.status = EnrollmentStatus.transferred
        current.left_on = date.today()
        db.flush()

    row = db.scalar(select(StudentEnrollment).where(
        StudentEnrollment.student_id == student.id, StudentEnrollment.section_id == section.id))
    if row:
        row.status = EnrollmentStatus.active
        row.left_on = None
        row.enrolled_on = date.today()
    else:
        row = StudentEnrollment(student_id=student.id, section_id=section.id, class_id=section.class_id)
        db.add(row)
    db.flush()
    audit_service.record(db, action="enrollment.create", actor_user_id=actor.id, entity_type="enrollment",
                         entity_id=row.id,
                         old_values={"section_id": str(current.section_id)} if current else None,
                         new_values={"student_id": str(student.id), "section_id": str(section.id)},
                         request=request)
    commit_or_conflict(db, "The student is already in a section of this class.")
    return s.EnrollmentOut(id=row.id, student_id=student.id, section_id=section.id,
                           section_label=section.label, status=row.status.value)


def withdraw(db: Session, actor: User, id_: uuid.UUID, request: Request | None) -> None:
    row = get_or_404(db, StudentEnrollment, id_, "Enrollment")
    if row.status == EnrollmentStatus.active:
        row.status = EnrollmentStatus.withdrawn
        row.left_on = date.today()
        audit_service.record(db, action="enrollment.withdraw", actor_user_id=actor.id,
                             entity_type="enrollment", entity_id=row.id, request=request)
        db.commit()


# -------------------------------------------------------- Section rosters --


def section_students(
    db: Session, section_id: uuid.UUID, *, faculty_id: uuid.UUID | None = None,
    subject_id: uuid.UUID | None = None,
) -> list[s.SectionStudentOut]:
    """Active students of a section. With `faculty_id`, also each student's
    attendance in that faculty member's subject(s) for the section."""
    rows = db.execute(
        select(StudentEnrollment.id, Student.id, User.id, User.full_name, User.email,
               Student.roll_number, User.is_active)
        .join(Student, Student.id == StudentEnrollment.student_id)
        .join(User, User.id == Student.user_id)
        .where(StudentEnrollment.section_id == section_id,
               StudentEnrollment.status == EnrollmentStatus.active)
        .order_by(Student.roll_number)
    ).all()

    tallies: dict[uuid.UUID, Tally] = {}
    remove_excused = bool(get_setting(db, "count_excused"))
    if faculty_id is not None:
        q = (
            select(AttendanceRecord.student_id, AttendanceRecord.status, func.count())
            .join(AttendanceSession, AttendanceSession.id == AttendanceRecord.session_id)
            .where(AttendanceSession.section_id == section_id,
                   AttendanceSession.faculty_id == faculty_id,
                   AttendanceSession.status == SessionStatus.closed)
            .group_by(AttendanceRecord.student_id, AttendanceRecord.status)
        )
        if subject_id:
            q = q.where(AttendanceSession.subject_id == subject_id)
        for student_id, status, count in db.execute(q):
            tallies.setdefault(student_id, Tally()).add(AttendanceStatus(status), count)

    out = []
    for enr_id, student_id, user_id, name, email, roll, active in rows:
        item = s.SectionStudentOut(student_id=student_id, user_id=user_id, enrollment_id=enr_id,
                                   full_name=name, email=email, roll_number=roll, is_active=active)
        if faculty_id is not None:
            t = tallies.get(student_id, Tally())
            item.conducted = t.conducted(remove_excused)
            item.present = t.present
            item.percent = t.percent(remove_excused)
        out.append(item)
    return out


def faculty_can_see_section(db: Session, faculty: Faculty, section_id: uuid.UUID,
                            subject_id: uuid.UUID | None) -> None:
    q = select(FacultySubjectAssignment.id).where(
        FacultySubjectAssignment.faculty_id == faculty.id,
        FacultySubjectAssignment.section_id == section_id,
        FacultySubjectAssignment.is_active.is_(True),
    )
    if subject_id:
        q = q.where(FacultySubjectAssignment.subject_id == subject_id)
    if db.scalar(q) is None:
        raise forbidden("You aren't assigned to teach this section.")
