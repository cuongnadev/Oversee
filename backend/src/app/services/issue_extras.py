import uuid

from fastapi import HTTPException, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.core.permissions import role_has_permission
from app.models.enums import IssueLinkType, Permission
from app.models.issue import Issue
from app.models.issue_extras import (
    IssueAttachment,
    IssueComment,
    IssueLink,
    IssueWatcher,
)
from app.models.user import User
from app.schemas.issue import (
    IssueAttachmentCreate,
    IssueCommentCreate,
    IssueLinkCreate,
    IssueWatchResponse,
)
from app.services.issue import _resolve_effective_role, log_activity
from app.services.notification import emit_comment_and_mention_notifications


def enrich_issue_watch_state(
    db: Session,
    issue: Issue,
    user_id: uuid.UUID,
) -> Issue:
    """Attach watcher_count and is_watching for the requesting user onto an Issue."""
    watcher_count = (
        db.scalar(
            select(func.count(IssueWatcher.id)).where(
                IssueWatcher.issue_id == issue.id
            )
        )
        or 0
    )
    is_watching = (
        db.scalar(
            select(IssueWatcher.id).where(
                IssueWatcher.issue_id == issue.id,
                IssueWatcher.user_id == user_id,
            )
        )
        is not None
    )
    issue._watcher_count = int(watcher_count)
    issue._is_watching = is_watching
    return issue


# ---------------------------------------------------------------------------
# Comments
# ---------------------------------------------------------------------------
def list_issue_comments(db: Session, issue_id: uuid.UUID) -> list[IssueComment]:
    """List non-deleted comments for an issue ordered oldest first."""
    return list(
        db.scalars(
            select(IssueComment)
            .options(selectinload(IssueComment.author))
            .where(
                IssueComment.issue_id == issue_id,
                IssueComment.deleted_at.is_(None),
            )
            .order_by(IssueComment.created_at.asc())
        ).all()
    )


def create_issue_comment(
    db: Session,
    issue: Issue,
    actor: User,
    data: IssueCommentCreate,
) -> IssueComment:
    """Create a comment on an issue and record activity."""
    comment = IssueComment(
        issue_id=issue.id,
        author_id=actor.id,
        body=data.body,
    )
    db.add(comment)
    db.flush()

    log_activity(
        issue_id=issue.id,
        actor_id=actor.id,
        action="comment_added",
        old_value=None,
        new_value=data.body[:120],
        db=db,
    )
    emit_comment_and_mention_notifications(
        db,
        issue=issue,
        actor=actor,
        comment_body=data.body,
    )
    db.commit()

    return db.scalar(
        select(IssueComment)
        .options(selectinload(IssueComment.author))
        .where(IssueComment.id == comment.id)
    )


def delete_issue_comment(
    db: Session,
    issue: Issue,
    comment_id: uuid.UUID,
    actor: User,
) -> None:
    """Soft-delete a comment. Allowed for the comment author or users with ISSUE_DELETE."""
    comment = db.scalar(
        select(IssueComment).where(
            IssueComment.id == comment_id,
            IssueComment.issue_id == issue.id,
            IssueComment.deleted_at.is_(None),
        )
    )
    if comment is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Comment not found.",
        )

    actor_role = _resolve_effective_role(db, issue.project_id, actor.id)
    can_delete_any = actor_role is not None and role_has_permission(
        actor_role, Permission.ISSUE_DELETE
    )
    if comment.author_id != actor.id and not can_delete_any:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only delete your own comments.",
        )

    comment.soft_delete()
    db.commit()


# ---------------------------------------------------------------------------
# Watchers
# ---------------------------------------------------------------------------
def watch_issue(
    db: Session,
    issue: Issue,
    actor: User,
) -> IssueWatchResponse:
    """Subscribe actor to watch an issue (idempotent)."""
    existing = db.scalar(
        select(IssueWatcher).where(
            IssueWatcher.issue_id == issue.id,
            IssueWatcher.user_id == actor.id,
        )
    )
    if existing is None:
        db.add(IssueWatcher(issue_id=issue.id, user_id=actor.id))
        db.commit()

    count = (
        db.scalar(
            select(func.count(IssueWatcher.id)).where(
                IssueWatcher.issue_id == issue.id
            )
        )
        or 0
    )
    return IssueWatchResponse(
        issue_id=issue.id,
        is_watching=True,
        watcher_count=int(count),
    )


