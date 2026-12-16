import heapq
import uuid
from collections import defaultdict
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.permissions import role_has_permission
from app.models.activity import Activity
from app.models.enums import (
    IssueLinkType,
    IssuePriority,
    IssueStatus,
    Permission,
    SprintStatus,
)
from app.models.issue import Issue
from app.models.issue_extras import IssueLink
from app.models.project import Project
from app.models.sprint import Sprint
from app.models.user import User
from app.schemas.auto_schedule import (
    AutoScheduleApplyRequest,
    AutoScheduleApplyResponse,
    AutoScheduleChangeItem,
    AutoScheduleMode,
    AutoSchedulePreviewRequest,
    AutoSchedulePreviewResponse,
    CircularDependencyItem,
)
from app.services.issue import _resolve_effective_role

DEFAULT_ESTIMATED_HOURS = 4.0
DEFAULT_DAILY_CAPACITY_HOURS = 8.0
_HOURS_EPSILON = 1e-6
_UNASSIGNED_BUCKET = "__unassigned__"

_PRIORITY_RANK: dict[IssuePriority, int] = {
    IssuePriority.URGENT: 0,
    IssuePriority.HIGH: 1,
    IssuePriority.MEDIUM: 2,
    IssuePriority.LOW: 3,
    IssuePriority.LOWEST: 4,
}

_TERMINAL_STATUSES: frozenset[IssueStatus] = frozenset(
    {IssueStatus.DONE, IssueStatus.CANCELED}
)


@dataclass(frozen=True)
class SchedulableTask:
    """Immutable projection of an Issue consumed by the pure scheduling engine."""

    id: uuid.UUID
    issue_number: int
    title: str
    priority: IssuePriority
    status: IssueStatus
    estimate: float | None
    assignee_id: uuid.UUID | None
    assignee_name: str | None
    start_date: datetime | None
    end_date: datetime | None
    backlog_rank: float = 0.0


@dataclass(frozen=True)
class ScheduledChange:
    """Computed schedule delta for a single task."""

    issue_id: uuid.UUID
    issue_key: str
    title: str
    priority: IssuePriority
    estimated_hours: float
    assignee_id: uuid.UUID | None
    assignee_name: str | None
    old_start_date: datetime | None
    old_end_date: datetime | None
    new_start_date: datetime
    new_end_date: datetime


@dataclass(frozen=True)
class CircularDependencyWarning:
    """Human-readable report for a circular dependency broken deterministically."""

    issue_ids: tuple[uuid.UUID, ...]
    issue_keys: tuple[str, ...]
    message: str


@dataclass(frozen=True)
class ScheduleComputationResult:
    """Output of pure auto-schedule calculation."""

    mode: AutoScheduleMode
    anchor_date: date
    changes: tuple[ScheduledChange, ...]
    skipped_count: int
    circular_dependencies: tuple[CircularDependencyWarning, ...]


def next_workday(day: date) -> date:
    """Advance Saturday/Sunday to the following Monday; return Mon-Fri unchanged."""
    weekday = day.weekday()
    if weekday == 5:
        return day + timedelta(days=2)
    if weekday == 6:
        return day + timedelta(days=1)
    return day


def _to_utc_midnight(day: date) -> datetime:
    return datetime(day.year, day.month, day.day, tzinfo=UTC)


def _to_utc_date(dt: datetime) -> date:
    if dt.tzinfo is not None:
        return dt.astimezone(UTC).date()
    return dt.date()


def _effective_hours(estimate: float | None, default_hours: float) -> float:
    if estimate is not None and estimate > 0:
        return float(estimate)
    return float(default_hours)


def _bucket_key(assignee_id: uuid.UUID | None) -> str:
    return str(assignee_id) if assignee_id is not None else _UNASSIGNED_BUCKET


def _sort_key(task: SchedulableTask) -> tuple[int, float, int, str]:
    return (
        _PRIORITY_RANK.get(task.priority, 99),
        task.backlog_rank,
        task.issue_number,
        str(task.id),
    )


def _issue_key(project_key: str, issue_number: int) -> str:
    return f"{project_key.upper()}-{issue_number}"


