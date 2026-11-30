from datetime import timedelta

import pytest

from app.models import AttendanceStatus, UserRole
from app.services.dashboard_service import today
from tests.conftest import auth, login


@pytest.fixture
def admin_h(client, factory):
    admin = factory.user(UserRole.admin, email="boss@college.edu")
    return auth(login(client, admin.email))


def _setup_structure(client, h):
    dept = client.post("/api/admin/departments", headers=h, json={"code": "comp", "name": "Computer Engineering"})
    assert dept.status_code == 201, dept.text
    dept = dept.json()
    assert dept["code"] == "COMP"  # codes are normalised to upper case
    course = client.post("/api/admin/courses", headers=h, json={
        "department_id": dept["id"], "code": "BTECH-CE", "name": "B.Tech CE",
        "duration_years": 4, "total_semesters": 8}).json()
    klass = client.post("/api/admin/classes", headers=h, json={
        "course_id": course["id"], "academic_year": "2026-27", "semester": 3, "name": "SE Comp"}).json()
    sec_a = client.post("/api/admin/sections", headers=h, json={"class_id": klass["id"], "name": "a"}).json()
    sec_b = client.post("/api/admin/sections", headers=h, json={"class_id": klass["id"], "name": "B"}).json()
    subject = client.post("/api/admin/subjects", headers=h, json={
        "course_id": course["id"], "code": "CS301", "name": "Data Structures", "semester": 3}).json()
    return dept, course, klass, sec_a, sec_b, subject


def test_only_admins_reach_admin_endpoints(client, factory):
    ac = factory.academics()
    s_user, _ = factory.student(ac)
    f_user, _, _ = factory.faculty(ac)
    for user in (s_user, f_user):
        h = auth(login(client, user.email))
        assert client.get("/api/admin/users", headers=h).status_code == 403
        assert client.post("/api/admin/departments", headers=h, json={"code": "X", "name": "X"}).status_code == 403
    assert client.get("/api/admin/users").status_code == 401


def test_academic_structure_crud_and_conflicts(client, admin_h):
    dept, course, klass, sec_a, _, subject = _setup_structure(client, admin_h)
    assert sec_a["label"] == "SE Comp A" and sec_a["student_count"] == 0

    dup = client.post("/api/admin/departments", headers=admin_h, json={"code": "COMP", "name": "Other"})
    assert dup.status_code == 409 and dup.json()["error"]["code"] == "conflict"

    renamed = client.put(f"/api/admin/subjects/{subject['id']}", headers=admin_h, json={"name": "DSA"})
    assert renamed.json()["name"] == "DSA"

    # Deactivated items disappear from default lists but stay in history.
    client.put(f"/api/admin/courses/{course['id']}", headers=admin_h, json={"is_active": False})
    assert client.get("/api/admin/courses", headers=admin_h).json() == []
    assert len(client.get("/api/admin/courses?include_inactive=true", headers=admin_h).json()) == 1

    bad_year = client.post("/api/admin/classes", headers=admin_h, json={
        "course_id": course["id"], "academic_year": "2026", "semester": 3, "name": "X"})
    assert bad_year.status_code == 422

    half_geo = client.put(f"/api/admin/sections/{sec_a['id']}", headers=admin_h, json={"geo_lat": 18.5})
    assert half_geo.status_code == 422


def test_create_student_gives_one_time_temporary_password(client, admin_h):
    dept, course, _, sec_a, _, _ = _setup_structure(client, admin_h)
    res = client.post("/api/admin/students", headers=admin_h, json={
        "email": "New.Student@College.edu", "full_name": "New Student", "roll_number": "se-001",
        "department_id": dept["id"], "course_id": course["id"], "admission_year": 2025,
        "section_id": sec_a["id"]})
    assert res.status_code == 201, res.text
    body = res.json()
    temp = body["temporary_password"]
    assert body["user"]["email"] == "new.student@college.edu"
    assert body["user"]["must_change_password"] is True
    assert body["user"]["student"]["roll_number"] == "SE-001"
    assert body["user"]["student"]["section_label"] == "SE Comp A"

    tokens = login(client, "new.student@college.edu", temp)
    assert tokens["user"]["must_change_password"] is True

    again = client.post("/api/admin/students", headers=admin_h, json={
        "email": "other@college.edu", "full_name": "Other", "roll_number": "SE-001",
        "department_id": dept["id"], "course_id": course["id"], "admission_year": 2025})
    assert again.status_code == 409


