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
    Project,
    ProjectMember,
    RoleType,
    Sprint,
    SprintStatus,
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
def roadmap_env(db_session):
    owner = User(
        email="rm_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Roadmap Owner",
    )
    db_session.add(owner)
    db_session.flush()

    ws = Workspace(name="RM WS", slug="rm-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()
    db_session.add(
        WorkspaceMember(workspace_id=ws.id, user_id=owner.id, role=RoleType.OWNER)
    )

    proj = Project(name="Roadmap Proj", key="RMP", workspace_id=ws.id)
    db_session.add(proj)
    db_session.flush()
    db_session.add(
        ProjectMember(project_id=proj.id, user_id=owner.id, role=RoleType.OWNER)
    )

    now = datetime.now(UTC)
    sprint = Sprint(
        project_id=proj.id,
        name="Sprint 1",
        start_date=now,
        end_date=now + timedelta(days=14),
        status=SprintStatus.ACTIVE,
    )
    db_session.add(sprint)
    db_session.commit()
    return {"owner": owner, "ws": ws, "proj": proj, "sprint": sprint}


def test_alembic_initiatives_milestones_migration_upgrade_downgrade(tmp_path):
    db_file = tmp_path / "alembic_roadmap.sqlite3"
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
        assert {"initiatives", "milestones"} <= tables
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "initiative_id" in issue_cols
    finally:
        engine.dispose()

    run_alembic("downgrade", "d4e5f6a7b8c9")
    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert not ({"initiatives", "milestones"} & tables)
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "initiative_id" not in issue_cols
    finally:
        engine.dispose()

    run_alembic("upgrade", "head")


def test_initiatives_hierarchy_auto_progress_and_zero_child_safety(
    api_client, roadmap_env
):
    owner = roadmap_env["owner"]
    proj = roadmap_env["proj"]
    now = datetime.now(UTC)

    # 1. Create Initiative
    r_init = api_client.post(
        f"/api/v1/projects/{proj.id}/initiatives",
        headers=_auth(owner),
        json={
            "name": "Q4 Platform Reliability",
            "description": "Zero-downtime deploys and observability",
            "status": "in_progress",
            "target_date": (now + timedelta(days=45)).isoformat(),
        },
    )
    assert r_init.status_code == 201, r_init.text
    init_id = r_init.json()["id"]

    # 2. Empty initiative has 0% progress safely
    r_empty = api_client.get(
        f"/api/v1/projects/{proj.id}/initiatives/hierarchy",
        headers=_auth(owner),
    )
    assert r_empty.status_code == 200, r_empty.text
    assert r_empty.json()["initiatives"][0]["progress_percentage"] == 0.0

    # 3. Create Epic linked to Initiative + standalone unassigned Epic
    r_epic1 = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Telemetry Pipeline",
            "type": "epic",
            "status": "in_progress",
            "initiative_id": init_id,
            "start_date": now.isoformat(),
            "end_date": (now + timedelta(days=20)).isoformat(),
        },
    )
    assert r_epic1.status_code == 201, r_epic1.text
    epic1_id = r_epic1.json()["id"]

    r_epic2 = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Standalone UX Polish",
            "type": "epic",
            "status": "todo",
        },
    )
    assert r_epic2.status_code == 201, r_epic2.text

    # 4. Add 2 child tasks under epic1: 1 done, 1 todo -> 50% progress
    r_c1 = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Add OpenTelemetry exporter",
            "type": "task",
            "status": "done",
            "parent_id": epic1_id,
            "estimate": 5.0,
        },
    )
    assert r_c1.status_code == 201, r_c1.text

    r_c2 = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Create SLO alerts",
            "type": "task",
            "status": "todo",
            "parent_id": epic1_id,
            "estimate": 3.0,
        },
    )
    assert r_c2.status_code == 201, r_c2.text

    # 5. Soft-deleted child should not affect progress
    r_c3 = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Obsolete task",
            "type": "task",
            "status": "todo",
            "parent_id": epic1_id,
        },
    )
    assert r_c3.status_code == 201
    api_client.delete(f"/api/v1/issues/{r_c3.json()['id']}", headers=_auth(owner))

    # 6. Check hierarchy progress rollup
    r_tree = api_client.get(
        f"/api/v1/projects/{proj.id}/initiatives/hierarchy",
        headers=_auth(owner),
    )
    assert r_tree.status_code == 200, r_tree.text
    body = r_tree.json()
    assert len(body["initiatives"]) == 1
    init_node = body["initiatives"][0]
    assert init_node["total_issues"] == 2
    assert init_node["completed_issues"] == 1
    assert init_node["progress_percentage"] == 50.0
    assert len(init_node["epics"]) == 1
    assert init_node["epics"][0]["progress_percentage"] == 50.0
    assert len(init_node["epics"][0]["children"]) == 2
    assert len(body["unassigned_epics"]) == 1
    assert body["unassigned_epics"][0]["progress_percentage"] == 0.0

    # 7. Patch & Delete initiative
    r_patch = api_client.patch(
        f"/api/v1/initiatives/{init_id}",
        headers=_auth(owner),
        json={"name": "Q4 Platform Reliability v2"},
    )
    assert r_patch.status_code == 200
    assert r_patch.json()["name"] == "Q4 Platform Reliability v2"

    r_del = api_client.delete(f"/api/v1/initiatives/{init_id}", headers=_auth(owner))
    assert r_del.status_code == 204


def test_milestones_crud_and_roadmap_aggregation(api_client, roadmap_env):
    owner = roadmap_env["owner"]
    proj = roadmap_env["proj"]
    now = datetime.now(UTC)

    r_epic = api_client.post(
        f"/api/v1/projects/{proj.id}/issues",
        headers=_auth(owner),
        json={
            "title": "Public Beta Launch",
            "type": "epic",
            "status": "in_progress",
            "start_date": now.isoformat(),
            "end_date": (now + timedelta(days=30)).isoformat(),
        },
    )
    assert r_epic.status_code == 201
    epic_id = r_epic.json()["id"]

    r_ms = api_client.post(
        f"/api/v1/projects/{proj.id}/milestones",
        headers=_auth(owner),
        json={
            "name": "Beta Freeze",
            "description": "Code freeze before public release",
            "target_date": (now + timedelta(days=25)).isoformat(),
            "status": "planned",
            "epic_id": epic_id,
        },
    )
    assert r_ms.status_code == 201, r_ms.text
    ms_id = r_ms.json()["id"]

    r_roadmap = api_client.get(
        f"/api/v1/projects/{proj.id}/roadmap",
        headers=_auth(owner),
    )
    assert r_roadmap.status_code == 200, r_roadmap.text
    rm = r_roadmap.json()
    assert len(rm["epics"]) == 1
    assert len(rm["milestones"]) == 1
    assert rm["milestones"][0]["name"] == "Beta Freeze"
    assert len(rm["sprints"]) == 1

    # Patch milestone target_date & status
    r_ms_patch = api_client.patch(
        f"/api/v1/milestones/{ms_id}",
        headers=_auth(owner),
        json={"status": "reached", "target_date": (now + timedelta(days=27)).isoformat()},
    )
    assert r_ms_patch.status_code == 200
    assert r_ms_patch.json()["status"] == "reached"

    r_ms_del = api_client.delete(f"/api/v1/milestones/{ms_id}", headers=_auth(owner))
    assert r_ms_del.status_code == 204
