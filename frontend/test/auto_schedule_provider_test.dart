import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auto_schedule/application/auto_schedule_provider.dart';
import 'package:frontend/features/auto_schedule/data/auto_schedule_repository.dart';
import 'package:frontend/features/auto_schedule/domain/auto_schedule_models.dart';

class _FakeAutoScheduleRepository implements AutoScheduleRepository {
  AutoSchedulePreviewResult Function(
    String projectId,
    AutoScheduleMode mode,
    DateTime? startDate,
  )? onPreview;

  Future<AutoScheduleApplyResult> Function(
    String projectId,
    List<AutoScheduleChange> changes,
  )? onApply;

  final List<AutoScheduleMode> requestedModes = [];
  final List<DateTime?> requestedStartDates = [];
  int applyCalls = 0;

  @override
  Future<AutoSchedulePreviewResult> previewSchedule(
    String projectId, {
    required AutoScheduleMode mode,
    DateTime? startDate,
  }) async {
    requestedModes.add(mode);
    requestedStartDates.add(startDate);
    if (onPreview != null) {
      return onPreview!(projectId, mode, startDate);
    }
    return AutoSchedulePreviewResult(
      mode: mode,
      anchorDate: startDate ?? DateTime.utc(2026, 12, 21),
      changes: const [],
      skippedCount: 0,
      circularDependencies: const [],
    );
  }

  @override
  Future<AutoScheduleApplyResult> applySchedule(
    String projectId, {
    required List<AutoScheduleChange> changes,
  }) async {
    applyCalls += 1;
    if (onApply != null) {
      return onApply!(projectId, changes);
    }
    return AutoScheduleApplyResult(
      updatedCount: changes.length,
      updatedIssueIds: changes.map((c) => c.issueId).toList(),
    );
  }
}

