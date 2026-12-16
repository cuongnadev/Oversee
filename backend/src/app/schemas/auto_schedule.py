import enum
import uuid
from datetime import UTC, date, datetime
from typing import Self

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.models.enums import IssuePriority


class AutoScheduleMode(str, enum.Enum):
    """Scheduling scope mode for Auto Schedule."""

    UNSCHEDULED_ONLY = "unscheduled_only"
    RESCHEDULE_INCOMPLETE = "reschedule_incomplete"


class AutoSchedulePreviewRequest(BaseModel):
    """Request body for previewing a project auto-schedule."""

    model_config = ConfigDict(extra="forbid")

    mode: AutoScheduleMode = AutoScheduleMode.UNSCHEDULED_ONLY
    start_date: date | None = Field(
        default=None,
        description="Optional anchor start date (YYYY-MM-DD). Defaults to active sprint start or today.",
    )


class AutoScheduleChangeItem(BaseModel):
    """Single task date change proposed by Auto Schedule."""

    issue_id: uuid.UUID
    issue_key: str
    title: str
    priority: IssuePriority
    estimated_hours: float
    assignee_id: uuid.UUID | None = None
    assignee_name: str | None = None
    old_start_date: datetime | None = None
    old_end_date: datetime | None = None
    new_start_date: datetime
    new_end_date: datetime


class CircularDependencyItem(BaseModel):
    """Warning describing a detected circular dependency chain that was broken."""

    issue_ids: list[uuid.UUID]
    issue_keys: list[str]
    message: str


class AutoSchedulePreviewResponse(BaseModel):
    """Preview payload returned before committing any DB changes."""

    mode: AutoScheduleMode
    anchor_date: date
    changes: list[AutoScheduleChangeItem]
    skipped_count: int
    circular_dependencies: list[CircularDependencyItem] = Field(default_factory=list)


class AutoScheduleApplyItem(BaseModel):
    """Approved date assignment for a single issue in a batch update."""

    model_config = ConfigDict(extra="forbid")

    issue_id: uuid.UUID
    start_date: datetime
    end_date: datetime

    @field_validator("start_date", "end_date", mode="after")
    @classmethod
    def ensure_utc(cls, value: datetime) -> datetime:
        if value.tzinfo is None:
            return value.replace(tzinfo=UTC)
        return value.astimezone(UTC)

    @model_validator(mode="after")
    def validate_dates(self) -> Self:
        if self.end_date < self.start_date:
            raise ValueError("Issue end_date cannot be earlier than start_date.")
        return self


class AutoScheduleApplyRequest(BaseModel):
    """Batch request to persist approved auto-scheduled task dates."""

    model_config = ConfigDict(extra="forbid")

    items: list[AutoScheduleApplyItem] = Field(min_length=1, max_length=500)


class AutoScheduleApplyResponse(BaseModel):
    """Summary of persisted batch schedule updates."""

    updated_count: int
    updated_issue_ids: list[uuid.UUID]