def test_student_course_must_match_department_and_section(client, admin_h):
    dept, course, _, sec_a, _, _ = _setup_structure(client, admin_h)
    other_dept = client.post("/api/admin/departments", headers=admin_h, json={"code": "MECH", "name": "Mech"}).json()
    res = client.post("/api/admin/students", headers=admin_h, json={
        "email": "x@college.edu", "full_name": "X Y", "roll_number": "R1",
        "department_id": other_dept["id"], "course_id": course["id"], "admission_year": 2025})
    assert res.status_code == 422


def test_deactivate_reactivate_and_admin_password_reset(client, admin_h, factory):
    user = factory.user(UserRole.faculty, email="t@college.edu")
    tokens = login(client, user.email)

    res = client.delete(f"/api/admin/users/{user.id}", headers=admin_h)
    assert res.status_code == 200 and res.json()["is_active"] is False
    assert client.get("/api/auth/me", headers=auth(tokens)).status_code == 401  # sessions end at once
    blocked = client.post("/api/auth/login", json={"email": user.email, "password": "Secret123"})
    assert blocked.json()["error"]["code"] == "account_disabled"

    client.post(f"/api/admin/users/{user.id}/activate", headers=admin_h)
    temp = client.post(f"/api/admin/users/{user.id}/reset-password", headers=admin_h).json()["temporary_password"]
    assert client.post("/api/auth/login", json={"email": user.email, "password": "Secret123"}).status_code == 401
    assert login(client, user.email, temp)["user"]["must_change_password"] is True


def test_admin_cannot_deactivate_self(client, admin_h):
    me = client.get("/api/auth/me", headers=admin_h).json()
    assert client.delete(f"/api/admin/users/{me['id']}", headers=admin_h).status_code == 422


def test_user_list_search_and_edit(client, admin_h):
    dept, course, _, sec_a, _, _ = _setup_structure(client, admin_h)
    for i, name in enumerate(["Asha Rao", "Bala Iyer"]):
        client.post("/api/admin/students", headers=admin_h, json={
            "email": f"s{i}@college.edu", "full_name": name, "roll_number": f"R{i}",
            "department_id": dept["id"], "course_id": course["id"], "admission_year": 2025,
            "section_id": sec_a["id"]})
    page = client.get("/api/admin/users?role=student&q=asha", headers=admin_h).json()
    assert page["total"] == 1
    item = page["items"][0]
    assert (item["identifier"], item["subtitle"]) == ("R0", "SE Comp A")

    updated = client.put(f"/api/admin/users/{item['id']}", headers=admin_h,
                         json={"full_name": "Asha R. Rao", "roll_number": "r-100"})
    assert updated.json()["full_name"] == "Asha R. Rao"
    assert updated.json()["student"]["roll_number"] == "R-100"


def test_csv_import_is_all_or_nothing(client, admin_h):
    dept, course, _, sec_a, _, _ = _setup_structure(client, admin_h)
    base = {"department_id": dept["id"], "course_id": course["id"], "admission_year": 2025,
            "section_id": sec_a["id"]}
    bad_csv = "full_name,email,roll_number\nAsha Rao,asha@college.edu,R1\nNo Email,,R2\nDup,asha@college.edu,R3\n"
    res = client.post("/api/admin/students/import", headers=admin_h, json={**base, "csv_text": bad_csv}).json()
    assert res["created"] == []
    assert [e["row"] for e in res["errors"]] == [3, 4]
    assert client.get("/api/admin/users?role=student", headers=admin_h).json()["total"] == 0

    good_csv = "Full_Name,Email,Roll_Number,Phone\nAsha Rao,asha@college.edu,R1,9876543210\nBala Iyer,bala@college.edu,R2,\n"
    res = client.post("/api/admin/students/import", headers=admin_h, json={**base, "csv_text": good_csv}).json()
    assert res["errors"] == []
    assert [c["roll_number"] for c in res["created"]] == ["R1", "R2"]
    login(client, "bala@college.edu", res["created"][1]["temporary_password"])
    roster = client.get(f"/api/admin/sections/{sec_a['id']}/students", headers=admin_h).json()
    assert len(roster) == 2

    missing_col = client.post("/api/admin/students/import", headers=admin_h,
                              json={**base, "csv_text": "name,email\nA,a@college.edu"}).json()
    assert "Missing column" in missing_col["errors"][0]["message"]


