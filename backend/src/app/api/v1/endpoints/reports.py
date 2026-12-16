import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.db.session import get_db
from app.models.user import User
from app.schemas.report import ProjectReportsResponse
from app.services.report import get_project_reports

router = APIRouter()


@router.get(
    "/{project_id}/reports",
    response_model=ProjectReportsResponse,
    status_code=status.HTTP_200_OK,
    summary="Get project analytics reports (burndown, burnup, velocity, workload)",
)
def get_reports(
    project_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    range_key: str = Query(
        default="current_sprint",
        alias="range",
        description="Time window: 7d, 30d, or current_sprint",
    ),
    sprint_id: uuid.UUID | None = Query(default=None),
) -> ProjectReportsResponse:
    return get_project_reports(
        db=db,
        project_id=project_id,
        actor=current_user,
        range_key=range_key,
        sprint_id=sprint_id,
    )
