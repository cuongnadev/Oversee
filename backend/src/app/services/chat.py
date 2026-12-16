import uuid
from datetime import UTC, datetime

from fastapi import HTTPException, status
from sqlalchemy import delete, func, or_, select
from sqlalchemy.orm import Session, selectinload

from app.models.chat import (
    ChatConversation,
    ChatMessage,
    ChatMessageAttachment,
    ChatMessageReference,
    ChatParticipant,
)
from app.models.document import Document
from app.models.enums import (
    ChatConversationType,
    ChatReferenceType,
    NotificationType,
    RoleType,
)
from app.models.issue import Issue
from app.models.membership import ProjectMember, WorkspaceMember
from app.models.project import Project
from app.models.user import User
from app.models.workspace import Workspace
from app.schemas.chat import (
    ChatAttachmentResponse,
    ChatConversationResponse,
    ChatMessageCreate,
    ChatMessagePageResponse,
    ChatMessageResponse,
    ChatParticipantResponse,
    ChatReferenceResponse,
    ChatReplySummary,
    ChatUserSummary,
    CitableItemResponse,
)
from app.services.issue import _resolve_effective_role
from app.services.notification import emit_notification

_LEADER_ROLES: frozenset[RoleType] = frozenset({RoleType.OWNER, RoleType.ADMIN})


def default_can_send_for_role(role: RoleType) -> bool:
    """By default, only OWNER and ADMIN (leaders) can send messages in group chats."""
    return role in _LEADER_ROLES


def _make_direct_key(user_a: uuid.UUID, user_b: uuid.UUID) -> str:
    left, right = sorted([str(user_a), str(user_b)])
    return f"{left}:{right}"


def _display_name(user: User | None) -> str:
    if user is None:
        return "Member"
    return (user.full_name or "").strip() or user.email


def _message_preview_text(msg: ChatMessage | None) -> str | None:
    if msg is None:
        return None
    if msg.content:
        return msg.content[:120]
    if msg.attachments:
        return "[Image]"
    if msg.references:
        ref = msg.references[0]
        label = ref.snapshot_key or ref.snapshot_title
        return f"Cited {label}"
    return None


def _is_group_leader(
    db: Session,
    conv: ChatConversation,
    user_id: uuid.UUID,
) -> bool:
    if conv.type == ChatConversationType.DIRECT:
        return False
    ws_member = db.scalar(
        select(WorkspaceMember).where(
            WorkspaceMember.workspace_id == conv.workspace_id,
            WorkspaceMember.user_id == user_id,
        )
    )
    if ws_member is not None and ws_member.role in _LEADER_ROLES:
        return True
    if conv.project_id is not None:
        pm = db.scalar(
            select(ProjectMember).where(
                ProjectMember.project_id == conv.project_id,
                ProjectMember.user_id == user_id,
            )
        )
        if pm is not None and pm.role in _LEADER_ROLES:
            return True
    return False


def _member_role_for_conversation(
    db: Session,
    conv: ChatConversation,
    user_id: uuid.UUID,
) -> RoleType | None:
    if conv.project_id is not None:
        return _resolve_effective_role(db, conv.project_id, user_id)
    ws_member = db.scalar(
        select(WorkspaceMember).where(
            WorkspaceMember.workspace_id == conv.workspace_id,
            WorkspaceMember.user_id == user_id,
        )
    )
    return ws_member.role if ws_member is not None else None


# ---------------------------------------------------------------------------
# Auto-provisioning & Membership Synchronization
# ---------------------------------------------------------------------------


