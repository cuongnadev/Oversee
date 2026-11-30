import subprocess
import sys
from pathlib import Path

import pytest
from sqlalchemy import create_engine, inspect
from sqlalchemy.exc import IntegrityError

from app.core.security import hash_password
from app.models import (
    Issue,
    IssueAttachment,
    IssueComment,
    IssueLink,
    IssueLinkType,
    IssueWatcher,
    Project,
    User,
    Workspace,
)

BACKEND_DIR = Path(__file__).resolve().parent.parent


def _seed_issue(db_session):
    owner = User(
        email="sidesheet_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Sidesheet Owner",
    )
    other = User(
        email="sidesheet_other@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Other Member",
    )
    db_session.add_all([owner, other])
    db_session.flush()

    ws = Workspace(name="SideSheet WS", slug="sidesheet-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()

    proj = Project(name="SideSheet Proj", key="SSP", workspace_id=ws.id)
    db_session.add(proj)
    db_session.flush()

    issue1 = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Primary Issue",
        label="Frontend",
        reporter_id=owner.id,
    )
    issue2 = Issue(
        project_id=proj.id,
        issue_number=2,
        title="Linked Target Issue",
        reporter_id=owner.id,
    )
    db_session.add_all([issue1, issue2])
    db_session.commit()
    return owner, other, proj, issue1, issue2


def test_issue_label_and_extra_tables_persist(db_session):
    owner, other, _proj, issue1, issue2 = _seed_issue(db_session)

    assert issue1.label == "Frontend"

    comment = IssueComment(
        issue_id=issue1.id,
        author_id=owner.id,
        body="First discussion comment",
    )
    watcher = IssueWatcher(issue_id=issue1.id, user_id=owner.id)
    internal_link = IssueLink(
        issue_id=issue1.id,
        target_issue_id=issue2.id,
        link_type=IssueLinkType.BLOCKS,
        created_by=owner.id,
    )
    external_link = IssueLink(
        issue_id=issue1.id,
        link_type=IssueLinkType.EXTERNAL,
        url="https://example.com/spec",
        title="Spec Doc",
        created_by=owner.id,
    )
    attachment = IssueAttachment(
        issue_id=issue1.id,
        uploaded_by=owner.id,
        file_name="mockup.png",
        file_url="https://cdn.example.com/mockup.png",
        mime_type="image/png",
        file_size=4096,
    )

    db_session.add_all([comment, watcher, internal_link, external_link, attachment])
    db_session.commit()

    db_session.refresh(issue1)
    assert len(issue1.comments) == 1
    assert issue1.comments[0].body == "First discussion comment"
    assert len(issue1.watchers) == 1
    assert issue1.watchers[0].user_id == owner.id
    assert len(issue1.links) == 2
    assert len(issue1.attachments) == 1
    assert issue1.attachments[0].file_name == "mockup.png"

    # Unique constraint on (issue_id, user_id) for watchers
    dup_watcher = IssueWatcher(issue_id=issue1.id, user_id=owner.id)
    with pytest.raises(IntegrityError), db_session.begin_nested():
        db_session.add(dup_watcher)
        db_session.flush()

    # Different user can watch the same issue
    second_watcher = IssueWatcher(issue_id=issue1.id, user_id=other.id)
    db_session.add(second_watcher)
    db_session.commit()


def test_alembic_sidesheet_migration_upgrade_and_downgrade(tmp_path):
    db_file = tmp_path / "alembic_sidesheet.sqlite3"
    db_url = f"sqlite:///{db_file.as_posix()}"

    alembic_exe = Path(sys.executable).parent / "alembic.exe"
    if not alembic_exe.exists():
        alembic_exe = Path(sys.executable).parent / "alembic"

    def run_alembic(*args: str):
        result = subprocess.run(
            [str(alembic_exe), "-x", f"url={db_url}", *args],
            cwd=BACKEND_DIR,
            capture_output=True,
            text=True,
            check=False,
        )
        assert result.returncode == 0, f"alembic {args} failed:\n{result.stdout}\n{result.stderr}"

    run_alembic("upgrade", "head")

    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert {"issue_comments", "issue_watchers", "issue_links", "issue_attachments"} <= tables
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "label" in issue_cols
    finally:
        engine.dispose()

    run_alembic("downgrade", "b2c3d4e5f6a7")

    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert not ({"issue_comments", "issue_watchers", "issue_links", "issue_attachments"} & tables)
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "label" not in issue_cols
    finally:
        engine.dispose()

    run_alembic("upgrade", "head")


