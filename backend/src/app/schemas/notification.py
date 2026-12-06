import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.enums import IssuePriority, IssueStatus, NotificationType
from app.schemas.user import UserResponse


class NotificationIssueSummary(BaseModel):
    """Compact summary of the issue referenced by a notification."""

    id: uuid.UUID
    project_id: uuid.UUID
    project_key: str | None = None
    issue_number: int
    title: str
    status: IssueStatus
    priority: IssuePriority

    model_config = ConfigDict(from_attributes=True)


class NotificationResponse(BaseModel):
    """Serialized notification item for Inbox & Bell popover."""

    id: uuid.UUID
    recipient_id: uuid.UUID
    actor_id: uuid.UUID | None = None
    workspace_id: uuid.UUID | None = None
    project_id: uuid.UUID | None = None
    issue_id: uuid.UUID | None = None
    type: NotificationType
    title: str
    body: str | None = None
    is_read: bool = False
    read_at: datetime | None = None
    is_archived: bool = False
    snoozed_until: datetime | None = None
    created_at: datetime
    actor: UserResponse | None = None
    issue: NotificationIssueSummary | None = None

    model_config = ConfigDict(from_attributes=True)


class NotificationPageResponse(BaseModel):
    """Paginated notification list with live unread count."""

    items: list[NotificationResponse] = Field(default_factory=list)
    total: int = 0
    unread_count: int = 0
    page: int = 1
    page_size: int = 30


class NotificationUnreadCountResponse(BaseModel):
    """Unread notification count response."""

    unread_count: int = 0


class NotificationUpdate(BaseModel):
    """Partial update payload for read, archive, and snooze actions."""

    model_config = ConfigDict(extra="forbid")

    is_read: bool | None = None
    is_archived: bool | None = None
    snoozed_until: datetime | None = None
    clear_snooze: bool = False


class NotificationMarkAllReadRequest(BaseModel):
    """Optional scope filters when marking all notifications as read."""

    model_config = ConfigDict(extra="forbid")

    workspace_id: uuid.UUID | None = None
    project_id: uuid.UUID | None = None


class NotificationMarkAllReadResponse(BaseModel):
    """Result of marking notifications read."""

    updated: int = 0


class NotificationPreferenceResponse(BaseModel):
    """User notification channel and event preferences."""

    in_app_enabled: bool = True
    email_enabled: bool = True
    on_assigned: bool = True
    on_mentioned: bool = True
    on_comment: bool = True
    on_status_change: bool = True
    on_sprint_change: bool = True

    model_config = ConfigDict(from_attributes=True)


class NotificationPreferenceUpdate(BaseModel):
    """Partial update schema for user notification preferences."""

    model_config = ConfigDict(extra="forbid")

    in_app_enabled: bool | None = None
    email_enabled: bool | None = None
    on_assigned: bool | None = None
    on_mentioned: bool | None = None
    on_comment: bool | None = None
    on_status_change: bool | None = None
    on_sprint_change: bool | None = None
