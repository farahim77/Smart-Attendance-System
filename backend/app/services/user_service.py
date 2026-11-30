"""User management for administrators.

New accounts get a random temporary password, shown to the admin ONCE, and
must change it at first login. Deactivation is a soft delete: the account
can't sign in and all its sessions end immediately, but history is kept.
"""

import csv
import io
import secrets
import string
import uuid
from datetime import UTC, datetime

from email_validator import EmailNotValidError, validate_email
from fastapi import Request
from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.security import hash_password
from app.models import (
    Class,
    Course,
    Department,
    EnrollmentStatus,
    Faculty,
    FacultySubjectAssignment,
    RefreshToken,
    Section,
    Student,
    StudentEnrollment,
    User,
    UserRole,
)
from app.schemas import users as s
from app.schemas.common import Page
from app.services import audit_service
from app.services.db_utils import changes, commit_or_conflict, get_or_404, unique_conflict

DUPLICATE = "That email, roll number or employee code is already in use."


def temporary_password() -> str:
    """10 random characters, always with letters and digits, no look-alikes."""
    letters = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz"
    digits = "23456789"
    chars = [secrets.choice(letters) for _ in range(7)] + [secrets.choice(digits) for _ in range(3)]
    secrets.SystemRandom().shuffle(chars)
    return "".join(chars)


def _end_sessions(db: Session, user: User) -> None:
    user.token_version += 1
    db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user.id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=datetime.now(UTC))
    )


# ------------------------------------------------------------- read side --

def _active_enrollment(db: Session, student_id: uuid.UUID) -> StudentEnrollment | None:
    return db.scalar(
        select(StudentEnrollment)
        .where(StudentEnrollment.student_id == student_id,
               StudentEnrollment.status == EnrollmentStatus.active)
        .order_by(StudentEnrollment.created_at.desc())
    )


def user_detail(db: Session, user: User) -> s.UserDetail:
    detail = s.UserDetail(
        id=user.id, email=user.email, full_name=user.full_name, phone=user.phone, role=user.role,
        is_active=user.is_active, must_change_password=user.must_change_password,
        last_login_at=user.last_login_at, created_at=user.created_at,
    )
    student = db.scalar(select(Student).where(Student.user_id == user.id))
    if student:
        enr = _active_enrollment(db, student.id)
        section = db.get(Section, enr.section_id) if enr else None
        detail.student = s.StudentInfo(
            student_id=student.id, roll_number=student.roll_number,
            enrollment_number=student.enrollment_number,
            department_id=student.department_id,
            department_name=db.get(Department, student.department_id).name,
            course_id=student.course_id, course_name=db.get(Course, student.course_id).name,
            admission_year=student.admission_year,
            enrollment_id=enr.id if enr else None,
            section_id=section.id if section else None,
            section_label=section.label if section else None,
        )
    faculty = db.scalar(select(Faculty).where(Faculty.user_id == user.id))
    if faculty:
        detail.faculty = s.FacultyInfo(
            faculty_id=faculty.id, employee_code=faculty.employee_code,
            department_id=faculty.department_id,
            department_name=db.get(Department, faculty.department_id).name,
            designation=faculty.designation,
            active_assignments=db.scalar(
                select(func.count()).select_from(FacultySubjectAssignment).where(
                    FacultySubjectAssignment.faculty_id == faculty.id,
                    FacultySubjectAssignment.is_active.is_(True),
                )
            ) or 0,
        )
    return detail