def ensure_workspace_group_chat(
    db: Session,
    workspace: Workspace,
    *,
    creator_id: uuid.UUID | None = None,
    sync_all_members: bool = False,
) -> ChatConversation:
    """Get or create the attached group chat for a Workspace (does not commit)."""
    conv = db.scalar(
        select(ChatConversation).where(
            ChatConversation.workspace_id == workspace.id,
            ChatConversation.type == ChatConversationType.WORKSPACE_GROUP,
            ChatConversation.deleted_at.is_(None),
        )
    )
    if conv is None:
        conv = ChatConversation(
            workspace_id=workspace.id,
            project_id=None,
            type=ChatConversationType.WORKSPACE_GROUP,
            name=f"{workspace.name} General",
            created_by=creator_id or workspace.owner_id,
        )
        db.add(conv)
        db.flush()

    if sync_all_members:
        ws_members = list(
            db.scalars(
                select(WorkspaceMember).where(
                    WorkspaceMember.workspace_id == workspace.id
                )
            ).all()
        )
        existing_ids = set(
            db.scalars(
                select(ChatParticipant.user_id).where(
                    ChatParticipant.conversation_id == conv.id
                )
            ).all()
        )
        for wm in ws_members:
            if wm.user_id not in existing_ids:
                db.add(
                    ChatParticipant(
                        conversation_id=conv.id,
                        user_id=wm.user_id,
                        can_send=default_can_send_for_role(wm.role),
                    )
                )
        db.flush()
    elif creator_id is not None:
        existing = db.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == conv.id,
                ChatParticipant.user_id == creator_id,
            )
        )
        if existing is None:
            db.add(
                ChatParticipant(
                    conversation_id=conv.id,
                    user_id=creator_id,
                    can_send=True,
                )
            )
            db.flush()

    return conv


def ensure_project_group_chat(
    db: Session,
    project: Project,
    *,
    creator_id: uuid.UUID | None = None,
    sync_all_members: bool = False,
) -> ChatConversation:
    """Get or create the attached group chat for a Project (does not commit)."""
    conv = db.scalar(
        select(ChatConversation).where(
            ChatConversation.project_id == project.id,
            ChatConversation.type == ChatConversationType.PROJECT_GROUP,
            ChatConversation.deleted_at.is_(None),
        )
    )
    if conv is None:
        conv = ChatConversation(
            workspace_id=project.workspace_id,
            project_id=project.id,
            type=ChatConversationType.PROJECT_GROUP,
            name=f"{project.name} ({project.key})",
            created_by=creator_id,
        )
        db.add(conv)
        db.flush()

    if sync_all_members:
        proj_members = list(
            db.scalars(
                select(ProjectMember).where(ProjectMember.project_id == project.id)
            ).all()
        )
        ws_leaders = list(
            db.scalars(
                select(WorkspaceMember).where(
                    WorkspaceMember.workspace_id == project.workspace_id,
                    WorkspaceMember.role.in_([RoleType.OWNER, RoleType.ADMIN]),
                )
            ).all()
        )
        existing_ids = set(
            db.scalars(
                select(ChatParticipant.user_id).where(
                    ChatParticipant.conversation_id == conv.id
                )
            ).all()
        )
        for pm in proj_members:
            if pm.user_id not in existing_ids:
                db.add(
                    ChatParticipant(
                        conversation_id=conv.id,
                        user_id=pm.user_id,
                        can_send=default_can_send_for_role(pm.role),
                    )
                )
                existing_ids.add(pm.user_id)
        for wl in ws_leaders:
            if wl.user_id not in existing_ids:
                db.add(
                    ChatParticipant(
                        conversation_id=conv.id,
                        user_id=wl.user_id,
                        can_send=True,
                    )
                )
                existing_ids.add(wl.user_id)
        db.flush()
    elif creator_id is not None:
        existing = db.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == conv.id,
                ChatParticipant.user_id == creator_id,
            )
        )
        if existing is None:
            db.add(
                ChatParticipant(
                    conversation_id=conv.id,
                    user_id=creator_id,
                    can_send=True,
                )
            )
            db.flush()

    return conv


