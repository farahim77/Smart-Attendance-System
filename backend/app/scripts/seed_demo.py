"""Fill the SEPARATE demo database with realistic sample data.

    .venv\\Scripts\\python.exe -m app.scripts.seed_demo
    .venv\\Scripts\\python.exe -m app.scripts.seed_demo --reset   # wipe and re-create

Safety: this only ever connects to DEMO_DATABASE_URL, and refuses to run if
that URL is the same as DATABASE_URL. Real attendance data is never touched.

All demo accounts share one password, printed at the end (generated fresh
each run unless --password-stdin is given).
"""

import argparse
import os
import random
import secrets
import sys
from datetime import UTC, date, datetime, time, timedelta

from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, func, select, text
from sqlalchemy.orm import Session

from app.core.config import BACKEND_DIR, get_settings
from app.core.security import hash_password, password_problem
from app.models import (
    AttendanceMethod,
    AttendanceRecord,
    AttendanceSession,
    AttendanceStatus,
    Class,
    Course,
    Department,
    Faculty,
    FacultySubjectAssignment,
    Section,
    SessionStatus,
    Student,
    StudentEnrollment,
    Subject,
    User,
    UserRole,
)

STUDENT_NAMES = [
    "Aarav Patel", "Diya Sharma", "Vivaan Gupta", "Ananya Iyer", "Arjun Nair",
    "Ishita Reddy", "Kabir Singh", "Meera Joshi", "Rohan Desai", "Saanvi Kulkarni",
    "Tanvi Mehta", "Yash Chavan", "Neha Pillai", "Aditya Rao", "Pooja Menon",
    "Siddharth Bose", "Riya Kapoor", "Nikhil Jain",
]

# (code, name, faculty index) — each subject is taught to both sections.
SUBJECTS = [
    ("CS301", "Data Structures", 0),
    ("CS302", "Database Management Systems", 1),
    ("CS303", "Operating Systems", 0),
    ("CS304", "Computer Networks", 1),
]

# Per-student "how likely to attend" so dashboards show a realistic spread,
# including a few students below the 75% minimum.
ATTENDANCE_PROFILE = [0.95, 0.9, 0.88, 0.85, 0.82, 0.8, 0.78, 0.7, 0.62]


def _demo_url() -> str:
    settings = get_settings()
    if settings.demo_database_url is None:
        raise SystemExit("DEMO_DATABASE_URL is not set in backend/.env")
    demo = settings.demo_database_url.get_secret_value()
    if demo == settings.database_url.get_secret_value():
        raise SystemExit("Refusing: DEMO_DATABASE_URL must differ from DATABASE_URL.")
    return demo


def _migrate(url: str, reset: bool) -> None:
    engine = create_engine(url)
    if reset:
        with engine.begin() as conn:
            conn.execute(text("DROP SCHEMA public CASCADE"))
            conn.execute(text("CREATE SCHEMA public"))
    engine.dispose()
    os.environ["ALEMBIC_DATABASE_URL"] = url
    cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    cfg.set_main_option("script_location", str(BACKEND_DIR / "migrations"))
    command.upgrade(cfg, "head")


def _ist(day: date, hour: int, minute: int = 0) -> datetime:
    return datetime.combine(day, time(hour, minute), tzinfo=get_settings().tz).astimezone(UTC)


