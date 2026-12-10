import uuid
from datetime import UTC, datetime

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.permissions import role_has_permission
from app.models.enums import IssueStatus, IssueType, Permission
from app.models.initiative import Initiative, Milestone
from app.models.issue import Issue
from app.models.project import Project
from app.models.sprint import Sprint
from app.models.user import User
from app.schemas.roadmap import (
    ChildIssueNode,
    EpicTreeNode,
    InitiativeCreate,
    InitiativesHierarchyResponse,
    InitiativeTreeNode,
    InitiativeUpdate,
    MilestoneCreate,
    MilestoneResponse,
    MilestoneUpdate,
    RoadmapResponse,
    RoadmapSprintBand,
)
from app.services.issue import _resolve_effective_role


def _get_project_or_404(db: Session, project_id: uuid.UUID) -> Project:
    proj = db.scalar(
        select(Project).where(Project.id == project_id, Project.deleted_at.is_(None))
    )
    if proj is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Project not found."
        )
    return proj


def _require_project_permission(
    db: Session, project_id: uuid.UUID, actor: User, permission: Permission
) -> None:
    role = _resolve_effective_role(db, project_id, actor.id)
    if not role:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Project not found.",
        )
    if not role_has_permission(role, permission):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Insufficient permissions for this project operation.",
        )


def _validate_initiative_owner(
    db: Session, project_id: uuid.UUID, owner_id: uuid.UUID | None
) -> None:
    if owner_id is None:
        return
    owner = db.scalar(
        select(User).where(User.id == owner_id, User.deleted_at.is_(None))
    )
    if owner is None or not owner.is_active:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Initiative owner not found or inactive.",
        )
    if _resolve_effective_role(db, project_id, owner_id) is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Initiative owner must belong to this project.",
        )


def _validate_milestone_epic(
    db: Session, project_id: uuid.UUID, epic_id: uuid.UUID | None
) -> None:
    if epic_id is None:
        return
    epic = db.scalar(
        select(Issue).where(Issue.id == epic_id, Issue.deleted_at.is_(None))
    )
    if epic is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Linked epic not found.",
        )
    if epic.project_id != project_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Linked epic must belong to the same project.",
        )
    if epic.type != IssueType.EPIC:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Linked issue must be an epic.",
        )


def _compute_pct(completed: int, total: int) -> float:
    if total <= 0:
        return 0.0
    return round((completed / total) * 100.0, 1)


def _build_epic_nodes(db: Session, project_id: uuid.UUID) -> list[EpicTreeNode]:
    issues = list(
        db.scalars(
            select(Issue)
            .options(selectinload(Issue.assignee))
            .where(Issue.project_id == project_id, Issue.deleted_at.is_(None))
            .order_by(Issue.issue_number.asc())
        ).all()
    )

    epics = [i for i in issues if i.type == IssueType.EPIC]
    children_by_parent: dict[uuid.UUID, list[Issue]] = {}
    for item in issues:
        if item.parent_id is not None:
            children_by_parent.setdefault(item.parent_id, []).append(item)

    nodes: list[EpicTreeNode] = []
    for epic in epics:
        direct_children = children_by_parent.get(epic.id, [])
        all_descendants: list[Issue] = []
        queue = list(direct_children)
        seen: set[uuid.UUID] = {epic.id}
        while queue:
            cur = queue.pop(0)
            if cur.id in seen:
                continue
            seen.add(cur.id)
            all_descendants.append(cur)
            queue.extend(children_by_parent.get(cur.id, []))

        total_issues = len(all_descendants)
        completed_issues = sum(
            1 for c in all_descendants if c.status == IssueStatus.DONE
        )
        total_sp = sum(float(c.estimate or 0.0) for c in all_descendants)
        completed_sp = sum(
            float(c.estimate or 0.0)
            for c in all_descendants
            if c.status == IssueStatus.DONE
        )

        # Roll up dates if epic has none explicitly set
        start_dates = [c.start_date for c in all_descendants if c.start_date is not None]
        end_dates = [c.end_date for c in all_descendants if c.end_date is not None]
        eff_start = epic.start_date or (min(start_dates) if start_dates else None)
        eff_end = epic.end_date or (max(end_dates) if end_dates else None)

        nodes.append(
            EpicTreeNode(
                id=epic.id,
                project_id=epic.project_id,
                issue_number=epic.issue_number,
                title=epic.title,
                description=epic.description,
                status=epic.status,
                priority=epic.priority,
                initiative_id=epic.initiative_id,
                assignee_id=epic.assignee_id,
                assignee=epic.assignee,
                start_date=eff_start,
                end_date=eff_end,
                total_issues=total_issues,
                completed_issues=completed_issues,
                total_story_points=round(total_sp, 1),
                completed_story_points=round(completed_sp, 1),
                progress_percentage=_compute_pct(completed_issues, total_issues),
                children=[
                    ChildIssueNode(
                        id=c.id,
                        project_id=c.project_id,
                        issue_number=c.issue_number,
                        title=c.title,
                        type=c.type,
                        status=c.status,
                        priority=c.priority,
                        estimate=c.estimate,
                        assignee_id=c.assignee_id,
                        assignee=c.assignee,
                        start_date=c.start_date,
                        end_date=c.end_date,
                    )
                    for c in direct_children
                ],
            )
        )
    return nodes


