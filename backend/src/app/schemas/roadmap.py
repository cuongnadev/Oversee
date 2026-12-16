import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.enums import (
    InitiativeStatus,
    IssuePriority,
    IssueStatus,
    IssueType,
    MilestoneStatus,
    SprintStatus,
)
from app.schemas.user import UserResponse


class InitiativeCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=1, max_length=200)
    description: str | None = None
    status: InitiativeStatus = InitiativeStatus.PLANNED
    color: str | None = Field(default=None, max_length=20)
    owner_id: uuid.UUID | None = None
    start_date: datetime | None = None
    target_date: datetime | None = None

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Initiative name cannot be blank.")
        return cleaned


class InitiativeUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str | None = Field(default=None, min_length=1, max_length=200)
    description: str | None = None
    status: InitiativeStatus | None = None
    color: str | None = Field(default=None, max_length=20)
    owner_id: uuid.UUID | None = None
    start_date: datetime | None = None
    target_date: datetime | None = None


class InitiativeResponse(BaseModel):
    id: uuid.UUID
    project_id: uuid.UUID
    owner_id: uuid.UUID | None = None
    name: str
    description: str | None = None
    status: InitiativeStatus
    color: str | None = None
    start_date: datetime | None = None
    target_date: datetime | None = None
    created_at: datetime
    updated_at: datetime
    owner: UserResponse | None = None

    model_config = ConfigDict(from_attributes=True)


class ChildIssueNode(BaseModel):
    id: uuid.UUID
    project_id: uuid.UUID
    issue_number: int
    title: str
    type: IssueType
    status: IssueStatus
    priority: IssuePriority
    estimate: float | None = None
    assignee_id: uuid.UUID | None = None
    assignee: UserResponse | None = None
    start_date: datetime | None = None
    end_date: datetime | None = None


class EpicTreeNode(BaseModel):
    id: uuid.UUID
    project_id: uuid.UUID
    issue_number: int
    title: str
    description: str | None = None
    status: IssueStatus
    priority: IssuePriority
    initiative_id: uuid.UUID | None = None
    assignee_id: uuid.UUID | None = None
    assignee: UserResponse | None = None
    start_date: datetime | None = None
    end_date: datetime | None = None
    total_issues: int = 0
    completed_issues: int = 0
    total_story_points: float = 0.0
    completed_story_points: float = 0.0
    progress_percentage: float = 0.0
    children: list[ChildIssueNode] = Field(default_factory=list)


class InitiativeTreeNode(BaseModel):
    id: uuid.UUID
    project_id: uuid.UUID
    owner_id: uuid.UUID | None = None
    name: str
    description: str | None = None
    status: InitiativeStatus
    color: str | None = None
    start_date: datetime | None = None
    target_date: datetime | None = None
    owner: UserResponse | None = None
    total_issues: int = 0
    completed_issues: int = 0
    total_story_points: float = 0.0
    completed_story_points: float = 0.0
    progress_percentage: float = 0.0
    epics: list[EpicTreeNode] = Field(default_factory=list)


class InitiativesHierarchyResponse(BaseModel):
    project_id: uuid.UUID
    project_key: str
    initiatives: list[InitiativeTreeNode] = Field(default_factory=list)
    unassigned_epics: list[EpicTreeNode] = Field(default_factory=list)


class MilestoneCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=1, max_length=200)
    description: str | None = None
    target_date: datetime
    status: MilestoneStatus = MilestoneStatus.PLANNED
    epic_id: uuid.UUID | None = None

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Milestone name cannot be blank.")
        return cleaned


class MilestoneUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str | None = Field(default=None, min_length=1, max_length=200)
    description: str | None = None
    target_date: datetime | None = None
    status: MilestoneStatus | None = None
    epic_id: uuid.UUID | None = None


class MilestoneResponse(BaseModel):
    id: uuid.UUID
    project_id: uuid.UUID
    epic_id: uuid.UUID | None = None
    name: str
    description: str | None = None
    target_date: datetime
    status: MilestoneStatus
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class RoadmapSprintBand(BaseModel):
    id: uuid.UUID
    name: str
    status: SprintStatus
    start_date: datetime | None = None
    end_date: datetime | None = None


class RoadmapResponse(BaseModel):
    project_id: uuid.UUID
    project_key: str
    epics: list[EpicTreeNode] = Field(default_factory=list)
    milestones: list[MilestoneResponse] = Field(default_factory=list)
    sprints: list[RoadmapSprintBand] = Field(default_factory=list)
