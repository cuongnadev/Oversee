import uuid

from pydantic import BaseModel, Field


class ReportSummaryMetrics(BaseModel):
    total_issues: int = 0
    completed_issues: int = 0
    completion_rate: float = 0.0
    avg_velocity: float = 0.0
    active_story_points: float = 0.0
    overdue_issues: int = 0


class BurndownReportPoint(BaseModel):
    date: str
    ideal_remaining: float
    actual_remaining: float | None = None


class BurnupReportPoint(BaseModel):
    date: str
    total_scope: float
    completed_scope: float


class VelocitySprintPoint(BaseModel):
    sprint_id: uuid.UUID
    sprint_name: str
    status: str
    committed_points: float = 0.0
    completed_points: float = 0.0
    committed_issues: int = 0
    completed_issues: int = 0


class MemberWorkloadPoint(BaseModel):
    user_id: uuid.UUID
    full_name: str
    email: str
    avatar_url: str | None = None
    open_count: int = 0
    in_progress_count: int = 0
    done_count: int = 0
    overdue_count: int = 0
    story_points: float = 0.0


class ProjectReportsResponse(BaseModel):
    project_id: uuid.UUID
    range: str
    active_sprint_name: str | None = None
    summary: ReportSummaryMetrics
    burndown: list[BurndownReportPoint] = Field(default_factory=list)
    burnup: list[BurnupReportPoint] = Field(default_factory=list)
    velocity: list[VelocitySprintPoint] = Field(default_factory=list)
    workload: list[MemberWorkloadPoint] = Field(default_factory=list)