def sync_workspace_chat_member(
    db: Session,
    workspace_id: uuid.UUID,
    user_id: uuid.UUID,
    role: RoleType,
) -> None:
    """Add or update a member's participation in the Workspace attached group chat."""
    workspace = db.scalar(
        select(Workspace).where(
            Workspace.id == workspace_id,
            Workspace.deleted_at.is_(None),
        )
    )
    if workspace is None:
        return
    conv = ensure_workspace_group_chat(db, workspace)
    participant = db.scalar(
        select(ChatParticipant).where(
            ChatParticipant.conversation_id == conv.id,
            ChatParticipant.user_id == user_id,
        )
    )
    if participant is None:
        db.add(
            ChatParticipant(
                conversation_id=conv.id,
                user_id=user_id,
                can_send=default_can_send_for_role(role),
            )
        )
    else:
        participant.can_send = default_can_send_for_role(role)

    # When a workspace leader is demoted to MEMBER/VIEWER, remove inherited project
    # group access where they have no explicit ProjectMember row, or resync can_send.
    if role not in _LEADER_ROLES:
        proj_convs = list(
            db.scalars(
                select(ChatConversation).where(
                    ChatConversation.workspace_id == workspace_id,
                    ChatConversation.type == ChatConversationType.PROJECT_GROUP,
                    ChatConversation.project_id.is_not(None),
                )
            ).all()
        )
        for pconv in proj_convs:
            pm = db.scalar(
                select(ProjectMember).where(
                    ProjectMember.project_id == pconv.project_id,
                    ProjectMember.user_id == user_id,
                )
            )
            p_part = db.scalar(
                select(ChatParticipant).where(
                    ChatParticipant.conversation_id == pconv.id,
                    ChatParticipant.user_id == user_id,
                )
            )
            if pm is None and p_part is not None:
                db.delete(p_part)
            elif pm is not None and p_part is not None:
                p_part.can_send = default_can_send_for_role(pm.role)
    db.flush()


def sync_project_chat_member(
    db: Session,
    project_id: uuid.UUID,
    user_id: uuid.UUID,
    role: RoleType,
) -> None:
    """Add or update a member's participation in the Project attached group chat."""
    project = db.scalar(
        select(Project).where(
            Project.id == project_id,
            Project.deleted_at.is_(None),
        )
    )
    if project is None:
        return
    conv = ensure_project_group_chat(db, project)
    participant = db.scalar(
        select(ChatParticipant).where(
            ChatParticipant.conversation_id == conv.id,
            ChatParticipant.user_id == user_id,
        )
    )
    if participant is None:
        db.add(
            ChatParticipant(
                conversation_id=conv.id,
                user_id=user_id,
                can_send=default_can_send_for_role(role),
            )
        )
    else:
        participant.can_send = default_can_send_for_role(role)
    db.flush()


def remove_chat_member_for_workspace(
    db: Session,
    workspace_id: uuid.UUID,
    user_id: uuid.UUID,
) -> None:
    """Remove a user from all conversations (group and 1-1 direct) within a workspace."""
    conv_ids = list(
        db.scalars(
            select(ChatConversation.id).where(
                ChatConversation.workspace_id == workspace_id,
            )
        ).all()
    )
    if conv_ids:
        db.execute(
            delete(ChatParticipant).where(
                ChatParticipant.conversation_id.in_(conv_ids),
                ChatParticipant.user_id == user_id,
            )
        )
        db.flush()


def remove_chat_member_for_project(
    db: Session,
    project_id: uuid.UUID,
    user_id: uuid.UUID,
) -> None:
    """Remove a user from the project's attached group chat."""
    conv_ids = list(
        db.scalars(
            select(ChatConversation.id).where(
                ChatConversation.project_id == project_id,
                ChatConversation.type == ChatConversationType.PROJECT_GROUP,
            )
        ).all()
    )
    if conv_ids:
        db.execute(
            delete(ChatParticipant).where(
                ChatParticipant.conversation_id.in_(conv_ids),
                ChatParticipant.user_id == user_id,
            )
        )
        db.flush()


# ---------------------------------------------------------------------------
# Conversation & Message Operations
# ---------------------------------------------------------------------------


def _require_workspace_member(
    db: Session, workspace_id: uuid.UUID, user_id: uuid.UUID
) -> tuple[Workspace, WorkspaceMember]:
    workspace = db.scalar(
        select(Workspace).where(
            Workspace.id == workspace_id,
            Workspace.deleted_at.is_(None),
        )
    )
    if workspace is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Workspace not found."
        )
    member = db.scalar(
        select(WorkspaceMember).where(
            WorkspaceMember.workspace_id == workspace_id,
            WorkspaceMember.user_id == user_id,
        )
    )
    if member is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Workspace not found."
        )
    return workspace, member


