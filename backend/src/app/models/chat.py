import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import (
    Boolean,
    DateTime,
    Enum,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.models.base import BaseAuditEntity, BaseEntity
from app.models.enums import ChatConversationType, ChatReferenceType

if TYPE_CHECKING:
    from app.models.document import Document
    from app.models.issue import Issue
    from app.models.project import Project
    from app.models.user import User
    from app.models.workspace import Workspace


class ChatConversation(BaseEntity):
    """Group chat (attached to a workspace or project) or 1-1 direct chat."""

    __tablename__ = "chat_conversations"
    __table_args__ = (
        UniqueConstraint(
            "workspace_id",
            "direct_key",
            name="uq_chat_conversations_workspace_direct_key",
        ),
    )

    workspace_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("workspaces.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    project_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("projects.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
        default=None,
    )
    type: Mapped[ChatConversationType] = mapped_column(
        Enum(ChatConversationType, native_enum=False, length=30),
        nullable=False,
        index=True,
    )
    name: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
        default=None,
    )
    direct_key: Mapped[str | None] = mapped_column(
        String(120),
        nullable=True,
        default=None,
        comment="Deterministic sorted pair '<min_uid>:<max_uid>' for 1-1 direct chats",
    )
    created_by: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    last_message_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        index=True,
        default=None,
    )

    workspace: Mapped[Workspace] = relationship("Workspace", foreign_keys=[workspace_id])
    project: Mapped[Project | None] = relationship("Project", foreign_keys=[project_id])
    creator: Mapped[User | None] = relationship("User", foreign_keys=[created_by])
    participants: Mapped[list[ChatParticipant]] = relationship(
        "ChatParticipant",
        cascade="all, delete-orphan",
        passive_deletes=True,
        back_populates="conversation",
    )
    messages: Mapped[list[ChatMessage]] = relationship(
        "ChatMessage",
        cascade="all, delete-orphan",
        passive_deletes=True,
        back_populates="conversation",
    )


class ChatParticipant(BaseAuditEntity):
    """Membership & send permission for a user inside a chat conversation."""

    __tablename__ = "chat_participants"
    __table_args__ = (
        UniqueConstraint(
            "conversation_id",
            "user_id",
            name="uq_chat_participants_conversation_user",
        ),
    )

    conversation_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("chat_conversations.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    can_send: Mapped[bool] = mapped_column(
        Boolean,
        default=False,
        server_default="0",
        nullable=False,
    )
    last_read_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        default=None,
    )

    conversation: Mapped[ChatConversation] = relationship(
        "ChatConversation",
        foreign_keys=[conversation_id],
        back_populates="participants",
    )
    user: Mapped[User] = relationship("User", foreign_keys=[user_id])


class ChatMessage(BaseEntity):
    """Single message sent in a chat conversation with optional images, citations, or reply."""

    __tablename__ = "chat_messages"

    conversation_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("chat_conversations.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    sender_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    content: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
        default=None,
    )
    reply_to_message_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("chat_messages.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )

    conversation: Mapped[ChatConversation] = relationship(
        "ChatConversation",
        foreign_keys=[conversation_id],
        back_populates="messages",
    )
    sender: Mapped[User] = relationship("User", foreign_keys=[sender_id])
    reply_to: Mapped[ChatMessage | None] = relationship(
        "ChatMessage",
        remote_side="ChatMessage.id",
        foreign_keys=[reply_to_message_id],
    )
    attachments: Mapped[list[ChatMessageAttachment]] = relationship(
        "ChatMessageAttachment",
        cascade="all, delete-orphan",
        passive_deletes=True,
        back_populates="message",
    )
    references: Mapped[list[ChatMessageReference]] = relationship(
        "ChatMessageReference",
        cascade="all, delete-orphan",
        passive_deletes=True,
        back_populates="message",
    )


class ChatMessageAttachment(BaseAuditEntity):
    """Image-only Cloudinary attachment linked to a chat message."""

    __tablename__ = "chat_message_attachments"

    message_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("chat_messages.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    file_name: Mapped[str] = mapped_column(String(255), nullable=False)
    url: Mapped[str] = mapped_column(String(2048), nullable=False)
    public_id: Mapped[str] = mapped_column(String(255), nullable=False)
    mime_type: Mapped[str] = mapped_column(String(100), nullable=False)
    file_size: Mapped[int] = mapped_column(Integer, nullable=False)
    width: Mapped[int | None] = mapped_column(Integer, nullable=True, default=None)
    height: Mapped[int | None] = mapped_column(Integer, nullable=True, default=None)

    message: Mapped[ChatMessage] = relationship(
        "ChatMessage",
        foreign_keys=[message_id],
        back_populates="attachments",
    )


class ChatMessageReference(BaseAuditEntity):
    """Citation/reference card linking an Issue or Document inside a chat message."""

    __tablename__ = "chat_message_references"

    message_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("chat_messages.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    ref_type: Mapped[ChatReferenceType] = mapped_column(
        Enum(ChatReferenceType, native_enum=False, length=30),
        nullable=False,
    )
    issue_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("issues.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    document_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("documents.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
        default=None,
    )
    snapshot_key: Mapped[str | None] = mapped_column(
        String(50),
        nullable=True,
        default=None,
    )
    snapshot_title: Mapped[str] = mapped_column(String(255), nullable=False)
    quote_text: Mapped[str | None] = mapped_column(Text, nullable=True, default=None)

    message: Mapped[ChatMessage] = relationship(
        "ChatMessage",
        foreign_keys=[message_id],
        back_populates="references",
    )
    issue: Mapped[Issue | None] = relationship("Issue", foreign_keys=[issue_id])
    document: Mapped[Document | None] = relationship("Document", foreign_keys=[document_id])