def get_initiatives_hierarchy(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
) -> InitiativesHierarchyResponse:
    project = _get_project_or_404(db, project_id)
    _require_project_permission(db, project_id, actor, Permission.ISSUE_READ)

    initiatives = list(
        db.scalars(
            select(Initiative)
            .options(selectinload(Initiative.owner))
            .where(
                Initiative.project_id == project_id,
                Initiative.deleted_at.is_(None),
            )
            .order_by(Initiative.created_at.asc())
        ).all()
    )

    epic_nodes = _build_epic_nodes(db, project_id)
    epics_by_init: dict[uuid.UUID, list[EpicTreeNode]] = {}
    unassigned_epics: list[EpicTreeNode] = []

    valid_init_ids = {i.id for i in initiatives}
    for epic in epic_nodes:
        if epic.initiative_id is not None and epic.initiative_id in valid_init_ids:
            epics_by_init.setdefault(epic.initiative_id, []).append(epic)
        else:
            unassigned_epics.append(epic)

    tree: list[InitiativeTreeNode] = []
    for init in initiatives:
        linked_epics = epics_by_init.get(init.id, [])
        total_issues = sum(e.total_issues for e in linked_epics)
        completed_issues = sum(e.completed_issues for e in linked_epics)
        total_sp = round(sum(e.total_story_points for e in linked_epics), 1)
        completed_sp = round(sum(e.completed_story_points for e in linked_epics), 1)

        tree.append(
            InitiativeTreeNode(
                id=init.id,
                project_id=init.project_id,
                owner_id=init.owner_id,
                name=init.name,
                description=init.description,
                status=init.status,
                color=init.color,
                start_date=init.start_date,
                target_date=init.target_date,
                owner=init.owner,
                total_issues=total_issues,
                completed_issues=completed_issues,
                total_story_points=total_sp,
                completed_story_points=completed_sp,
                progress_percentage=_compute_pct(completed_issues, total_issues),
                epics=linked_epics,
            )
        )

    return InitiativesHierarchyResponse(
        project_id=project.id,
        project_key=project.key,
        initiatives=tree,
        unassigned_epics=unassigned_epics,
    )


def create_initiative(
    db: Session,
    project_id: uuid.UUID,
    actor: User,
    data: InitiativeCreate,
) -> Initiative:
    _get_project_or_404(db, project_id)
    _require_project_permission(db, project_id, actor, Permission.ISSUE_CREATE)
    owner_id = data.owner_id or actor.id
    _validate_initiative_owner(db, project_id, owner_id)
    init = Initiative(
        project_id=project_id,
        owner_id=owner_id,
        name=data.name,
        description=data.description,
        status=data.status,
        color=data.color,
        start_date=data.start_date,
        target_date=data.target_date,
    )
    db.add(init)
    db.commit()
    return db.scalar(
        select(Initiative)
        .options(selectinload(Initiative.owner))
        .where(Initiative.id == init.id)
    )


def update_initiative(
    db: Session,
    initiative_id: uuid.UUID,
    actor: User,
    data: InitiativeUpdate,
) -> Initiative:
    init = db.scalar(
        select(Initiative)
        .options(selectinload(Initiative.owner))
        .where(Initiative.id == initiative_id, Initiative.deleted_at.is_(None))
    )
    if init is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Initiative not found."
        )
    _get_project_or_404(db, init.project_id)
    _require_project_permission(db, init.project_id, actor, Permission.ISSUE_UPDATE)

    updates = data.model_dump(exclude_unset=True)
    if "owner_id" in updates:
        _validate_initiative_owner(db, init.project_id, data.owner_id)
    for k, v in updates.items():
        setattr(init, k, v)
    db.commit()
    return db.scalar(
        select(Initiative)
        .options(selectinload(Initiative.owner))
        .where(Initiative.id == init.id)
    )


