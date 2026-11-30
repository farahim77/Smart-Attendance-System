from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.deps import require_admin, require_faculty, require_student
from app.database.session import get_db
from app.models import User
from app.schemas.dashboard import AdminDashboardOut, FacultyDashboardOut, StudentDashboardOut
from app.services import dashboard_service

router = APIRouter(tags=["dashboards"])


@router.get("/student/dashboard", response_model=StudentDashboardOut)
def student_dashboard(
    user: User = Depends(require_student), db: Session = Depends(get_db)
) -> StudentDashboardOut:
    return dashboard_service.student_dashboard(db, user)


@router.get("/faculty/dashboard", response_model=FacultyDashboardOut)
def faculty_dashboard(
    user: User = Depends(require_faculty), db: Session = Depends(get_db)
) -> FacultyDashboardOut:
    return dashboard_service.faculty_dashboard(db, user)


@router.get("/admin/dashboard", response_model=AdminDashboardOut)
def admin_dashboard(
    _: User = Depends(require_admin), db: Session = Depends(get_db)
) -> AdminDashboardOut:
    return dashboard_service.admin_dashboard(db)
