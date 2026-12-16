import uuid
from datetime import UTC, date, datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from app.core.security import create_access_token, hash_password
from app.db.session import get_db
from app.main import app
from app.models import (
    Activity,
    Issue,
    IssueLink,
    IssueLinkType,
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
from app.services.auto_schedule import (
    AutoScheduleMode,
    SchedulableTask,
    compute_auto_schedule,
)


def _dt(year: int, month: int, day: int) -> datetime:
    return datetime(year, month, day, tzinfo=UTC)


def _task(
    *,
    number: int,
    title: str | None = None,
    priority: IssuePriority = IssuePriority.MEDIUM,
    status: IssueStatus = IssueStatus.TODO,
    estimate: float | None = 4.0,
    assignee_id: uuid.UUID | None = None,
    assignee_name: str | None = None,
    start_date: datetime | None = None,
    end_date: datetime | None = None,
    backlog_rank: float = 0.0,
) -> SchedulableTask:
    return SchedulableTask(
        id=uuid.uuid4(),
        issue_number=number,
        title=title or f"Task {number}",
        priority=priority,
        status=status,
        estimate=estimate,
        assignee_id=assignee_id,
        assignee_name=assignee_name,
        start_date=start_date,
        end_date=end_date,
        backlog_rank=backlog_rank,
    )


class TestComputeAutoSchedule:
    def test_weekend_skipping_and_friday_spillover(self) -> None:
        alice = uuid.uuid4()
        # Anchor on Saturday 2026-12-19 shifts to Monday 2026-12-21
        t_sat = _task(number=1, estimate=4.0, assignee_id=alice, assignee_name="Alice")
        sat_result = compute_auto_schedule(
            tasks=[t_sat],
            dependencies=[],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 19),
            project_key="OVS",
        )
        assert sat_result.anchor_date == date(2026, 12, 21)
        assert len(sat_result.changes) == 1
        assert sat_result.changes[0].new_start_date.date() == date(2026, 12, 21)
        assert sat_result.changes[0].new_end_date.date() == date(2026, 12, 21)

        # 12h task starting Friday 2026-12-18 consumes 8h Fri + 4h Mon (skips Sat/Sun)
        t_big = _task(
            number=2,
            priority=IssuePriority.URGENT,
            estimate=12.0,
            assignee_id=alice,
            assignee_name="Alice",
        )
        t_follow = _task(
            number=3,
            priority=IssuePriority.HIGH,
            estimate=4.0,
            assignee_id=alice,
            assignee_name="Alice",
        )
        fri_result = compute_auto_schedule(
            tasks=[t_big, t_follow],
            dependencies=[],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 18),
            project_key="OVS",
        )
        by_id = {c.issue_id: c for c in fri_result.changes}
        assert by_id[t_big.id].new_start_date.date() == date(2026, 12, 18)
        assert by_id[t_big.id].new_end_date.date() == date(2026, 12, 21)
        # Remaining 4h on Monday fits t_follow on the same Monday
        assert by_id[t_follow.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_follow.id].new_end_date.date() == date(2026, 12, 21)

    def test_priority_ordering_and_8h_daily_capacity(self) -> None:
        alice = uuid.uuid4()
        t_low = _task(
            number=1,
            priority=IssuePriority.LOW,
            estimate=None,  # defaults to 4h
            assignee_id=alice,
            assignee_name="Alice",
        )
        t_urgent = _task(
            number=2,
            priority=IssuePriority.URGENT,
            estimate=0.0,  # <= 0 defaults to 4h
            assignee_id=alice,
            assignee_name="Alice",
        )
        t_high = _task(
            number=3,
            priority=IssuePriority.HIGH,
            estimate=4.0,
            assignee_id=alice,
            assignee_name="Alice",
        )

        result = compute_auto_schedule(
            tasks=[t_low, t_urgent, t_high],
            dependencies=[],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),  # Monday
            project_key="OVS",
        )

        by_id = {c.issue_id: c for c in result.changes}
        assert by_id[t_urgent.id].estimated_hours == 4.0
        assert by_id[t_low.id].estimated_hours == 4.0
        assert by_id[t_urgent.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_high.id].new_start_date.date() == date(2026, 12, 21)
        # Alice already has 8h on Monday -> Low spills to Tuesday
        assert by_id[t_low.id].new_start_date.date() == date(2026, 12, 22)
        assert by_id[t_low.id].new_end_date.date() == date(2026, 12, 22)

    def test_dependency_blocked_by_starts_after_prerequisite_ends(self) -> None:
        alice = uuid.uuid4()
        bob = uuid.uuid4()
        t_prereq = _task(
            number=1,
            priority=IssuePriority.LOW,
            estimate=8.0,
            assignee_id=alice,
            assignee_name="Alice",
        )
        t_dependent = _task(
            number=2,
            priority=IssuePriority.URGENT,
            estimate=4.0,
            assignee_id=bob,
            assignee_name="Bob",
        )
        t_done = _task(
            number=3,
            priority=IssuePriority.LOW,
            status=IssueStatus.DONE,
            estimate=8.0,
            assignee_id=alice,
            start_date=_dt(2026, 12, 25),
            end_date=_dt(2026, 12, 25),
        )
        t_after_done = _task(
            number=4,
            priority=IssuePriority.HIGH,
            estimate=4.0,
            assignee_id=bob,
            assignee_name="Bob",
        )

        result = compute_auto_schedule(
            tasks=[t_prereq, t_dependent, t_done, t_after_done],
            dependencies=[
                (t_prereq.id, t_dependent.id),
                (t_done.id, t_after_done.id),
            ],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),  # Monday
            project_key="OVS",
        )

        by_id = {c.issue_id: c for c in result.changes}
        # Prereq runs Mon 2026-12-21, Dependent starts strictly after on Tue 2026-12-22
        assert by_id[t_prereq.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_prereq.id].new_end_date.date() == date(2026, 12, 21)
        assert by_id[t_dependent.id].new_start_date.date() == date(2026, 12, 22)
        assert by_id[t_dependent.id].new_end_date.date() == date(2026, 12, 22)
        # DONE prerequisite does not delay t_after_done
        assert by_id[t_after_done.id].new_start_date.date() == date(2026, 12, 21)
        assert t_done.id not in by_id

    def test_unscheduled_only_preserves_existing_and_reserves_capacity(self) -> None:
        alice = uuid.uuid4()
        bob = uuid.uuid4()
        t_fixed = _task(
            number=1,
            priority=IssuePriority.MEDIUM,
            estimate=8.0,
            assignee_id=alice,
            assignee_name="Alice",
            start_date=_dt(2026, 12, 21),
            end_date=_dt(2026, 12, 21),
        )
        t_alice_new = _task(
            number=2,
            priority=IssuePriority.URGENT,
            estimate=4.0,
            assignee_id=alice,
            assignee_name="Alice",
        )
        t_bob_blocked = _task(
            number=3,
            priority=IssuePriority.URGENT,
            estimate=4.0,
            assignee_id=bob,
            assignee_name="Bob",
        )

        result = compute_auto_schedule(
            tasks=[t_fixed, t_alice_new, t_bob_blocked],
            dependencies=[(t_fixed.id, t_bob_blocked.id)],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),
            project_key="OVS",
        )

        by_id = {c.issue_id: c for c in result.changes}
        assert t_fixed.id not in by_id
        assert result.skipped_count == 1
        # Alice's Monday is full from t_fixed -> t_alice_new starts Tuesday
        assert by_id[t_alice_new.id].new_start_date.date() == date(2026, 12, 22)
        # Bob's task is blocked by t_fixed (ends Monday) -> starts Tuesday
        assert by_id[t_bob_blocked.id].new_start_date.date() == date(2026, 12, 22)

    def test_reschedule_incomplete_reschedules_all_non_terminal_and_skips_done_canceled(
        self,
    ) -> None:
        alice = uuid.uuid4()
        t_todo = _task(
            number=1,
            priority=IssuePriority.HIGH,
            status=IssueStatus.TODO,
            estimate=8.0,
            assignee_id=alice,
            start_date=_dt(2026, 12, 28),
            end_date=_dt(2026, 12, 28),
        )
        t_in_prog = _task(
            number=2,
            priority=IssuePriority.MEDIUM,
            status=IssueStatus.IN_PROGRESS,
            estimate=4.0,
            assignee_id=alice,
            start_date=_dt(2026, 12, 29),
            end_date=_dt(2026, 12, 29),
        )
        t_done = _task(
            number=3,
            status=IssueStatus.DONE,
            estimate=8.0,
            assignee_id=alice,
            start_date=_dt(2026, 12, 21),
            end_date=_dt(2026, 12, 21),
        )
        t_canceled = _task(
            number=4,
            status=IssueStatus.CANCELED,
            estimate=8.0,
            assignee_id=alice,
        )

        result = compute_auto_schedule(
            tasks=[t_todo, t_in_prog, t_done, t_canceled],
            dependencies=[],
            mode=AutoScheduleMode.RESCHEDULE_INCOMPLETE,
            anchor_date=date(2026, 12, 21),
            project_key="OVS",
        )

        by_id = {c.issue_id: c for c in result.changes}
        assert set(by_id.keys()) == {t_todo.id, t_in_prog.id}
        assert result.skipped_count == 2
        assert by_id[t_todo.id].old_start_date == _dt(2026, 12, 28)
        assert by_id[t_todo.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_in_prog.id].new_start_date.date() == date(2026, 12, 22)

    def test_circular_dependency_two_node_and_three_node_with_tail_terminates(
        self,
    ) -> None:
        alice = uuid.uuid4()
        # 2-node cycle: A <-> B
        t_a = _task(number=1, priority=IssuePriority.URGENT, estimate=8.0, assignee_id=alice)
        t_b = _task(number=2, priority=IssuePriority.LOW, estimate=8.0, assignee_id=alice)

        two_res = compute_auto_schedule(
            tasks=[t_a, t_b],
            dependencies=[(t_a.id, t_b.id), (t_b.id, t_a.id)],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),
            project_key="OVS",
        )
        assert len(two_res.changes) == 2
        assert len(two_res.circular_dependencies) >= 1
        cycle_keys = two_res.circular_dependencies[0].issue_keys
        assert "OVS-1" in cycle_keys and "OVS-2" in cycle_keys
        # Deterministic break picks higher priority (OVS-1) first
        by_id = {c.issue_id: c for c in two_res.changes}
        assert by_id[t_a.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_b.id].new_start_date.date() == date(2026, 12, 22)

        # 3-node cycle C -> D -> E -> C with downstream tail E -> F
        bob = uuid.uuid4()
        t_c = _task(number=10, priority=IssuePriority.HIGH, estimate=8.0, assignee_id=bob)
        t_d = _task(number=11, priority=IssuePriority.MEDIUM, estimate=8.0, assignee_id=bob)
        t_e = _task(number=12, priority=IssuePriority.LOW, estimate=8.0, assignee_id=bob)
        t_f = _task(number=13, priority=IssuePriority.URGENT, estimate=4.0, assignee_id=bob)

        three_res = compute_auto_schedule(
            tasks=[t_c, t_d, t_e, t_f],
            dependencies=[
                (t_c.id, t_d.id),
                (t_d.id, t_e.id),
                (t_e.id, t_c.id),
                (t_e.id, t_f.id),
            ],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),
            project_key="OVS",
        )
        assert len(three_res.changes) == 4
        assert len(three_res.circular_dependencies) >= 1
        three_by_id = {c.issue_id: c for c in three_res.changes}
        # Tail F still starts after E ends
        assert three_by_id[t_f.id].new_start_date > three_by_id[t_e.id].new_end_date

    def test_different_assignees_schedule_in_parallel(self) -> None:
        alice = uuid.uuid4()
        bob = uuid.uuid4()
        t_alice = _task(number=1, estimate=8.0, assignee_id=alice, assignee_name="Alice")
        t_bob = _task(number=2, estimate=8.0, assignee_id=bob, assignee_name="Bob")

        result = compute_auto_schedule(
            tasks=[t_alice, t_bob],
            dependencies=[],
            mode=AutoScheduleMode.UNSCHEDULED_ONLY,
            anchor_date=date(2026, 12, 21),
            project_key="OVS",
        )

        by_id = {c.issue_id: c for c in result.changes}
        assert by_id[t_alice.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_alice.id].new_end_date.date() == date(2026, 12, 21)
        assert by_id[t_bob.id].new_start_date.date() == date(2026, 12, 21)
        assert by_id[t_bob.id].new_end_date.date() == date(2026, 12, 21)


