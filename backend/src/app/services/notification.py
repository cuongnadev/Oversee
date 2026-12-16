import re
import uuid
from datetime import UTC, datetime

from fastapi import HTTPException, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, selectinload

from app.models.enums import IssueStatus, NotificationType
from app.models.issue import Issue
from app.models.issue_extras import IssueWatcher
from app.models.membership import WorkspaceMember
from app.models.notification import Notification, NotificationPreference
from app.models.project import Project
from app.models.user import User
from app.schemas.notification import (
    NotificationPreferenceUpdate,
    NotificationUpdate,
)

_MENTION_PATTERN = re.compile(r"@([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}|[A-Za-z0-9._\-]+)")


def get_or_create_notification_preferences(
    db: Session,
    user_id: uuid.UUID,
) -> NotificationPreference:
    """Return user's notification preferences, initializing defaults if absent."""
    pref = db.scalar(
        select(NotificationPreference).where(NotificationPreference.user_id == user_id)
    )
    if pref is None:
        pref = NotificationPreference(user_id=user_id)
        db.add(pref)
        db.commit()
        db.refresh(pref)
    return pref


def update_notification_preferences(
    db: Session,
    user_id: uuid.UUID,
    data: NotificationPreferenceUpdate,
) -> NotificationPreference:
    """Partially update notification preferences for a user."""
    pref = get_or_create_notification_preferences(db, user_id)
    updates = data.model_dump(exclude_unset=True)
    for field, value in updates.items():
        if value is not None:
            setattr(pref, field, value)
    db.commit()
    db.refresh(pref)
    return pref


def _preference_allows(
    db: Session,
    recipient_id: uuid.UUID,
    notif_type: NotificationType,
) -> bool:
    pref = db.scalar(
        select(NotificationPreference).where(
            NotificationPreference.user_id == recipient_id
        )
    )
    if pref is None:
        return True
    if not pref.in_app_enabled:
        return False
    mapping = {
        NotificationType.ASSIGNED: pref.on_assigned,
        NotificationType.MENTIONED: pref.on_mentioned,
        NotificationType.COMMENTED: pref.on_comment,
        NotificationType.STATUS_CHANGED: pref.on_status_change,
        NotificationType.SPRINT_CHANGED: pref.on_sprint_change,
    }
    return mapping.get(notif_type, True)


def emit_notification(
    db: Session,
    *,
    recipient_id: uuid.UUID,
    actor_id: uuid.UUID | None,
    notif_type: NotificationType,
    title: str,
    body: str | None = None,
    workspace_id: uuid.UUID | None = None,
    project_id: uuid.UUID | None = None,
    issue_id: uuid.UUID | None = None,
) -> Notification | None:
    """Create a notification record if recipient differs from actor and preferences allow."""
    if actor_id is not None and recipient_id == actor_id:
        return None
    if not _preference_allows(db, recipient_id, notif_type):
        return None

    notif = Notification(
        recipient_id=recipient_id,
        actor_id=actor_id,
        workspace_id=workspace_id,
        project_id=project_id,
        issue_id=issue_id,
        type=notif_type,
        title=title[:255],
        body=body,
    )
    db.add(notif)
    return notif


def _resolve_project(db: Session, project_id: uuid.UUID) -> Project | None:
    return db.scalar(select(Project).where(Project.id == project_id))


def emit_assignment_notification(
    db: Session,
    *,
    issue: Issue,
    actor: User,
    recipient_id: uuid.UUID,
) -> None:
    """Emit an ASSIGNED notification when an issue is assigned to another user."""
    project = _resolve_project(db, issue.project_id)
    key = f"{project.key}-{issue.issue_number}" if project else f"#{issue.issue_number}"
    emit_notification(
        db,
        recipient_id=recipient_id,
        actor_id=actor.id,
        notif_type=NotificationType.ASSIGNED,
        title=f"{actor.full_name} assigned you to {key}: {issue.title}",
        body=issue.description[:200] if issue.description else None,
        workspace_id=project.workspace_id if project else None,
        project_id=issue.project_id,
        issue_id=issue.id,
    )