def seed(db: Session, password: str) -> None:
    rng = random.Random(42)
    pw_hash = hash_password(password)

    def user(email: str, name: str, role: UserRole) -> User:
        u = User(email=email, full_name=name, password_hash=pw_hash, role=role, must_change_password=False)
        db.add(u)
        db.flush()
        return u

    dept = Department(code="COMP", name="Computer Engineering")
    db.add(dept)
    db.flush()
    course = Course(department_id=dept.id, code="BTECH-CE", name="B.Tech Computer Engineering",
                    duration_years=4, total_semesters=8)
    db.add(course)
    db.flush()
    klass = Class(course_id=course.id, academic_year="2026-27", semester=3, name="SE Comp")
    db.add(klass)
    db.flush()
    sections = [Section(class_id=klass.id, name=n, room=f"Room 30{i + 1}") for i, n in enumerate("AB")]
    db.add_all(sections)
    db.flush()
    subjects = [Subject(course_id=course.id, code=c, name=n, semester=3, credits=4) for c, n, _ in SUBJECTS]
    db.add_all(subjects)
    db.flush()

    user("admin@demo.edu", "Priya Sharma", UserRole.admin)
    faculty = []
    for i, (name, code) in enumerate([("Rahul Verma", "FAC001"), ("Sunita Kulkarni", "FAC002")]):
        u = user(f"faculty{i + 1}@demo.edu" if i else "faculty@demo.edu", name, UserRole.faculty)
        f = Faculty(user_id=u.id, employee_code=code, department_id=dept.id, designation="Assistant Professor")
        db.add(f)
        faculty.append(f)
    db.flush()

    students: list[tuple[Student, Section, float]] = []
    for i, name in enumerate(STUDENT_NAMES):
        email = "student@demo.edu" if i == 0 else f"student{i + 1}@demo.edu"
        u = user(email, name, UserRole.student)
        s = Student(user_id=u.id, roll_number=f"SE-{i + 1:03d}", department_id=dept.id,
                    course_id=course.id, admission_year=2025)
        db.add(s)
        db.flush()
        section = sections[i % 2]
        db.add(StudentEnrollment(student_id=s.id, section_id=section.id, class_id=klass.id))
        students.append((s, section, ATTENDANCE_PROFILE[i % len(ATTENDANCE_PROFILE)]))
    db.flush()

    assignments = {}
    for subj, (_, _, fac_idx) in zip(subjects, SUBJECTS, strict=True):
        for sec in sections:
            a = FacultySubjectAssignment(faculty_id=faculty[fac_idx].id, subject_id=subj.id, section_id=sec.id)
            db.add(a)
            db.flush()
            assignments[(subj.id, sec.id)] = (a, faculty[fac_idx])

    today = datetime.now(get_settings().tz).date()
    start_day = today - timedelta(days=150)
    slots = [9, 10, 11, 14]  # each subject has a fixed hour
    for offset in range((today - start_day).days + 1):
        day = start_day + timedelta(days=offset)
        if day.weekday() >= 5:  # weekdays only
            continue
        for idx, subj in enumerate(subjects):
            if (offset + idx) % 2:  # each subject ~every other weekday
                continue
            for sec_idx, sec in enumerate(sections):
                a, fac = assignments[(subj.id, sec.id)]
                start = _ist(day, slots[idx], 30 * sec_idx)
                is_today = day == today
                status = SessionStatus.scheduled if is_today else SessionStatus.closed
                session = AttendanceSession(
                    assignment_id=a.id, subject_id=subj.id, section_id=sec.id, faculty_id=fac.id,
                    session_date=day, scheduled_start=start, scheduled_end=start + timedelta(hours=1),
                    status=status, created_by=fac.user_id,
                    opened_at=None if is_today else start,
                    closes_at=None if is_today else start + timedelta(minutes=10),
                    closed_at=None if is_today else start + timedelta(minutes=10),
                )
                db.add(session)
                db.flush()
                if is_today:
                    continue
                for student, st_sec, likelihood in students:
                    if st_sec.id != sec.id:
                        continue
                    roll = rng.random()
                    if roll < likelihood:
                        st, method = AttendanceStatus.present, AttendanceMethod.qr_face
                    elif roll < likelihood + 0.02:
                        st, method = AttendanceStatus.pending_review, AttendanceMethod.qr_only
                    else:
                        st, method = AttendanceStatus.absent, AttendanceMethod.auto_absent
                    db.add(AttendanceRecord(
                        session_id=session.id, student_id=student.id, status=st, method=method,
                        face_verified=method == AttendanceMethod.qr_face,
                        marked_at=start + timedelta(minutes=rng.randint(1, 9)),
                        marked_by=student.user_id if st != AttendanceStatus.absent else None,
                    ))
    db.commit()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Seed the separate demo database.")
    parser.add_argument("--reset", action="store_true", help="wipe the demo database first")
    parser.add_argument("--password-stdin", action="store_true")
    args = parser.parse_args(argv)

    url = _demo_url()
    _migrate(url, args.reset)

    password = sys.stdin.readline().rstrip("\r\n") if args.password_stdin else (
        "Demo-" + secrets.token_urlsafe(6) + "1"
    )
    problem = password_problem(password)
    if problem:
        print(f"Password rejected: {problem}", file=sys.stderr)
        return 2

    engine = create_engine(url)
    with Session(engine) as db:
        if db.scalar(select(func.count()).select_from(User)):
            print("Demo database already has data. Use --reset to re-create it.", file=sys.stderr)
            return 1
        seed(db, password)
        counts = {
            "users": db.scalar(select(func.count()).select_from(User)),
            "sessions": db.scalar(select(func.count()).select_from(AttendanceSession)),
            "records": db.scalar(select(func.count()).select_from(AttendanceRecord)),
        }
    engine.dispose()
    print(f"Demo data created: {counts}")
    print("Demo accounts: admin@demo.edu, faculty@demo.edu, student@demo.edu (+ more)")
    if not args.password_stdin:
        print(f"Demo password (all accounts): {password}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
