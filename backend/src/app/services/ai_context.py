import uuid
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.models.activity import Activity
from app.models.document import Document
from app.models.enums import IssueLinkType, IssuePriority, IssueStatus, SprintStatus
from app.models.issue import Issue
from app.models.issue_extras import IssueLink
from app.models.membership import ProjectMember
from app.models.project import Project
from app.models.sprint import Sprint

STALE_IN_PROGRESS_DAYS = 3

PRIORITY_ORDER: dict[IssuePriority, int] = {
    IssuePriority.URGENT: 0,
    IssuePriority.HIGH: 1,
    IssuePriority.MEDIUM: 2,
    IssuePriority.LOW: 3,
    IssuePriority.LOWEST: 4,
}


def _as_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=UTC)
    return dt.astimezone(UTC)


@dataclass(frozen=True)
class MemberWorkloadSummary:
    user_id: uuid.UUID | None
    name: str
    role: str | None
    open_issues: int
    total_points: float


@dataclass(frozen=True)
class ProjectAiContext:
    project: Project
    members: list[ProjectMember]
    sprints: list[Sprint]
    active_sprint: Sprint | None
    issues: list[Issue]
    open_issues: list[Issue]
    blocker_issues: list[Issue]
    stale_issues: list[Issue]
    unestimated_backlog_issues: list[Issue]
    blocking_links: list[IssueLink]
    recent_activities: list[Activity]
    documents: list[Document]
    workloads: list[MemberWorkloadSummary]
    issues_by_number: dict[int, Issue] = field(default_factory=dict)

    def issue_key(self, issue: Issue) -> str:
        return f"{self.project.key}-{issue.issue_number}"

    def to_prompt_summary(self) -> str:
        """Render a compact, structured text snapshot for LLM system prompts."""
        lines: list[str] = [
            f"Project: {self.project.name} (key: {self.project.key})",
        ]
        if self.project.description:
            lines.append(f"Description: {self.project.description[:300]}")

        member_str = ", ".join(
            f"{m.user.full_name} ({m.role.value})" for m in self.members if m.user is not None
        )
        if member_str:
            lines.append(f"Members: {member_str}")

        if self.active_sprint is not None:
            sp = self.active_sprint
            sp_issues = [i for i in self.issues if i.sprint_id == sp.id]
            done_cnt = sum(1 for i in sp_issues if i.status == IssueStatus.DONE)
            total_pts = sum(i.estimate or 0.0 for i in sp_issues)
            done_pts = sum(i.estimate or 0.0 for i in sp_issues if i.status == IssueStatus.DONE)
            end_utc = _as_utc(sp.end_date)
            days_left = (
                max(0, (end_utc - datetime.now(UTC)).days) if end_utc is not None else None
            )
            lines.append(
                f"Active Sprint: {sp.name} (status={sp.status.value}, goal={sp.goal or 'none'}, "
                f"issues={done_cnt}/{len(sp_issues)}, points={done_pts:.1f}/{total_pts:.1f}, "
                f"days_remaining={days_left})"
            )
        else:
            lines.append("Active Sprint: None")

        lines.append(
            f"Health Counts: open={len(self.open_issues)}, blockers={len(self.blocker_issues)}, "
            f"stale_in_progress_3d={len(self.stale_issues)}, "
            f"unestimated_backlog={len(self.unestimated_backlog_issues)}"
        )

        if self.workloads:
            wl_parts = [
                f"{w.name}: {w.open_issues} open ({w.total_points:.1f} pts)"
                for w in self.workloads[:10]
            ]
            lines.append("Workload: " + "; ".join(wl_parts))

        if self.blocker_issues:
            lines.append("Blockers / Urgent & High Open Issues:")
            for issue in self.blocker_issues[:10]:
                assignee = issue.assignee.full_name if issue.assignee else "Unassigned"
                lines.append(
                    f"- {self.issue_key(issue)} [{issue.priority.value}/{issue.status.value}] "
                    f"{issue.title} (assignee={assignee}, est={issue.estimate})"
                )

        if self.stale_issues:
            lines.append("Stale In-Progress Issues (>=3 days):")
            for issue in self.stale_issues[:8]:
                assignee = issue.assignee.full_name if issue.assignee else "Unassigned"
                lines.append(f"- {self.issue_key(issue)} {issue.title} (assignee={assignee})")

        if self.blocking_links:
            lines.append("Blocking Relations:")
            for link in self.blocking_links[:10]:
                if link.issue and link.target_issue:
                    lines.append(
                        f"- {self.issue_key(link.issue)} {link.link_type.value} "
                        f"{self.issue_key(link.target_issue)}"
                    )

        prioritized = sorted(
            self.open_issues,
            key=lambda i: (PRIORITY_ORDER.get(i.priority, 9), i.issue_number),
        )[:30]
        if prioritized:
            lines.append("Open Issues (top 30):")
            for issue in prioritized:
                assignee = issue.assignee.full_name if issue.assignee else "Unassigned"
                loc = "Backlog" if issue.sprint_id is None else f"Sprint({issue.sprint_id})"
                lines.append(
                    f"- {self.issue_key(issue)} [{issue.type.value}/{issue.status.value}/"
                    f"{issue.priority.value}] {issue.title} | label={issue.label or 'none'} "
                    f"| est={issue.estimate} | assignee={assignee} | {loc}"
                )

        if self.recent_activities:
            lines.append("Recent Activity (latest 15):")
            for act in self.recent_activities[:15]:
                actor_name = act.actor.full_name if act.actor else "Unknown"
                issue_ref = (
                    f"{self.project.key}-{act.issue.issue_number}" if act.issue else str(act.issue_id)
                )
                lines.append(
                    f"- {actor_name} {act.action} on {issue_ref} "
                    f"({act.old_value or '-'} -> {act.new_value or '-'})"
                )

        if self.documents:
            lines.append("Project Documents:")
            for doc in self.documents[:10]:
                snippet = (doc.content or "").strip().replace("\n", " ")[:300]
                lines.append(f"- {doc.title}: {snippet or '(empty)'}")

        return "\n".join(lines)