def _reserve_fixed_task_capacity(
    task: SchedulableTask,
    used_hours: dict[tuple[str, date], float],
    *,
    daily_capacity_hours: float,
    default_hours: float,
) -> None:
    """Reserve working-day hours for an already-scheduled incomplete task."""
    if task.start_date is None or task.end_date is None:
        return
    start_d = _to_utc_date(task.start_date)
    end_d = _to_utc_date(task.end_date)
    if end_d < start_d:
        return

    workdays: list[date] = []
    cur = start_d
    while cur <= end_d:
        if cur.weekday() < 5:
            workdays.append(cur)
        cur += timedelta(days=1)
    if not workdays:
        return

    bucket = _bucket_key(task.assignee_id)
    remaining = _effective_hours(task.estimate, default_hours)
    per_day_even = remaining / len(workdays)
    # Allocate evenly across existing scheduled workdays, capped at daily capacity.
    for day in workdays:
        key = (bucket, day)
        used_hours[key] = min(
            daily_capacity_hours,
            used_hours.get(key, 0.0) + per_day_even,
        )


def _allocate_task_dates(
    *,
    bucket: str,
    hours_needed: float,
    earliest_date: date,
    used_hours: dict[tuple[str, date], float],
    daily_capacity_hours: float,
) -> tuple[date, date]:
    """Allocate working-day hours without exceeding daily_capacity_hours per assignee."""
    remaining = hours_needed
    current = next_workday(earliest_date)
    assigned_start: date | None = None
    assigned_end = current

    while remaining > _HOURS_EPSILON:
        current = next_workday(current)
        used = used_hours.get((bucket, current), 0.0)
        available = daily_capacity_hours - used
        if available > _HOURS_EPSILON:
            take = min(available, remaining)
            used_hours[(bucket, current)] = used + take
            if assigned_start is None:
                assigned_start = current
            assigned_end = current
            remaining -= take
        if remaining > _HOURS_EPSILON:
            current = next_workday(current + timedelta(days=1))

    assert assigned_start is not None
    return assigned_start, assigned_end


def _find_cycle_in_remaining(
    remaining_ids: set[uuid.UUID],
    adj: dict[uuid.UUID, list[uuid.UUID]],
    task_map: dict[uuid.UUID, SchedulableTask],
) -> list[uuid.UUID]:
    """Extract one deterministic directed cycle among remaining unscheduled nodes."""
    # Reverse-safe DFS over induced subgraph of remaining_ids ordered by priority.
    ordered_nodes = sorted(remaining_ids, key=lambda tid: _sort_key(task_map[tid]))
    state: dict[uuid.UUID, int] = {}  # 0=unvisited, 1=visiting, 2=done
    stack: list[uuid.UUID] = []
    index_in_stack: dict[uuid.UUID, int] = {}

    for start in ordered_nodes:
        if state.get(start, 0) != 0:
            continue
        # Iterative DFS to avoid recursion limits on deep graphs.
        call_stack: list[tuple[uuid.UUID, int]] = [(start, 0)]
        state[start] = 1
        index_in_stack[start] = len(stack)
        stack.append(start)

        while call_stack:
            node, edge_idx = call_stack[-1]
            neighbors = [n for n in adj.get(node, []) if n in remaining_ids]
            if edge_idx < len(neighbors):
                call_stack[-1] = (node, edge_idx + 1)
                nxt = neighbors[edge_idx]
                nxt_state = state.get(nxt, 0)
                if nxt_state == 1:
                    cycle_start = index_in_stack[nxt]
                    return stack[cycle_start:] + [nxt]
                if nxt_state == 0:
                    state[nxt] = 1
                    index_in_stack[nxt] = len(stack)
                    stack.append(nxt)
                    call_stack.append((nxt, 0))
            else:
                call_stack.pop()
                stack.pop()
                index_in_stack.pop(node, None)
                state[node] = 2

    return []


