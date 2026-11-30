"""Test setup.

Tests run against the separate TEST_DATABASE_URL database (never the real
one). The schema is built with the real Alembic migration, and every table
is emptied before each test.
"""

import os
import uuid
from collections.abc import Iterator
from datetime import UTC, date, datetime, timedelta

import pytest

# ---- Point the app at the test database BEFORE importing anything that
# ---- creates the engine.
from app.core.config import get_settings

_base = get_settings()
if _base.test_database_url is None:
    raise RuntimeError("TEST_DATABASE_URL must be set in backend/.env to run tests")
TEST_URL = _base.test_database_url.get_secret_value()
if TEST_URL == _base.database_url.get_secret_value():
    raise RuntimeError("TEST_DATABASE_URL must differ from DATABASE_URL")
os.environ["DATABASE_URL"] = TEST_URL
os.environ["ENVIRONMENT"] = "test"
os.environ["RATE_LIMIT_ENABLED"] = "false"
get_settings.cache_clear()

from alembic import command  # noqa: E402
from alembic.config import Config  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import text  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app.core.config import BACKEND_DIR  # noqa: E402
from app.core.rate_limit import limiter  # noqa: E402
from app.core.security import hash_password  # noqa: E402
from app.database.base import Base  # noqa: E402
from app.database.session import SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.models import (  # noqa: E402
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

PASSWORD = "Secret123"


@pytest.fixture(scope="session", autouse=True)
def _schema() -> Iterator[None]:
    with engine.begin() as conn:
        conn.execute(text("DROP SCHEMA public CASCADE"))
        conn.execute(text("CREATE SCHEMA public"))
    os.environ["ALEMBIC_DATABASE_URL"] = TEST_URL
    cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    cfg.set_main_option("script_location", str(BACKEND_DIR / "migrations"))
    command.upgrade(cfg, "head")
    yield


@pytest.fixture(autouse=True)
def _clean_tables() -> Iterator[None]:
    tables = ", ".join(
        t.name for t in reversed(Base.metadata.sorted_tables) if t.name != "system_settings"
    )
    with engine.begin() as conn:
        conn.execute(text(f"TRUNCATE {tables} RESTART IDENTITY CASCADE"))
    limiter.reset()
    limiter.enabled = False
    yield


@pytest.fixture
def client() -> Iterator[TestClient]:
    with TestClient(app) as c:
        yield c


@pytest.fixture
def db() -> Iterator[Session]:
    with SessionLocal() as session:
        yield session


# ----------------------------------------------------------- factories ----


class Factory:
    """Small helpers to build test data in the database."""

    def __init__(self, db: Session) -> None:
        self.db = db
        self._n = 0

    def _next(self) -> int:
        self._n += 1
        return self._n

    def user(
        self,
        role: UserRole = UserRole.student,
        *,
        email: str | None = None,
        password: str = PASSWORD,
        must_change: bool = False,
        active: bool = True,
    ) -> User:
        n = self._next()
        u = User(
            email=email or f"{role.value}{n}@college.edu",
            full_name=f"Test {role.value.title()} {n}",
            password_hash=hash_password(password),
            role=role,
            must_change_password=must_change,
            is_active=active,
        )
        self.db.add(u)
        self.db.commit()
        return u

    def academics(self) -> dict:
        dept = Department(code=f"D{self._next()}", name=f"Dept {self._n}")
        self.db.add(dept)
        self.db.flush()
        course = Course(department_id=dept.id, code=f"C{self._next()}", name="Course",
                        duration_years=4, total_semesters=8)
        self.db.add(course)
        self.db.flush()
        klass = Class(course_id=course.id, academic_year="2026-27", semester=3, name="SE Comp")
        self.db.add(klass)
        self.db.flush()
        section = Section(class_id=klass.id, name="A")
        subject = Subject(course_id=course.id, code="CS301", name="Data Structures", semester=3)
        self.db.add_all([section, subject])
        self.db.commit()
        return {"dept": dept, "course": course, "class": klass, "section": section, "subject": subject}

    def student(self, ac: dict, **user_kwargs) -> tuple[User, Student]:
        u = self.user(UserRole.student, **user_kwargs)
        s = Student(user_id=u.id, roll_number=f"R{self._next()}", department_id=ac["dept"].id,
                    course_id=ac["course"].id, admission_year=2025)
        self.db.add(s)
        self.db.flush()
        self.db.add(StudentEnrollment(student_id=s.id, section_id=ac["section"].id, class_id=ac["class"].id))
        self.db.commit()
        return u, s

    def faculty(self, ac: dict, **user_kwargs) -> tuple[User, Faculty, FacultySubjectAssignment]:
        u = self.user(UserRole.faculty, **user_kwargs)
        f = Faculty(user_id=u.id, employee_code=f"E{self._next()}", department_id=ac["dept"].id)
        self.db.add(f)
        self.db.flush()
        a = FacultySubjectAssignment(faculty_id=f.id, subject_id=ac["subject"].id, section_id=ac["section"].id)
        self.db.add(a)
        self.db.commit()
        return u, f, a

    def session(
        self,
        ac: dict,
        faculty: Faculty,
        assignment: FacultySubjectAssignment,
        *,
        day: date,
        status: SessionStatus = SessionStatus.closed,
        hour: int = 4,
    ) -> AttendanceSession:
        start = datetime(day.year, day.month, day.day, hour, 0, tzinfo=UTC)
        s = AttendanceSession(
            assignment_id=assignment.id, subject_id=ac["subject"].id, section_id=ac["section"].id,
            faculty_id=faculty.id, session_date=day, scheduled_start=start,
            scheduled_end=start + timedelta(hours=1), status=status, created_by=faculty.user_id,
        )
        self.db.add(s)
        self.db.commit()
        return s

    def record(self, session: AttendanceSession, student: Student, status: AttendanceStatus) -> None:
        self.db.add(AttendanceRecord(
            session_id=session.id, student_id=student.id, status=status,
            method=AttendanceMethod.manual, marked_at=session.scheduled_start,
        ))
        self.db.commit()


@pytest.fixture
def factory(db: Session) -> Factory:
    return Factory(db)


def login(client: TestClient, email: str, password: str = PASSWORD) -> dict:
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.text
    return res.json()


def auth(tokens: dict) -> dict:
    return {"Authorization": f"Bearer {tokens['access_token']}"}


def random_uuid() -> str:
    return str(uuid.uuid4())