def _auth(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(subject=str(user.id))}"}


@pytest.fixture
def api_client(db_session):
    app.dependency_overrides[get_db] = lambda: db_session
    with TestClient(app) as client:
        yield client
    app.dependency_overrides.clear()


@pytest.fixture
def schedule_env(db_session):
    owner = User(
        email="sched_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Alice Owner",
    )
    dev = User(
        email="sched_dev@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Bob Dev",
    )
    viewer = User(
        email="sched_viewer@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Vicky Viewer",
    )
    outsider = User(
        email="sched_outsider@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Oscar Outsider",
    )
    db_session.add_all([owner, dev, viewer, outsider])
    db_session.flush()

    ws = Workspace(name="Sched WS", slug="sched-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()
    db_session.add_all(
        [
            WorkspaceMember(workspace_id=ws.id, user_id=owner.id, role=RoleType.OWNER),
            WorkspaceMember(workspace_id=ws.id, user_id=dev.id, role=RoleType.MEMBER),
            WorkspaceMember(workspace_id=ws.id, user_id=viewer.id, role=RoleType.VIEWER),
        ]
    )

    proj = Project(name="Sched Proj", key="SCH", workspace_id=ws.id)
    other_proj = Project(name="Other Proj", key="OTH", workspace_id=ws.id)
    db_session.add_all([proj, other_proj])
    db_session.flush()
    db_session.add_all(
        [
            ProjectMember(project_id=proj.id, user_id=owner.id, role=RoleType.OWNER),
            ProjectMember(project_id=proj.id, user_id=dev.id, role=RoleType.MEMBER),
            ProjectMember(project_id=proj.id, user_id=viewer.id, role=RoleType.VIEWER),
            ProjectMember(project_id=other_proj.id, user_id=owner.id, role=RoleType.OWNER),
        ]
    )

    # Future Monday sprint anchor (>= today)
    today = datetime.now(UTC).date()
    days_until_next_monday = (7 - today.weekday()) % 7
    if days_until_next_monday == 0:
        days_until_next_monday = 7
    sprint_monday = today + timedelta(days=days_until_next_monday)

    active_sprint = Sprint(
        project_id=proj.id,
        name="Active Sprint",
        start_date=datetime(
            sprint_monday.year, sprint_monday.month, sprint_monday.day, tzinfo=UTC
        ),
        end_date=datetime(
            sprint_monday.year, sprint_monday.month, sprint_monday.day, tzinfo=UTC
        )
        + timedelta(days=14),
        status=SprintStatus.ACTIVE,
    )
    db_session.add(active_sprint)
    db_session.flush()

    i1 = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Backend API",
        priority=IssuePriority.LOW,
        status=IssueStatus.TODO,
        estimate=8.0,
        reporter_id=owner.id,
        assignee_id=owner.id,
        sprint_id=active_sprint.id,
    )
    i2 = Issue(
        project_id=proj.id,
        issue_number=2,
        title="Frontend Integration",
        priority=IssuePriority.URGENT,
        status=IssueStatus.TODO,
        estimate=4.0,
        reporter_id=owner.id,
        assignee_id=dev.id,
        sprint_id=active_sprint.id,
    )
    i3 = Issue(
        project_id=proj.id,
        issue_number=3,
        title="QA Verification",
        priority=IssuePriority.HIGH,
        status=IssueStatus.TODO,
        estimate=None,
        reporter_id=owner.id,
        assignee_id=dev.id,
        sprint_id=active_sprint.id,
    )
    other_issue = Issue(
        project_id=other_proj.id,
        issue_number=1,
        title="Foreign Task",
        priority=IssuePriority.MEDIUM,
        status=IssueStatus.TODO,
        reporter_id=owner.id,
    )
    db_session.add_all([i1, i2, i3, other_issue])
    db_session.flush()

    # i1 BLOCKS i2, and i3 BLOCKED_BY i2 (tests both link_type directions)
    db_session.add_all(
        [
            IssueLink(
                issue_id=i1.id,
                target_issue_id=i2.id,
                link_type=IssueLinkType.BLOCKS,
                created_by=owner.id,
            ),
            IssueLink(
                issue_id=i3.id,
                target_issue_id=i2.id,
                link_type=IssueLinkType.BLOCKED_BY,
                created_by=owner.id,
            ),
        ]
    )
    db_session.commit()

    return {
        "owner": owner,
        "dev": dev,
        "viewer": viewer,
        "outsider": outsider,
        "project": proj,
        "other_project": other_proj,
        "sprint_monday": sprint_monday,
        "i1": i1,
        "i2": i2,
        "i3": i3,
        "other_issue": other_issue,
    }