def compute_auto_schedule(
    tasks: list[SchedulableTask],
    dependencies: list[tuple[uuid.UUID, uuid.UUID]],
    *,
    mode: AutoScheduleMode,
    anchor_date: date,
    project_key: str = "TASK",
    daily_capacity_hours: float = DEFAULT_DAILY_CAPACITY_HOURS,
    default_hours: float = DEFAULT_ESTIMATED_HOURS,
) -> ScheduleComputationResult:
    """
    Compute workday start/end dates for eligible project tasks.

    Rules enforced:
    - Anchor date normalized to Mon-Fri; weekends always skipped.
    - Priority order: Urgent > High > Medium > Low > Lowest.
    - Prerequisites (prereq_id, dependent_id) force dependent_id to start strictly
      after prereq_id ends (next workday).
    - Max daily_capacity_hours (default 8h) per assignee per workday.
    - Circular dependencies are detected, reported as warnings, and broken
      deterministically by highest priority to guarantee O((V + E) log V) termination.
    """
    effective_anchor = next_workday(anchor_date)
    all_by_id = {t.id: t for t in tasks}

    eligible: dict[uuid.UUID, SchedulableTask] = {}
    fixed_incomplete: dict[uuid.UUID, SchedulableTask] = {}
    skipped_count = 0

    for task in tasks:
        if task.status in _TERMINAL_STATUSES:
            skipped_count += 1
            continue
        is_dated = task.start_date is not None and task.end_date is not None
        if mode == AutoScheduleMode.UNSCHEDULED_ONLY and is_dated:
            fixed_incomplete[task.id] = task
            skipped_count += 1
        else:
            eligible[task.id] = task

    used_hours: dict[tuple[str, date], float] = {}
    for fixed_task in fixed_incomplete.values():
        _reserve_fixed_task_capacity(
            fixed_task,
            used_hours,
            daily_capacity_hours=daily_capacity_hours,
            default_hours=default_hours,
        )

    # Deduplicate dependency edges (prereq -> dependent) within project tasks.
    unique_edges: set[tuple[uuid.UUID, uuid.UUID]] = set()
    for prereq_id, dep_id in dependencies:
        if (
            prereq_id != dep_id
            and prereq_id in all_by_id
            and dep_id in eligible
        ):
            unique_edges.add((prereq_id, dep_id))

    adj: dict[uuid.UUID, list[uuid.UUID]] = defaultdict(list)
    in_degree: dict[uuid.UUID, int] = {tid: 0 for tid in eligible}
    earliest_start: dict[uuid.UUID, date] = {tid: effective_anchor for tid in eligible}

    for prereq_id, dep_id in unique_edges:
        if prereq_id in eligible:
            adj[prereq_id].append(dep_id)
            in_degree[dep_id] += 1
        elif prereq_id in fixed_incomplete:
            fixed_end = fixed_incomplete[prereq_id].end_date
            if fixed_end is not None:
                after_fixed = next_workday(_to_utc_date(fixed_end) + timedelta(days=1))
                if after_fixed > earliest_start[dep_id]:
                    earliest_start[dep_id] = after_fixed
        # Terminal (DONE/CANCELED) prerequisites do not block eligible tasks.

    ready_heap: list[tuple[tuple[int, float, int, str], uuid.UUID]] = []
    for tid, deg in in_degree.items():
        if deg == 0:
            heapq.heappush(ready_heap, (_sort_key(eligible[tid]), tid))

    scheduled_ids: set[uuid.UUID] = set()
    remaining_ids: set[uuid.UUID] = set(eligible.keys())
    changes: list[ScheduledChange] = []
    cycle_warnings: list[CircularDependencyWarning] = []
    seen_cycle_signatures: set[frozenset[uuid.UUID]] = set()

    while remaining_ids:
        if not ready_heap:
            # Deadlock: all remaining nodes are blocked by a cycle.
            cycle_nodes = _find_cycle_in_remaining(remaining_ids, adj, eligible)
            if cycle_nodes:
                sig = frozenset(cycle_nodes)
                if sig not in seen_cycle_signatures:
                    seen_cycle_signatures.add(sig)
                    keys = tuple(
                        _issue_key(project_key, eligible[nid].issue_number)
                        for nid in cycle_nodes
                    )
                    cycle_warnings.append(
                        CircularDependencyWarning(
                            issue_ids=tuple(cycle_nodes),
                            issue_keys=keys,
                            message=(
                                "Circular dependency detected ("
                                + " -> ".join(keys)
                                + "). Resolved automatically by priority order."
                            ),
                        )
                    )
            # Break deadlock deterministically using highest-priority node inside the cycle
            # so downstream non-cycle tail tasks still respect their prerequisite edges.
            candidates = set(cycle_nodes) if cycle_nodes else remaining_ids
            breaker_id = min(candidates, key=lambda tid: _sort_key(eligible[tid]))
            in_degree[breaker_id] = 0
            heapq.heappush(ready_heap, (_sort_key(eligible[breaker_id]), breaker_id))

        _, current_id = heapq.heappop(ready_heap)
        if current_id in scheduled_ids:
            continue

        scheduled_ids.add(current_id)
        remaining_ids.remove(current_id)

        task = eligible[current_id]
        hours = _effective_hours(task.estimate, default_hours)
        new_start_d, new_end_d = _allocate_task_dates(
            bucket=_bucket_key(task.assignee_id),
            hours_needed=hours,
            earliest_date=earliest_start[current_id],
            used_hours=used_hours,
            daily_capacity_hours=daily_capacity_hours,
        )
        new_start_dt = _to_utc_midnight(new_start_d)
        new_end_dt = _to_utc_midnight(new_end_d)

        old_start_d = _to_utc_date(task.start_date) if task.start_date is not None else None
        old_end_d = _to_utc_date(task.end_date) if task.end_date is not None else None
        if old_start_d != new_start_d or old_end_d != new_end_d:
            changes.append(
                ScheduledChange(
                    issue_id=task.id,
                    issue_key=_issue_key(project_key, task.issue_number),
                    title=task.title,
                    priority=task.priority,
                    estimated_hours=hours,
                    assignee_id=task.assignee_id,
                    assignee_name=task.assignee_name,
                    old_start_date=task.start_date,
                    old_end_date=task.end_date,
                    new_start_date=new_start_dt,
                    new_end_date=new_end_dt,
                )
            )

        dep_earliest = next_workday(new_end_d + timedelta(days=1))
        for dep_id in adj.get(current_id, []):
            if dep_id in scheduled_ids:
                continue
            if dep_earliest > earliest_start[dep_id]:
                earliest_start[dep_id] = dep_earliest
            in_degree[dep_id] = max(0, in_degree[dep_id] - 1)
            if in_degree[dep_id] == 0:
                heapq.heappush(ready_heap, (_sort_key(eligible[dep_id]), dep_id))

    return ScheduleComputationResult(
        mode=mode,
        anchor_date=effective_anchor,
        changes=tuple(changes),
        skipped_count=skipped_count,
        circular_dependencies=tuple(cycle_warnings),
    )


