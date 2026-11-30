"""Admin-only endpoints. Every route requires role=admin (checked against the
database, not the token)."""

import uuid

from fastapi import APIRouter, Depends, Query, Request, Response, status
from sqlalchemy.orm import Session

from app.core.deps import require_admin
from app.database.session import get_db
from app.models import User, UserRole
from app.schemas import academic as a
from app.schemas import users as u
from app.schemas.common import Page
from app.schemas.misc import AuditLogOut, SettingsOut, SettingsUpdate
from app.services import academic_service, assignment_service, misc_service, settings_service, user_service
from app.services.db_utils import get_or_404

router = APIRouter(prefix="/admin", tags=["admin"])
NO_CONTENT = Response(status_code=status.HTTP_204_NO_CONTENT)

Admin = Depends(require_admin)
Db = Depends(get_db)


# ------------------------------------------------------- Academic setup --

@router.get("/departments", response_model=list[a.DepartmentOut])
def list_departments(include_inactive: bool = False, _: User = Admin, db: Session = Db):
    return academic_service.list_departments(db, include_inactive)


@router.post("/departments", response_model=a.DepartmentOut, status_code=201)
def create_department(body: a.DepartmentIn, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.create_department(db, actor, body, request)


@router.put("/departments/{id_}", response_model=a.DepartmentOut)
def update_department(id_: uuid.UUID, body: a.DepartmentUpdate, request: Request,
                      actor: User = Admin, db: Session = Db):
    return academic_service.update_department(db, actor, id_, body, request)


@router.get("/courses", response_model=list[a.CourseOut])
def list_courses(department_id: uuid.UUID | None = None, include_inactive: bool = False,
                 _: User = Admin, db: Session = Db):
    return academic_service.list_courses(db, department_id, include_inactive)


@router.post("/courses", response_model=a.CourseOut, status_code=201)
def create_course(body: a.CourseIn, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.create_course(db, actor, body, request)


@router.put("/courses/{id_}", response_model=a.CourseOut)
def update_course(id_: uuid.UUID, body: a.CourseUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.update_course(db, actor, id_, body, request)


@router.get("/subjects", response_model=list[a.SubjectOut])
def list_subjects(course_id: uuid.UUID | None = None, include_inactive: bool = False,
                  _: User = Admin, db: Session = Db):
    return academic_service.list_subjects(db, course_id, include_inactive)


@router.post("/subjects", response_model=a.SubjectOut, status_code=201)
def create_subject(body: a.SubjectIn, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.create_subject(db, actor, body, request)


@router.put("/subjects/{id_}", response_model=a.SubjectOut)
def update_subject(id_: uuid.UUID, body: a.SubjectUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.update_subject(db, actor, id_, body, request)


@router.get("/classes", response_model=list[a.ClassOut])
def list_classes(course_id: uuid.UUID | None = None, include_inactive: bool = False,
                 _: User = Admin, db: Session = Db):
    return academic_service.list_classes(db, course_id, include_inactive)


@router.post("/classes", response_model=a.ClassOut, status_code=201)
def create_class(body: a.ClassIn, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.create_class(db, actor, body, request)


@router.put("/classes/{id_}", response_model=a.ClassOut)
def update_class(id_: uuid.UUID, body: a.ClassUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.update_class(db, actor, id_, body, request)


@router.get("/sections", response_model=list[a.SectionOut])
def list_sections(class_id: uuid.UUID | None = None, _: User = Admin, db: Session = Db):
    return academic_service.list_sections(db, class_id)


@router.post("/sections", response_model=a.SectionOut, status_code=201)
def create_section(body: a.SectionIn, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.create_section(db, actor, body, request)


@router.put("/sections/{id_}", response_model=a.SectionOut)
def update_section(id_: uuid.UUID, body: a.SectionUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return academic_service.update_section(db, actor, id_, body, request)


@router.delete("/sections/{id_}", status_code=204)
def delete_section(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    academic_service.delete_section(db, actor, id_, request)
    return NO_CONTENT


@router.get("/sections/{id_}/students", response_model=list[a.SectionStudentOut])
def section_students(id_: uuid.UUID, _: User = Admin, db: Session = Db):
    return assignment_service.section_students(db, id_)


# ------------------------------------------- Assignments & enrollments --

@router.get("/assignments", response_model=list[a.AssignmentOut])
def list_assignments(section_id: uuid.UUID | None = None, faculty_id: uuid.UUID | None = None,
                     subject_id: uuid.UUID | None = None, _: User = Admin, db: Session = Db):
    return assignment_service.list_assignments(db, section_id=section_id, faculty_id=faculty_id,
                                               subject_id=subject_id)


@router.post("/assignments", response_model=a.AssignmentOut, status_code=201)
def create_assignment(body: a.AssignmentIn, request: Request, actor: User = Admin, db: Session = Db):
    return assignment_service.create_assignment(db, actor, body, request)


@router.delete("/assignments/{id_}", status_code=204)
def remove_assignment(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    assignment_service.remove_assignment(db, actor, id_, request)
    return NO_CONTENT


@router.post("/enrollments", response_model=a.EnrollmentOut, status_code=201)
def enroll(body: a.EnrollmentIn, request: Request, actor: User = Admin, db: Session = Db):
    return assignment_service.enroll(db, actor, body, request)


@router.delete("/enrollments/{id_}", status_code=204)
def withdraw(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    assignment_service.withdraw(db, actor, id_, request)
    return NO_CONTENT


# ------------------------------------------------------------------ Users --

@router.get("/users", response_model=Page[u.UserListItem])
def list_users(
    role: UserRole | None = None, q: str | None = Query(default=None, max_length=100),
    active: bool | None = None, section_id: uuid.UUID | None = None,
    page: int = Query(default=1, ge=1), page_size: int = Query(default=30, ge=1, le=100),
    _: User = Admin, db: Session = Db,
):
    return user_service.list_users(db, role=role, q=q, active=active, section_id=section_id,
                                   page=page, page_size=page_size)


@router.get("/users/{id_}", response_model=u.UserDetail)
def get_user(id_: uuid.UUID, _: User = Admin, db: Session = Db):
    return user_service.user_detail(db, get_or_404(db, User, id_, "User"))


@router.post("/students", response_model=u.CreatedUser, status_code=201)
def create_student(body: u.StudentCreate, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.create_student(db, actor, body, request)


@router.post("/students/import", response_model=u.ImportResult)
def import_students(body: u.ImportRequest, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.import_students(db, actor, body, request)


@router.post("/faculty", response_model=u.CreatedUser, status_code=201)
def create_faculty(body: u.FacultyCreate, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.create_faculty(db, actor, body, request)


@router.post("/admins", response_model=u.CreatedUser, status_code=201)
def create_admin(body: u.AdminCreate, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.create_admin(db, actor, body, request)


@router.put("/users/{id_}", response_model=u.UserDetail)
def update_user(id_: uuid.UUID, body: u.UserUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.update_user(db, actor, id_, body, request)


@router.delete("/users/{id_}", response_model=u.UserDetail)
def deactivate_user(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    """Deactivates (never hard-deletes) so attendance history is kept."""
    return user_service.set_active(db, actor, id_, False, request)


@router.post("/users/{id_}/activate", response_model=u.UserDetail)
def activate_user(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.set_active(db, actor, id_, True, request)


@router.post("/users/{id_}/reset-password", response_model=u.TemporaryPassword)
def reset_password(id_: uuid.UUID, request: Request, actor: User = Admin, db: Session = Db):
    return user_service.reset_password(db, actor, id_, request)


# ------------------------------------------------------ Settings & audit --

@router.get("/settings", response_model=SettingsOut)
def get_settings_(_: User = Admin, db: Session = Db):
    return SettingsOut(values=settings_service.all_settings(db))


@router.put("/settings", response_model=SettingsOut)
def update_settings(body: SettingsUpdate, request: Request, actor: User = Admin, db: Session = Db):
    return SettingsOut(values=settings_service.update_settings(db, actor, body.values, request))


@router.get("/audit-logs", response_model=Page[AuditLogOut])
def audit_logs(action: str | None = Query(default=None, max_length=60),
               page: int = Query(default=1, ge=1), page_size: int = Query(default=50, ge=1, le=100),
               _: User = Admin, db: Session = Db):
    return misc_service.audit_logs(db, action=action, page=page, page_size=page_size)
