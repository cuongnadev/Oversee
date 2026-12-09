from datetime import UTC, datetime, timedelta

import pytest
from fastapi.testclient import TestClient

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
    Sprint,
    SprintStatus,
    User,
    Workspace,
    WorkspaceMember,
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
def analytics_env(db_session):
    owner = User(
        email="rep_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Alice Lead",
    )
    dev = User(
        email="rep_dev@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Bob Dev",
    )
    db_session.add_all([owner, dev])
    db_session.flush()

    ws = Workspace(name="Analytics WS", slug="analytics-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()
    db_session.add_all(
        [
            WorkspaceMember(workspace_id=ws.id, user_id=owner.id, role=RoleType.OWNER),
            WorkspaceMember(workspace_id=ws.id, user_id=dev.id, role=RoleType.MEMBER),
        ]
    )

    proj = Project(name="Analytics Proj", key="ANL", workspace_id=ws.id)
    db_session.add(proj)
    db_session.flush()
    db_session.add_all(
        [
            ProjectMember(project_id=proj.id, user_id=owner.id, role=RoleType.OWNER),
            ProjectMember(project_id=proj.id, user_id=dev.id, role=RoleType.MEMBER),
        ]
    )

    now = datetime.now(UTC)
    s1 = Sprint(
        project_id=proj.id,
        name="Sprint 1",
        start_date=now - timedelta(days=20),
        end_date=now - timedelta(days=7),
        status=SprintStatus.COMPLETED,
    )
    s2 = Sprint(
        project_id=proj.id,
        name="Sprint 2",
        start_date=now - timedelta(days=5),
        end_date=now + timedelta(days=5),
        status=SprintStatus.ACTIVE,
    )
    db_session.add_all([s1, s2])
    db_session.flush()

    # Sprint 1: 8 committed, 5 completed
    db_session.add_all(
        [
            Issue(
                project_id=proj.id,
                issue_number=1,
                title="S1 Done",
                status=IssueStatus.DONE,
                priority=IssuePriority.MEDIUM,
                reporter_id=owner.id,
                assignee_id=owner.id,
                sprint_id=s1.id,
                estimate=5.0,
                completed_at=now - timedelta(days=10),
            ),
            Issue(
                project_id=proj.id,
                issue_number=2,
                title="S1 Carryover",
                status=IssueStatus.TODO,
                priority=IssuePriority.LOW,
                reporter_id=owner.id,
                assignee_id=owner.id,
                sprint_id=s1.id,
                estimate=3.0,
            ),
        ]
    )

    # Sprint 2 (active): 10 points total; 4 points completed 2 days ago, 6 still active
    db_session.add_all(
        [
            Issue(
                project_id=proj.id,
                issue_number=3,
                title="S2 Finished 2 days ago",
                status=IssueStatus.DONE,
                priority=IssuePriority.HIGH,
                reporter_id=owner.id,
                assignee_id=dev.id,
                sprint_id=s2.id,
                estimate=4.0,
                completed_at=now - timedelta(days=2),
            ),
            Issue(
                project_id=proj.id,
                issue_number=4,
                title="S2 In Progress Overdue",
                status=IssueStatus.IN_PROGRESS,
                priority=IssuePriority.URGENT,
                reporter_id=owner.id,
                assignee_id=dev.id,
                sprint_id=s2.id,
                estimate=6.0,
                end_date=now - timedelta(days=1),
            ),
        ]
    )
    db_session.commit()
    return {"owner": owner, "dev": dev, "ws": ws, "proj": proj, "s1": s1, "s2": s2}


def test_member_list_includes_active_and_completed_task_counts(api_client, analytics_env):
    owner = analytics_env["owner"]
    dev = analytics_env["dev"]
    proj = analytics_env["proj"]
    ws = analytics_env["ws"]

    r_pm = api_client.get(f"/api/v1/projects/{proj.id}/members", headers=_auth(owner))
    assert r_pm.status_code == 200, r_pm.text
    by_user = {m["user_id"]: m for m in r_pm.json()}
    assert by_user[str(dev.id)]["active_task_count"] == 1
    assert by_user[str(dev.id)]["completed_task_count"] == 1
    assert by_user[str(owner.id)]["active_task_count"] == 1
    assert by_user[str(owner.id)]["completed_task_count"] == 1

    r_wm = api_client.get(f"/api/v1/workspaces/{ws.id}/members", headers=_auth(owner))
    assert r_wm.status_code == 200, r_wm.text
    ws_by_user = {m["user_id"]: m for m in r_wm.json()}
    assert ws_by_user[str(dev.id)]["active_task_count"] == 1


def test_sprint_burndown_uses_real_historical_completion_dates(api_client, analytics_env):
    owner = analytics_env["owner"]
    s2 = analytics_env["s2"]

    r = api_client.get(f"/api/v1/sprints/{s2.id}/progress", headers=_auth(owner))
    assert r.status_code == 200, r.text
    burndown = r.json()["burndown"]
    elapsed = [pt["actual_remaining"] for pt in burndown if pt["actual_remaining"] is not None]
    # Day 0 (5 days ago) had 10.0 remaining; today has 6.0 remaining -> NOT a flat constant!
    assert elapsed[0] == 10.0
    assert elapsed[-1] == 6.0
    assert len(set(elapsed)) >= 2


def test_project_reports_endpoint_ranges_velocity_burnup_and_workload(
    api_client, analytics_env
):
    owner = analytics_env["owner"]
    dev = analytics_env["dev"]
    proj = analytics_env["proj"]

    for rng in ("7d", "30d", "current_sprint"):
        r = api_client.get(
            f"/api/v1/projects/{proj.id}/reports?range={rng}",
            headers=_auth(owner),
        )
        assert r.status_code == 200, r.text
        data = r.json()
        assert data["range"] == rng
        assert len(data["burndown"]) > 0
        assert len(data["burnup"]) > 0
        assert len(data["velocity"]) == 2

    # Check specific numbers for current_sprint
    r_cs = api_client.get(
        f"/api/v1/projects/{proj.id}/reports?range=current_sprint",
        headers=_auth(owner),
    )
    body = r_cs.json()
    assert body["summary"]["overdue_issues"] == 1
    vel_by_name = {v["sprint_name"]: v for v in body["velocity"]}
    assert vel_by_name["Sprint 1"]["committed_points"] == 8.0
    assert vel_by_name["Sprint 1"]["completed_points"] == 5.0
    assert vel_by_name["Sprint 2"]["committed_points"] == 10.0
    assert vel_by_name["Sprint 2"]["completed_points"] == 4.0

    wl_by_user = {w["user_id"]: w for w in body["workload"]}
    assert wl_by_user[str(dev.id)]["in_progress_count"] == 1
    assert wl_by_user[str(dev.id)]["done_count"] == 1
    assert wl_by_user[str(dev.id)]["overdue_count"] == 1