def _require_conversation_participant(
    db: Session, conversation_id: uuid.UUID, user_id: uuid.UUID
) -> tuple[ChatConversation, ChatParticipant]:
    conv = db.scalar(
        select(ChatConversation).where(
            ChatConversation.id == conversation_id,
            ChatConversation.deleted_at.is_(None),
        )
    )
    if conv is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Conversation not found."
        )

    workspace = db.scalar(
        select(Workspace).where(
            Workspace.id == conv.workspace_id,
            Workspace.deleted_at.is_(None),
        )
    )
    ws_member = (
        db.scalar(
            select(WorkspaceMember).where(
                WorkspaceMember.workspace_id == conv.workspace_id,
                WorkspaceMember.user_id == user_id,
            )
        )
        if workspace is not None
        else None
    )
    if workspace is None or ws_member is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Conversation not found."
        )

    if conv.project_id is not None:
        project = db.scalar(
            select(Project).where(
                Project.id == conv.project_id,
                Project.deleted_at.is_(None),
            )
        )
        if project is None or _resolve_effective_role(db, conv.project_id, user_id) is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Conversation not found."
            )

    participant = db.scalar(
        select(ChatParticipant).where(
            ChatParticipant.conversation_id == conversation_id,
            ChatParticipant.user_id == user_id,
        )
    )
    if participant is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Conversation not found."
        )
    return conv, participant


def serialize_chat_message(msg: ChatMessage) -> ChatMessageResponse:
    reply_summary: ChatReplySummary | None = None
    if msg.reply_to is not None:
        reply_summary = ChatReplySummary(
            id=msg.reply_to.id,
            sender_name=_display_name(msg.reply_to.sender),
            content_preview=_message_preview_text(msg.reply_to) or "",
        )

    references = [
        ChatReferenceResponse(
            id=ref.id,
            ref_type=ref.ref_type,
            issue_id=ref.issue_id,
            document_id=ref.document_id,
            project_id=(
                ref.issue.project_id
                if ref.issue is not None
                else (ref.document.project_id if ref.document is not None else None)
            ),
            snapshot_key=ref.snapshot_key,
            snapshot_title=ref.snapshot_title,
            quote_text=ref.quote_text,
        )
        for ref in msg.references
    ]

    return ChatMessageResponse(
        id=msg.id,
        conversation_id=msg.conversation_id,
        sender_id=msg.sender_id,
        sender=ChatUserSummary.model_validate(msg.sender),
        content=msg.content,
        reply_to_message_id=msg.reply_to_message_id,
        reply_to=reply_summary,
        attachments=[
            ChatAttachmentResponse.model_validate(att) for att in msg.attachments
        ],
        references=references,
        created_at=msg.created_at,
    )


def _serialize_conversation(
    db: Session,
    conv: ChatConversation,
    participant: ChatParticipant,
    actor_id: uuid.UUID,
) -> ChatConversationResponse:
    parts = list(
        db.scalars(
            select(ChatParticipant)
            .options(selectinload(ChatParticipant.user))
            .where(ChatParticipant.conversation_id == conv.id)
        ).all()
    )

    peer_user: ChatUserSummary | None = None
    display_title = conv.name or "Chat"
    if conv.type == ChatConversationType.DIRECT:
        peer = next((p.user for p in parts if p.user_id != actor_id), None)
        if peer is not None:
            peer_user = ChatUserSummary.model_validate(peer)
            display_title = _display_name(peer)

    last_msg = db.scalar(
        select(ChatMessage)
        .options(
            selectinload(ChatMessage.attachments),
            selectinload(ChatMessage.references),
        )
        .where(
            ChatMessage.conversation_id == conv.id,
            ChatMessage.deleted_at.is_(None),
        )
        .order_by(ChatMessage.created_at.desc())
        .limit(1)
    )

    unread_stmt = select(func.count(ChatMessage.id)).where(
        ChatMessage.conversation_id == conv.id,
        ChatMessage.deleted_at.is_(None),
        ChatMessage.sender_id != actor_id,
    )
    if participant.last_read_at is not None:
        unread_stmt = unread_stmt.where(ChatMessage.created_at > participant.last_read_at)
    unread_count = int(db.scalar(unread_stmt) or 0)

    effective_can_send = (
        True if conv.type == ChatConversationType.DIRECT else bool(participant.can_send)
    )
    return ChatConversationResponse(
        id=conv.id,
        workspace_id=conv.workspace_id,
        project_id=conv.project_id,
        type=conv.type,
        name=display_title,
        can_send=effective_can_send,
        can_manage_permissions=_is_group_leader(db, conv, actor_id),
        unread_count=unread_count,
        participant_count=len(parts),
        peer_user=peer_user,
        last_message_preview=_message_preview_text(last_msg),
        last_message_at=conv.last_message_at or (last_msg.created_at if last_msg else None),
    )