# ---------------------------------------------------------------------------
# API Integration & Review Focus Tests (Task 2)
# ---------------------------------------------------------------------------
from fastapi.testclient import TestClient

from app.core.security import create_access_token
from app.db.session import get_db
from app.main import app
from app.models.enums import RoleType
from app.models.membership import ProjectMember, WorkspaceMember


def _auth(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(subject=str(user.id))}"}


@pytest.fixture
def api_client(db_session):
    app.dependency_overrides[get_db] = lambda: db_session
    with TestClient(app) as client:
        yield client
    app.dependency_overrides.clear()


@pytest.fixture
def sidesheet_env(db_session):
    admin = User(
        email="ss_admin@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Admin User",
    )
    member1 = User(
        email="ss_m1@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Member One",
    )
    member2 = User(
        email="ss_m2@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Member Two",
    )
    viewer = User(
        email="ss_viewer@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Viewer User",
    )
    db_session.add_all([admin, member1, member2, viewer])
    db_session.flush()

    ws = Workspace(name="SS API WS", slug="ss-api-ws", owner_id=admin.id)
    db_session.add(ws)
    db_session.flush()

    db_session.add_all(
        [
            WorkspaceMember(workspace_id=ws.id, user_id=admin.id, role=RoleType.OWNER),
            WorkspaceMember(workspace_id=ws.id, user_id=member1.id, role=RoleType.MEMBER),
            WorkspaceMember(workspace_id=ws.id, user_id=member2.id, role=RoleType.MEMBER),
            WorkspaceMember(workspace_id=ws.id, user_id=viewer.id, role=RoleType.MEMBER),
        ]
    )

    proj = Project(name="Platform", key="PLT", workspace_id=ws.id)
    other_proj = Project(name="Other", key="OTH", workspace_id=ws.id)
    db_session.add_all([proj, other_proj])
    db_session.flush()

    db_session.add_all(
        [
            ProjectMember(project_id=proj.id, user_id=admin.id, role=RoleType.ADMIN),
            ProjectMember(project_id=proj.id, user_id=member1.id, role=RoleType.MEMBER),
            ProjectMember(project_id=proj.id, user_id=member2.id, role=RoleType.MEMBER),
            ProjectMember(project_id=proj.id, user_id=viewer.id, role=RoleType.VIEWER),
            ProjectMember(project_id=other_proj.id, user_id=admin.id, role=RoleType.ADMIN),
        ]
    )

    epic = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Design System",
        type="epic",
        reporter_id=admin.id,
    )
    issue_a = Issue(
        project_id=proj.id,
        issue_number=2,
        title="Responsive mobile layout",
        reporter_id=admin.id,
    )
    issue_b = Issue(
        project_id=proj.id,
        issue_number=3,
        title="API Docs",
        reporter_id=member1.id,
    )
    other_issue = Issue(
        project_id=other_proj.id,
        issue_number=1,
        title="Foreign Project Issue",
        reporter_id=admin.id,
    )
    db_session.add_all([epic, issue_a, issue_b, other_issue])
    db_session.commit()
    return {
        "admin": admin,
        "member1": member1,
        "member2": member2,
        "viewer": viewer,
        "proj": proj,
        "epic": epic,
        "issue_a": issue_a,
        "issue_b": issue_b,
        "other_issue": other_issue,
    }


