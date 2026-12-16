import hashlib
import uuid

import httpx
import pytest
from fastapi import HTTPException
from sqlalchemy import select

from app.core.security import hash_password
from app.models import (
    ChatConversation,
    ChatConversationType,
    ChatParticipant,
    ChatReferenceType,
    Document,
    Issue,
    Notification,
    NotificationType,
    Project,
    RoleType,
    User,
    Workspace,
)
from app.schemas.chat import ChatMessageCreate, ChatReferenceInput
from app.schemas.membership import (
    ProjectMemberCreate,
    ProjectMemberUpdate,
    WorkspaceMemberCreate,
    WorkspaceMemberUpdate,
)
from app.schemas.project import ProjectCreate
from app.schemas.workspace import WorkspaceCreate
from app.services.chat import (
    get_or_create_direct_conversation,
    send_chat_message,
    update_participant_send_permission,
)
from app.services.cloudinary_upload import (
    MAX_CHAT_IMAGE_BYTES,
    upload_chat_image_to_cloudinary,
)
from app.services.project import (
    add_project_member,
    create_project,
    remove_project_member,
    update_project_member_role,
)
from app.services.workspace import (
    add_workspace_member,
    create_workspace,
    remove_workspace_member,
    update_workspace_member_role,
)

# Minimal valid 1x1 PNG header + bytes
_VALID_PNG_BYTES = (
    b"\x89PNG\r\n\x1a\n"
    b"\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde"
    b"\x00\x00\x00\x0cIDATx\x9cc\xf8\xff\xff?\x00\x05\xfe\x02\xfeA\x89\x18\xb5"
    b"\x00\x00\x00\x00IEND\xaeB`\x82"
)