def list_workspace_conversations(
    db: Session,
    workspace_id: uuid.UUID,
    actor: User,
) -> list[ChatConversationResponse]:
    """List all conversations visible to actor in workspace (auto-syncing group chats)."""
    workspace, ws_member = _require_workspace_member(db, workspace_id, actor.id)

    # Lazily ensure workspace group chat and project group chats exist for older rows
    ensure_workspace_group_chat(db, workspace, sync_all_members=True)
    if ws_member.role in _LEADER_ROLES:
        accessible_projects = list(
            db.scalars(
                select(Project).where(
                    Project.workspace_id == workspace_id,
                    Project.deleted_at.is_(None),
                )
            ).all()
        )
    else:
        accessible_projects = list(
            db.scalars(
                select(Project)
                .join(ProjectMember, ProjectMember.project_id == Project.id)
                .where(
                    Project.workspace_id == workspace_id,
                    Project.deleted_at.is_(None),
                    ProjectMember.user_id == actor.id,
                )
            ).all()
        )
    for proj in accessible_projects:
        ensure_project_group_chat(db, proj, sync_all_members=True)
    db.commit()

    rows = db.execute(
        select(ChatConversation, ChatParticipant)
        .join(ChatParticipant, ChatParticipant.conversation_id == ChatConversation.id)
        .where(
            ChatConversation.workspace_id == workspace_id,
            ChatConversation.deleted_at.is_(None),
            ChatParticipant.user_id == actor.id,
        )
        .order_by(
            ChatConversation.last_message_at.desc().nullslast(),
            ChatConversation.created_at.asc(),
        )
    ).all()

    return [
        _serialize_conversation(db, conv, part, actor.id) for conv, part in rows
    ]


def get_or_create_direct_conversation(
    db: Session,
    workspace_id: uuid.UUID,
    actor: User,
    target_user_id: uuid.UUID,
) -> ChatConversationResponse:
    """Get or create a 1-1 direct chat between two members of the same workspace."""
    _require_workspace_member(db, workspace_id, actor.id)
    if target_user_id == actor.id:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Cannot start a direct chat with yourself.",
        )

    target_member = db.scalar(
        select(WorkspaceMember)
        .options(selectinload(WorkspaceMember.user))
        .where(
            WorkspaceMember.workspace_id == workspace_id,
            WorkspaceMember.user_id == target_user_id,
        )
    )
    if target_member is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Target user is not a member of this workspace.",
        )

    direct_key = _make_direct_key(actor.id, target_user_id)
    conv = db.scalar(
        select(ChatConversation).where(
            ChatConversation.workspace_id == workspace_id,
            ChatConversation.direct_key == direct_key,
            ChatConversation.deleted_at.is_(None),
        )
    )
    if conv is None:
        conv = ChatConversation(
            workspace_id=workspace_id,
            project_id=None,
            type=ChatConversationType.DIRECT,
            name=None,
            direct_key=direct_key,
            created_by=actor.id,
        )
        db.add(conv)
        db.flush()
        db.add_all(
            [
                ChatParticipant(
                    conversation_id=conv.id, user_id=actor.id, can_send=True
                ),
                ChatParticipant(
                    conversation_id=conv.id, user_id=target_user_id, can_send=True
                ),
            ]
        )
        db.commit()
        db.refresh(conv)

    actor_part = db.scalar(
        select(ChatParticipant).where(
            ChatParticipant.conversation_id == conv.id,
            ChatParticipant.user_id == actor.id,
        )
    )
    assert actor_part is not None
    return _serialize_conversation(db, conv, actor_part, actor.id)