def unwatch_issue(
    db: Session,
    issue: Issue,
    actor: User,
) -> IssueWatchResponse:
    """Unsubscribe actor from watching an issue (idempotent)."""
    existing = db.scalar(
        select(IssueWatcher).where(
            IssueWatcher.issue_id == issue.id,
            IssueWatcher.user_id == actor.id,
        )
    )
    if existing is not None:
        db.delete(existing)
        db.commit()

    count = (
        db.scalar(
            select(func.count(IssueWatcher.id)).where(
                IssueWatcher.issue_id == issue.id
            )
        )
        or 0
    )
    return IssueWatchResponse(
        issue_id=issue.id,
        is_watching=False,
        watcher_count=int(count),
    )


# ---------------------------------------------------------------------------
# Links
# ---------------------------------------------------------------------------
def list_issue_links(db: Session, issue_id: uuid.UUID) -> list[IssueLink]:
    """List internal and external links attached to an issue."""
    return list(
        db.scalars(
            select(IssueLink)
            .options(selectinload(IssueLink.target_issue))
            .where(IssueLink.issue_id == issue_id)
            .order_by(IssueLink.created_at.asc())
        ).all()
    )


def create_issue_link(
    db: Session,
    issue: Issue,
    actor: User,
    data: IssueLinkCreate,
) -> IssueLink:
    """Create an internal issue link or external URL link with integrity checks."""
    if data.link_type != IssueLinkType.EXTERNAL:
        if data.target_issue_id == issue.id:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="An issue cannot be linked to itself.",
            )
        target = db.scalar(
            select(Issue).where(
                Issue.id == data.target_issue_id,
                Issue.project_id == issue.project_id,
                Issue.deleted_at.is_(None),
            )
        )
        if target is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Target issue not found in this project.",
            )
        duplicate = db.scalar(
            select(IssueLink).where(
                IssueLink.issue_id == issue.id,
                IssueLink.target_issue_id == data.target_issue_id,
                IssueLink.link_type == data.link_type,
            )
        )
        if duplicate is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This issue link already exists.",
            )

    link = IssueLink(
        issue_id=issue.id,
        target_issue_id=data.target_issue_id,
        link_type=data.link_type,
        url=data.url,
        title=data.title,
        created_by=actor.id,
    )
    db.add(link)
    db.commit()

    return db.scalar(
        select(IssueLink)
        .options(selectinload(IssueLink.target_issue))
        .where(IssueLink.id == link.id)
    )


def delete_issue_link(
    db: Session,
    issue: Issue,
    link_id: uuid.UUID,
) -> None:
    """Delete a link attached to an issue."""
    link = db.scalar(
        select(IssueLink).where(
            IssueLink.id == link_id,
            IssueLink.issue_id == issue.id,
        )
    )
    if link is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Issue link not found.",
        )
    db.delete(link)
    db.commit()


# ---------------------------------------------------------------------------
# Attachments
# ---------------------------------------------------------------------------
def list_issue_attachments(
    db: Session,
    issue_id: uuid.UUID,
) -> list[IssueAttachment]:
    """List attachment metadata entries for an issue."""
    return list(
        db.scalars(
            select(IssueAttachment)
            .options(selectinload(IssueAttachment.uploader))
            .where(IssueAttachment.issue_id == issue_id)
            .order_by(IssueAttachment.created_at.asc())
        ).all()
    )


def create_issue_attachment(
    db: Session,
    issue: Issue,
    actor: User,
    data: IssueAttachmentCreate,
) -> IssueAttachment:
    """Attach a URL/file metadata entry to an issue."""
    attachment = IssueAttachment(
        issue_id=issue.id,
        uploaded_by=actor.id,
        file_name=data.file_name,
        file_url=data.file_url,
        mime_type=data.mime_type,
        file_size=data.file_size,
    )
    db.add(attachment)
    db.commit()

    return db.scalar(
        select(IssueAttachment)
        .options(selectinload(IssueAttachment.uploader))
        .where(IssueAttachment.id == attachment.id)
    )


def delete_issue_attachment(
    db: Session,
    issue: Issue,
    attachment_id: uuid.UUID,
) -> None:
    """Delete an attachment from an issue."""
    attachment = db.scalar(
        select(IssueAttachment).where(
            IssueAttachment.id == attachment_id,
            IssueAttachment.issue_id == issue.id,
        )
    )
    if attachment is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Attachment not found.",
        )
    db.delete(attachment)
    db.commit()
