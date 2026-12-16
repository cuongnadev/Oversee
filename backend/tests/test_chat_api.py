import uuid

import httpx
import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.core.security import create_access_token, hash_password
from app.db.session import get_db
from app.main import app
from app.models import (
    Document,
    Issue,
    RoleType,
    User,
)
from app.schemas.membership import ProjectMemberCreate, WorkspaceMemberCreate
from app.schemas.project import ProjectCreate
from app.schemas.workspace import WorkspaceCreate
from app.services.project import add_project_member, create_project
from app.services.workspace import add_workspace_member, create_workspace

_VALID_PNG_BYTES = (
    b"\x89PNG\r\n\x1a\n"
    b"\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde"
    b"\x00\x00\x00\x0cIDATx\x9cc\xf8\xff\xff?\x00\x05\xfe\x02\xfeA\x89\x18\xb5"
    b"\x00\x00\x00\x00IEND\xaeB`\x82"
)


def _auth(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(subject=str(user.id))}"}


@pytest.fixture
def api_client(db_session):
    app.dependency_overrides[get_db] = lambda: db_session
    with TestClient(app) as client:
        yield client
    app.dependency_overrides.clear()


@pytest.fixture
def chat_api_env(db_session):
    owner = User(
        email="chat_api_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Alice Leader",
    )
    member = User(
        email="chat_api_member@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Bob Member",
    )
    outsider = User(
        email="chat_api_outsider@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Oscar Outsider",
    )
    db_session.add_all([owner, member, outsider])
    db_session.commit()

    ws = create_workspace(
        db_session,
        owner,
        WorkspaceCreate(name="Chat API WS", slug=f"chat-api-{uuid.uuid4().hex[:6]}"),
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
        ProjectCreate(name="Alpha", key="ALP"),
    )
    add_project_member(
        db_session,
        owner,
        proj.id,
        ProjectMemberCreate(email=member.email, role=RoleType.MEMBER),
    )
    issue = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Realtime Chat Spec",
        reporter_id=owner.id,
    )
    doc = Document(
        project_id=proj.id,
        title="Design System Guide",
        content="Tokens and spacing",
        author_id=owner.id,
    )
    db_session.add_all([issue, doc])
    db_session.commit()

    return {
        "owner": owner,
        "member": member,
        "outsider": outsider,
        "workspace": ws,
        "project": proj,
        "issue": issue,
        "doc": doc,
    }