def list_users(
    db: Session, *, role: UserRole | None, q: str | None, active: bool | None,
    section_id: uuid.UUID | None, page: int, page_size: int,
) -> Page[s.UserListItem]:
    query = (
        select(User, Student.roll_number, Faculty.employee_code, Department.name,
               func.coalesce(Student.id, Faculty.id))
        .outerjoin(Student, Student.user_id == User.id)
        .outerjoin(Faculty, Faculty.user_id == User.id)
        .outerjoin(Department, Department.id == func.coalesce(Student.department_id, Faculty.department_id))
    )
    if role:
        query = query.where(User.role == role)
    if active is not None:
        query = query.where(User.is_active.is_(active))
    if section_id:
        query = query.join(StudentEnrollment, StudentEnrollment.student_id == Student.id).where(
            StudentEnrollment.section_id == section_id,
            StudentEnrollment.status == EnrollmentStatus.active,
        )
    if q:
        like = f"%{q.strip().lower()}%"
        query = query.where(or_(
            func.lower(User.full_name).like(like), User.email.like(like),
            func.lower(Student.roll_number).like(like), func.lower(Faculty.employee_code).like(like),
        ))
    total = db.scalar(select(func.count()).select_from(query.subquery())) or 0
    rows = db.execute(
        query.order_by(User.full_name).offset((page - 1) * page_size).limit(page_size)
    ).all()

    # Section labels for the students on this page.
    student_user_ids = [u.id for u, roll, *_ in rows if roll is not None]
    labels: dict[uuid.UUID, str] = {}
    if student_user_ids:
        for user_id, class_name, sec_name in db.execute(
            select(Student.user_id, Class.name, Section.name)
            .join(StudentEnrollment, StudentEnrollment.student_id == Student.id)
            .join(Section, Section.id == StudentEnrollment.section_id)
            .join(Class, Class.id == Section.class_id)
            .where(Student.user_id.in_(student_user_ids),
                   StudentEnrollment.status == EnrollmentStatus.active)
        ):
            labels[user_id] = f"{class_name} {sec_name}"

    items = [
        s.UserListItem(
            id=u.id, email=u.email, full_name=u.full_name, role=u.role, is_active=u.is_active,
            must_change_password=u.must_change_password, last_login_at=u.last_login_at,
            identifier=roll or emp,
            subtitle=labels.get(u.id, "No section") if roll is not None else dept,
            profile_id=profile_id,
        )
        for u, roll, emp, dept, profile_id in rows
    ]
    return Page(items=items, total=total, page=page, page_size=page_size)


# ------------------------------------------------------------ write side --

def _new_user(db: Session, body: s.AdminCreate, role: UserRole) -> tuple[User, str]:
    password = temporary_password()
    user = User(email=body.email, full_name=body.full_name, phone=body.phone or None, role=role,
                password_hash=hash_password(password), must_change_password=True)
    db.add(user)
    db.flush()
    return user, password


def _check_course(db: Session, department_id: uuid.UUID, course_id: uuid.UUID) -> None:
    get_or_404(db, Department, department_id, "Department")
    course = get_or_404(db, Course, course_id, "Course")
    if course.department_id != department_id:
        raise AppError(422, "validation_error", "That course belongs to a different department.")


def _section_for_course(db: Session, section_id: uuid.UUID, course_id: uuid.UUID) -> Section:
    section = get_or_404(db, Section, section_id, "Section")
    if section.class_.course_id != course_id:
        raise AppError(422, "validation_error", "That section belongs to a different course.")
    return section


def _created(db: Session, actor: User, user: User, password: str, request: Request | None) -> s.CreatedUser:
    audit_service.record(db, action="user.create", actor_user_id=actor.id, entity_type="user",
                         entity_id=user.id, new_values={"email": user.email, "role": user.role.value},
                         request=request)
    commit_or_conflict(db, DUPLICATE)
    return s.CreatedUser(user=user_detail(db, user), temporary_password=password)


def create_admin(db, actor, body: s.AdminCreate, request) -> s.CreatedUser:
    with unique_conflict(db, DUPLICATE):
        user, password = _new_user(db, body, UserRole.admin)
    return _created(db, actor, user, password, request)


def create_faculty(db, actor, body: s.FacultyCreate, request) -> s.CreatedUser:
    get_or_404(db, Department, body.department_id, "Department")
    with unique_conflict(db, DUPLICATE):
        user, password = _new_user(db, body, UserRole.faculty)
        db.add(Faculty(user_id=user.id, employee_code=body.employee_code,
                       department_id=body.department_id, designation=body.designation or None))
        db.flush()
    return _created(db, actor, user, password, request)


