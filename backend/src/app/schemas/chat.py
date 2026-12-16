import uuid
from datetime import datetime
from typing import Self
from urllib.parse import urlparse

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.config import get_settings
from app.models.enums import ChatConversationType, ChatReferenceType, RoleType
from app.services.cloudinary_upload import MAX_CHAT_IMAGE_BYTES

_ALLOWED_ATTACHMENT_MIMES: frozenset[str] = frozenset(
    {"image/png", "image/jpeg", "image/jpg", "image/webp", "image/gif"}
)


class ChatUserSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email: str
    full_name: str | None = None
    avatar_url: str | None = None


class ChatAttachmentInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_name: str = Field(min_length=1, max_length=255)
    url: str = Field(min_length=1, max_length=2048)
    public_id: str = Field(min_length=1, max_length=255)
    mime_type: str = Field(min_length=1, max_length=100)
    file_size: int = Field(ge=1, le=MAX_CHAT_IMAGE_BYTES)
    width: int | None = None
    height: int | None = None

    @field_validator("mime_type")
    @classmethod
    def validate_mime_type(cls, value: str) -> str:
        normalized = value.split(";")[0].strip().lower()
        if normalized not in _ALLOWED_ATTACHMENT_MIMES:
            raise ValueError("Only PNG, JPEG, WebP, and GIF image MIME types are allowed.")
        return normalized

    @field_validator("public_id")
    @classmethod
    def validate_public_id(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned.startswith("oversee/chat/") or ".." in cleaned:
            raise ValueError("Attachment public_id must belong to the oversee/chat/ folder.")
        return cleaned

    @field_validator("url")
    @classmethod
    def validate_cloudinary_url(cls, value: str) -> str:
        cleaned = value.strip()
        parsed = urlparse(cleaned)
        if parsed.scheme != "https" or parsed.hostname != "res.cloudinary.com":
            raise ValueError("Attachment URL must be a valid HTTPS Cloudinary URL.")
        if parsed.username or parsed.password:
            raise ValueError("Attachment URL must not include embedded credentials.")
        cfg = get_settings()
        if cfg.cloudinary_cloud_name and cfg.cloudinary_cloud_name.strip():
            expected_prefix = f"/{cfg.cloudinary_cloud_name.strip()}/image/upload/"
            if not parsed.path.startswith(expected_prefix):
                raise ValueError("Attachment URL does not match configured Cloudinary account.")
        elif "/image/upload/" not in parsed.path:
            raise ValueError("Attachment URL must point to a Cloudinary image resource.")
        return cleaned


class ChatAttachmentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID | None = None
    file_name: str
    url: str
    public_id: str
    mime_type: str
    file_size: int
    width: int | None = None
    height: int | None = None


class ChatReferenceInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    ref_type: ChatReferenceType
    issue_id: uuid.UUID | None = None
    document_id: uuid.UUID | None = None
    quote_text: str | None = Field(default=None, max_length=1000)

    @model_validator(mode="after")
    def validate_target(self) -> Self:
        if self.ref_type == ChatReferenceType.ISSUE and self.issue_id is None:
            raise ValueError("issue_id is required when ref_type is 'issue'.")
        if self.ref_type == ChatReferenceType.DOCUMENT and self.document_id is None:
            raise ValueError("document_id is required when ref_type is 'document'.")
        return self


class ChatReferenceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    ref_type: ChatReferenceType
    issue_id: uuid.UUID | None = None
    document_id: uuid.UUID | None = None
    project_id: uuid.UUID | None = None
    snapshot_key: str | None = None
    snapshot_title: str
    quote_text: str | None = None


class ChatReplySummary(BaseModel):
    id: uuid.UUID
    sender_name: str
    content_preview: str


class ChatMessageCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    content: str | None = Field(default=None, max_length=4000)
    reply_to_message_id: uuid.UUID | None = None
    attachments: list[ChatAttachmentInput] = Field(default_factory=list, max_length=5)
    references: list[ChatReferenceInput] = Field(default_factory=list, max_length=5)

    @model_validator(mode="after")
    def ensure_non_empty(self) -> Self:
        cleaned = (self.content or "").strip()
        if not cleaned and not self.attachments and not self.references:
            raise ValueError(
                "Message must contain text, an image attachment, or a reference."
            )
        self.content = cleaned or None
        return self


class ChatMessageResponse(BaseModel):
    id: uuid.UUID
    conversation_id: uuid.UUID
    sender_id: uuid.UUID
    sender: ChatUserSummary
    content: str | None = None
    reply_to_message_id: uuid.UUID | None = None
    reply_to: ChatReplySummary | None = None
    attachments: list[ChatAttachmentResponse] = Field(default_factory=list)
    references: list[ChatReferenceResponse] = Field(default_factory=list)
    created_at: datetime


class ChatMessagePageResponse(BaseModel):
    items: list[ChatMessageResponse]
    has_more: bool = False


class ChatParticipantResponse(BaseModel):
    user_id: uuid.UUID
    user: ChatUserSummary
    role: RoleType | None = None
    can_send: bool
    last_read_at: datetime | None = None


class ChatParticipantPermissionUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    can_send: bool


class DirectConversationCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    target_user_id: uuid.UUID


class ChatConversationResponse(BaseModel):
    id: uuid.UUID
    workspace_id: uuid.UUID
    project_id: uuid.UUID | None = None
    type: ChatConversationType
    name: str
    can_send: bool
    can_manage_permissions: bool
    unread_count: int = 0
    participant_count: int = 0
    peer_user: ChatUserSummary | None = None
    last_message_preview: str | None = None
    last_message_at: datetime | None = None


class CitableItemResponse(BaseModel):
    ref_type: ChatReferenceType
    id: uuid.UUID
    project_id: uuid.UUID
    key: str | None = None
    title: str
    subtitle: str | None = None