def delete_initiative(
    db: Session,
    initiative_id: uuid.UUID,
    actor: User,
) -> None:
    init = db.scalar(
        select(Initiative).where(
            Initiative.id == initiative_id, Initiative.deleted_at.is_(None)
        )
    )
    if init is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Initiative not found."
        )
    _get_project_or_404(db, init.project_id)
    _require_project_permission(db, init.project_id, actor, Permission.ISSUE_DELETE)
    init.deleted_at = datetime.now(UTC)
    epics = list(
        db.scalars(
            select(Issue).where(
                Issue.project_id == init.project_id,
                Issue.initiative_id == initiative_id,
            )
        ).all()
    )
    for epic in epics:
        epic.initiative_id = None
    db.commit()


def list_milestones(
    db: Session, project_id: uuid.UUID, actor: User
) -> list[Milestone]:
    _get_project_or_404(db, project_id)
    _require_project_permission(db, project_id, actor, Permission.ISSUE_READ)
    return list(
        db.scalars(
            select(Milestone)
            .where(Milestone.project_id == project_id, Milestone.deleted_at.is_(None))
            .order_by(Milestone.target_date.asc())
        ).all()
    )


def create_milestone(
    db: Session, project_id: uuid.UUID, actor: User, data: MilestoneCreate
) -> Milestone:
    _get_project_or_404(db, project_id)
    _require_project_permission(db, project_id, actor, Permission.ISSUE_CREATE)
    _validate_milestone_epic(db, project_id, data.epic_id)
    ms = Milestone(
        project_id=project_id,
        epic_id=data.epic_id,
        name=data.name,
        description=data.description,
        target_date=data.target_date,
        status=data.status,
    )
    db.add(ms)
    db.commit()
    db.refresh(ms)
    return ms


def update_milestone(
    db: Session, milestone_id: uuid.UUID, actor: User, data: MilestoneUpdate
) -> Milestone:
    ms = db.scalar(
        select(Milestone).where(
            Milestone.id == milestone_id, Milestone.deleted_at.is_(None)
        )
    )
    if ms is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Milestone not found."
        )
    _get_project_or_404(db, ms.project_id)
    _require_project_permission(db, ms.project_id, actor, Permission.ISSUE_UPDATE)
    updates = data.model_dump(exclude_unset=True)
    if "epic_id" in updates:
        _validate_milestone_epic(db, ms.project_id, data.epic_id)
    for k, v in updates.items():
        setattr(ms, k, v)
    db.commit()
    db.refresh(ms)
    return ms


def delete_milestone(db: Session, milestone_id: uuid.UUID, actor: User) -> None:
    ms = db.scalar(
        select(Milestone).where(
            Milestone.id == milestone_id, Milestone.deleted_at.is_(None)
        )
    )
    if ms is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Milestone not found."
        )
    _get_project_or_404(db, ms.project_id)
    _require_project_permission(db, ms.project_id, actor, Permission.ISSUE_DELETE)
    ms.deleted_at = datetime.now(UTC)
    db.commit()


def get_project_roadmap(
    db: Session, project_id: uuid.UUID, actor: User
) -> RoadmapResponse:
    project = _get_project_or_404(db, project_id)
    _require_project_permission(db, project_id, actor, Permission.ISSUE_READ)

    epics = _build_epic_nodes(db, project_id)
    milestones = list_milestones(db, project_id, actor)
    sprints = list(
        db.scalars(
            select(Sprint)
            .where(Sprint.project_id == project_id, Sprint.deleted_at.is_(None))
            .order_by(Sprint.start_date.asc())
        ).all()
    )

    return RoadmapResponse(
        project_id=project.id,
        project_key=project.key,
        epics=epics,
        milestones=[MilestoneResponse.model_validate(m) for m in milestones],
        sprints=[
            RoadmapSprintBand(
                id=s.id,
                name=s.name,
                status=s.status,
                start_date=s.start_date,
                end_date=s.end_date,
            )
            for s in sprints
        ],
    )