def create_student(db, actor, body: s.StudentCreate, request) -> s.CreatedUser:
    _check_course(db, body.department_id, body.course_id)
    section = _section_for_course(db, body.section_id, body.course_id) if body.section_id else None
    with unique_conflict(db, DUPLICATE):
        user, password = _new_user(db, body, UserRole.student)
        student = Student(user_id=user.id, roll_number=body.roll_number,
                          enrollment_number=body.enrollment_number or None,
                          department_id=body.department_id, course_id=body.course_id,
                          admission_year=body.admission_year)
        db.add(student)
        db.flush()
        if section:
            db.add(StudentEnrollment(student_id=student.id, section_id=section.id, class_id=section.class_id))
            db.flush()
    return _created(db, actor, user, password, request)


def update_user(db, actor, user_id: uuid.UUID, body: s.UserUpdate, request) -> s.UserDetail:
    user = get_or_404(db, User, user_id, "User")
    data = body.model_dump(exclude_unset=True)
    old, new = {}, {}

    user_fields = {k: data[k] for k in ("email", "full_name", "phone") if k in data}
    user_fields = {k: v for k, v in user_fields.items() if v is not None or k == "phone"}
    o, n = changes(user, user_fields)
    old.update(o)
    new.update(n)

    student = db.scalar(select(Student).where(Student.user_id == user.id))
    faculty = db.scalar(select(Faculty).where(Faculty.user_id == user.id))
    if student:
        fields = {k: data[k] for k in ("roll_number", "enrollment_number", "admission_year") if k in data}
        fields = {k: v for k, v in fields.items() if v is not None or k == "enrollment_number"}
        if data.get("department_id"):
            _check_course(db, data["department_id"], student.course_id)
            fields["department_id"] = data["department_id"]
        o, n = changes(student, fields)
        old.update(o)
        new.update(n)
    if faculty:
        fields = {k: data[k] for k in ("employee_code", "designation") if k in data}
        fields = {k: v for k, v in fields.items() if v is not None or k == "designation"}
        if data.get("department_id"):
            get_or_404(db, Department, data["department_id"], "Department")
            fields["department_id"] = data["department_id"]
        o, n = changes(faculty, fields)
        old.update(o)
        new.update(n)

    if new:
        audit_service.record(db, action="user.update", actor_user_id=actor.id, entity_type="user",
                             entity_id=user.id, old_values=old, new_values=new, request=request)
        commit_or_conflict(db, DUPLICATE)
    return user_detail(db, user)


def set_active(db, actor: User, user_id: uuid.UUID, active: bool, request) -> s.UserDetail:
    user = get_or_404(db, User, user_id, "User")
    if user.id == actor.id and not active:
        raise AppError(422, "validation_error", "You can't deactivate your own account.")
    if user.is_active != active:
        user.is_active = active
        if not active:
            _end_sessions(db, user)
        audit_service.record(db, action="user.activate" if active else "user.deactivate",
                             actor_user_id=actor.id, entity_type="user", entity_id=user.id,
                             request=request)
        db.commit()
    return user_detail(db, user)


def reset_password(db, actor: User, user_id: uuid.UUID, request) -> s.TemporaryPassword:
    user = get_or_404(db, User, user_id, "User")
    password = temporary_password()
    user.password_hash = hash_password(password)
    user.must_change_password = True
    user.failed_login_count = 0
    user.locked_until = None
    _end_sessions(db, user)
    audit_service.record(db, action="user.password_reset_by_admin", actor_user_id=actor.id,
                         entity_type="user", entity_id=user.id, request=request)
    db.commit()
    return s.TemporaryPassword(temporary_password=password)


# ---------------------------------------------------------------- import --

MAX_IMPORT_ROWS = 500
REQUIRED_COLUMNS = ("full_name", "email", "roll_number")


