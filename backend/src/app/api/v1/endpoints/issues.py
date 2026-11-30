import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, require_issue_permission
from app.core.permissions import role_has_permission
from app.db.session import get_db
from app.models.enums import IssueType, Permission
from app.models.issue import Issue
from app.models.user import User
from app.schemas.issue import (
    IssueActivityResponse,
    IssueAssigneeUpdate,
    IssueAttachmentCreate,
    IssueAttachmentResponse,
    IssueCommentCreate,
    IssueCommentResponse,
    IssueCreate,
    IssueLinkCreate,
    IssueLinkResponse,
    IssuePageResponse,
    IssuePriorityUpdate,
    IssueRankUpdate,
    IssueResponse,
    IssueStatusUpdate,
    IssueUpdate,
    IssueWatchResponse,
)
from app.services.issue import (
    _resolve_effective_role,
    assign_issue,
    change_issue_priority,
    change_issue_status,
    create_issue,
    delete_issue,
    get_issue_activities,
    get_issue_by_id,
    list_project_issues,
    list_sub_issues,
    move_issue_to_backlog,
    parse_issue_priorities,
    parse_issue_statuses,
    reorder_backlog_issue,
    restore_issue,
    update_issue,
)
from app.services.issue_extras import (
    create_issue_attachment,
    create_issue_comment,
    create_issue_link,
    delete_issue_attachment,
    delete_issue_comment,
    delete_issue_link,
    enrich_issue_watch_state,
    list_issue_attachments,
    list_issue_comments,
    list_issue_links,
    unwatch_issue,
    watch_issue,
)

router = APIRouter()


@router.post(
    "",
    response_model=IssueResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create issue",
    description="Create a new issue/task. Requires project_id in body and ISSUE_CREATE permission in that project.",
)
def create_issue_endpoint(
    data: IssueCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Create a new issue directly via the issues router."""
    if data.project_id is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Field 'project_id' is required when creating an issue.",
        )
    return create_issue(
        db=db,
        actor=current_user,
        project_id=data.project_id,
        data=data,
    )


@router.get(
    "",
    response_model=IssuePageResponse,
    status_code=status.HTTP_200_OK,
    summary="List issues",
    description="List issues with filtering, sorting, and pagination. Requires project_id in query and ISSUE_READ permission.",
)
def list_issues_endpoint(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    project_id: Annotated[
        uuid.UUID | None,
        Query(description="Project ID to list issues for (required)"),
    ] = None,
    page: int = Query(1, ge=1, description="Page number starting from 1"),
    page_size: int = Query(
        20, ge=1, le=100, description="Number of items per page (max 100)"
    ),
    status_filter: Annotated[
        list[str] | None,
        Query(
            alias="status",
            description="Filter by issue status (repeatable or comma-separated)",
        ),
    ] = None,
    assignee_id: Annotated[
        uuid.UUID | None,
        Query(description="Filter by assignee user ID"),
    ] = None,
    assignee: Annotated[
        str | None,
        Query(description="Filter by assignee ('unassigned' or user UUID string)"),
    ] = None,
    priority: Annotated[
        list[str] | None,
        Query(description="Filter by priority (repeatable or comma-separated)"),
    ] = None,
    sprint_id: Annotated[
        uuid.UUID | None,
        Query(description="Filter by sprint ID"),
    ] = None,
    sprint: Annotated[
        str | None,
        Query(description="Filter by sprint ('none', 'backlog', or sprint UUID)"),
    ] = None,
    type: Annotated[
        IssueType | None,
        Query(description="Filter by issue type"),
    ] = None,
    parent_id: Annotated[
        uuid.UUID | None,
        Query(description="Filter by parent issue ID"),
    ] = None,
    search: Annotated[
        str | None,
        Query(description="Search keyword in title or description"),
    ] = None,
    sort: Annotated[
        str | None,
        Query(description="Multi-field sort expression"),
    ] = None,
    sort_by: Annotated[
        str | None,
        Query(description="Field name to sort by"),
    ] = None,
    order: Annotated[
        str,
        Query(description="Sort direction ('asc' or 'desc')"),
    ] = "asc",
    cursor: Annotated[
        str | None,
        Query(description="Cursor for cursor-based pagination"),
    ] = None,
) -> IssuePageResponse:
    """List issues directly with filtering, multi-field sorting, and pagination."""
    if project_id is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Field 'project_id' is required when listing issues.",
        )

    effective_role = _resolve_effective_role(db, project_id, current_user.id)
    if not effective_role or not role_has_permission(
        effective_role, Permission.ISSUE_READ
    ):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Project not found or insufficient permissions.",
        )

    parsed_statuses = parse_issue_statuses(status_filter)
    parsed_priorities = parse_issue_priorities(priority)

    return list_project_issues(
        db=db,
        project_id=project_id,
        page=page,
        page_size=page_size,
        statuses=parsed_statuses,
        assignee_id=assignee_id,
        assignee=assignee,
        priorities=parsed_priorities,
        sprint_id=sprint_id,
        sprint=sprint,
        issue_type=type,
        parent_id=parent_id,
        search=search,
        sort=sort,
        sort_by=sort_by,
        order=order,
        cursor=cursor,
    )


@router.get(
    "/{issue_id}",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Get issue by ID",
    description="Retrieve details of a single issue. Requires project membership or workspace admin access.",
)
def get_issue(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Retrieve details of an active issue including reporter and watch state."""
    loaded = get_issue_by_id(db, issue.id)
    return enrich_issue_watch_state(db, loaded, current_user.id)


@router.patch(
    "/{issue_id}",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Update issue",
    description="Update issue attributes. Requires ISSUE_UPDATE permission (MEMBER or higher).",
)
def update_issue_endpoint(
    data: IssueUpdate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    allow_open_subissues: Annotated[
        bool | None,
        Query(
            description="Allow transitioning to DONE even if sub-issues are open",
        ),
    ] = None,
) -> IssueResponse:
    """Update attributes of an existing issue."""
    effective_allow = (
        allow_open_subissues
        if allow_open_subissues is not None
        else (data.allow_open_subissues or False)
    )
    updated = update_issue(
        db=db,
        issue=issue,
        actor=current_user,
        data=data,
        allow_open_subissues=effective_allow,
    )
    return enrich_issue_watch_state(db, updated, current_user.id)


@router.delete(
    "/{issue_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete (archive) issue",
    description="Soft delete an issue and its active sub-issues. Requires ISSUE_DELETE permission (ADMIN or higher).",
)
def delete_issue_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_DELETE))],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    """Soft delete an issue."""
    delete_issue(db=db, issue=issue)