def emit_status_change_notifications(
    db: Session,
    *,
    issue: Issue,
    actor: User,
    old_status: IssueStatus,
    new_status: IssueStatus,
) -> None:
    """Notify assignee and issue watchers when status changes."""
    project = _resolve_project(db, issue.project_id)
    key = f"{project.key}-{issue.issue_number}" if project else f"#{issue.issue_number}"
    watcher_ids = list(
        db.scalars(
            select(IssueWatcher.user_id).where(IssueWatcher.issue_id == issue.id)
        ).all()
    )
    recipients: set[uuid.UUID] = set(watcher_ids)
    if issue.assignee_id is not None:
        recipients.add(issue.assignee_id)
    recipients.discard(actor.id)

    for rid in recipients:
        emit_notification(
            db,
            recipient_id=rid,
            actor_id=actor.id,
            notif_type=NotificationType.STATUS_CHANGED,
            title=f"{key} moved from {old_status.value} to {new_status.value}",
            body=issue.title,
            workspace_id=project.workspace_id if project else None,
            project_id=issue.project_id,
            issue_id=issue.id,
        )


def emit_comment_and_mention_notifications(
    db: Session,
    *,
    issue: Issue,
    actor: User,
    comment_body: str,
) -> None:
    """Parse @mentions in comment body and notify mentioned users, assignee, and watchers."""
    project = _resolve_project(db, issue.project_id)
    key = f"{project.key}-{issue.issue_number}" if project else f"#{issue.issue_number}"
    workspace_id = project.workspace_id if project else None

    mentioned_tokens = {m.lower() for m in _MENTION_PATTERN.findall(comment_body)}
    mentioned_user_ids: set[uuid.UUID] = set()

    if mentioned_tokens and workspace_id is not None:
        ws_users = list(
            db.scalars(
                select(User)
                .join(WorkspaceMember, WorkspaceMember.user_id == User.id)
                .where(
                    WorkspaceMember.workspace_id == workspace_id,
                    User.deleted_at.is_(None),
                )
            ).all()
        )
        for u in ws_users:
            email_lower = u.email.lower()
            local_part = email_lower.split("@")[0]
            name_slug = u.full_name.lower().replace(" ", "")
            first_name = u.full_name.lower().split(" ")[0] if u.full_name else ""
            if (
                email_lower in mentioned_tokens
                or local_part in mentioned_tokens
                or name_slug in mentioned_tokens
                or (first_name and first_name in mentioned_tokens)
            ):
                if u.id != actor.id:
                    mentioned_user_ids.add(u.id)

    for rid in mentioned_user_ids:
        emit_notification(
            db,
            recipient_id=rid,
            actor_id=actor.id,
            notif_type=NotificationType.MENTIONED,
            title=f"{actor.full_name} mentioned you in {key}: {issue.title}",
            body=comment_body[:240],
            workspace_id=workspace_id,
            project_id=issue.project_id,
            issue_id=issue.id,
        )

    watcher_ids = set(
        db.scalars(
            select(IssueWatcher.user_id).where(IssueWatcher.issue_id == issue.id)
        ).all()
    )
    comment_recipients = set(watcher_ids)
    if issue.assignee_id is not None:
        comment_recipients.add(issue.assignee_id)
    if issue.reporter_id is not None:
        comment_recipients.add(issue.reporter_id)
    comment_recipients -= mentioned_user_ids
    comment_recipients.discard(actor.id)

    for rid in comment_recipients:
        emit_notification(
            db,
            recipient_id=rid,
            actor_id=actor.id,
            notif_type=NotificationType.COMMENTED,
            title=f"{actor.full_name} commented on {key}: {issue.title}",
            body=comment_body[:240],
            workspace_id=workspace_id,
            project_id=issue.project_id,
            issue_id=issue.id,
        )


def _active_not_snoozed_clause(now: datetime):
    return or_(
        Notification.snoozed_until.is_(None),
        Notification.snoozed_until <= now,
    )


def count_unread_notifications(
    db: Session,
    user_id: uuid.UUID,
    *,
    workspace_id: uuid.UUID | None = None,
    project_id: uuid.UUID | None = None,
) -> int:
    """Count active (non-archived, non-snoozed) unread notifications for a user."""
    now = datetime.now(UTC)
    stmt = select(func.count(Notification.id)).where(
        Notification.recipient_id == user_id,
        Notification.deleted_at.is_(None),
        Notification.is_read.is_(False),
        Notification.is_archived.is_(False),
        _active_not_snoozed_clause(now),
    )
    if workspace_id is not None:
        stmt = stmt.where(Notification.workspace_id == workspace_id)
    if project_id is not None:
        stmt = stmt.where(Notification.project_id == project_id)
    return int(db.scalar(stmt) or 0)