void main() {
  group('AutoSchedulePreviewResult.fromJson', () {
    test('parses changes, anchor_date, skipped_count, and cycle warnings', () {
      final json = {
        'mode': 'unscheduled_only',
        'anchor_date': '2026-12-21',
        'skipped_count': 2,
        'changes': [
          {
            'issue_id': 'issue-1',
            'issue_key': 'OVS-1',
            'title': 'Build API',
            'priority': 'urgent',
            'estimated_hours': 8.0,
            'assignee_id': 'user-1',
            'assignee_name': 'Alice',
            'old_start_date': null,
            'old_end_date': null,
            'new_start_date': '2026-12-21T00:00:00Z',
            'new_end_date': '2026-12-21T00:00:00Z',
          },
        ],
        'circular_dependencies': [
          {
            'issue_ids': ['issue-1', 'issue-2', 'issue-1'],
            'issue_keys': ['OVS-1', 'OVS-2', 'OVS-1'],
            'message': 'Circular dependency detected (OVS-1 -> OVS-2 -> OVS-1).',
          },
        ],
      };

      final parsed = AutoSchedulePreviewResult.fromJson(json);

      expect(parsed.mode, AutoScheduleMode.unscheduledOnly);
      expect(parsed.anchorDate, DateTime.utc(2026, 12, 21));
      expect(parsed.skippedCount, 2);
      expect(parsed.changes, hasLength(1));
      expect(parsed.changes.first.issueKey, 'OVS-1');
      expect(parsed.changes.first.priority, IssuePriority.urgent);
      expect(parsed.changes.first.estimatedHours, 8.0);
      expect(parsed.changes.first.assigneeName, 'Alice');
      expect(parsed.changes.first.oldStartDate, isNull);
      expect(parsed.changes.first.newStartDate, DateTime.utc(2026, 12, 21));
      expect(parsed.circularDependencies, hasLength(1));
      expect(parsed.circularDependencies.first.issueKeys, ['OVS-1', 'OVS-2', 'OVS-1']);
    });
  });

  group('AutoScheduleNotifier', () {
    test('loads preview and reloads when mode changes', () async {
      final repo = _FakeAutoScheduleRepository();
      repo.onPreview = (projectId, mode, startDate) {
        return AutoSchedulePreviewResult(
          mode: mode,
          anchorDate: DateTime.utc(2026, 12, 21),
          skippedCount: mode == AutoScheduleMode.unscheduledOnly ? 1 : 0,
          changes: [
            AutoScheduleChange(
              issueId: mode == AutoScheduleMode.unscheduledOnly ? 'i-1' : 'i-2',
              issueKey: mode == AutoScheduleMode.unscheduledOnly ? 'OVS-1' : 'OVS-2',
              title: 'Task',
              priority: IssuePriority.high,
              estimatedHours: 4.0,
              assigneeId: 'u-1',
              assigneeName: 'Alice',
              oldStartDate: null,
              oldEndDate: null,
              newStartDate: DateTime.utc(2026, 12, 21),
              newEndDate: DateTime.utc(2026, 12, 21),
            ),
          ],
          circularDependencies: const [],
        );
      };

      final notifier = AutoScheduleNotifier(
        projectId: 'proj-1',
        repository: repo,
      );

      await notifier.loadPreview();
      expect(notifier.state.isLoading, isFalse);
      expect(notifier.state.errorMessage, isNull);
      expect(notifier.state.preview?.changes.first.issueKey, 'OVS-1');

      await notifier.setMode(AutoScheduleMode.rescheduleIncomplete);
      expect(notifier.state.mode, AutoScheduleMode.rescheduleIncomplete);
      expect(notifier.state.preview?.changes.first.issueKey, 'OVS-2');
      expect(repo.requestedModes, [
        AutoScheduleMode.unscheduledOnly,
        AutoScheduleMode.rescheduleIncomplete,
      ]);
    });

    test('applySchedule persists changes and handles errors cleanly', () async {
      final repo = _FakeAutoScheduleRepository();
      repo.onPreview = (projectId, mode, startDate) {
        return AutoSchedulePreviewResult(
          mode: mode,
          anchorDate: DateTime.utc(2026, 12, 21),
          skippedCount: 0,
          changes: [
            AutoScheduleChange(
              issueId: 'i-1',
              issueKey: 'OVS-1',
              title: 'Task 1',
              priority: IssuePriority.urgent,
              estimatedHours: 4.0,
              assigneeId: null,
              assigneeName: null,
              oldStartDate: null,
              oldEndDate: null,
              newStartDate: DateTime.utc(2026, 12, 21),
              newEndDate: DateTime.utc(2026, 12, 21),
            ),
          ],
          circularDependencies: const [],
        );
      };

      final notifier = AutoScheduleNotifier(
        projectId: 'proj-1',
        repository: repo,
      );
      await notifier.loadPreview();

      final ok = await notifier.applySchedule();
      expect(ok, isTrue);
      expect(repo.applyCalls, 1);
      expect(notifier.state.appliedCount, 1);
      expect(notifier.state.isApplying, isFalse);

      // Error case
      repo.onApply = (_, _) async =>
          throw const AppException(message: 'Permission denied', statusCode: 403);
      final failed = await notifier.applySchedule();
      expect(failed, isFalse);
      expect(notifier.state.applyErrorMessage, 'Permission denied');
      expect(notifier.state.isApplying, isFalse);
    });

    test('clears stale preview and blocks apply when reload fails', () async {
      final repo = _FakeAutoScheduleRepository();
      var shouldFail = false;
      repo.onPreview = (projectId, mode, startDate) {
        if (shouldFail) {
          throw const AppException(message: 'Network timeout');
        }
        return AutoSchedulePreviewResult(
          mode: mode,
          anchorDate: DateTime.utc(2026, 12, 21),
          skippedCount: 0,
          changes: [
            AutoScheduleChange(
              issueId: 'i-1',
              issueKey: 'OVS-1',
              title: 'Task 1',
              priority: IssuePriority.urgent,
              estimatedHours: 4.0,
              assigneeId: null,
              assigneeName: null,
              oldStartDate: null,
              oldEndDate: null,
              newStartDate: DateTime.utc(2026, 12, 21),
              newEndDate: DateTime.utc(2026, 12, 21),
            ),
          ],
          circularDependencies: const [],
        );
      };

      final notifier = AutoScheduleNotifier(
        projectId: 'proj-1',
        repository: repo,
      );
      await notifier.loadPreview();
      expect(notifier.state.changes, hasLength(1));

      shouldFail = true;
      await notifier.setMode(AutoScheduleMode.rescheduleIncomplete);

      expect(notifier.state.errorMessage, 'Network timeout');
      expect(notifier.state.preview, isNull);
      expect(notifier.state.changes, isEmpty);
      expect(await notifier.applySchedule(), isFalse);
      expect(repo.applyCalls, 0);
    });
  });
}
