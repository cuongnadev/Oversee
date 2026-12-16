import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import Boolean, DateTime, Enum, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.models.base import BaseAuditEntity, BaseEntity
from app.models.enums import NotificationType

if TYPE_CHECKING:
    from app.models.issue import Issue
    from app.models.project import Project
    from app.models.user import User
    from app.models.workspace import Workspace


class Notification(BaseEntity):
    """User-facing inbox notification linked optionally to a workspace, project, and issue."""

    __tablename__ = "notifications"

    recipient_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    actor_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    workspace_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("workspaces.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
        default=None,
    )
    project_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("projects.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
        default=None,
    )
    issue_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
        default=None,
    )
    type: Mapped[NotificationType] = mapped_column(
        Enum(NotificationType, native_enum=False, length=50),
        nullable=False,
        index=True,
    )
    title: Mapped[str] = mapped_column(String(255), nullable=False)
    body: Mapped[str | None] = mapped_column(Text, nullable=True, default=None)
    is_read: Mapped[bool] = mapped_column(
        Boolean, default=False, server_default="0", nullable=False, index=True
    )
    read_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True, default=None
    )
    is_archived: Mapped[bool] = mapped_column(
        Boolean, default=False, server_default="0", nullable=False, index=True
    )
    snoozed_until: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True, default=None, index=True
    )

    recipient: Mapped[User] = relationship("User", foreign_keys=[recipient_id])
    actor: Mapped[User | None] = relationship("User", foreign_keys=[actor_id])
    workspace: Mapped[Workspace | None] = relationship(
        "Workspace", foreign_keys=[workspace_id]
    )
    project: Mapped[Project | None] = relationship("Project", foreign_keys=[project_id])
    issue: Mapped[Issue | None] = relationship("Issue", foreign_keys=[issue_id])


class NotificationPreference(BaseAuditEntity):
    """Per-user channel and event notification settings."""

    __tablename__ = "notification_preferences"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        unique=True,
        index=True,
    )
    in_app_enabled: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    email_enabled: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    on_assigned: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    on_mentioned: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    on_comment: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    on_status_change: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )
    on_sprint_change: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default="1", nullable=False
    )

    user: Mapped[User] = relationship("User", foreign_keys=[user_id])