def list_notifications(
    db: Session,
    user_id: uuid.UUID,
    *,
    tab: str = "all",
    workspace_id: uuid.UUID | None = None,
    project_id: uuid.UUID | None = None,
    page: int = 1,
    page_size: int = 30,
) -> tuple[list[Notification], int, int]:
    """List inbox notifications for a user filtered by tab and optional scope."""
    now = datetime.now(UTC)
    base_where = [
        Notification.recipient_id == user_id,
        Notification.deleted_at.is_(None),
    ]
    if workspace_id is not None:
        base_where.append(Notification.workspace_id == workspace_id)
    if project_id is not None:
        base_where.append(Notification.project_id == project_id)

    tab_norm = (tab or "all").lower()
    if tab_norm == "archived":
        base_where.append(Notification.is_archived.is_(True))
    elif tab_norm == "snoozed":
        base_where.append(Notification.is_archived.is_(False))
        base_where.append(Notification.snoozed_until.is_not(None))
        base_where.append(Notification.snoozed_until > now)
    else:
        base_where.append(Notification.is_archived.is_(False))
        base_where.append(_active_not_snoozed_clause(now))
        if tab_norm == "unread":
            base_where.append(Notification.is_read.is_(False))
        elif tab_norm == "mentioned":
            base_where.append(Notification.type == NotificationType.MENTIONED)
        elif tab_norm == "assigned":
            base_where.append(Notification.type == NotificationType.ASSIGNED)

    total = int(
        db.scalar(select(func.count(Notification.id)).where(*base_where)) or 0
    )
    unread_count = count_unread_notifications(
        db, user_id, workspace_id=workspace_id, project_id=project_id
    )

    offset = (page - 1) * page_size
    items = list(
        db.scalars(
            select(Notification)
            .options(
                selectinload(Notification.actor),
                selectinload(Notification.issue).selectinload(Issue.project),
            )
            .where(*base_where)
            .order_by(Notification.created_at.desc())
            .offset(offset)
            .limit(page_size)
        ).all()
    )
    return items, total, unread_count


def update_notification(
    db: Session,
    user_id: uuid.UUID,
    notification_id: uuid.UUID,
    data: NotificationUpdate,
) -> Notification:
    """Update read, archive, or snooze state on a user's notification."""
    notif = db.scalar(
        select(Notification)
        .options(
            selectinload(Notification.actor),
            selectinload(Notification.issue).selectinload(Issue.project),
        )
        .where(
            Notification.id == notification_id,
            Notification.recipient_id == user_id,
            Notification.deleted_at.is_(None),
        )
    )
    if notif is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Notification not found.",
        )

    updates = data.model_dump(exclude_unset=True)
    if "is_read" in updates and data.is_read is not None:
        notif.is_read = data.is_read
        notif.read_at = datetime.now(UTC) if data.is_read else None
    if "is_archived" in updates and data.is_archived is not None:
        notif.is_archived = data.is_archived
    if data.clear_snooze:
        notif.snoozed_until = None
    elif "snoozed_until" in updates:
        notif.snoozed_until = data.snoozed_until

    db.commit()
    db.refresh(notif)
    return notif


def mark_all_notifications_read(
    db: Session,
    user_id: uuid.UUID,
    *,
    workspace_id: uuid.UUID | None = None,
    project_id: uuid.UUID | None = None,
) -> int:
    """Mark all active unread notifications for a user as read."""
    now = datetime.now(UTC)
    stmt = select(Notification).where(
        Notification.recipient_id == user_id,
        Notification.deleted_at.is_(None),
        Notification.is_read.is_(False),
        Notification.is_archived.is_(False),
        _active_not_snoozed_clause(now),
    )
    if workspace_id is not None:
        stmt = stmt.where(Notification.workspace_id == workspace_id)
    if project_id is not None:
        stmt = stmt.where(Notification.project_id == project_id)

    unread = list(db.scalars(stmt).all())
    for item in unread:
        item.is_read = True
        item.read_at = now
    db.commit()
    return len(unread)