def list_conversation_messages(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
    *,
    limit: int = 50,
    before_id: uuid.UUID | None = None,
) -> ChatMessagePageResponse:
    """List chronological message history for a conversation the actor belongs to."""
    _require_conversation_participant(db, conversation_id, actor.id)

    stmt = (
        select(ChatMessage)
        .options(
            selectinload(ChatMessage.sender),
            selectinload(ChatMessage.attachments),
            selectinload(ChatMessage.references).selectinload(ChatMessageReference.issue),
            selectinload(ChatMessage.references).selectinload(
                ChatMessageReference.document
            ),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.sender),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.attachments),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.references),
        )
        .where(
            ChatMessage.conversation_id == conversation_id,
            ChatMessage.deleted_at.is_(None),
        )
    )

    if before_id is not None:
        anchor = db.scalar(
            select(ChatMessage).where(
                ChatMessage.id == before_id,
                ChatMessage.conversation_id == conversation_id,
            )
        )
        if anchor is not None:
            stmt = stmt.where(ChatMessage.created_at < anchor.created_at)

    rows = list(
        db.scalars(
            stmt.order_by(ChatMessage.created_at.desc()).limit(limit + 1)
        ).all()
    )
    has_more = len(rows) > limit
    page_rows = list(reversed(rows[:limit]))

    return ChatMessagePageResponse(
        items=[serialize_chat_message(m) for m in page_rows],
        has_more=has_more,
    )


def verify_can_send_in_conversation(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
) -> tuple[ChatConversation, ChatParticipant]:
    """Verify membership and send permission before uploading images or sending."""
    conv, participant = _require_conversation_participant(db, conversation_id, actor.id)
    if conv.type != ChatConversationType.DIRECT and not participant.can_send:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to send messages in this group chat.",
        )
    return conv, participant