def _require_project_permission(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
    permission: Permission,
) -> Project:
    """Verify project existence and RBAC (404 for non-members, 403 for insufficient role)."""
    project = db.scalar(
        select(Project).where(Project.id == project_id, Project.deleted_at.is_(None))
    )
    if project is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Project not found.",
        )
    role = _resolve_effective_role(db, project_id, actor.id)
    if role is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Project not found.",
        )
    if not role_has_permission(role, permission):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Insufficient permissions for auto-schedule operation.",
        )
    return project


def _resolve_default_anchor_date(
    db: Session,
    project_id: uuid.UUID,
    requested_start_date: date | None,
) -> date:
    """Use requested start_date, else active sprint start_date if >= today, else today (UTC)."""
    if requested_start_date is not None:
        return requested_start_date
    today = datetime.now(UTC).date()
    active_sprint = db.scalar(
        select(Sprint)
        .where(
            Sprint.project_id == project_id,
            Sprint.status == SprintStatus.ACTIVE,
            Sprint.deleted_at.is_(None),
        )
        .order_by(Sprint.start_date.asc(), Sprint.created_at.asc())
    )
    if active_sprint is not None and active_sprint.start_date is not None:
        sprint_start = _to_utc_date(active_sprint.start_date)
        if sprint_start >= today:
            return sprint_start
    return today


