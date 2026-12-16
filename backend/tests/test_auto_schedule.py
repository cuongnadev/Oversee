import uuid
from datetime import UTC, date, datetime

from app.models.enums import IssuePriority, IssueStatus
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
