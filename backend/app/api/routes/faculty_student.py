import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.deps import require_faculty, require_student
from app.database.session import get_db
from app.models import User
from app.schemas.academic import SectionStudentOut
from app.schemas.misc import FacultyClassOut, StudentProfileOut
from app.services import assignment_service, misc_service

router = APIRouter(tags=["faculty", "student"])


@router.get("/faculty/classes", response_model=list[FacultyClassOut])
def faculty_classes(user: User = Depends(require_faculty), db: Session = Depends(get_db)):
    """The subjects + sections this faculty member teaches."""
    return misc_service.faculty_classes(db, misc_service.faculty_for(db, user))


@router.get("/faculty/sections/{section_id}/students", response_model=list[SectionStudentOut])
def faculty_section_students(
    section_id: uuid.UUID, subject_id: uuid.UUID | None = None,
    user: User = Depends(require_faculty), db: Session = Depends(get_db),
):
    """Students of a section the faculty member teaches, with their attendance
    in that faculty member's subject (all their subjects if none given)."""
    faculty = misc_service.faculty_for(db, user)
    assignment_service.faculty_can_see_section(db, faculty, section_id, subject_id)
    return assignment_service.section_students(db, section_id, faculty_id=faculty.id, subject_id=subject_id)


@router.get("/student/profile", response_model=StudentProfileOut)
def student_profile(user: User = Depends(require_student), db: Session = Depends(get_db)):
    return misc_service.student_profile(db, user)
