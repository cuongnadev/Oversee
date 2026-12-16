import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import DateTime, Enum, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.models.base import BaseEntity
from app.models.enums import InitiativeStatus, MilestoneStatus

if TYPE_CHECKING:
    from app.models.issue import Issue
    from app.models.project import Project
    from app.models.user import User


class Initiative(BaseEntity):
    """High-level strategic Initiative grouping multiple Epics inside a project."""

    __tablename__ = "initiatives"

    project_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("projects.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    owner_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True, default=None)
    status: Mapped[InitiativeStatus] = mapped_column(
        Enum(InitiativeStatus, native_enum=False, length=50),
        default=InitiativeStatus.PLANNED,
        nullable=False,
        index=True,
    )
    color: Mapped[str | None] = mapped_column(String(20), nullable=True, default=None)
    start_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True, default=None
    )
    target_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True, default=None
    )

    project: Mapped[Project] = relationship("Project", foreign_keys=[project_id])
    owner: Mapped[User | None] = relationship("User", foreign_keys=[owner_id])


class Milestone(BaseEntity):
    """Target delivery checkpoint displayed on a project's Roadmap timeline."""

    __tablename__ = "milestones"

    project_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("projects.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    epic_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("issues.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True, default=None)
    target_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, index=True
    )
    status: Mapped[MilestoneStatus] = mapped_column(
        Enum(MilestoneStatus, native_enum=False, length=50),
        default=MilestoneStatus.PLANNED,
        nullable=False,
        index=True,
    )

    project: Mapped[Project] = relationship("Project", foreign_keys=[project_id])
    epic: Mapped[Issue | None] = relationship("Issue", foreign_keys=[epic_id])
