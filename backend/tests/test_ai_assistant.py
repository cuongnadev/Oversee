import uuid
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.security import create_access_token, hash_password
from app.db.session import get_db
from app.main import app
from app.models import (
    Activity,
    Document,
    Issue,
    IssueLink,
    IssueLinkType,
    IssuePriority,
    IssueStatus,
    IssueType,
    Project,
    ProjectMember,
    RoleType,
    Sprint,
    SprintStatus,
    User,
    Workspace,
    WorkspaceMember,
)


@pytest.fixture
def client(db_session):
    def override_get_db():
        yield db_session

    app.dependency_overrides[get_db] = override_get_db
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


def _auth_header(user_id: uuid.UUID) -> dict[str, str]:
    token = create_access_token(user_id)
    return {"Authorization": f"Bearer {token}"}


def _seed_ai_project(db_session):
    owner = User(
        email="ai_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Alice Owner",
    )
    viewer = User(
        email="ai_viewer@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Bob Viewer",
    )
    outsider = User(
        email="ai_outsider@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Eve Outsider",
    )
    db_session.add_all([owner, viewer, outsider])
    db_session.flush()

    ws = Workspace(name="AI Workspace", slug="ai-workspace", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()

    db_session.add_all(
        [
            WorkspaceMember(workspace_id=ws.id, user_id=owner.id, role=RoleType.OWNER),
            WorkspaceMember(workspace_id=ws.id, user_id=viewer.id, role=RoleType.VIEWER),
        ]
    )

    proj = Project(
        name="Oversee AI",
        key="OVS",
        description="Central project management platform",
        workspace_id=ws.id,
    )
    db_session.add(proj)
    db_session.flush()

    db_session.add_all(
        [
            ProjectMember(project_id=proj.id, user_id=owner.id, role=RoleType.OWNER),
            ProjectMember(project_id=proj.id, user_id=viewer.id, role=RoleType.VIEWER),
        ]
    )

    now = datetime.now(UTC)
    sprint = Sprint(
        project_id=proj.id,
        name="Sprint 4 - Delivery",
        goal="Ship AI Assistant and stabilize auth",
        start_date=now - timedelta(days=5),
        end_date=now + timedelta(days=5),
        status=SprintStatus.ACTIVE,
        capacity=20.0,
    )
    db_session.add(sprint)
    db_session.flush()

    stale_time = now - timedelta(days=5)
    issue_blocker = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Fix OAuth token refresh race condition",
        description="Detailed bug description with logs.\n\n## Acceptance Criteria\n- [ ] Token rotates once",
        type=IssueType.BUG,
        status=IssueStatus.IN_PROGRESS,
        priority=IssuePriority.URGENT,
        label="Backend",
        reporter_id=owner.id,
        assignee_id=owner.id,
        sprint_id=sprint.id,
        estimate=5.0,
    )
    issue_blocker.updated_at = stale_time

    issue_done = Issue(
        project_id=proj.id,
        issue_number=2,
        title="Setup PostgreSQL connection pooling",
        description="Configure SQLAlchemy engine pool.\n\n## Acceptance Criteria\n- [x] Pool works",
        type=IssueType.TASK,
        status=IssueStatus.DONE,
        priority=IssuePriority.MEDIUM,
        label="Backend",
        reporter_id=owner.id,
        assignee_id=owner.id,
        sprint_id=sprint.id,
        estimate=3.0,
    )

    issue_backlog_needs_ac = Issue(
        project_id=proj.id,
        issue_number=3,
        title="Add CSV export for sprint velocity report",
        description="Users want to export weekly sprint velocity metrics into CSV format for stakeholder decks.",
        type=IssueType.STORY,
        status=IssueStatus.BACKLOG,
        priority=IssuePriority.HIGH,
        label="Frontend",
        reporter_id=owner.id,
        estimate=5.0,
    )

    issue_backlog_sparse = Issue(
        project_id=proj.id,
        issue_number=4,
        title="Improve keyboard shortcut accessibility",
        description=None,
        type=IssueType.TASK,
        status=IssueStatus.BACKLOG,
        priority=IssuePriority.MEDIUM,
        label=None,
        reporter_id=owner.id,
        estimate=None,
    )

    db_session.add_all(
        [issue_blocker, issue_done, issue_backlog_needs_ac, issue_backlog_sparse]
    )
    db_session.flush()

    db_session.add(
        IssueLink(
            issue_id=issue_blocker.id,
            target_issue_id=issue_backlog_needs_ac.id,
            link_type=IssueLinkType.BLOCKS,
            created_by=owner.id,
        )
    )
    db_session.add(
        Activity(
            issue_id=issue_blocker.id,
            actor_id=owner.id,
            action="status_changed",
            old_value="todo",
            new_value="in_progress",
        )
    )
    db_session.add(
        Document(
            project_id=proj.id,
            title="Architecture RFC",
            content="FastAPI backend with PostgreSQL and Flutter Riverpod frontend.",
            author_id=owner.id,
        )
    )
    db_session.commit()

    return {
        "owner": owner,
        "viewer": viewer,
        "outsider": outsider,
        "project": proj,
        "sprint": sprint,
        "issues": [
            issue_blocker,
            issue_done,
            issue_backlog_needs_ac,
            issue_backlog_sparse,
        ],
    }