def send_chat_message(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
    data: ChatMessageCreate,
) -> tuple[ChatMessageResponse, list[uuid.UUID]]:
    """Persist a chat message with attachments/citations, emit notifications, and return recipient IDs."""
    conv, participant = verify_can_send_in_conversation(db, conversation_id, actor)

    if data.reply_to_message_id is not None:
        reply_target = db.scalar(
            select(ChatMessage).where(
                ChatMessage.id == data.reply_to_message_id,
                ChatMessage.conversation_id == conv.id,
                ChatMessage.deleted_at.is_(None),
            )
        )
        if reply_target is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Replied message not found in this conversation.",
            )

    participant_ids = list(
        db.scalars(
            select(ChatParticipant.user_id).where(
                ChatParticipant.conversation_id == conv.id
            )
        ).all()
    )

    def _citation_allowed_for_project(target_project_id: uuid.UUID) -> bool:
        if conv.project_id is not None and target_project_id != conv.project_id:
            return False
        if _resolve_effective_role(db, target_project_id, actor.id) is None:
            return False
        if conv.project_id is None:
            return all(
                _resolve_effective_role(db, target_project_id, uid) is not None
                for uid in participant_ids
            )
        return True

    # Validate Issue/Document references belong to this workspace/project without leaking metadata
    resolved_refs: list[ChatMessageReference] = []
    for ref_in in data.references:
        if ref_in.ref_type == ChatReferenceType.ISSUE and ref_in.issue_id is not None:
            issue = db.scalar(
                select(Issue)
                .options(selectinload(Issue.project))
                .where(Issue.id == ref_in.issue_id, Issue.deleted_at.is_(None))
            )
            if (
                issue is None
                or issue.project is None
                or issue.project.deleted_at is not None
                or issue.project.workspace_id != conv.workspace_id
                or not _citation_allowed_for_project(issue.project_id)
            ):
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Referenced issue not found in this project.",
                )
            resolved_refs.append(
                ChatMessageReference(
                    ref_type=ChatReferenceType.ISSUE,
                    issue_id=issue.id,
                    snapshot_key=f"{issue.project.key.upper()}-{issue.issue_number}",
                    snapshot_title=issue.title[:255],
                    quote_text=(ref_in.quote_text or "").strip() or None,
                )
            )
        elif (
            ref_in.ref_type == ChatReferenceType.DOCUMENT
            and ref_in.document_id is not None
        ):
            doc = db.scalar(
                select(Document)
                .options(selectinload(Document.project))
                .where(Document.id == ref_in.document_id, Document.deleted_at.is_(None))
            )
            if (
                doc is None
                or doc.project is None
                or doc.project.deleted_at is not None
                or doc.project.workspace_id != conv.workspace_id
                or not _citation_allowed_for_project(doc.project_id)
            ):
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Referenced document not found in this project.",
                )
            resolved_refs.append(
                ChatMessageReference(
                    ref_type=ChatReferenceType.DOCUMENT,
                    document_id=doc.id,
                    snapshot_key=doc.project.key.upper(),
                    snapshot_title=doc.title[:255],
                    quote_text=(ref_in.quote_text or "").strip() or None,
                )
            )

    now = datetime.now(UTC)
    msg = ChatMessage(
        conversation_id=conv.id,
        sender_id=actor.id,
        content=data.content,
        reply_to_message_id=data.reply_to_message_id,
    )
    db.add(msg)
    db.flush()

    for att in data.attachments:
        db.add(
            ChatMessageAttachment(
                message_id=msg.id,
                file_name=att.file_name,
                url=att.url,
                public_id=att.public_id,
                mime_type=att.mime_type,
                file_size=att.file_size,
                width=att.width,
                height=att.height,
            )
        )
    for ref in resolved_refs:
        ref.message_id = msg.id
        db.add(ref)

    conv.last_message_at = now
    participant.last_read_at = now

    sender_name = _display_name(actor)
    preview = data.content or (
        "[Image]"
        if data.attachments
        else (f"Cited {resolved_refs[0].snapshot_title}" if resolved_refs else "")
    )
    notif_title = (
        f"{sender_name} sent a message"
        if conv.type == ChatConversationType.DIRECT
        else f"{sender_name} in {conv.name or 'Group Chat'}"
    )
    for uid in participant_ids:
        if uid != actor.id:
            emit_notification(
                db,
                recipient_id=uid,
                actor_id=actor.id,
                notif_type=NotificationType.CHAT_MESSAGE,
                title=notif_title,
                body=preview[:300] if preview else None,
                workspace_id=conv.workspace_id,
                project_id=conv.project_id,
            )

    db.commit()

    hydrated = db.scalar(
        select(ChatMessage)
        .options(
            selectinload(ChatMessage.sender),
            selectinload(ChatMessage.attachments),
            selectinload(ChatMessage.references).selectinload(ChatMessageReference.issue),
            selectinload(ChatMessage.references).selectinload(
                ChatMessageReference.document
            ),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.sender),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.attachments),
            selectinload(ChatMessage.reply_to).selectinload(ChatMessage.references),
        )
        .where(ChatMessage.id == msg.id)
    )
    assert hydrated is not None
    return serialize_chat_message(hydrated), participant_ids


def mark_conversation_read(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
) -> datetime:
    """Update actor's last_read_at timestamp for unread badge calculation."""
    _, participant = _require_conversation_participant(db, conversation_id, actor.id)
    now = datetime.now(UTC)
    participant.last_read_at = now
    db.commit()
    return now


def list_conversation_participants(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
) -> list[ChatParticipantResponse]:
    """List participants with their workspace/project role and send permission."""
    conv, _ = _require_conversation_participant(db, conversation_id, actor.id)
    parts = list(
        db.scalars(
            select(ChatParticipant)
            .options(selectinload(ChatParticipant.user))
            .where(ChatParticipant.conversation_id == conv.id)
            .order_by(ChatParticipant.created_at.asc())
        ).all()
    )
    return [
        ChatParticipantResponse(
            user_id=p.user_id,
            user=ChatUserSummary.model_validate(p.user),
            role=_member_role_for_conversation(db, conv, p.user_id),
            can_send=(
                True if conv.type == ChatConversationType.DIRECT else bool(p.can_send)
            ),
            last_read_at=p.last_read_at,
        )
        for p in parts
    ]


