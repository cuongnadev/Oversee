import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.db.session import get_db
from app.models.user import User
from app.schemas.notification import (
    NotificationMarkAllReadRequest,
    NotificationMarkAllReadResponse,
    NotificationPageResponse,
    NotificationResponse,
    NotificationUnreadCountResponse,
    NotificationUpdate,
)
from app.services.notification import (
    count_unread_notifications,
    list_notifications,
    mark_all_notifications_read,
    update_notification,
)

router = APIRouter()


@router.get(
    "",
    response_model=NotificationPageResponse,
    status_code=status.HTTP_200_OK,
    summary="List notifications for current user",
)
def get_notifications(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    tab: str = Query(
        default="all",
        description="Filter tab: all, unread, mentioned, assigned, snoozed, archived",
    ),
    workspace_id: uuid.UUID | None = Query(default=None),
    project_id: uuid.UUID | None = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=30, ge=1, le=100),
) -> NotificationPageResponse:
    items, total, unread_count = list_notifications(
        db=db,
        user_id=current_user.id,
        tab=tab,
        workspace_id=workspace_id,
        project_id=project_id,
        page=page,
        page_size=page_size,
    )
    return NotificationPageResponse(
        items=items,
        total=total,
        unread_count=unread_count,
        page=page,
        page_size=page_size,
    )


@router.get(
    "/unread-count",
    response_model=NotificationUnreadCountResponse,
    status_code=status.HTTP_200_OK,
    summary="Get unread notification count",
)
def get_unread_count(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    workspace_id: uuid.UUID | None = Query(default=None),
    project_id: uuid.UUID | None = Query(default=None),
) -> NotificationUnreadCountResponse:
    count = count_unread_notifications(
        db=db,
        user_id=current_user.id,
        workspace_id=workspace_id,
        project_id=project_id,
    )
    return NotificationUnreadCountResponse(unread_count=count)


@router.post(
    "/mark-all-read",
    response_model=NotificationMarkAllReadResponse,
    status_code=status.HTTP_200_OK,
    summary="Mark all active notifications as read",
)
def mark_all_read(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    payload: NotificationMarkAllReadRequest | None = None,
) -> NotificationMarkAllReadResponse:
    req = payload or NotificationMarkAllReadRequest()
    updated = mark_all_notifications_read(
        db=db,
        user_id=current_user.id,
        workspace_id=req.workspace_id,
        project_id=req.project_id,
    )
    return NotificationMarkAllReadResponse(updated=updated)


@router.patch(
    "/{notification_id}",
    response_model=NotificationResponse,
    status_code=status.HTTP_200_OK,
    summary="Update notification read/archive/snooze state",
)
def patch_notification(
    notification_id: uuid.UUID,
    data: NotificationUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> NotificationResponse:
    return update_notification(
        db=db,
        user_id=current_user.id,
        notification_id=notification_id,
        data=data,
    )