@router.post(
    "/{issue_id}/restore",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Restore deleted issue",
    description="Restore a soft-deleted issue and its sub-issues. Requires ISSUE_DELETE permission (ADMIN or higher).",
)
def restore_issue_endpoint(
    issue_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Restore a soft-deleted issue."""
    return restore_issue(db=db, issue_id=issue_id, actor=current_user)


@router.get(
    "/{issue_id}/sub-issues",
    response_model=list[IssueResponse],
    status_code=status.HTTP_200_OK,
    summary="List sub-issues",
    description="Retrieve all active child issues for a parent issue. Requires ISSUE_READ permission.",
)
def get_sub_issues(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueResponse]:
    """Retrieve child issues of the specified parent issue."""
    return list_sub_issues(db=db, issue_id=issue.id)


# ---------------------------------------------------------------------------
# Issue Assignment and Priority Endpoints (#95)
# ---------------------------------------------------------------------------
@router.patch(
    "/{issue_id}/assignee",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Update issue assignee",
    description=(
        "Assign an issue to a project member or unassign it (assignee_id=null). "
        "Assignee must be an active member of the project. Requires ISSUE_UPDATE permission."
    ),
)
def update_issue_assignee(
    data: IssueAssigneeUpdate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Change the assignee of an issue."""
    updated = assign_issue(
        db=db,
        issue=issue,
        actor=current_user,
        assignee_id=data.assignee_id,
    )
    return enrich_issue_watch_state(db, updated, current_user.id)


@router.patch(
    "/{issue_id}/priority",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Update issue priority",
    description="Change the priority level of an issue. Requires ISSUE_UPDATE permission.",
)
def update_issue_priority(
    data: IssuePriorityUpdate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Change the priority of an issue."""
    updated = change_issue_priority(
        db=db,
        issue=issue,
        actor=current_user,
        priority=data.priority,
    )
    return enrich_issue_watch_state(db, updated, current_user.id)


@router.patch(
    "/{issue_id}/status",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Update issue status",
    description=(
        "Transition an issue to a new status following valid workflow transition rules. "
        "Invalid transitions return 422 Unprocessable Content. "
        "Transitioning to DONE with open sub-issues returns 400 Bad Request unless allow_open_subissues=True. "
        "Requires ISSUE_UPDATE permission."
    ),
)
def update_issue_status(
    data: IssueStatusUpdate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    allow_open_subissues: Annotated[
        bool | None,
        Query(
            description="Allow transitioning to DONE even if sub-issues are open",
        ),
    ] = None,
) -> IssueResponse:
    """Change the workflow status of an issue."""
    effective_allow = (
        allow_open_subissues
        if allow_open_subissues is not None
        else data.allow_open_subissues
    )
    updated = change_issue_status(
        db=db,
        issue=issue,
        actor=current_user,
        new_status=data.status,
        allow_open_subissues=effective_allow,
    )
    return enrich_issue_watch_state(db, updated, current_user.id)


@router.get(
    "/{issue_id}/activities",
    response_model=list[IssueActivityResponse],
    status_code=status.HTTP_200_OK,
    summary="List issue activity history",
    description="Retrieve activity history for the specified issue. Requires ISSUE_READ permission.",
)
def get_issue_activity_history(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueActivityResponse]:
    """Retrieve activity log entries for the specified issue."""
    return get_issue_activities(issue_id=issue.id, db=db)


@router.get(
    "/{issue_id}/activity",
    response_model=list[IssueActivityResponse],
    status_code=status.HTTP_200_OK,
    summary="List issue activity history (singular alias)",
    include_in_schema=False,
)
def get_issue_activity_history_alias(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueActivityResponse]:
    """Retrieve activity log entries for the specified issue (alias)."""
    return get_issue_activities(issue_id=issue.id, db=db)


@router.post(
    "/{issue_id}/backlog",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Move issue to backlog",
    description="Move this issue to the product backlog by unsetting its sprint. Requires ISSUE_UPDATE permission.",
)
def move_issue_to_backlog_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Move an issue into the product backlog."""
    return move_issue_to_backlog(db=db, issue=issue, actor=current_user)


@router.patch(
    "/{issue_id}/rank",
    response_model=IssueResponse,
    status_code=status.HTTP_200_OK,
    summary="Update issue backlog rank",
    description="Update the rank position of an issue within the backlog. Requires ISSUE_UPDATE permission.",
)
def update_issue_rank_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    data: IssueRankUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueResponse:
    """Update issue backlog rank."""
    return reorder_backlog_issue(
        db=db,
        project_id=issue.project_id,
        issue_id=issue.id,
        actor=current_user,
        previous_issue_id=data.previous_issue_id,
        next_issue_id=data.next_issue_id,
        target_rank=data.target_rank,
        position=data.position,
    )


# ---------------------------------------------------------------------------
# Issue SideSheet Endpoints: Comments, Watchers, Links, Attachments
# ---------------------------------------------------------------------------
@router.get(
    "/{issue_id}/comments",
    response_model=list[IssueCommentResponse],
    status_code=status.HTTP_200_OK,
    summary="List issue comments",
)
def get_issue_comments_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueCommentResponse]:
    """Retrieve all active comments for an issue."""
    return list_issue_comments(db=db, issue_id=issue.id)


@router.post(
    "/{issue_id}/comments",
    response_model=IssueCommentResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create issue comment",
)
def create_issue_comment_endpoint(
    data: IssueCommentCreate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_COMMENT))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueCommentResponse:
    """Post a new comment on an issue."""
    return create_issue_comment(db=db, issue=issue, actor=current_user, data=data)


