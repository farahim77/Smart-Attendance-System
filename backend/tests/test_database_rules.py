"""Rules enforced by PostgreSQL itself, so a bug in app code can't break them."""

from datetime import timedelta

import pytest
from sqlalchemy.exc import DBAPIError, IntegrityError

from app.models import AttendanceStatus, Student, UserRole
from app.services.dashboard_service import today


def test_duplicate_attendance_is_impossible(factory, db):
    ac = factory.academics()
    _, student = factory.student(ac)
    _, fac, assignment = factory.faculty(ac)
    sess = factory.session(ac, fac, assignment, day=today() - timedelta(days=1))
    factory.record(sess, student, AttendanceStatus.present)
    with pytest.raises(IntegrityError):
        factory.record(sess, student, AttendanceStatus.present)
    db.rollback()


def test_student_profile_requires_student_role(factory, db):
    ac = factory.academics()
    teacher = factory.user(UserRole.faculty)
    db.add(Student(user_id=teacher.id, roll_number="X1", department_id=ac["dept"].id,
                   course_id=ac["course"].id, admission_year=2025))
    with pytest.raises(DBAPIError, match="requires a user with role student"):
        db.commit()
    db.rollback()


def test_role_cannot_change_once_a_profile_exists(factory, db):
    ac = factory.academics()
    user, _ = factory.student(ac)
    user.role = UserRole.admin
    with pytest.raises(DBAPIError, match="cannot change role"):
        db.commit()
    db.rollback()


def test_emails_are_stored_lowercase(factory, db):
    with pytest.raises(IntegrityError):
        factory.user(email="Mixed@College.edu")
    db.rollback()