def import_students(db, actor: User, body: s.ImportRequest, request) -> s.ImportResult:
    """All-or-nothing: if any row has a problem, nothing is created and every
    problem is reported with its row number."""
    _check_course(db, body.department_id, body.course_id)
    section = _section_for_course(db, body.section_id, body.course_id) if body.section_id else None

    reader = csv.DictReader(io.StringIO(body.csv_text.strip()))
    headers = [h.strip().lower() for h in (reader.fieldnames or [])]
    missing = [c for c in REQUIRED_COLUMNS if c not in headers]
    if missing:
        return s.ImportResult(created=[], errors=[s.ImportRowError(
            row=1, message=f"Missing column(s): {', '.join(missing)}. "
                           "First line must be: full_name,email,roll_number[,enrollment_number][,phone]")])

    rows, errors = [], []
    seen_emails, seen_rolls = set(), set()
    for line_no, raw in enumerate(reader, start=2):
        row = {(k or "").strip().lower(): (v or "").strip() for k, v in raw.items()}
        if not any(row.values()):
            continue
        name, email, roll = row.get("full_name", ""), row.get("email", "").lower(), row.get("roll_number", "").upper()
        problem = None
        if len(name) < 2:
            problem = "full_name is missing"
        elif not roll or len(roll) > 30:
            problem = "roll_number is missing or too long"
        else:
            try:
                email = validate_email(email, check_deliverability=False).normalized.lower()
            except EmailNotValidError:
                problem = f"'{email}' is not a valid email"
        if not problem and email in seen_emails:
            problem = f"email {email} appears twice in the file"
        if not problem and roll in seen_rolls:
            problem = f"roll_number {roll} appears twice in the file"
        if problem:
            errors.append(s.ImportRowError(row=line_no, message=problem))
            continue
        seen_emails.add(email)
        seen_rolls.add(roll)
        rows.append((line_no, name, email, roll, row.get("enrollment_number") or None, row.get("phone") or None))
        if len(rows) > MAX_IMPORT_ROWS:
            return s.ImportResult(created=[], errors=[s.ImportRowError(
                row=line_no, message=f"At most {MAX_IMPORT_ROWS} students per import.")])

    if rows:
        taken_emails = set(db.scalars(select(User.email).where(User.email.in_([r[2] for r in rows]))))
        taken_rolls = set(db.scalars(select(Student.roll_number).where(Student.roll_number.in_([r[3] for r in rows]))))
        for line_no, _, email, roll, *_ in rows:
            if email in taken_emails:
                errors.append(s.ImportRowError(row=line_no, message=f"email {email} already has an account"))
            elif roll in taken_rolls:
                errors.append(s.ImportRowError(row=line_no, message=f"roll_number {roll} already exists"))
    if not rows and not errors:
        errors.append(s.ImportRowError(row=2, message="The file has no student rows."))
    if errors:
        return s.ImportResult(created=[], errors=sorted(errors, key=lambda e: e.row))

    created = []
    for _, name, email, roll, enrollment_no, phone in rows:
        password = temporary_password()
        user = User(email=email, full_name=name, phone=phone, role=UserRole.student,
                    password_hash=hash_password(password), must_change_password=True)
        db.add(user)
        db.flush()
        student = Student(user_id=user.id, roll_number=roll, enrollment_number=enrollment_no,
                          department_id=body.department_id, course_id=body.course_id,
                          admission_year=body.admission_year)
        db.add(student)
        db.flush()
        if section:
            db.add(StudentEnrollment(student_id=student.id, section_id=section.id, class_id=section.class_id))
        created.append(s.ImportedStudent(email=email, full_name=name, roll_number=roll, temporary_password=password))
    audit_service.record(db, action="user.import", actor_user_id=actor.id, entity_type="user",
                         new_values={"count": len(created), "section_id": str(body.section_id) if section else None},
                         request=request)
    commit_or_conflict(db, DUPLICATE)
    return s.ImportResult(created=created, errors=[])