def preview_project_auto_schedule(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
    request: AutoSchedulePreviewRequest,
) -> AutoSchedulePreviewResponse:
    """Compute a dry-run schedule preview for a project without mutating DB rows."""
    project = _require_project_permission(db, project_id, actor, Permission.ISSUE_READ)

    issues = list(
        db.scalars(
            select(Issue)
            .options(selectinload(Issue.assignee))
            .where(Issue.project_id == project_id, Issue.deleted_at.is_(None))
            .order_by(Issue.backlog_rank.asc(), Issue.issue_number.asc())
        ).all()
    )
    issue_ids = [issue.id for issue in issues]

    dependencies: list[tuple[uuid.UUID, uuid.UUID]] = []
    if issue_ids:
        links = list(
            db.scalars(
                select(IssueLink).where(
                    IssueLink.issue_id.in_(issue_ids),
                    IssueLink.target_issue_id.in_(issue_ids),
                    IssueLink.link_type.in_(
                        [IssueLinkType.BLOCKS, IssueLinkType.BLOCKED_BY]
                    ),
                )
            ).all()
        )
        for link in links:
            if link.target_issue_id is None:
                continue
            if link.link_type == IssueLinkType.BLOCKS:
                dependencies.append((link.issue_id, link.target_issue_id))
            elif link.link_type == IssueLinkType.BLOCKED_BY:
                dependencies.append((link.target_issue_id, link.issue_id))

    schedulable = [
        SchedulableTask(
            id=issue.id,
            issue_number=issue.issue_number,
            title=issue.title,
            priority=issue.priority,
            status=issue.status,
            estimate=issue.estimate,
            assignee_id=issue.assignee_id,
            assignee_name=(
                issue.assignee.full_name or issue.assignee.email
                if issue.assignee is not None
                else None
            ),
            start_date=issue.start_date,
            end_date=issue.end_date,
            backlog_rank=issue.backlog_rank,
        )
        for issue in issues
    ]

    anchor = _resolve_default_anchor_date(db, project_id, request.start_date)
    result = compute_auto_schedule(
        tasks=schedulable,
        dependencies=dependencies,
        mode=request.mode,
        anchor_date=anchor,
        project_key=project.key,
    )

    return AutoSchedulePreviewResponse(
        mode=result.mode,
        anchor_date=result.anchor_date,
        changes=[
            AutoScheduleChangeItem(
                issue_id=c.issue_id,
                issue_key=c.issue_key,
                title=c.title,
                priority=c.priority,
                estimated_hours=c.estimated_hours,
                assignee_id=c.assignee_id,
                assignee_name=c.assignee_name,
                old_start_date=c.old_start_date,
                old_end_date=c.old_end_date,
                new_start_date=c.new_start_date,
                new_end_date=c.new_end_date,
            )
            for c in result.changes
        ],
        skipped_count=result.skipped_count,
        circular_dependencies=[
            CircularDependencyItem(
                issue_ids=list(w.issue_ids),
                issue_keys=list(w.issue_keys),
                message=w.message,
            )
            for w in result.circular_dependencies
        ],
    )


def apply_project_auto_schedule(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
    request: AutoScheduleApplyRequest,
) -> AutoScheduleApplyResponse:
    """Atomically batch-update start_date and end_date for project-scoped issues."""
    _require_project_permission(db, project_id, actor, Permission.ISSUE_UPDATE)

    seen_ids: set[uuid.UUID] = set()
    for item in request.items:
        if item.issue_id in seen_ids:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=f"Duplicate issue_id '{item.issue_id}' in batch schedule request.",
            )
        seen_ids.add(item.issue_id)

    requested_ids = list(seen_ids)
    issues = list(
        db.scalars(
            select(Issue).where(
                Issue.project_id == project_id,
                Issue.id.in_(requested_ids),
                Issue.deleted_at.is_(None),
            )
        ).all()
    )
    issues_by_id = {issue.id: issue for issue in issues}
    missing_ids = [str(iid) for iid in requested_ids if iid not in issues_by_id]
    if missing_ids:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="One or more issues were not found in this project.",
        )

    terminal_ids = [
        issue.id for issue in issues if issue.status in _TERMINAL_STATUSES
    ]
    if terminal_ids:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Cannot modify schedule dates of DONE or CANCELED issues.",
        )

    updated_ids: list[uuid.UUID] = []
    for item in request.items:
        issue = issues_by_id[item.issue_id]
        old_range = (
            f"{_to_utc_date(issue.start_date).isoformat() if issue.start_date else 'none'}"
            f" -> {_to_utc_date(issue.end_date).isoformat() if issue.end_date else 'none'}"
        )
        new_range = (
            f"{_to_utc_date(item.start_date).isoformat()}"
            f" -> {_to_utc_date(item.end_date).isoformat()}"
        )
        issue.start_date = item.start_date
        issue.end_date = item.end_date
        updated_ids.append(issue.id)
        db.add(
            Activity(
                issue_id=issue.id,
                actor_id=actor.id,
                action="schedule_updated",
                old_value=old_range,
                new_value=new_range,
            )
        )

    db.commit()
    return AutoScheduleApplyResponse(
        updated_count=len(updated_ids),
        updated_issue_ids=updated_ids,
    )