def build_project_context(db: Session, project_id: uuid.UUID) -> ProjectAiContext:
    """Load a bounded live snapshot of project state for AI grounding."""
    project = db.scalar(
        select(Project).where(Project.id == project_id, Project.deleted_at.is_(None))
    )
    if project is None:
        raise ValueError(f"Project {project_id} not found")

    members = list(
        db.scalars(
            select(ProjectMember)
            .where(ProjectMember.project_id == project_id)
            .options(selectinload(ProjectMember.user))
        )
    )

    sprints = list(
        db.scalars(
            select(Sprint)
            .where(Sprint.project_id == project_id, Sprint.deleted_at.is_(None))
            .order_by(Sprint.created_at.desc())
        )
    )
    active_sprint = next((s for s in sprints if s.status == SprintStatus.ACTIVE), None)
    if active_sprint is None:
        active_sprint = next((s for s in sprints if s.status == SprintStatus.PLANNED), None)

    issues = list(
        db.scalars(
            select(Issue)
            .where(Issue.project_id == project_id, Issue.deleted_at.is_(None))
            .options(selectinload(Issue.assignee))
            .order_by(Issue.issue_number.asc())
        )
    )

    closed_statuses = {IssueStatus.DONE, IssueStatus.CANCELED}
    open_issues = [i for i in issues if i.status not in closed_statuses]
    blocker_issues = [
        i
        for i in open_issues
        if i.priority in (IssuePriority.URGENT, IssuePriority.HIGH)
    ]

    stale_cutoff = datetime.now(UTC) - timedelta(days=STALE_IN_PROGRESS_DAYS)
    stale_issues = [
        i
        for i in open_issues
        if i.status == IssueStatus.IN_PROGRESS
        and (_as_utc(i.updated_at or i.created_at) or datetime.now(UTC)) <= stale_cutoff
    ]

    unestimated_backlog_issues = [
        i for i in open_issues if i.sprint_id is None and i.estimate is None
    ]

    issue_ids = [i.id for i in issues]
    blocking_links: list[IssueLink] = []
    recent_activities: list[Activity] = []
    if issue_ids:
        blocking_links = list(
            db.scalars(
                select(IssueLink)
                .where(
                    IssueLink.issue_id.in_(issue_ids),
                    IssueLink.link_type.in_(
                        [IssueLinkType.BLOCKS, IssueLinkType.BLOCKED_BY]
                    ),
                )
                .options(selectinload(IssueLink.issue), selectinload(IssueLink.target_issue))
                .limit(20)
            )
        )
        recent_activities = list(
            db.scalars(
                select(Activity)
                .where(Activity.issue_id.in_(issue_ids))
                .options(selectinload(Activity.actor), selectinload(Activity.issue))
                .order_by(Activity.created_at.desc())
                .limit(15)
            )
        )

    documents = list(
        db.scalars(
            select(Document)
            .where(Document.project_id == project_id, Document.deleted_at.is_(None))
            .order_by(Document.updated_at.desc())
            .limit(10)
        )
    )

    member_roles = {m.user_id: m.role.value for m in members}
    workload_map: dict[uuid.UUID | None, list[Issue]] = {}
    for issue in open_issues:
        workload_map.setdefault(issue.assignee_id, []).append(issue)

    workloads: list[MemberWorkloadSummary] = []
    for uid, assigned in workload_map.items():
        if uid is None:
            name = "Unassigned"
        else:
            first_assignee = next((i.assignee for i in assigned if i.assignee is not None), None)
            name = first_assignee.full_name if first_assignee else str(uid)
        workloads.append(
            MemberWorkloadSummary(
                user_id=uid,
                name=name,
                role=member_roles.get(uid) if uid else None,
                open_issues=len(assigned),
                total_points=sum(i.estimate or 0.0 for i in assigned),
            )
        )
    workloads.sort(key=lambda w: (w.user_id is None, -w.open_issues, -w.total_points))

    return ProjectAiContext(
        project=project,
        members=members,
        sprints=sprints,
        active_sprint=active_sprint,
        issues=issues,
        open_issues=open_issues,
        blocker_issues=blocker_issues,
        stale_issues=stale_issues,
        unestimated_backlog_issues=unestimated_backlog_issues,
        blocking_links=blocking_links,
        recent_activities=recent_activities,
        documents=documents,
        workloads=workloads,
        issues_by_number={i.issue_number: i for i in issues},
    )