class TestAutoScheduleAPI:
    def test_preview_endpoint_reads_links_and_uses_active_sprint_start(
        self, api_client, schedule_env
    ) -> None:
        proj = schedule_env["project"]
        owner = schedule_env["owner"]
        sprint_monday = schedule_env["sprint_monday"]

        resp = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/preview",
            json={"mode": "unscheduled_only"},
            headers=_auth(owner),
        )
        assert resp.status_code == 200, resp.text
        body = resp.json()
        assert body["anchor_date"] == sprint_monday.isoformat()
        assert body["circular_dependencies"] == []

        changes_by_key = {c["issue_key"]: c for c in body["changes"]}
        assert set(changes_by_key.keys()) == {"SCH-1", "SCH-2", "SCH-3"}
        # Chain: SCH-1 (Mon) -> SCH-2 (Tue) -> SCH-3 (Wed)
        assert changes_by_key["SCH-1"]["new_start_date"].startswith(
            sprint_monday.isoformat()
        )
        assert changes_by_key["SCH-2"]["new_start_date"].startswith(
            (sprint_monday + timedelta(days=1)).isoformat()
        )
        assert changes_by_key["SCH-3"]["new_start_date"].startswith(
            (sprint_monday + timedelta(days=2)).isoformat()
        )
        assert changes_by_key["SCH-3"]["estimated_hours"] == 4.0

    def test_apply_endpoint_batch_updates_dates_and_logs_activity(
        self, api_client, db_session, schedule_env
    ) -> None:
        proj = schedule_env["project"]
        owner = schedule_env["owner"]

        preview_resp = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/preview",
            json={"mode": "unscheduled_only"},
            headers=_auth(owner),
        )
        assert preview_resp.status_code == 200
        changes = preview_resp.json()["changes"]

        apply_payload = {
            "items": [
                {
                    "issue_id": c["issue_id"],
                    "start_date": c["new_start_date"],
                    "end_date": c["new_end_date"],
                }
                for c in changes
            ]
        }
        apply_resp = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json=apply_payload,
            headers=_auth(owner),
        )
        assert apply_resp.status_code == 200, apply_resp.text
        apply_body = apply_resp.json()
        assert apply_body["updated_count"] == 3
        assert len(apply_body["updated_issue_ids"]) == 3

        db_session.expire_all()
        refreshed_i1 = db_session.get(Issue, schedule_env["i1"].id)
        assert refreshed_i1.start_date is not None
        assert refreshed_i1.end_date is not None

        activities = list(
            db_session.scalars(
                select(Activity).where(Activity.issue_id == schedule_env["i1"].id)
            ).all()
        )
        assert any(a.action == "schedule_updated" for a in activities)

    def test_auto_schedule_rbac_outsider_404_and_viewer_apply_403(
        self, api_client, schedule_env
    ) -> None:
        proj = schedule_env["project"]
        outsider = schedule_env["outsider"]
        viewer = schedule_env["viewer"]
        i1 = schedule_env["i1"]

        assert (
            api_client.post(
                f"/api/v1/projects/{proj.id}/auto-schedule/preview",
                json={"mode": "unscheduled_only"},
                headers=_auth(outsider),
            ).status_code
            == 404
        )
        assert (
            api_client.post(
                f"/api/v1/projects/{proj.id}/auto-schedule/apply",
                json={
                    "items": [
                        {
                            "issue_id": str(i1.id),
                            "start_date": "2026-12-21T00:00:00Z",
                            "end_date": "2026-12-21T00:00:00Z",
                        }
                    ]
                },
                headers=_auth(outsider),
            ).status_code
            == 404
        )
        assert (
            api_client.post(
                f"/api/v1/projects/{proj.id}/auto-schedule/preview",
                json={"mode": "unscheduled_only"},
                headers=_auth(viewer),
            ).status_code
            == 200
        )
        assert (
            api_client.post(
                f"/api/v1/projects/{proj.id}/auto-schedule/apply",
                json={
                    "items": [
                        {
                            "issue_id": str(i1.id),
                            "start_date": "2026-12-21T00:00:00Z",
                            "end_date": "2026-12-21T00:00:00Z",
                        }
                    ]
                },
                headers=_auth(viewer),
            ).status_code
            == 403
        )

    def test_apply_rejects_cross_project_issue_and_invalid_date_range(
        self, api_client, db_session, schedule_env
    ) -> None:
        proj = schedule_env["project"]
        owner = schedule_env["owner"]
        i1 = schedule_env["i1"]
        foreign = schedule_env["other_issue"]

        # Mixing valid issue + foreign issue must reject atomically with 404 and zero writes
        resp = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json={
                "items": [
                    {
                        "issue_id": str(i1.id),
                        "start_date": "2026-12-21T00:00:00Z",
                        "end_date": "2026-12-21T00:00:00Z",
                    },
                    {
                        "issue_id": str(foreign.id),
                        "start_date": "2026-12-21T00:00:00Z",
                        "end_date": "2026-12-21T00:00:00Z",
                    },
                ]
            },
            headers=_auth(owner),
        )
        assert resp.status_code == 404
        db_session.expire_all()
        assert db_session.get(Issue, i1.id).start_date is None

        # Invalid date range (end < start) returns 422
        bad_dates = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json={
                "items": [
                    {
                        "issue_id": str(i1.id),
                        "start_date": "2026-12-23T00:00:00Z",
                        "end_date": "2026-12-21T00:00:00Z",
                    }
                ]
            },
            headers=_auth(owner),
        )
        assert bad_dates.status_code == 422

    def test_apply_rejects_terminal_status_issues_and_handles_mixed_timezones(
        self, api_client, db_session, schedule_env
    ) -> None:
        proj = schedule_env["project"]
        owner = schedule_env["owner"]
        i1 = schedule_env["i1"]

        done_issue = Issue(
            project_id=proj.id,
            issue_number=99,
            title="Already Completed",
            priority=IssuePriority.MEDIUM,
            status=IssueStatus.DONE,
            reporter_id=owner.id,
        )
        db_session.add(done_issue)
        db_session.commit()

        # Applying to a DONE issue must return 422 and leave i1 untouched
        term_resp = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json={
                "items": [
                    {
                        "issue_id": str(i1.id),
                        "start_date": "2026-12-21T00:00:00Z",
                        "end_date": "2026-12-21T00:00:00Z",
                    },
                    {
                        "issue_id": str(done_issue.id),
                        "start_date": "2026-12-21T00:00:00Z",
                        "end_date": "2026-12-21T00:00:00Z",
                    },
                ]
            },
            headers=_auth(owner),
        )
        assert term_resp.status_code == 422
        db_session.expire_all()
        assert db_session.get(Issue, i1.id).start_date is None
        assert db_session.get(Issue, done_issue.id).start_date is None

        # Mixed naive start_date + aware end_date must normalize cleanly (200, not 500)
        mixed_ok = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json={
                "items": [
                    {
                        "issue_id": str(i1.id),
                        "start_date": "2026-12-21T00:00:00",
                        "end_date": "2026-12-22T00:00:00Z",
                    }
                ]
            },
            headers=_auth(owner),
        )
        assert mixed_ok.status_code == 200, mixed_ok.text

        # Mixed naive/aware where end < start must return 422 (not 500 TypeError)
        mixed_bad = api_client.post(
            f"/api/v1/projects/{proj.id}/auto-schedule/apply",
            json={
                "items": [
                    {
                        "issue_id": str(i1.id),
                        "start_date": "2026-12-23T00:00:00",
                        "end_date": "2026-12-21T00:00:00Z",
                    }
                ]
            },
            headers=_auth(owner),
        )
        assert mixed_bad.status_code == 422
