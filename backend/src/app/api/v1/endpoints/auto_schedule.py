import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.db.session import get_db
from app.models.user import User
from app.schemas.auto_schedule import (
    AutoScheduleApplyRequest,
    AutoScheduleApplyResponse,
    AutoSchedulePreviewRequest,
    AutoSchedulePreviewResponse,
)
from app.services.auto_schedule import (
    apply_project_auto_schedule,
    preview_project_auto_schedule,
)

router = APIRouter()


@router.post(
    "/{project_id}/auto-schedule/preview",
    response_model=AutoSchedulePreviewResponse,
    status_code=status.HTTP_200_OK,
    summary="Preview auto-scheduled dates for project tasks",
)
def preview_auto_schedule_endpoint(
    project_id: uuid.UUID,
    data: AutoSchedulePreviewRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AutoSchedulePreviewResponse:
    """Compute and return proposed start/end date changes without writing to DB."""
    return preview_project_auto_schedule(
        db=db,
        project_id=project_id,
        actor=current_user,
        request=data,
    )


@router.post(
    "/{project_id}/auto-schedule/apply",
    response_model=AutoScheduleApplyResponse,
    status_code=status.HTTP_200_OK,
    summary="Apply auto-scheduled task dates in batch",
)
def apply_auto_schedule_endpoint(
    project_id: uuid.UUID,
    data: AutoScheduleApplyRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AutoScheduleApplyResponse:
    """Persist approved task schedule dates in a single atomic DB transaction."""
    return apply_project_auto_schedule(
        db=db,
        project_id=project_id,
        actor=current_user,
        request=data,
    )