def test_issue_label_update_clear_and_reporter_response(api_client, sidesheet_env):
    issue_a = sidesheet_env["issue_a"]
    epic = sidesheet_env["epic"]
    member1 = sidesheet_env["member1"]

    # Set label & parent (Epic)
    res = api_client.patch(
        f"/api/v1/issues/{issue_a.id}",
        json={"label": "Frontend", "parent_id": str(epic.id)},
        headers=_auth(member1),
    )
    assert res.status_code == 200
    body = res.json()
    assert body["label"] == "Frontend"
    assert body["parent_id"] == str(epic.id)
    assert body["reporter"]["full_name"] == "Admin User"

    # Clear label with whitespace and clear parent_id with null
    res2 = api_client.patch(
        f"/api/v1/issues/{issue_a.id}",
        json={"label": "   ", "parent_id": None},
        headers=_auth(member1),
    )
    assert res2.status_code == 200
    assert res2.json()["label"] is None
    assert res2.json()["parent_id"] is None

    # Activity log recorded label_changed
    acts = api_client.get(
        f"/api/v1/issues/{issue_a.id}/activities",
        headers=_auth(member1),
    )
    assert acts.status_code == 200
    assert any(a["action"] == "label_changed" for a in acts.json())


def test_comments_crud_and_rbac(api_client, sidesheet_env):
    issue_a = sidesheet_env["issue_a"]
    admin = sidesheet_env["admin"]
    member1 = sidesheet_env["member1"]
    member2 = sidesheet_env["member2"]
    viewer = sidesheet_env["viewer"]

    # Viewer cannot create comment
    r_viewer = api_client.post(
        f"/api/v1/issues/{issue_a.id}/comments",
        json={"body": "Viewer comment"},
        headers=_auth(viewer),
    )
    assert r_viewer.status_code == 403

    # Member1 creates comment
    r_create = api_client.post(
        f"/api/v1/issues/{issue_a.id}/comments",
        json={"body": "Looks good!"},
        headers=_auth(member1),
    )
    assert r_create.status_code == 201
    comment = r_create.json()
    assert comment["body"] == "Looks good!"
    assert comment["author"]["full_name"] == "Member One"

    # List comments
    r_list = api_client.get(
        f"/api/v1/issues/{issue_a.id}/comments",
        headers=_auth(viewer),
    )
    assert r_list.status_code == 200
    assert len(r_list.json()) == 1

    # Member2 cannot delete Member1's comment
    r_forbid = api_client.delete(
        f"/api/v1/issues/{issue_a.id}/comments/{comment['id']}",
        headers=_auth(member2),
    )
    assert r_forbid.status_code == 403

    # Member1 can delete own comment
    r_del = api_client.delete(
        f"/api/v1/issues/{issue_a.id}/comments/{comment['id']}",
        headers=_auth(member1),
    )
    assert r_del.status_code == 204

    # Admin can delete another member's comment
    r_c2 = api_client.post(
        f"/api/v1/issues/{issue_a.id}/comments",
        json={"body": "Second comment"},
        headers=_auth(member1),
    )
    c2_id = r_c2.json()["id"]
    r_admin_del = api_client.delete(
        f"/api/v1/issues/{issue_a.id}/comments/{c2_id}",
        headers=_auth(admin),
    )
    assert r_admin_del.status_code == 204


def test_watch_unwatch_idempotent_and_reflected_on_get_issue(api_client, sidesheet_env):
    issue_a = sidesheet_env["issue_a"]
    viewer = sidesheet_env["viewer"]
    member1 = sidesheet_env["member1"]

    r1 = api_client.post(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(viewer))
    assert r1.status_code == 200
    assert r1.json()["is_watching"] is True
    assert r1.json()["watcher_count"] == 1

    # Idempotent second watch
    r2 = api_client.post(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(viewer))
    assert r2.status_code == 200
    assert r2.json()["watcher_count"] == 1

    # Reflected on GET /issues/{id} and preserved on PATCH /issues/{id}
    g_viewer = api_client.get(f"/api/v1/issues/{issue_a.id}", headers=_auth(viewer)).json()
    g_member = api_client.get(f"/api/v1/issues/{issue_a.id}", headers=_auth(member1)).json()
    assert g_viewer["is_watching"] is True
    assert g_viewer["watcher_count"] == 1
    assert g_member["is_watching"] is False
    assert g_member["watcher_count"] == 1

    # Member watches and then updates title -> watch state must stay true
    api_client.post(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(member1))
    patched = api_client.patch(
        f"/api/v1/issues/{issue_a.id}",
        json={"title": "Updated while watching"},
        headers=_auth(member1),
    ).json()
    assert patched["is_watching"] is True
    assert patched["watcher_count"] == 2
    api_client.delete(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(member1))

    # Unwatch idempotent
    d1 = api_client.delete(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(viewer))
    assert d1.status_code == 200
    assert d1.json()["is_watching"] is False
    assert d1.json()["watcher_count"] == 0
    d2 = api_client.delete(f"/api/v1/issues/{issue_a.id}/watch", headers=_auth(viewer))
    assert d2.status_code == 200
    assert d2.json()["watcher_count"] == 0


