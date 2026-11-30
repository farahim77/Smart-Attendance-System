from datetime import timedelta

from app.models import AttendanceStatus, SessionStatus, UserRole
from app.services.dashboard_service import today
from tests.conftest import auth, login


def test_new_student_sees_no_percentage_not_zero(client, factory):
    ac = factory.academics()
    user, _ = factory.student(ac)
    body = client.get("/api/student/dashboard", headers=auth(login(client, user.email))).json()
    assert body["overall_percent"] is None
    assert body["conducted"] == 0
    assert body["min_percent"] == 75
    assert body["recent"] == []


def test_student_dashboard_counts_only_closed_sessions(client, factory):
    ac = factory.academics()
    s_user, student = factory.student(ac)
    _, fac, assignment = factory.faculty(ac)
    d = today() - timedelta(days=10)

    for i, status in enumerate(
        [AttendanceStatus.present, AttendanceStatus.present, AttendanceStatus.present, AttendanceStatus.absent]
    ):
        sess = factory.session(ac, fac, assignment, day=d + timedelta(days=i))
        factory.record(sess, student, status)
    # Excused is removed from both sides (count_excused = true by default).
    excused = factory.session(ac, fac, assignment, day=d + timedelta(days=5))
    factory.record(excused, student, AttendanceStatus.excused)
    # A still-open session doesn't count yet.
    live = factory.session(ac, fac, assignment, day=today(), status=SessionStatus.open)
    factory.record(live, student, AttendanceStatus.present)

    body = client.get("/api/student/dashboard", headers=auth(login(client, s_user.email))).json()
    assert body["conducted"] == 4
    assert body["present"] == 3
    assert body["absent"] == 1
    assert body["overall_percent"] == 75.0
    assert body["subjects"][0]["code"] == "CS301"
    assert body["subjects"][0]["percent"] == 75.0
    assert body["recent"][0]["session_id"] == str(live.id)  # newest first


def test_pending_review_counts_as_conducted_not_present(client, factory):
    ac = factory.academics()
    s_user, student = factory.student(ac)
    _, fac, assignment = factory.faculty(ac)
    factory.record(factory.session(ac, fac, assignment, day=today() - timedelta(days=2)), student,
                   AttendanceStatus.present)
    factory.record(factory.session(ac, fac, assignment, day=today() - timedelta(days=1)), student,
                   AttendanceStatus.pending_review)
    body = client.get("/api/student/dashboard", headers=auth(login(client, s_user.email))).json()
    assert body["pending_review"] == 1
    assert body["overall_percent"] == 50.0


def test_each_role_only_reaches_its_own_dashboard(client, factory):
    ac = factory.academics()
    s_user, _ = factory.student(ac)
    f_user, _, _ = factory.faculty(ac)
    admin = factory.user(UserRole.admin)
    s, f, a = (auth(login(client, u.email)) for u in (s_user, f_user, admin))

    assert client.get("/api/student/dashboard", headers=s).status_code == 200
    assert client.get("/api/faculty/dashboard", headers=f).status_code == 200
    assert client.get("/api/admin/dashboard", headers=a).status_code == 200
    for path, headers in [
        ("/api/admin/dashboard", s), ("/api/faculty/dashboard", s),
        ("/api/admin/dashboard", f), ("/api/student/dashboard", f),
        ("/api/student/dashboard", a), ("/api/faculty/dashboard", a),
    ]:
        assert client.get(path, headers=headers).status_code == 403, path


def test_student_without_profile_gets_clear_error(client, factory):
    user = factory.user(UserRole.student)
    res = client.get("/api/student/dashboard", headers=auth(login(client, user.email)))
    assert res.status_code == 404
    assert res.json()["error"]["code"] == "profile_missing"


def test_faculty_dashboard(client, factory):
    ac = factory.academics()
    _, s1 = factory.student(ac)
    _, s2 = factory.student(ac)
    f_user, fac, assignment = factory.faculty(ac)
    past = factory.session(ac, fac, assignment, day=today() - timedelta(days=1))
    factory.record(past, s1, AttendanceStatus.present)
    factory.record(past, s2, AttendanceStatus.absent)
    now = factory.session(ac, fac, assignment, day=today(), status=SessionStatus.open)
    factory.record(now, s1, AttendanceStatus.present)

    body = client.get("/api/faculty/dashboard", headers=auth(login(client, f_user.email))).json()
    assert body["assigned_subjects"] == 1
    assert body["assigned_sections"] == 1
    assert body["total_students"] == 2
    assert body["average_percent"] == 50.0
    assert len(body["today_sessions"]) == 1
    t = body["today_sessions"][0]
    assert (t["status"], t["present_count"], t["total_students"]) == ("open", 1, 2)
    assert t["section_label"] == "SE Comp A"
    assert body["recent_sessions"][0]["id"] == str(past.id)


def test_admin_dashboard(client, factory):
    ac = factory.academics()
    _, s1 = factory.student(ac)
    factory.student(ac, active=False)  # deactivated students aren't counted
    _, fac, assignment = factory.faculty(ac)
    admin = factory.user(UserRole.admin)
    factory.record(factory.session(ac, fac, assignment, day=today(), status=SessionStatus.closed), s1,
                   AttendanceStatus.present)

    body = client.get("/api/admin/dashboard", headers=auth(login(client, admin.email))).json()
    assert body["total_students"] == 1
    assert body["total_faculty"] == 1
    assert body["total_departments"] == 1
    assert body["total_classes"] == 1
    assert body["today_sessions"] == 1
    assert body["today_present"] == 1
    assert body["average_percent"] == 100.0
    assert len(body["monthly_trend"]) == 6
    assert body["monthly_trend"][-1] == {"month": today().strftime("%Y-%m"), "percent": 100.0}
