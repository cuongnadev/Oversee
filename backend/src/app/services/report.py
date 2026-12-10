import uuid
from datetime import UTC, date, datetime, timedelta

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.permissions import role_has_permission
from app.models.enums import IssueStatus, Permission, SprintStatus
from app.models.issue import Issue
from app.models.membership import ProjectMember
from app.models.project import Project
from app.models.sprint import Sprint
from app.models.user import User
from app.schemas.report import (
    BurndownReportPoint,
    BurnupReportPoint,
    MemberWorkloadPoint,
    ProjectReportsResponse,
    ReportSummaryMetrics,
    VelocitySprintPoint,
)
from app.services.issue import _resolve_effective_role


def _issue_weight(issue: Issue) -> float:
    return float(issue.estimate) if issue.estimate is not None and issue.estimate > 0 else 1.0


def _completed_date(issue: Issue) -> date | None:
    if issue.status != IssueStatus.DONE:
        return None
    if issue.completed_at is not None:
        return issue.completed_at.date()
    return issue.updated_at.date() if issue.updated_at is not None else None


def get_project_reports(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
    *,
    range_key: str = "current_sprint",
    sprint_id: uuid.UUID | None = None,
) -> ProjectReportsResponse:
    """Compute real Burn-down, Burn-up, Velocity, and Member Workload analytics."""
    proj = db.scalar(
        select(Project).where(Project.id == project_id, Project.deleted_at.is_(None))
    )
    if proj is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Project not found."
        )
    role = _resolve_effective_role(db, project_id, actor.id)
    if not role:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Project not found.",
        )
    if not role_has_permission(role, Permission.ISSUE_READ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Insufficient permissions to view project reports.",
        )

    issues = list(
        db.scalars(
            select(Issue)
            .where(Issue.project_id == project_id, Issue.deleted_at.is_(None))
            .order_by(Issue.created_at.asc())
        ).all()
    )
    sprints = list(
        db.scalars(
            select(Sprint)
            .where(Sprint.project_id == project_id, Sprint.deleted_at.is_(None))
            .order_by(Sprint.start_date.asc(), Sprint.created_at.asc())
        ).all()
    )
    members = list(
        db.scalars(
            select(ProjectMember)
            .options(selectinload(ProjectMember.user))
            .where(ProjectMember.project_id == project_id)
        ).all()
    )

    today = datetime.now(UTC).date()
    norm_range = (range_key or "current_sprint").lower()
    if norm_range not in ("7d", "30d", "current_sprint"):
        norm_range = "current_sprint"

    selected_sprint: Sprint | None = None
    if sprint_id is not None:
        selected_sprint = next((s for s in sprints if s.id == sprint_id), None)
    if selected_sprint is None:
        selected_sprint = next(
            (s for s in sprints if s.status == SprintStatus.ACTIVE),
            sprints[-1] if sprints else None,
        )

    # Determine time window & scoped issues for burndown/burnup
    if norm_range == "7d":
        start_d = today - timedelta(days=6)
        end_d = today
        scoped_issues = [i for i in issues if i.status != IssueStatus.CANCELED]
    elif norm_range == "30d":
        start_d = today - timedelta(days=29)
        end_d = today
        scoped_issues = [i for i in issues if i.status != IssueStatus.CANCELED]
    else:
        if (
            selected_sprint is not None
            and selected_sprint.start_date is not None
            and selected_sprint.end_date is not None
        ):
            start_d = selected_sprint.start_date.date()
            end_d = selected_sprint.end_date.date()
            scoped_issues = [
                i
                for i in issues
                if i.sprint_id == selected_sprint.id and i.status != IssueStatus.CANCELED
            ]
        else:
            start_d = today - timedelta(days=13)
            end_d = today
            scoped_issues = [i for i in issues if i.status != IssueStatus.CANCELED]

    total_days = max(1, (end_d - start_d).days)
    total_scope_pts = round(sum(_issue_weight(i) for i in scoped_issues), 2)

    burndown: list[BurndownReportPoint] = []
    burnup: list[BurnupReportPoint] = []

    for offset in range(total_days + 1):
        day = start_d + timedelta(days=offset)
        day_str = day.isoformat()
        ideal = round(total_scope_pts * (1.0 - (offset / total_days)), 2)

        is_elapsed = day <= today or (
            norm_range == "current_sprint"
            and selected_sprint is not None
            and selected_sprint.status == SprintStatus.COMPLETED
        )

        if is_elapsed:
            completed_by_day = sum(
                _issue_weight(i)
                for i in scoped_issues
                if (cd := _completed_date(i)) is not None and cd <= day
            )
            remaining = round(max(0.0, total_scope_pts - completed_by_day), 2)
            scope_by_day = round(
                sum(
                    _issue_weight(i)
                    for i in scoped_issues
                    if i.created_at is None or i.created_at.date() <= day
                ),
                2,
            )
            effective_scope = max(scope_by_day, completed_by_day, total_scope_pts)
            burndown.append(
                BurndownReportPoint(
                    date=day_str, ideal_remaining=ideal, actual_remaining=remaining
                )
            )
            burnup.append(
                BurnupReportPoint(
                    date=day_str,
                    total_scope=round(effective_scope, 2),
                    completed_scope=round(completed_by_day, 2),
                )
            )
        else:
            burndown.append(
                BurndownReportPoint(
                    date=day_str, ideal_remaining=ideal, actual_remaining=None
                )
            )
            burnup.append(
                BurnupReportPoint(
                    date=day_str,
                    total_scope=total_scope_pts,
                    completed_scope=round(
                        sum(
                            _issue_weight(i)
                            for i in scoped_issues
                            if _completed_date(i) is not None
                        ),
                        2,
                    ),
                )
            )

    # Velocity across sprints
    velocity: list[VelocitySprintPoint] = []
    for sp in sprints[-8:]:
        sp_issues = [
            i for i in issues if i.sprint_id == sp.id and i.status != IssueStatus.CANCELED
        ]
        committed_pts = round(sum(float(i.estimate or 0.0) for i in sp_issues), 2)
        completed_pts = round(
            sum(float(i.estimate or 0.0) for i in sp_issues if i.status == IssueStatus.DONE),
            2,
        )
        velocity.append(
            VelocitySprintPoint(
                sprint_id=sp.id,
                sprint_name=sp.name,
                status=sp.status.value if hasattr(sp.status, "value") else str(sp.status),
                committed_points=committed_pts,
                completed_points=completed_pts,
                committed_issues=len(sp_issues),
                completed_issues=sum(1 for i in sp_issues if i.status == IssueStatus.DONE),
            )
        )

    # Workload by member
    workload: list[MemberWorkloadPoint] = []
    workload_issues = scoped_issues if scoped_issues else issues
    for m in members:
        if m.user is None:
            continue
        user_issues = [i for i in workload_issues if i.assignee_id == m.user_id]
        open_count = sum(
            1
            for i in user_issues
            if i.status in (IssueStatus.BACKLOG, IssueStatus.TODO)
        )
        in_progress_count = sum(
            1
            for i in user_issues
            if i.status in (IssueStatus.IN_PROGRESS, IssueStatus.IN_REVIEW)
        )
        done_count = sum(1 for i in user_issues if i.status == IssueStatus.DONE)
        overdue_count = sum(
            1
            for i in user_issues
            if i.end_date is not None
            and i.end_date.date() < today
            and i.status not in (IssueStatus.DONE, IssueStatus.CANCELED)
        )
        pts = round(sum(float(i.estimate or 0.0) for i in user_issues), 2)
        workload.append(
            MemberWorkloadPoint(
                user_id=m.user_id,
                full_name=m.user.full_name,
                email=m.user.email,
                avatar_url=m.user.avatar_url,
                open_count=open_count,
                in_progress_count=in_progress_count,
                done_count=done_count,
                overdue_count=overdue_count,
                story_points=pts,
            )
        )

    # Summary KPIs
    total_cnt = len(scoped_issues)
    done_cnt = sum(1 for i in scoped_issues if i.status == IssueStatus.DONE)
    completion_rate = round((done_cnt / total_cnt) * 100.0, 1) if total_cnt > 0 else 0.0
    completed_sprints = [v for v in velocity if v.completed_points > 0]
    avg_vel = (
        round(
            sum(v.completed_points for v in completed_sprints) / len(completed_sprints),
            1,
        )
        if completed_sprints
        else 0.0
    )
    active_sp = round(
        sum(
            float(i.estimate or 0.0)
            for i in scoped_issues
            if i.status not in (IssueStatus.DONE, IssueStatus.CANCELED)
        ),
        1,
    )
    overdue_total = sum(
        1
        for i in scoped_issues
        if i.end_date is not None
        and i.end_date.date() < today
        and i.status not in (IssueStatus.DONE, IssueStatus.CANCELED)
    )

    return ProjectReportsResponse(
        project_id=project_id,
        range=norm_range,
        active_sprint_name=selected_sprint.name if selected_sprint else None,
        summary=ReportSummaryMetrics(
            total_issues=total_cnt,
            completed_issues=done_cnt,
            completion_rate=completion_rate,
            avg_velocity=avg_vel,
            active_story_points=active_sp,
            overdue_issues=overdue_total,
        ),
        burndown=burndown,
        burnup=burnup,
        velocity=velocity,
        workload=workload,
    )