class TestCloudinaryUpload:
    def test_cloudinary_rejects_non_image_spoofed_bytes_and_oversized_file(
        self, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        monkeypatch.setenv("CLOUDINARY_CLOUD_NAME", "test-cloud")
        monkeypatch.setenv("CLOUDINARY_API_KEY", "test-key")
        monkeypatch.setenv("CLOUDINARY_API_SECRET", "test-secret")
        monkeypatch.setenv("CLOUDINARY_UPLOAD_PRESET", "chat_preset")

        # Spoofed extension/MIME with plain text bytes must fail BEFORE network call
        with pytest.raises(HTTPException) as exc_spoof:
            upload_chat_image_to_cloudinary(
                file_bytes=b"not actually a png",
                file_name="evil.png",
                content_type="image/png",
            )
        assert exc_spoof.value.status_code == 422

        # Oversized payload (> 5 MB) rejected with 413
        oversized = _VALID_PNG_BYTES + (b"\x00" * (MAX_CHAT_IMAGE_BYTES + 1))
        with pytest.raises(HTTPException) as exc_big:
            upload_chat_image_to_cloudinary(
                file_bytes=oversized,
                file_name="huge.png",
                content_type="image/png",
            )
        assert exc_big.value.status_code == 413

        # Valid PNG uploads with valid Cloudinary SHA-1 signature
        captured: dict[str, object] = {}

        def _fake_post(url: str, data: dict, files: dict, timeout: float):
            captured["url"] = url
            captured["data"] = data
            captured["files"] = files
            return httpx.Response(
                status_code=200,
                json={
                    "secure_url": "https://res.cloudinary.com/test-cloud/image/upload/v1/oversee/chat/img.png",
                    "public_id": "oversee/chat/img",
                    "bytes": len(_VALID_PNG_BYTES),
                    "width": 1,
                    "height": 1,
                    "format": "png",
                },
                request=httpx.Request("POST", url),
            )

        monkeypatch.setattr(httpx, "post", _fake_post)

        result = upload_chat_image_to_cloudinary(
            file_bytes=_VALID_PNG_BYTES,
            file_name="screenshot.png",
            content_type="image/png",
        )
        assert result.url.startswith("https://res.cloudinary.com/test-cloud/")
        assert result.public_id == "oversee/chat/img"
        assert result.mime_type == "image/png"
        assert captured["url"] == "https://api.cloudinary.com/v1_1/test-cloud/image/upload"

        sent_data = captured["data"]
        assert isinstance(sent_data, dict)
        assert sent_data["api_key"] == "test-key"
        assert sent_data["upload_preset"] == "chat_preset"
        # Verify SHA-1 signature matches Cloudinary signing specification
        params_to_sign = "&".join(
            f"{k}={sent_data[k]}"
            for k in sorted(("folder", "timestamp", "upload_preset"))
        )
        expected_sig = hashlib.sha1(
            f"{params_to_sign}test-secret".encode("utf-8")
        ).hexdigest()
        assert sent_data["signature"] == expected_sig


class TestChatProvisioningAndPermissions:
    def test_workspace_and_project_creation_auto_provisions_group_chat_with_owner_only_send(
        self, db_session
    ) -> None:
        owner = User(
            email="chat_prov_owner@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Owner One",
        )
        leader = User(
            email="chat_prov_admin@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Leader Admin",
        )
        member = User(
            email="chat_prov_member@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Regular Member",
        )
        db_session.add_all([owner, leader, member])
        db_session.commit()

        ws = create_workspace(
            db_session,
            owner,
            WorkspaceCreate(name="Core Team", slug=f"core-team-{uuid.uuid4().hex[:6]}"),
        )
        ws_chat = db_session.scalar(
            select(ChatConversation).where(
                ChatConversation.workspace_id == ws.id,
                ChatConversation.type == ChatConversationType.WORKSPACE_GROUP,
            )
        )
        assert ws_chat is not None
        owner_ws_part = db_session.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == ws_chat.id,
                ChatParticipant.user_id == owner.id,
            )
        )
        assert owner_ws_part is not None and owner_ws_part.can_send is True

        # Add ADMIN (leader -> can_send=True) and MEMBER (default -> can_send=False)
        add_workspace_member(
            db_session,
            owner,
            ws.id,
            WorkspaceMemberCreate(email=leader.email, role=RoleType.ADMIN),
        )
        add_workspace_member(
            db_session,
            owner,
            ws.id,
            WorkspaceMemberCreate(email=member.email, role=RoleType.MEMBER),
        )
        leader_ws_part = db_session.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == ws_chat.id,
                ChatParticipant.user_id == leader.id,
            )
        )
        member_ws_part = db_session.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == ws_chat.id,
                ChatParticipant.user_id == member.id,
            )
        )
        assert leader_ws_part is not None and leader_ws_part.can_send is True
        assert member_ws_part is not None and member_ws_part.can_send is False

        # Project creation auto-creates attached project group chat
        proj = create_project(
            db_session,
            owner,
            ws.id,
            ProjectCreate(name="Mobile App", key="MOB"),
        )
        proj_chat = db_session.scalar(
            select(ChatConversation).where(
                ChatConversation.project_id == proj.id,
                ChatConversation.type == ChatConversationType.PROJECT_GROUP,
            )
        )
        assert proj_chat is not None

        add_project_member(
            db_session,
            owner,
            proj.id,
            ProjectMemberCreate(email=member.email, role=RoleType.MEMBER),
        )
        member_proj_part = db_session.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == proj_chat.id,
                ChatParticipant.user_id == member.id,
            )
        )
        assert member_proj_part is not None and member_proj_part.can_send is False

        # Promoting member to ADMIN automatically grants can_send=True
        update_project_member_role(
            db_session,
            owner,
            proj.id,
            member.id,
            ProjectMemberUpdate(role=RoleType.ADMIN),
        )
        db_session.refresh(member_proj_part)
        assert member_proj_part.can_send is True

        # Removing project member removes them from the project group chat
        remove_project_member(db_session, owner, proj.id, member.id)
        removed_proj_part = db_session.scalar(
            select(ChatParticipant).where(
                ChatParticipant.conversation_id == proj_chat.id,
                ChatParticipant.user_id == member.id,
            )
        )
        assert removed_proj_part is None

        # Promoting & removing workspace member syncs workspace group chat too
        update_workspace_member_role(
            db_session,
            owner,
            ws.id,
            member.id,
            WorkspaceMemberUpdate(role=RoleType.ADMIN),
        )
        db_session.refresh(member_ws_part)
        assert member_ws_part.can_send is True
        remove_workspace_member(db_session, owner, ws.id, member.id)
        assert (
            db_session.scalar(
                select(ChatParticipant).where(
                    ChatParticipant.conversation_id == ws_chat.id,
                    ChatParticipant.user_id == member.id,
                )
            )
            is None
        )

    def test_direct_chat_allows_both_sides_to_send_and_is_idempotent(
        self, db_session
    ) -> None:
        owner = User(
            email="dm_owner@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Alice",
        )
        member = User(
            email="dm_member@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Bob",
        )
        db_session.add_all([owner, member])
        db_session.commit()

        ws = create_workspace(
            db_session,
            owner,
            WorkspaceCreate(name="DM WS", slug=f"dm-ws-{uuid.uuid4().hex[:6]}"),
        )
        add_workspace_member(
            db_session,
            owner,
            ws.id,
            WorkspaceMemberCreate(email=member.email, role=RoleType.MEMBER),
        )

        c1 = get_or_create_direct_conversation(db_session, ws.id, owner, member.id)
        c2 = get_or_create_direct_conversation(db_session, ws.id, member, owner.id)
        assert c1.id == c2.id
        assert c1.type == ChatConversationType.DIRECT
        parts = list(
            db_session.scalars(
                select(ChatParticipant).where(ChatParticipant.conversation_id == c1.id)
            ).all()
        )
        assert len(parts) == 2
        assert all(p.can_send is True for p in parts)

    def test_send_message_permission_citations_and_notification(
        self, db_session
    ) -> None:
        owner = User(
            email="msg_owner@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Lead Alice",
        )
        member = User(
            email="msg_member@example.com",
            hashed_password=hash_password("Password123!"),
            full_name="Dev Bob",
        )
        db_session.add_all([owner, member])
        db_session.commit()

        ws = create_workspace(
            db_session,
            owner,
            WorkspaceCreate(name="Msg WS", slug=f"msg-ws-{uuid.uuid4().hex[:6]}"),
        )
        add_workspace_member(
            db_session,
            owner,
            ws.id,
            WorkspaceMemberCreate(email=member.email, role=RoleType.MEMBER),
        )
        proj = create_project(
            db_session,
            owner,
            ws.id,
            ProjectCreate(name="Backend", key="BCK"),
        )
        add_project_member(
            db_session,
            owner,
            proj.id,
            ProjectMemberCreate(email=member.email, role=RoleType.MEMBER),
        )
        other_ws = create_workspace(
            db_session,
            owner,
            WorkspaceCreate(name="Foreign WS", slug=f"foreign-{uuid.uuid4().hex[:6]}"),
        )
        other_proj = create_project(
            db_session,
            owner,
            other_ws.id,
            ProjectCreate(name="Secret", key="SEC"),
        )
        issue = Issue(
            project_id=proj.id,
            issue_number=7,
            title="Implement WebSockets",
            reporter_id=owner.id,
        )
        doc = Document(
            project_id=proj.id,
            title="Chat Spec",
            content="Realtime design",
            author_id=owner.id,
        )
        foreign_issue = Issue(
            project_id=other_proj.id,
            issue_number=1,
            title="Foreign Secret",
            reporter_id=owner.id,
        )
        db_session.add_all([issue, doc, foreign_issue])
        db_session.commit()

        proj_chat = db_session.scalar(
            select(ChatConversation).where(ChatConversation.project_id == proj.id)
        )
        assert proj_chat is not None

        # Member starts without send permission -> 403
        with pytest.raises(HTTPException) as exc_denied:
            send_chat_message(
                db_session,
                proj_chat.id,
                member,
                ChatMessageCreate(content="Hello team!"),
            )
        assert exc_denied.value.status_code == 403

        # Owner grants send permission to member
        update_participant_send_permission(
            db_session, proj_chat.id, owner, member.id, can_send=True
        )

        # Foreign workspace issue citation rejected with 404
        with pytest.raises(HTTPException) as exc_foreign:
            send_chat_message(
                db_session,
                proj_chat.id,
                member,
                ChatMessageCreate(
                    content="Trying foreign cite",
                    references=[
                        ChatReferenceInput(
                            ref_type=ChatReferenceType.ISSUE,
                            issue_id=foreign_issue.id,
                        )
                    ],
                ),
            )
        assert exc_foreign.value.status_code == 404

        # Valid message with Issue + Document citations succeeds & notifies owner
        msg, recipient_ids = send_chat_message(
            db_session,
            proj_chat.id,
            member,
            ChatMessageCreate(
                content="Please review these two items",
                references=[
                    ChatReferenceInput(
                        ref_type=ChatReferenceType.ISSUE,
                        issue_id=issue.id,
                        quote_text="WS auth closes 4401",
                    ),
                    ChatReferenceInput(
                        ref_type=ChatReferenceType.DOCUMENT,
                        document_id=doc.id,
                    ),
                ],
            ),
        )
        assert owner.id in recipient_ids
        assert len(msg.references) == 2
        keys = {r.snapshot_key for r in msg.references}
        titles = {r.snapshot_title for r in msg.references}
        assert "BCK-7" in keys
        assert {"Implement WebSockets", "Chat Spec"} == titles

        notifs = list(
            db_session.scalars(
                select(Notification).where(
                    Notification.recipient_id == owner.id,
                    Notification.type == NotificationType.CHAT_MESSAGE,
                )
            ).all()
        )
        assert len(notifs) == 1
        assert "Dev Bob" in notifs[0].title
