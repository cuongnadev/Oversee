import subprocess
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect

from app.core.security import create_access_token, hash_password
from app.db.session import get_db
from app.main import app
from app.models import (
    Issue,
    IssuePriority,
    IssueStatus,
    Project,
    ProjectMember,
    RoleType,
    User,
    Workspace,
    WorkspaceMember,
)

BACKEND_DIR = Path(__file__).resolve().parent.parent


def _auth(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(subject=str(user.id))}"}


@pytest.fixture
def api_client(db_session):
    app.dependency_overrides[get_db] = lambda: db_session
    with TestClient(app) as client:
        yield client
    app.dependency_overrides.clear()


@pytest.fixture
def env(db_session):
    owner = User(
        email="notif_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Alice Owner",
    )
    member = User(
        email="notif_member@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Bob Member",
    )
    db_session.add_all([owner, member])
    db_session.flush()

    ws = Workspace(name="Core WS", slug="core-ws-notif", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()

    db_session.add_all(
        [
            WorkspaceMember(workspace_id=ws.id, user_id=owner.id, role=RoleType.OWNER),
            WorkspaceMember(workspace_id=ws.id, user_id=member.id, role=RoleType.MEMBER),
        ]
    )

    p1 = Project(name="Alpha Project", key="ALP", workspace_id=ws.id)
    p2 = Project(name="Beta Project", key="BET", workspace_id=ws.id)
    db_session.add_all([p1, p2])
    db_session.flush()

    db_session.add_all(
        [
            ProjectMember(project_id=p1.id, user_id=owner.id, role=RoleType.OWNER),
            ProjectMember(project_id=p1.id, user_id=member.id, role=RoleType.MEMBER),
            ProjectMember(project_id=p2.id, user_id=owner.id, role=RoleType.OWNER),
            ProjectMember(project_id=p2.id, user_id=member.id, role=RoleType.MEMBER),
        ]
    )
    db_session.commit()
    return {"owner": owner, "member": member, "ws": ws, "p1": p1, "p2": p2}


def test_alembic_notifications_migration_upgrade_and_downgrade(tmp_path):
    db_file = tmp_path / "alembic_notif.sqlite3"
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
        assert result.returncode == 0, (
            f"alembic {args} failed:\n{result.stdout}\n{result.stderr}"
        )

    run_alembic("upgrade", "head")
    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert {"notifications", "notification_preferences"} <= tables
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "completed_at" in issue_cols
    finally:
        engine.dispose()

    run_alembic("downgrade", "c3d4e5f6a7b8")
    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert not ({"notifications", "notification_preferences"} & tables)
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "completed_at" not in issue_cols
    finally:
        engine.dispose()

    run_alembic("upgrade", "head")


def test_notifications_flow_filters_snooze_archive_and_unread_count(api_client, env):
    owner = env["owner"]
    member = env["member"]
    p1 = env["p1"]

    # 1. Owner creates issue assigned to member -> triggers 'assigned' notification
    r = api_client.post(
        f"/api/v1/projects/{p1.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Build split-view Inbox",
            "type": "task",
            "status": "todo",
            "priority": "high",
            "assignee_id": str(member.id),
        },
    )
    assert r.status_code == 201, r.text
    issue_id = r.json()["id"]

    # 2. Owner comments mentioning member by email -> triggers 'mentioned' notification
    r_comment = api_client.post(
        f"/api/v1/issues/{issue_id}/comments",
        headers=_auth(owner),
        json={"body": "Hey @notif_member@example.com please check this!"},
    )
    assert r_comment.status_code == 201, r_comment.text

    # Member lists inbox notifications (default tab=all)
    r_list = api_client.get("/api/v1/notifications", headers=_auth(member))
    assert r_list.status_code == 200, r_list.text
    data = r_list.json()
    assert data["unread_count"] == 2
    assert len(data["items"]) == 2
    types = {item["type"] for item in data["items"]}
    assert types == {"assigned", "mentioned"}

    # Filter tab=mentioned
    r_mentioned = api_client.get(
        "/api/v1/notifications?tab=mentioned", headers=_auth(member)
    )
    assert r_mentioned.status_code == 200
    assert len(r_mentioned.json()["items"]) == 1
    assert r_mentioned.json()["items"][0]["type"] == "mentioned"
    mentioned_id = r_mentioned.json()["items"][0]["id"]

    # Filter tab=assigned
    r_assigned = api_client.get(
        "/api/v1/notifications?tab=assigned", headers=_auth(member)
    )
    assert r_assigned.status_code == 200
    assert len(r_assigned.json()["items"]) == 1
    assigned_id = r_assigned.json()["items"][0]["id"]

    # Snooze the mentioned notification -> must vanish from active all/unread and unread_count
    snooze_until = (datetime.now(UTC) + timedelta(hours=3)).isoformat()
    r_snooze = api_client.patch(
        f"/api/v1/notifications/{mentioned_id}",
        headers=_auth(member),
        json={"snoozed_until": snooze_until},
    )
    assert r_snooze.status_code == 200
    assert r_snooze.json()["snoozed_until"] is not None

    r_unread_count = api_client.get(
        "/api/v1/notifications/unread-count", headers=_auth(member)
    )
    assert r_unread_count.status_code == 200
    assert r_unread_count.json()["unread_count"] == 1

    r_snoozed_tab = api_client.get(
        "/api/v1/notifications?tab=snoozed", headers=_auth(member)
    )
    assert len(r_snoozed_tab.json()["items"]) == 1
    assert r_snoozed_tab.json()["items"][0]["id"] == mentioned_id

    # Mark assigned notification as read
    r_read = api_client.patch(
        f"/api/v1/notifications/{assigned_id}",
        headers=_auth(member),
        json={"is_read": True},
    )
    assert r_read.status_code == 200
    assert r_read.json()["is_read"] is True

    # Archive it -> appears in archived tab only
    r_arch = api_client.patch(
        f"/api/v1/notifications/{assigned_id}",
        headers=_auth(member),
        json={"is_archived": True},
    )
    assert r_arch.status_code == 200
    assert r_arch.json()["is_archived"] is True

    r_archived_tab = api_client.get(
        "/api/v1/notifications?tab=archived", headers=_auth(member)
    )
    assert len(r_archived_tab.json()["items"]) == 1

    # Unsnooze mentioned and mark-all-read
    api_client.patch(
        f"/api/v1/notifications/{mentioned_id}",
        headers=_auth(member),
        json={"clear_snooze": True},
    )
    r_mark_all = api_client.post(
        "/api/v1/notifications/mark-all-read",
        headers=_auth(member),
        json={},
    )
    assert r_mark_all.status_code == 200
    assert r_mark_all.json()["updated"] == 1

    r_count_after = api_client.get(
        "/api/v1/notifications/unread-count", headers=_auth(member)
    )
    assert r_count_after.json()["unread_count"] == 0