def test_ai_base_url_validation():
    s = Settings(
        secret_key="a" * 32,
        ai_base_url="http://localhost:11434/v1/",
    )
    assert s.ai_base_url == "http://localhost:11434/v1"

    with pytest.raises(ValueError, match="http:// or https://"):
        Settings(secret_key="a" * 32, ai_base_url="ftp://localhost:11434/v1")


def test_ai_endpoints_rbac(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id

    # Force deterministic mode so no real network call is attempted
    monkeypatch.setattr("app.services.ai.OpenAICompatibleClient.is_reachable", lambda self: False)

    # Unauthenticated -> 401
    res = client.get(f"/api/v1/projects/{project_id}/ai/status")
    assert res.status_code == 401

    # Outsider -> 404
    res = client.get(
        f"/api/v1/projects/{project_id}/ai/status",
        headers=_auth_header(data["outsider"].id),
    )
    assert res.status_code == 404

    # Viewer -> 200 (read-only access to AI endpoints)
    res = client.get(
        f"/api/v1/projects/{project_id}/ai/status",
        headers=_auth_header(data["viewer"].id),
    )
    assert res.status_code == 200
    body = res.json()
    assert body["active_sprint_name"] == "Sprint 4 - Delivery"
    assert body["open_issues_count"] == 3
    assert body["blocker_count"] == 2  # OVS-1 (urgent) + OVS-3 (high)
    assert body["stale_count"] == 1  # OVS-1 in_progress 5 days
    assert body["unestimated_backlog_count"] == 1  # OVS-4


def test_ai_chat_llm_mode_filters_hallucinated_issue_keys(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id

    def fake_chat(self, messages, *, temperature=0.2):
        return (
            "Top blocker is OVS-1 (stale for 5 days). Also ignore phantom OVS-999.",
            "llama3.2",
        )

    monkeypatch.setattr("app.services.ai.OpenAICompatibleClient.chat", fake_chat)

    res = client.post(
        f"/api/v1/projects/{project_id}/ai/chat",
        headers=_auth_header(data["owner"].id),
        json={"message": "What is blocking the sprint?", "history": [], "locale": "en"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["mode"] == "llm"
    assert body["model"] == "llama3.2"
    assert body["fallback_reason"] is None
    keys = [ref["issue_key"] for ref in body["referenced_issues"]]
    assert keys == ["OVS-1"]


def test_ai_chat_fallback_on_provider_error_en_and_vi(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id

    def raise_connect_error(self, messages, *, temperature=0.2):
        raise httpx.ConnectError("Connection refused")

    monkeypatch.setattr("app.services.ai.OpenAICompatibleClient.chat", raise_connect_error)

    res_en = client.post(
        f"/api/v1/projects/{project_id}/ai/chat",
        headers=_auth_header(data["owner"].id),
        json={"message": "Summarize sprint risk and blockers", "locale": "en"},
    )
    assert res_en.status_code == 200
    body_en = res_en.json()
    assert body_en["mode"] == "fallback"
    assert body_en["fallback_reason"]
    assert "OVS-1" in body_en["reply"]
    assert any(ref["issue_key"] == "OVS-1" for ref in body_en["referenced_issues"])

    res_vi = client.post(
        f"/api/v1/projects/{project_id}/ai/chat",
        headers=_auth_header(data["viewer"].id),
        json={"message": "Tóm tắt standup hôm nay", "locale": "vi"},
    )
    assert res_vi.status_code == 200
    body_vi = res_vi.json()
    assert body_vi["mode"] == "fallback"
    assert "Sprint 4 - Delivery" in body_vi["reply"]


def test_ai_triage_normalizes_subtask_and_validates_sprint(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id
    sprint_id = str(data["sprint"].id)

    def fake_triage_llm(self, messages, *, temperature=0.2):
        return (
            """```json
            {
              "summary": "Parsed 2 actionable items",
              "proposals": [
                {
                  "title": "Fix mobile drawer overflow",
                  "description": "Drawer clips on 360px screens.\\n\\n## Acceptance Criteria\\n- [ ] Fits 360px viewport",
                  "type": "subtask",
                  "priority": "urgent",
                  "label": "Frontend",
                  "estimate": 2,
                  "rationale": "UI regression on small screens"
                },
                {
                  "title": "Add rate limiting to login endpoint",
                  "description": "Prevent brute-force attempts.",
                  "type": "task",
                  "priority": "critical",
                  "label": "Backend",
                  "estimate": 3,
                  "rationale": "Security hardening"
                }
              ]
            }
            ```""",
            "llama3.2",
        )

    monkeypatch.setattr("app.services.ai.OpenAICompatibleClient.chat", fake_triage_llm)

    res = client.post(
        f"/api/v1/projects/{project_id}/ai/triage",
        headers=_auth_header(data["owner"].id),
        json={
            "raw_text": "- Fix mobile drawer overflow\n- Add rate limiting to login",
            "sprint_id": sprint_id,
            "locale": "en",
        },
    )
    assert res.status_code == 200
    body = res.json()
    assert body["mode"] == "llm"
    assert len(body["proposals"]) == 2
    # "subtask" must normalize to "task" so Approve & Create never hits HTTP 400
    assert body["proposals"][0]["type"] == "task"
    assert body["proposals"][0]["sprint_id"] == sprint_id
    # Unknown priority ("critical") normalizes to "medium" or "high"/"urgent" safely
    assert body["proposals"][1]["priority"] in {"lowest", "low", "medium", "high", "urgent"}

    # Invalid sprint_id not belonging to project -> 400
    bad = client.post(
        f"/api/v1/projects/{project_id}/ai/triage",
        headers=_auth_header(data["owner"].id),
        json={
            "raw_text": "Create a test issue",
            "sprint_id": str(uuid.uuid4()),
            "locale": "en",
        },
    )
    assert bad.status_code == 400


def test_ai_triage_malformed_json_falls_back(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id

    monkeypatch.setattr(
        "app.services.ai.OpenAICompatibleClient.chat",
        lambda self, messages, *, temperature=0.2: ("Sorry, not valid JSON!", "llama3.2"),
    )

    res = client.post(
        f"/api/v1/projects/{project_id}/ai/triage",
        headers=_auth_header(data["owner"].id),
        json={
            "raw_text": "- Urgent: fix login crash on Safari\n- Add dark mode export button",
            "locale": "en",
        },
    )
    assert res.status_code == 200
    body = res.json()
    assert body["mode"] == "fallback"
    assert len(body["proposals"]) == 2
    assert body["proposals"][0]["type"] == "bug"
    assert body["proposals"][0]["priority"] == "urgent"
    assert "Acceptance Criteria" in body["proposals"][0]["description"]


def test_ai_backlog_audit_is_non_destructive(client, db_session, monkeypatch):
    data = _seed_ai_project(db_session)
    project_id = data["project"].id

    monkeypatch.setattr(
        "app.services.ai.OpenAICompatibleClient.chat",
        lambda self, messages, *, temperature=0.2: (_ for _ in ()).throw(
            httpx.ConnectError("offline")
        ),
    )

    res = client.post(
        f"/api/v1/projects/{project_id}/ai/backlog-audit",
        headers=_auth_header(data["owner"].id),
        json={"max_items": 8, "locale": "en"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["mode"] == "fallback"
    by_key = {item["issue_key"]: item for item in body["suggestions"]}

    # OVS-3 has a valid description, estimate=5.0, label="Frontend" — only missing AC
    assert "OVS-3" in by_key
    ovs3 = by_key["OVS-3"]
    assert ovs3["gaps"] == ["missing_acceptance_criteria"]
    assert "export weekly sprint velocity metrics" in (ovs3["current_description"] or "")
    # Full replacement preserves original text + appends Acceptance Criteria
    assert "export weekly sprint velocity metrics" in (ovs3["suggested_description"] or "")
    assert "Acceptance Criteria" in (ovs3["suggested_description"] or "")
    # Non-gap fields remain None so sparse PATCH won't overwrite them
    assert ovs3["suggested_estimate"] is None
    assert ovs3["suggested_label"] is None
    assert ovs3["suggested_priority"] is None

    # OVS-4 has missing description, missing AC, missing estimate, missing label
    assert "OVS-4" in by_key
    ovs4 = by_key["OVS-4"]
    assert set(ovs4["gaps"]) == {
        "missing_description",
        "missing_acceptance_criteria",
        "missing_estimate",
        "missing_label",
    }
    assert ovs4["suggested_description"] is not None
    assert ovs4["suggested_estimate"] is not None
    assert ovs4["suggested_label"] is not None
    assert ovs4["suggested_priority"] is None