@router.delete(
    "/{issue_id}/comments/{comment_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete issue comment",
)
def delete_issue_comment_endpoint(
    comment_id: uuid.UUID,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_COMMENT))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    """Delete a comment (author or project admin/owner)."""
    delete_issue_comment(
        db=db,
        issue=issue,
        comment_id=comment_id,
        actor=current_user,
    )


@router.post(
    "/{issue_id}/watch",
    response_model=IssueWatchResponse,
    status_code=status.HTTP_200_OK,
    summary="Watch issue",
)
def watch_issue_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueWatchResponse:
    """Subscribe current user to watch this issue (idempotent)."""
    return watch_issue(db=db, issue=issue, actor=current_user)


@router.delete(
    "/{issue_id}/watch",
    response_model=IssueWatchResponse,
    status_code=status.HTTP_200_OK,
    summary="Unwatch issue",
)
def unwatch_issue_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueWatchResponse:
    """Unsubscribe current user from watching this issue (idempotent)."""
    return unwatch_issue(db=db, issue=issue, actor=current_user)


@router.get(
    "/{issue_id}/links",
    response_model=list[IssueLinkResponse],
    status_code=status.HTTP_200_OK,
    summary="List issue links",
)
def get_issue_links_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueLinkResponse]:
    """List internal and external links on an issue."""
    return list_issue_links(db=db, issue_id=issue.id)


@router.post(
    "/{issue_id}/links",
    response_model=IssueLinkResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create issue link",
)
def create_issue_link_endpoint(
    data: IssueLinkCreate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueLinkResponse:
    """Link an internal issue or external URL to this issue."""
    return create_issue_link(db=db, issue=issue, actor=current_user, data=data)


@router.delete(
    "/{issue_id}/links/{link_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete issue link",
)
def delete_issue_link_endpoint(
    link_id: uuid.UUID,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    """Remove a link from an issue."""
    delete_issue_link(db=db, issue=issue, link_id=link_id)


@router.get(
    "/{issue_id}/attachments",
    response_model=list[IssueAttachmentResponse],
    status_code=status.HTTP_200_OK,
    summary="List issue attachments",
)
def get_issue_attachments_endpoint(
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_READ))],
    db: Annotated[Session, Depends(get_db)],
) -> list[IssueAttachmentResponse]:
    """List attachments associated with an issue."""
    return list_issue_attachments(db=db, issue_id=issue.id)


@router.post(
    "/{issue_id}/attachments",
    response_model=IssueAttachmentResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Add issue attachment",
)
def create_issue_attachment_endpoint(
    data: IssueAttachmentCreate,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> IssueAttachmentResponse:
    """Attach a URL/file reference to an issue."""
    return create_issue_attachment(db=db, issue=issue, actor=current_user, data=data)


@router.delete(
    "/{issue_id}/attachments/{attachment_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete issue attachment",
)
def delete_issue_attachment_endpoint(
    attachment_id: uuid.UUID,
    issue: Annotated[Issue, Depends(require_issue_permission(Permission.ISSUE_UPDATE))],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    """Remove an attachment from an issue."""
    delete_issue_attachment(db=db, issue=issue, attachment_id=attachment_id)
