import uuid
from typing import TYPE_CHECKING

from sqlalchemy import Enum, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.models.base import BaseAuditEntity, BaseEntity
from app.models.enums import IssueLinkType

if TYPE_CHECKING:
    from app.models.issue import Issue
    from app.models.user import User


class IssueComment(BaseEntity):
    """Discussion comment attached to an issue (supports soft delete)."""

    __tablename__ = "issue_comments"

    issue_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    author_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    body: Mapped[str] = mapped_column(
        Text,
        nullable=False,
    )

    issue: Mapped[Issue] = relationship(
        "Issue",
        foreign_keys=[issue_id],
        back_populates="comments",
    )
    author: Mapped[User] = relationship(
        "User",
        foreign_keys=[author_id],
    )

    def __repr__(self) -> str:
        return f"<IssueComment(id={self.id}, issue_id={self.issue_id}, author_id={self.author_id})>"


class IssueWatcher(BaseAuditEntity):
    """Subscription junction tracking users watching an issue."""

    __tablename__ = "issue_watchers"
    __table_args__ = (
        UniqueConstraint("issue_id", "user_id", name="uq_issue_watchers_issue_user"),
    )

    issue_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )

    issue: Mapped[Issue] = relationship(
        "Issue",
        foreign_keys=[issue_id],
        back_populates="watchers",
    )
    user: Mapped[User] = relationship(
        "User",
        foreign_keys=[user_id],
    )

    def __repr__(self) -> str:
        return f"<IssueWatcher(issue_id={self.issue_id}, user_id={self.user_id})>"


class IssueLink(BaseAuditEntity):
    """Internal issue-to-issue relation or external URL reference attached to an issue."""

    __tablename__ = "issue_links"

    issue_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    target_issue_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
        default=None,
    )
    link_type: Mapped[IssueLinkType] = mapped_column(
        Enum(IssueLinkType, native_enum=False, length=30),
        default=IssueLinkType.RELATES_TO,
        nullable=False,
    )
    url: Mapped[str | None] = mapped_column(
        String(2048),
        nullable=True,
        default=None,
    )
    title: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
        default=None,
    )
    created_by: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )

    issue: Mapped[Issue] = relationship(
        "Issue",
        foreign_keys=[issue_id],
        back_populates="links",
    )
    target_issue: Mapped[Issue | None] = relationship(
        "Issue",
        foreign_keys=[target_issue_id],
    )
    creator: Mapped[User] = relationship(
        "User",
        foreign_keys=[created_by],
    )

    def __repr__(self) -> str:
        return (
            f"<IssueLink(id={self.id}, issue_id={self.issue_id}, "
            f"type='{self.link_type.value}')>"
        )


class IssueAttachment(BaseAuditEntity):
    """Attachment metadata & URL associated with an issue."""

    __tablename__ = "issue_attachments"

    issue_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("issues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    uploaded_by: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    file_name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
    )
    file_url: Mapped[str] = mapped_column(
        String(2048),
        nullable=False,
    )
    mime_type: Mapped[str | None] = mapped_column(
        String(120),
        nullable=True,
        default=None,
    )
    file_size: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
        default=None,
    )

    issue: Mapped[Issue] = relationship(
        "Issue",
        foreign_keys=[issue_id],
        back_populates="attachments",
    )
    uploader: Mapped[User] = relationship(
        "User",
        foreign_keys=[uploaded_by],
    )

    def __repr__(self) -> str:
        return (
            f"<IssueAttachment(id={self.id}, issue_id={self.issue_id}, "
            f"file_name='{self.file_name}')>"
        )