def test_links_internal_and_external_validation(api_client, sidesheet_env):
    issue_a = sidesheet_env["issue_a"]
    issue_b = sidesheet_env["issue_b"]
    other_issue = sidesheet_env["other_issue"]
    member1 = sidesheet_env["member1"]

    # Self-link rejected
    r_self = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "blocks", "target_issue_id": str(issue_a.id)},
        headers=_auth(member1),
    )
    assert r_self.status_code == 422

    # Cross-project link rejected
    r_cross = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "relates_to", "target_issue_id": str(other_issue.id)},
        headers=_auth(member1),
    )
    assert r_cross.status_code in (404, 422)

    # Valid internal link
    r_int = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "blocks", "target_issue_id": str(issue_b.id)},
        headers=_auth(member1),
    )
    assert r_int.status_code == 201
    link_id = r_int.json()["id"]
    assert r_int.json()["target_issue"]["title"] == "API Docs"

    # Duplicate internal link rejected (409)
    r_dup = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "blocks", "target_issue_id": str(issue_b.id)},
        headers=_auth(member1),
    )
    assert r_dup.status_code == 409

    # Invalid URL scheme rejected
    r_xss = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "external", "url": "javascript:alert(1)", "title": "Bad"},
        headers=_auth(member1),
    )
    assert r_xss.status_code == 422

    # Valid external link
    r_ext = api_client.post(
        f"/api/v1/issues/{issue_a.id}/links",
        json={"link_type": "external", "url": "https://figma.com/file/123", "title": "Figma"},
        headers=_auth(member1),
    )
    assert r_ext.status_code == 201

    # List & delete
    r_list = api_client.get(f"/api/v1/issues/{issue_a.id}/links", headers=_auth(member1))
    assert len(r_list.json()) == 2
    r_del = api_client.delete(
        f"/api/v1/issues/{issue_a.id}/links/{link_id}",
        headers=_auth(member1),
    )
    assert r_del.status_code == 204


def test_attachments_crud_and_url_validation(api_client, sidesheet_env):
    issue_a = sidesheet_env["issue_a"]
    member1 = sidesheet_env["member1"]

    # Reject javascript: URL
    r_bad = api_client.post(
        f"/api/v1/issues/{issue_a.id}/attachments",
        json={"file_name": "evil.html", "file_url": "javascript:alert(1)"},
        headers=_auth(member1),
    )
    assert r_bad.status_code == 422

    # Create valid attachment
    r_ok = api_client.post(
        f"/api/v1/issues/{issue_a.id}/attachments",
        json={
            "file_name": "design.png",
            "file_url": "https://cdn.example.com/design.png",
            "mime_type": "image/png",
            "file_size": 2048,
        },
        headers=_auth(member1),
    )
    assert r_ok.status_code == 201
    att = r_ok.json()
    assert att["file_name"] == "design.png"
    assert att["uploader"]["full_name"] == "Member One"

    # List & delete
    r_list = api_client.get(
        f"/api/v1/issues/{issue_a.id}/attachments",
        headers=_auth(member1),
    )
    assert len(r_list.json()) == 1
    r_del = api_client.delete(
        f"/api/v1/issues/{issue_a.id}/attachments/{att['id']}",
        headers=_auth(member1),
    )
    assert r_del.status_code == 204