def update_participant_send_permission(
    db: Session,
    conversation_id: uuid.UUID,
    actor: User,
    target_user_id: uuid.UUID,
    *,
    can_send: bool,
) -> tuple[ChatParticipantResponse, list[uuid.UUID]]:
    """Allow Project/Workspace OWNER or ADMIN to toggle a group member's can_send flag."""
    conv, _ = _require_conversation_participant(db, conversation_id, actor.id)
    if conv.type == ChatConversationType.DIRECT:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Both participants can always send messages in 1-1 direct chats.",
        )

    if not _is_group_leader(db, conv, actor.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only project or workspace leaders/owners can manage send permissions.",
        )

    target_part = db.scalar(
        select(ChatParticipant)
        .options(selectinload(ChatParticipant.user))
        .where(
            ChatParticipant.conversation_id == conv.id,
            ChatParticipant.user_id == target_user_id,
        )
    )
    if target_part is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Participant not found in this conversation.",
        )

    target_role = _member_role_for_conversation(db, conv, target_user_id)
    if target_role == RoleType.OWNER and not can_send:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot revoke send permission from an owner.",
        )

    target_part.can_send = can_send
    db.commit()
    db.refresh(target_part)

    participant_ids = list(
        db.scalars(
            select(ChatParticipant.user_id).where(
                ChatParticipant.conversation_id == conv.id
            )
        ).all()
    )
    return (
        ChatParticipantResponse(
            user_id=target_part.user_id,
            user=ChatUserSummary.model_validate(target_part.user),
            role=target_role,
            can_send=bool(target_part.can_send),
            last_read_at=target_part.last_read_at,
        ),
        participant_ids,
    )


def search_citable_entities(
    db: Session,
    workspace_id: uuid.UUID,
    actor: User,
    *,
    project_id: uuid.UUID | None = None,
    query: str | None = None,
    limit: int = 20,
) -> list[CitableItemResponse]:
    """Return searchable Issues and Documents the actor can cite in chat."""
    _, ws_member = _require_workspace_member(db, workspace_id, actor.id)

    if ws_member.role in _LEADER_ROLES:
        proj_ids = list(
            db.scalars(
                select(Project.id).where(
                    Project.workspace_id == workspace_id,
                    Project.deleted_at.is_(None),
                )
            ).all()
        )
    else:
        proj_ids = list(
            db.scalars(
                select(Project.id)
                .join(ProjectMember, ProjectMember.project_id == Project.id)
                .where(
                    Project.workspace_id == workspace_id,
                    Project.deleted_at.is_(None),
                    ProjectMember.user_id == actor.id,
                )
            ).all()
        )

    if project_id is not None:
        proj_ids = [pid for pid in proj_ids if pid == project_id]
    if not proj_ids:
        return []

    term = (query or "").strip()
    issue_stmt = (
        select(Issue)
        .options(selectinload(Issue.project))
        .where(Issue.project_id.in_(proj_ids), Issue.deleted_at.is_(None))
    )
    doc_stmt = (
        select(Document)
        .options(selectinload(Document.project))
        .where(Document.project_id.in_(proj_ids), Document.deleted_at.is_(None))
    )
    if term:
        like_term = f"%{term}%"
        issue_stmt = issue_stmt.where(
            or_(Issue.title.ilike(like_term), Issue.description.ilike(like_term))
        )
        doc_stmt = doc_stmt.where(
            or_(Document.title.ilike(like_term), Document.content.ilike(like_term))
        )

    issues = list(
        db.scalars(issue_stmt.order_by(Issue.updated_at.desc()).limit(limit)).all()
    )
    docs = list(
        db.scalars(doc_stmt.order_by(Document.updated_at.desc()).limit(limit)).all()
    )

    results: list[CitableItemResponse] = []
    for issue in issues:
        proj_key = issue.project.key.upper() if issue.project else "TASK"
        results.append(
            CitableItemResponse(
                ref_type=ChatReferenceType.ISSUE,
                id=issue.id,
                project_id=issue.project_id,
                key=f"{proj_key}-{issue.issue_number}",
                title=issue.title,
                subtitle=f"{issue.status.value} · {issue.priority.value}",
            )
        )
    for doc in docs:
        proj_key = doc.project.key.upper() if doc.project else "DOC"
        results.append(
            CitableItemResponse(
                ref_type=ChatReferenceType.DOCUMENT,
                id=doc.id,
                project_id=doc.project_id,
                key=proj_key,
                title=doc.title,
                subtitle=doc.project.name if doc.project else "Document",
            )
        )
    return results
