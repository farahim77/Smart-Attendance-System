"""Dashboard numbers for each role.

Attendance % = present ÷ conducted × 100, where "conducted" counts only
CLOSED sessions (scheduled/open/cancelled don't count). Pending-review
counts as conducted but not present. Excused classes are removed from both
sides when the `count_excused` setting is on. With nothing conducted, the
percentage is None ("—" in the app), never 0.
"""

import uuid
from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date, datetime

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import AppError
from app.models import (
    AttendanceRecord,
    AttendanceSession,
    AttendanceStatus,
    Class,
    Department,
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
from app.schemas.dashboard import (
    AdminDashboardOut,
    FacultyDashboardOut,
    MonthPointOut,
    RecentAttendanceOut,
    SessionSummaryOut,
    StudentDashboardOut,
    SubjectAttendanceOut,
)
from app.services.settings_service import get_setting, min_attendance_percent


@dataclass
class Tally:
    present: int = 0
    absent: int = 0
    pending: int = 0
    excused: int = 0

    def add(self, status: AttendanceStatus, count: int) -> None:
        if status == AttendanceStatus.present:
            self.present += count
        elif status == AttendanceStatus.absent:
            self.absent += count
        elif status == AttendanceStatus.pending_review:
            self.pending += count
        elif status == AttendanceStatus.excused:
            self.excused += count

    def conducted(self, remove_excused: bool) -> int:
        base = self.present + self.absent + self.pending
        return base if remove_excused else base + self.excused

    def percent(self, remove_excused: bool) -> float | None:
        return percent(self.present, self.conducted(remove_excused))


def percent(present: int, conducted: int) -> float | None:
    if conducted <= 0:
        return None
    return round(present * 100 / conducted, 1)


def today() -> date:
    return datetime.now(get_settings().tz).date()


def _profile_missing(kind: str) -> AppError:
    return AppError(
        404,
        "profile_missing",
        f"Your {kind} profile hasn't been set up yet. Please contact your administrator.",
    )


# ---------------------------------------------------------------- Student --


def student_dashboard(db: Session, user: User) -> StudentDashboardOut:
    student = db.scalar(select(Student).where(Student.user_id == user.id))
    if student is None:
        raise _profile_missing("student")
    remove_excused = bool(get_setting(db, "count_excused"))

    per_subject: dict[uuid.UUID, Tally] = defaultdict(Tally)
    rows = db.execute(
        select(AttendanceSession.subject_id, AttendanceRecord.status, func.count())
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(
            AttendanceRecord.student_id == student.id,
            AttendanceSession.status == SessionStatus.closed,
        )
        .group_by(AttendanceSession.subject_id, AttendanceRecord.status)
    ).all()
    for subject_id, status, count in rows:
        per_subject[subject_id].add(status, count)

    # Subjects the student currently takes (via active sections) + any with history.
    current_subject_ids = set(
        db.scalars(
            select(FacultySubjectAssignment.subject_id)
            .join(
                StudentEnrollment,
                StudentEnrollment.section_id == FacultySubjectAssignment.section_id,
            )
            .where(
                StudentEnrollment.student_id == student.id,
                StudentEnrollment.status == EnrollmentStatus.active,
                FacultySubjectAssignment.is_active.is_(True),
            )
        )
    )
    subject_ids = current_subject_ids | set(per_subject)
    subjects = (
        db.scalars(select(Subject).where(Subject.id.in_(subject_ids)).order_by(Subject.name)).all()
        if subject_ids
        else []
    )

    total = Tally()
    subject_out = []
    for s in subjects:
        t = per_subject.get(s.id, Tally())
        total.present += t.present
        total.absent += t.absent
        total.pending += t.pending
        total.excused += t.excused
        subject_out.append(
            SubjectAttendanceOut(
                subject_id=s.id,
                code=s.code,
                name=s.name,
                conducted=t.conducted(remove_excused),
                present=t.present,
                percent=t.percent(remove_excused),
            )
        )

    recent_rows = db.execute(
        select(
            AttendanceRecord.session_id,
            Subject.name,
            AttendanceSession.scheduled_start,
            AttendanceRecord.status,
        )
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .join(Subject, Subject.id == AttendanceSession.subject_id)
        .where(
            AttendanceRecord.student_id == student.id,
            AttendanceSession.status.in_([SessionStatus.open, SessionStatus.closed]),
        )
        .order_by(AttendanceSession.scheduled_start.desc())
        .limit(10)
    ).all()

    return StudentDashboardOut(
        overall_percent=total.percent(remove_excused),
        conducted=total.conducted(remove_excused),
        present=total.present,
        absent=total.absent,
        pending_review=total.pending,
        min_percent=min_attendance_percent(db),
        subjects=subject_out,
        recent=[
            RecentAttendanceOut(
                session_id=sid, subject_name=name, starts_at=start, status=status
            )
            for sid, name, start, status in recent_rows
        ],
    )


# ---------------------------------------------------------------- Faculty --


def _session_summaries(db: Session, sessions: Iterable[AttendanceSession]) -> list[SessionSummaryOut]:
    sessions = list(sessions)
    if not sessions:
        return []
    session_ids = [s.id for s in sessions]
    subject_ids = {s.subject_id for s in sessions}
    section_ids = {s.section_id for s in sessions}

    subjects = {s.id: s for s in db.scalars(select(Subject).where(Subject.id.in_(subject_ids)))}
    labels = {
        sec_id: f"{class_name} {sec_name}"
        for sec_id, class_name, sec_name in db.execute(
            select(Section.id, Class.name, Section.name)
            .join(Class, Class.id == Section.class_id)
            .where(Section.id.in_(section_ids))
        )
    }
    present = dict(
        db.execute(
            select(AttendanceRecord.session_id, func.count())
            .where(
                AttendanceRecord.session_id.in_(session_ids),
                AttendanceRecord.status == AttendanceStatus.present,
            )
            .group_by(AttendanceRecord.session_id)
        ).all()
    )
    enrolled = dict(
        db.execute(
            select(StudentEnrollment.section_id, func.count())
            .where(
                StudentEnrollment.section_id.in_(section_ids),
                StudentEnrollment.status == EnrollmentStatus.active,
            )
            .group_by(StudentEnrollment.section_id)
        ).all()
    )
    return [
        SessionSummaryOut(
            id=s.id,
            subject_code=subjects[s.subject_id].code,
            subject_name=subjects[s.subject_id].name,
            section_label=labels.get(s.section_id, ""),
            starts_at=s.scheduled_start,
            ends_at=s.scheduled_end,
            status=s.status,
            present_count=present.get(s.id, 0),
            total_students=enrolled.get(s.section_id, 0),
        )
        for s in sessions
    ]


def faculty_dashboard(db: Session, user: User) -> FacultyDashboardOut:
    faculty = db.scalar(select(Faculty).where(Faculty.user_id == user.id))
    if faculty is None:
        raise _profile_missing("faculty")
    remove_excused = bool(get_setting(db, "count_excused"))

    assignments = db.execute(
        select(FacultySubjectAssignment.subject_id, FacultySubjectAssignment.section_id).where(
            FacultySubjectAssignment.faculty_id == faculty.id,
            FacultySubjectAssignment.is_active.is_(True),
        )
    ).all()
    section_ids = {sec for _, sec in assignments}
    total_students = (
        db.scalar(
            select(func.count(func.distinct(StudentEnrollment.student_id))).where(
                StudentEnrollment.section_id.in_(section_ids),
                StudentEnrollment.status == EnrollmentStatus.active,
            )
        )
        if section_ids
        else 0
    )

    tally = Tally()
    for status, count in db.execute(
        select(AttendanceRecord.status, func.count())
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(
            AttendanceSession.faculty_id == faculty.id,
            AttendanceSession.status == SessionStatus.closed,
        )
        .group_by(AttendanceRecord.status)
    ):
        tally.add(status, count)

    day = today()
    today_sessions = db.scalars(
        select(AttendanceSession)
        .where(AttendanceSession.faculty_id == faculty.id, AttendanceSession.session_date == day)
        .order_by(AttendanceSession.scheduled_start)
    ).all()
    recent_sessions = db.scalars(
        select(AttendanceSession)
        .where(AttendanceSession.faculty_id == faculty.id, AttendanceSession.session_date < day)
        .order_by(AttendanceSession.scheduled_start.desc())
        .limit(5)
    ).all()

    return FacultyDashboardOut(
        assigned_subjects=len({subj for subj, _ in assignments}),
        assigned_sections=len(section_ids),
        total_students=total_students or 0,
        average_percent=tally.percent(remove_excused),
        min_percent=min_attendance_percent(db),
        today_sessions=_session_summaries(db, today_sessions),
        recent_sessions=_session_summaries(db, recent_sessions),
    )


# ------------------------------------------------------------------ Admin --


def _month_start(d: date, months_back: int) -> date:
    index = d.year * 12 + (d.month - 1) - months_back
    return date(index // 12, index % 12 + 1, 1)


def admin_dashboard(db: Session) -> AdminDashboardOut:
    remove_excused = bool(get_setting(db, "count_excused"))

    def active_count(model: type) -> int:
        return db.scalar(
            select(func.count()).select_from(model).join(User, User.id == model.user_id)
            .where(User.is_active.is_(True))
        ) or 0

    day = today()
    today_counts = Tally()
    for status, count in db.execute(
        select(AttendanceRecord.status, func.count())
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(AttendanceSession.session_date == day)
        .group_by(AttendanceRecord.status)
    ):
        today_counts.add(status, count)

    overall = Tally()
    for status, count in db.execute(
        select(AttendanceRecord.status, func.count())
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(AttendanceSession.status == SessionStatus.closed)
        .group_by(AttendanceRecord.status)
    ):
        overall.add(status, count)

    first_month = _month_start(day, 5)
    month_col = func.date_trunc("month", AttendanceSession.session_date)
    by_month: dict[str, Tally] = defaultdict(Tally)
    for month, status, count in db.execute(
        select(month_col, AttendanceRecord.status, func.count())
        .join(AttendanceSession, AttendanceRecord.session_id == AttendanceSession.id)
        .where(
            AttendanceSession.status == SessionStatus.closed,
            AttendanceSession.session_date >= first_month,
        )
        .group_by(month_col, AttendanceRecord.status)
    ):
        by_month[f"{month.year:04d}-{month.month:02d}"].add(status, count)

    trend = []
    for back in range(5, -1, -1):
        m = _month_start(day, back)
        key = f"{m.year:04d}-{m.month:02d}"
        trend.append(MonthPointOut(month=key, percent=by_month.get(key, Tally()).percent(remove_excused)))

    return AdminDashboardOut(
        total_students=active_count(Student),
        total_faculty=active_count(Faculty),
        total_departments=db.scalar(
            select(func.count()).select_from(Department).where(Department.is_active.is_(True))
        ) or 0,
        total_classes=db.scalar(
            select(func.count()).select_from(Class).where(Class.is_active.is_(True))
        ) or 0,
        today_sessions=db.scalar(
            select(func.count())
            .select_from(AttendanceSession)
            .where(
                AttendanceSession.session_date == day,
                AttendanceSession.status != SessionStatus.cancelled,
            )
        ) or 0,
        today_present=today_counts.present,
        today_absent=today_counts.absent,
        average_percent=overall.percent(remove_excused),
        min_percent=min_attendance_percent(db),
        monthly_trend=trend,
    )