def test_notification_preferences_get_and_patch(api_client, env):
    member = env["member"]

    r_get = api_client.get(
        "/api/v1/users/me/notification-preferences", headers=_auth(member)
    )
    assert r_get.status_code == 200, r_get.text
    prefs = r_get.json()
    assert prefs["in_app_enabled"] is True
    assert prefs["email_enabled"] is True
    assert prefs["on_assigned"] is True

    r_patch = api_client.patch(
        "/api/v1/users/me/notification-preferences",
        headers=_auth(member),
        json={"email_enabled": False, "on_status_change": False},
    )
    assert r_patch.status_code == 200, r_patch.text
    updated = r_patch.json()
    assert updated["email_enabled"] is False
    assert updated["on_status_change"] is False
    assert updated["in_app_enabled"] is True


def test_workspace_my_tasks_cross_project_and_completed_at(api_client, db_session, env):
    owner = env["owner"]
    member = env["member"]
    ws = env["ws"]
    p1 = env["p1"]
    p2 = env["p2"]

    now = datetime.now(UTC)
    i1 = Issue(
        project_id=p1.id,
        issue_number=1,
        title="Overdue Alpha Task",
        status=IssueStatus.IN_PROGRESS,
        priority=IssuePriority.URGENT,
        reporter_id=owner.id,
        assignee_id=member.id,
        end_date=now - timedelta(days=2),
    )
    i2 = Issue(
        project_id=p2.id,
        issue_number=1,
        title="Upcoming Beta Task",
        status=IssueStatus.TODO,
        priority=IssuePriority.MEDIUM,
        reporter_id=owner.id,
        assignee_id=member.id,
        end_date=now + timedelta(days=3),
    )
    i3 = Issue(
        project_id=p1.id,
        issue_number=2,
        title="Owner Task Not Mine",
        status=IssueStatus.TODO,
        priority=IssuePriority.LOW,
        reporter_id=owner.id,
        assignee_id=owner.id,
    )
    db_session.add_all([i1, i2, i3])
    db_session.commit()

    r_all = api_client.get(
        f"/api/v1/workspaces/{ws.id}/my-tasks", headers=_auth(member)
    )
    assert r_all.status_code == 200, r_all.text
    items = r_all.json()["items"]
    assert len(items) == 2
    keys = {item["project_key"] for item in items}
    assert keys == {"ALP", "BET"}

    # Filter due_filter=overdue
    r_overdue = api_client.get(
        f"/api/v1/workspaces/{ws.id}/my-tasks?due_filter=overdue",
        headers=_auth(member),
    )
    assert r_overdue.status_code == 200
    assert len(r_overdue.json()["items"]) == 1
    assert r_overdue.json()["items"][0]["title"] == "Overdue Alpha Task"

    # Transition i1: in_progress -> in_review -> done stamps completed_at
    r_rev = api_client.patch(
        f"/api/v1/issues/{i1.id}/status",
        headers=_auth(member),
        json={"status": "in_review"},
    )
    assert r_rev.status_code == 200
    assert r_rev.json()["completed_at"] is None

    r_done = api_client.patch(
        f"/api/v1/issues/{i1.id}/status",
        headers=_auth(member),
        json={"status": "done"},
    )
    assert r_done.status_code == 200
    assert r_done.json()["completed_at"] is not None

    # Moving back out of done clears completed_at
    r_reopen = api_client.patch(
        f"/api/v1/issues/{i1.id}/status",
        headers=_auth(member),
        json={"status": "in_progress"},
    )
    assert r_reopen.status_code == 200
    assert r_reopen.json()["completed_at"] is None
