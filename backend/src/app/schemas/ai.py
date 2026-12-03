import uuid
from typing import Literal

from pydantic import BaseModel, Field

from app.models.enums import IssuePriority, IssueStatus, IssueType

AiMode = Literal["llm", "fallback"]
AiLocale = Literal["en", "vi"]
TriageIssueType = Literal["epic", "story", "task", "bug"]


class AiStatusResponse(BaseModel):
    enabled: bool
    provider_mode: AiMode
    model: str
    provider_host: str
    reachable: bool
    active_sprint_name: str | None = None
    open_issues_count: int = 0
    blocker_count: int = 0
    stale_count: int = 0
    unestimated_backlog_count: int = 0


class AiChatHistoryItem(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=4000)


class AiChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=4000)
    history: list[AiChatHistoryItem] = Field(default_factory=list, max_length=20)
    locale: AiLocale = "en"


class AiReferencedIssue(BaseModel):
    id: uuid.UUID
    issue_key: str
    title: str
    status: IssueStatus
    priority: IssuePriority


class AiChatResponse(BaseModel):
    reply: str
    referenced_issues: list[AiReferencedIssue] = Field(default_factory=list)
    mode: AiMode
    model: str | None = None
    fallback_reason: str | None = None


class AiTriageRequest(BaseModel):
    raw_text: str = Field(min_length=5, max_length=8000)
    sprint_id: uuid.UUID | None = None
    locale: AiLocale = "en"


class AiIssueProposal(BaseModel):
    title: str = Field(min_length=1, max_length=255)
    description: str
    type: TriageIssueType = "task"
    priority: IssuePriority = IssuePriority.MEDIUM
    label: str | None = None
    estimate: float | None = Field(default=None, ge=0.0, le=100.0)
    sprint_id: uuid.UUID | None = None
    rationale: str | None = None


class AiTriageResponse(BaseModel):
    summary: str
    proposals: list[AiIssueProposal] = Field(default_factory=list)
    mode: AiMode
    model: str | None = None
    fallback_reason: str | None = None


class AiBacklogAuditRequest(BaseModel):
    max_items: int = Field(default=8, ge=1, le=15)
    locale: AiLocale = "en"


class AiBacklogAuditSuggestion(BaseModel):
    issue_id: uuid.UUID
    issue_key: str
    title: str
    current_description: str | None = None
    current_priority: IssuePriority
    current_estimate: float | None = None
    current_label: str | None = None
    gaps: list[str] = Field(default_factory=list)
    suggested_description: str | None = None
    suggested_estimate: float | None = Field(default=None, ge=0.0, le=100.0)
    suggested_priority: IssuePriority | None = None
    suggested_label: str | None = None
    rationale: str | None = None


class AiBacklogAuditResponse(BaseModel):
    summary: str
    audited_count: int = 0
    suggestions: list[AiBacklogAuditSuggestion] = Field(default_factory=list)
    mode: AiMode
    model: str | None = None
    fallback_reason: str | None = None


VALID_TOP_LEVEL_TYPES: frozenset[str] = frozenset(
    {IssueType.EPIC.value, IssueType.STORY.value, IssueType.TASK.value, IssueType.BUG.value}
)