def test_assignments_and_enrollment_transfer(client, admin_h):
    dept, course, klass, sec_a, sec_b, subject = _setup_structure(client, admin_h)
    fac = client.post("/api/admin/faculty", headers=admin_h, json={
        "email": "prof@college.edu", "full_name": "Prof X", "employee_code": "e1",
        "department_id": dept["id"]}).json()["user"]
    faculty_id = fac["faculty"]["faculty_id"]

    a = client.post("/api/admin/assignments", headers=admin_h, json={
        "faculty_id": faculty_id, "subject_id": subject["id"], "section_id": sec_a["id"]})
    assert a.status_code == 201 and a.json()["section_label"] == "SE Comp A"
    dup = client.post("/api/admin/assignments", headers=admin_h, json={
        "faculty_id": faculty_id, "subject_id": subject["id"], "section_id": sec_a["id"]})
    assert dup.status_code == 409

    # Subject from another course can't be assigned to this section.
    other_course = client.post("/api/admin/courses", headers=admin_h, json={
        "department_id": dept["id"], "code": "MTECH", "name": "M.Tech", "duration_years": 2,
        "total_semesters": 4}).json()
    other_subject = client.post("/api/admin/subjects", headers=admin_h, json={
        "course_id": other_course["id"], "code": "X1", "name": "X", "semester": 1}).json()
    wrong = client.post("/api/admin/assignments", headers=admin_h, json={
        "faculty_id": faculty_id, "subject_id": other_subject["id"], "section_id": sec_a["id"]})
    assert wrong.status_code == 422

    student = client.post("/api/admin/students", headers=admin_h, json={
        "email": "s@college.edu", "full_name": "Stu Dent", "roll_number": "R1",
        "department_id": dept["id"], "course_id": course["id"], "admission_year": 2025,
        "section_id": sec_a["id"]}).json()["user"]
    moved = client.post("/api/admin/enrollments", headers=admin_h, json={
        "student_id": student["student"]["student_id"], "section_id": sec_b["id"]})
    assert moved.status_code == 201
    detail = client.get(f"/api/admin/users/{student['id']}", headers=admin_h).json()
    assert detail["student"]["section_label"] == "SE Comp B"  # transferred, one active section
    assert client.get(f"/api/admin/sections/{sec_a['id']}/students", headers=admin_h).json() == []

    # A section in use can't be deleted; an empty one can.
    assert client.delete(f"/api/admin/sections/{sec_b['id']}", headers=admin_h).status_code == 409
    empty = client.post("/api/admin/sections", headers=admin_h, json={"class_id": klass["id"], "name": "C"}).json()
    assert client.delete(f"/api/admin/sections/{empty['id']}", headers=admin_h).status_code == 204

    assert client.delete(f"/api/admin/assignments/{a.json()['id']}", headers=admin_h).status_code == 204
    assert client.get("/api/admin/assignments", headers=admin_h).json() == []


def test_settings_are_validated_and_audited(client, admin_h):
    values = client.get("/api/admin/settings", headers=admin_h).json()["values"]
    assert values["min_attendance_percent"] == 75

    ok = client.put("/api/admin/settings", headers=admin_h,
                    json={"values": {"min_attendance_percent": 80, "geofence_enabled": True}})
    assert ok.json()["values"]["min_attendance_percent"] == 80
    for bad in ({"min_attendance_percent": 150}, {"geofence_enabled": "yes"}, {"nope": 1},
                {"qr_rotation_seconds": 7.5}):
        assert client.put("/api/admin/settings", headers=admin_h, json={"values": bad}).status_code == 422

    logs = client.get("/api/admin/audit-logs?action=settings", headers=admin_h).json()
    assert logs["total"] == 2
    assert {item["entity_id"] for item in logs["items"]} == {"min_attendance_percent", "geofence_enabled"}
    assert logs["items"][0]["actor_name"] is not None


def test_faculty_sees_only_own_sections_with_attendance(client, factory):
    ac = factory.academics()
    _, s1 = factory.student(ac)
    f_user, fac, assignment = factory.faculty(ac)
    other_user, _, _ = factory.faculty(factory.academics())
    sess = factory.session(ac, fac, assignment, day=today() - timedelta(days=1))
    factory.record(sess, s1, AttendanceStatus.present)

    h = auth(login(client, f_user.email))
    classes = client.get("/api/faculty/classes", headers=h).json()
    assert len(classes) == 1 and classes[0]["student_count"] == 1
    roster = client.get(f"/api/faculty/sections/{ac['section'].id}/students", headers=h).json()
    assert roster[0]["percent"] == 100.0 and roster[0]["conducted"] == 1

    other_h = auth(login(client, other_user.email))
    assert client.get(f"/api/faculty/sections/{ac['section'].id}/students", headers=other_h).status_code == 403


def test_student_profile(client, factory):
    ac = factory.academics()
    user, _ = factory.student(ac)
    body = client.get("/api/student/profile", headers=auth(login(client, user.email))).json()
    assert body["section_label"] == "SE Comp A"
    assert body["academic_year"] == "2026-27"