class TestChatAPI:
    def test_chat_rest_lifecycle_permissions_and_rbac(
        self, api_client, chat_api_env
    ) -> None:
        ws = chat_api_env["workspace"]
        proj = chat_api_env["project"]
        owner = chat_api_env["owner"]
        member = chat_api_env["member"]
        outsider = chat_api_env["outsider"]
        issue = chat_api_env["issue"]
        doc = chat_api_env["doc"]

        # Outsider gets 404 on workspace conversations
        assert (
            api_client.get(
                f"/api/v1/chat/workspaces/{ws.id}/conversations",
                headers=_auth(outsider),
            ).status_code
            == 404
        )

        # Member sees both auto-created group chats with can_send=False
        convs_resp = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/conversations",
            headers=_auth(member),
        )
        assert convs_resp.status_code == 200, convs_resp.text
        convs = convs_resp.json()
        proj_conv = next(c for c in convs if c["project_id"] == str(proj.id))
        assert proj_conv["can_send"] is False
        assert proj_conv["can_manage_permissions"] is False

        # Member cannot send before permission granted -> 403
        blocked_resp = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv['id']}/messages",
            json={"content": "Blocked attempt"},
            headers=_auth(member),
        )
        assert blocked_resp.status_code == 403

        # Non-leader member cannot grant themselves permission -> 403
        assert (
            api_client.patch(
                f"/api/v1/chat/conversations/{proj_conv['id']}/participants/{member.id}",
                json={"can_send": True},
                headers=_auth(member),
            ).status_code
            == 403
        )

        # Owner grants can_send to member -> 200
        grant_resp = api_client.patch(
            f"/api/v1/chat/conversations/{proj_conv['id']}/participants/{member.id}",
            json={"can_send": True},
            headers=_auth(owner),
        )
        assert grant_resp.status_code == 200
        assert grant_resp.json()["can_send"] is True

        # Owner cannot have send revoked -> 400
        assert (
            api_client.patch(
                f"/api/v1/chat/conversations/{proj_conv['id']}/participants/{owner.id}",
                json={"can_send": False},
                headers=_auth(owner),
            ).status_code
            == 400
        )

        # Citable search returns Issue and Document
        cite_resp = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/citable",
            params={"project_id": str(proj.id)},
            headers=_auth(member),
        )
        assert cite_resp.status_code == 200
        citable_ids = {item["id"] for item in cite_resp.json()}
        assert str(issue.id) in citable_ids
        assert str(doc.id) in citable_ids

        # Member sends message with Issue + Document citations
        send_resp = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv['id']}/messages",
            json={
                "content": "Checking both!",
                "references": [
                    {
                        "ref_type": "issue",
                        "issue_id": str(issue.id),
                        "quote_text": "Quoted line",
                    },
                    {"ref_type": "document", "document_id": str(doc.id)},
                ],
            },
            headers=_auth(member),
        )
        assert send_resp.status_code == 201, send_resp.text
        msg = send_resp.json()
        assert len(msg["references"]) == 2

        # Owner sees unread_count == 1, then marks read -> unread_count == 0
        owner_convs = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/conversations",
            headers=_auth(owner),
        ).json()
        owner_proj_conv = next(c for c in owner_convs if c["id"] == proj_conv["id"])
        assert owner_proj_conv["unread_count"] == 1

        read_resp = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv['id']}/read",
            headers=_auth(owner),
        )
        assert read_resp.status_code == 200

        # 1-1 Direct chat allows both sides to send immediately
        dm_resp = api_client.post(
            f"/api/v1/chat/workspaces/{ws.id}/direct",
            json={"target_user_id": str(owner.id)},
            headers=_auth(member),
        )
        assert dm_resp.status_code == 200, dm_resp.text
        dm = dm_resp.json()
        assert dm["type"] == "direct"
        assert dm["can_send"] is True
        # Toggling send permission on direct chat rejected -> 400
        assert (
            api_client.patch(
                f"/api/v1/chat/conversations/{dm['id']}/participants/{member.id}",
                json={"can_send": False},
                headers=_auth(owner),
            ).status_code
            == 400
        )

    def test_chat_image_upload_endpoint_validates_and_uploads_to_cloudinary(
        self, api_client, chat_api_env, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        ws = chat_api_env["workspace"]
        proj = chat_api_env["project"]
        owner = chat_api_env["owner"]
        member = chat_api_env["member"]

        monkeypatch.setenv("CLOUDINARY_CLOUD_NAME", "demo-cloud")
        monkeypatch.setenv("CLOUDINARY_API_KEY", "k-123")
        monkeypatch.setenv("CLOUDINARY_API_SECRET", "s-456")
        monkeypatch.setenv("CLOUDINARY_UPLOAD_PRESET", "chat_preset")

        convs = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/conversations",
            headers=_auth(owner),
        ).json()
        proj_conv_id = next(c["id"] for c in convs if c["project_id"] == str(proj.id))

        # Member without can_send gets 403 BEFORE Cloudinary upload
        denied = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/images",
            files={"file": ("shot.png", _VALID_PNG_BYTES, "image/png")},
            headers=_auth(member),
        )
        assert denied.status_code == 403

        # Non-image file rejected with 422
        bad_file = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/images",
            files={"file": ("notes.txt", b"hello plain text", "text/plain")},
            headers=_auth(owner),
        )
        assert bad_file.status_code == 422

        # Valid PNG uploaded via mocked Cloudinary response
        def _fake_post(url: str, data: dict, files: dict, timeout: float):
            return httpx.Response(
                status_code=200,
                json={
                    "secure_url": "https://res.cloudinary.com/demo-cloud/image/upload/v1/oversee/chat/shot.png",
                    "public_id": "oversee/chat/shot",
                    "bytes": len(_VALID_PNG_BYTES),
                    "width": 1,
                    "height": 1,
                },
                request=httpx.Request("POST", url),
            )

        monkeypatch.setattr(httpx, "post", _fake_post)

        ok = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/images",
            files={"file": ("shot.png", _VALID_PNG_BYTES, "image/png")},
            headers=_auth(owner),
        )
        assert ok.status_code == 200, ok.text
        att = ok.json()
        assert att["url"].startswith("https://res.cloudinary.com/demo-cloud/")
        assert att["public_id"] == "oversee/chat/shot"

    def test_chat_websocket_auth_and_realtime_broadcast(
        self, api_client, chat_api_env
    ) -> None:
        ws = chat_api_env["workspace"]
        proj = chat_api_env["project"]
        owner = chat_api_env["owner"]
        member = chat_api_env["member"]

        # Invalid JWT closes with 4401
        with (
            pytest.raises(WebSocketDisconnect) as exc_info,
            api_client.websocket_connect("/api/v1/chat/ws?token=invalid.jwt.token"),
        ):
            pass
        assert exc_info.value.code == 4401

        convs = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/conversations",
            headers=_auth(owner),
        ).json()
        proj_conv_id = next(c["id"] for c in convs if c["project_id"] == str(proj.id))

        member_token = create_access_token(subject=str(member.id))
        with api_client.websocket_connect(
            f"/api/v1/chat/ws?token={member_token}"
        ) as websocket:
            # 1) Owner grants can_send -> member receives chat.participant_updated live
            grant_resp = api_client.patch(
                f"/api/v1/chat/conversations/{proj_conv_id}/participants/{member.id}",
                json={"can_send": True},
                headers=_auth(owner),
            )
            assert grant_resp.status_code == 200
            perm_event = websocket.receive_json()
            assert perm_event["event"] == "chat.participant_updated"
            assert perm_event["conversation_id"] == proj_conv_id
            assert perm_event["participant"]["user_id"] == str(member.id)
            assert perm_event["participant"]["can_send"] is True

            # 2) Owner sends message -> member receives chat.message_created live
            send_resp = api_client.post(
                f"/api/v1/chat/conversations/{proj_conv_id}/messages",
                json={"content": "Live ping!"},
                headers=_auth(owner),
            )
            assert send_resp.status_code == 201
            msg_event = websocket.receive_json()
            assert msg_event["event"] == "chat.message_created"
            assert msg_event["message"]["content"] == "Live ping!"

    def test_security_hardening_attachment_urls_demotion_removed_dm_cross_project_and_inactive_ws(
        self, api_client, db_session, chat_api_env, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        ws = chat_api_env["workspace"]
        proj = chat_api_env["project"]
        owner = chat_api_env["owner"]
        member = chat_api_env["member"]

        monkeypatch.setenv("CLOUDINARY_CLOUD_NAME", "demo-cloud")

        convs = api_client.get(
            f"/api/v1/chat/workspaces/{ws.id}/conversations",
            headers=_auth(owner),
        ).json()
        proj_conv_id = next(c["id"] for c in convs if c["project_id"] == str(proj.id))

        # 1) Untrusted / javascript: / non-Cloudinary attachment URL rejected -> 422
        bad_att_resp = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/messages",
            json={
                "attachments": [
                    {
                        "file_name": "evil.png",
                        "url": "javascript:alert(1)",
                        "public_id": "oversee/chat/evil",
                        "mime_type": "image/png",
                        "file_size": 100,
                    }
                ]
            },
            headers=_auth(owner),
        )
        assert bad_att_resp.status_code == 422

        foreign_host_resp = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/messages",
            json={
                "attachments": [
                    {
                        "file_name": "track.png",
                        "url": "https://evil.example/track.png",
                        "public_id": "oversee/chat/track",
                        "mime_type": "image/png",
                        "file_size": 100,
                    }
                ]
            },
            headers=_auth(owner),
        )
        assert foreign_host_resp.status_code == 422

        # 2) Same-workspace cross-project Issue citation rejected -> 404
        secret_proj = create_project(
            db_session,
            owner,
            ws.id,
            ProjectCreate(name="Private Proj", key="PRV"),
        )
        secret_issue = Issue(
            project_id=secret_proj.id,
            issue_number=1,
            title="Confidential Payroll",
            reporter_id=owner.id,
        )
        db_session.add(secret_issue)
        db_session.commit()

        cross_proj_cite = api_client.post(
            f"/api/v1/chat/conversations/{proj_conv_id}/messages",
            json={
                "content": "Leaking other project",
                "references": [
                    {"ref_type": "issue", "issue_id": str(secret_issue.id)}
                ],
            },
            headers=_auth(owner),
        )
        assert cross_proj_cite.status_code == 404

        # 3) Promoting member -> ADMIN grants can_send; demoting ADMIN -> MEMBER revokes can_send
        promote_resp = api_client.patch(
            f"/api/v1/projects/{proj.id}/members/{member.id}",
            json={"role": "admin"},
            headers=_auth(owner),
        )
        assert promote_resp.status_code == 200
        assert (
            api_client.post(
                f"/api/v1/chat/conversations/{proj_conv_id}/messages",
                json={"content": "As admin"},
                headers=_auth(member),
            ).status_code
            == 201
        )
        demote_resp = api_client.patch(
            f"/api/v1/projects/{proj.id}/members/{member.id}",
            json={"role": "member"},
            headers=_auth(owner),
        )
        assert demote_resp.status_code == 200
        assert (
            api_client.post(
                f"/api/v1/chat/conversations/{proj_conv_id}/messages",
                json={"content": "Should be blocked after demotion"},
                headers=_auth(member),
            ).status_code
            == 403
        )

        # 4) Removed workspace member loses access to existing 1-1 DM -> 404
        dm = api_client.post(
            f"/api/v1/chat/workspaces/{ws.id}/direct",
            json={"target_user_id": str(owner.id)},
            headers=_auth(member),
        ).json()
        rm_resp = api_client.delete(
            f"/api/v1/workspaces/{ws.id}/members/{member.id}",
            headers=_auth(owner),
        )
        assert rm_resp.status_code in (200, 204)
        assert (
            api_client.post(
                f"/api/v1/chat/conversations/{dm['id']}/messages",
                json={"content": "Post-removal DM"},
                headers=_auth(member),
            ).status_code
            == 404
        )

        # 5) Inactive user rejected from WebSocket with 4401
        member.is_active = False
        db_session.commit()
        inactive_token = create_access_token(subject=str(member.id))
        with (
            pytest.raises(WebSocketDisconnect) as exc_inactive,
            api_client.websocket_connect(f"/api/v1/chat/ws?token={inactive_token}"),
        ):
            pass
        assert exc_inactive.value.code == 4401
