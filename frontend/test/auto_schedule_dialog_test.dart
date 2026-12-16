import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auto_schedule/data/auto_schedule_repository.dart';
import 'package:frontend/features/auto_schedule/domain/auto_schedule_models.dart';
import 'package:frontend/features/auto_schedule/presentation/auto_schedule_dialog.dart';
import 'package:frontend/features/issue/domain/issue_filter_state.dart';
import 'package:frontend/features/issue/presentation/widgets/board_filter_toolbar.dart';
import 'package:frontend/shared/widgets/app_empty_state.dart';
import 'package:frontend/shared/widgets/app_error_state.dart';

class _TestAutoScheduleRepository implements AutoScheduleRepository {
  Future<AutoSchedulePreviewResult> Function(
    String projectId,
    AutoScheduleMode mode,
    DateTime? startDate,
  ) onPreview;

  Future<AutoScheduleApplyResult> Function(
    String projectId,
    List<AutoScheduleChange> changes,
  )? onApply;

  final List<AutoScheduleMode> modesRequested = [];
  int applyCalls = 0;

  _TestAutoScheduleRepository({required this.onPreview});

  @override
  Future<AutoSchedulePreviewResult> previewSchedule(
    String projectId, {
    required AutoScheduleMode mode,
    DateTime? startDate,
  }) {
    modesRequested.add(mode);
    return onPreview(projectId, mode, startDate);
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

AutoSchedulePreviewResult _samplePreview({
  AutoScheduleMode mode = AutoScheduleMode.unscheduledOnly,
  List<AutoScheduleChange>? changes,
  List<CircularDependencyWarningModel> warnings = const [],
}) {
  return AutoSchedulePreviewResult(
    mode: mode,
    anchorDate: DateTime.utc(2026, 12, 21),
    skippedCount: 1,
    changes: changes ??
        [
          AutoScheduleChange(
            issueId: 'issue-1',
            issueKey: 'OVS-1',
            title: 'Design API contract',
            priority: IssuePriority.urgent,
            estimatedHours: 8.0,
            assigneeId: 'u-1',
            assigneeName: 'Alice Lead',
            oldStartDate: null,
            oldEndDate: null,
            newStartDate: DateTime.utc(2026, 12, 21),
            newEndDate: DateTime.utc(2026, 12, 21),
          ),
          AutoScheduleChange(
            issueId: 'issue-2',
            issueKey: 'OVS-2',
            title: 'Implement frontend modal',
            priority: IssuePriority.high,
            estimatedHours: 4.0,
            assigneeId: null,
            assigneeName: null,
            oldStartDate: DateTime.utc(2026, 12, 28),
            oldEndDate: DateTime.utc(2026, 12, 29),
            newStartDate: DateTime.utc(2026, 12, 22),
            newEndDate: DateTime.utc(2026, 12, 22),
          ),
        ],
    circularDependencies: warnings,
  );
}

void main() {
  Widget wrapDialog({
    required _TestAutoScheduleRepository repo,
    required Widget child,
  }) {
    return ProviderScope(
      overrides: [
        autoScheduleRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1200,
            height: 800,
            child: child,
          ),
        ),
      ),
    );
  }

  group('AutoScheduleDialog Widget Tests', () {
    testWidgets(
      'renders mode selector, preview table rows, and circular dependency warning',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _TestAutoScheduleRepository(
          onPreview: (_, mode, _) async => _samplePreview(
            mode: mode,
            warnings: const [
              CircularDependencyWarningModel(
                issueIds: ['issue-1', 'issue-2', 'issue-1'],
                issueKeys: ['OVS-1', 'OVS-2', 'OVS-1'],
                message:
                    'Circular dependency detected (OVS-1 -> OVS-2 -> OVS-1). Resolved automatically by priority order.',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          wrapDialog(
            repo: repo,
            child: const AutoScheduleDialog(projectId: 'proj-1'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Auto Schedule'), findsOneWidget);
        expect(find.text('Unscheduled tasks only'), findsOneWidget);
        expect(find.text('Reschedule all incomplete'), findsOneWidget);
        expect(find.text('Design API contract'), findsOneWidget);
        expect(find.text('Implement frontend modal'), findsOneWidget);
        expect(find.text('Alice Lead'), findsOneWidget);
        expect(find.text('Unassigned'), findsOneWidget);
        expect(find.textContaining('Circular dependency detected'), findsOneWidget);
        expect(find.text('Apply Schedule'), findsOneWidget);
      },
    );

    testWidgets('switching mode reloads preview and updates rows', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _TestAutoScheduleRepository(
        onPreview: (_, mode, _) async {
          if (mode == AutoScheduleMode.rescheduleIncomplete) {
            return _samplePreview(
              mode: mode,
              changes: [
                AutoScheduleChange(
                  issueId: 'issue-9',
                  issueKey: 'OVS-9',
                  title: 'Rescheduled Sprint Task',
                  priority: IssuePriority.medium,
                  estimatedHours: 4.0,
                  assigneeId: 'u-2',
                  assigneeName: 'Bob Dev',
                  oldStartDate: DateTime.utc(2026, 12, 30),
                  oldEndDate: DateTime.utc(2026, 12, 30),
                  newStartDate: DateTime.utc(2026, 12, 21),
                  newEndDate: DateTime.utc(2026, 12, 21),
                ),
              ],
            );
          }
          return _samplePreview(mode: mode);
        },
      );

      await tester.pumpWidget(
        wrapDialog(
          repo: repo,
          child: const AutoScheduleDialog(projectId: 'proj-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Design API contract'), findsOneWidget);

      await tester.tap(find.text('Reschedule all incomplete'));
      await tester.pumpAndSettle();

      expect(repo.modesRequested, [
        AutoScheduleMode.unscheduledOnly,
        AutoScheduleMode.rescheduleIncomplete,
      ]);
      expect(find.text('Rescheduled Sprint Task'), findsOneWidget);
      expect(find.text('Bob Dev'), findsOneWidget);
    });

    testWidgets('shows AppEmptyState and disables Apply when no changes', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _TestAutoScheduleRepository(
        onPreview: (_, mode, _) async => _samplePreview(
          mode: mode,
          changes: const [],
        ),
      );

      await tester.pumpWidget(
        wrapDialog(
          repo: repo,
          child: const AutoScheduleDialog(projectId: 'proj-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppEmptyState), findsOneWidget);

      await tester.tap(find.text('Apply Schedule'));
      await tester.pumpAndSettle();
      expect(repo.applyCalls, 0);
    });

    testWidgets('shows AppErrorView on failure and retries cleanly', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      var attempts = 0;
      final repo = _TestAutoScheduleRepository(
        onPreview: (_, mode, _) async {
          attempts += 1;
          if (attempts == 1) {
            throw const AppException(message: 'Failed to compute schedule');
          }
          return _samplePreview(mode: mode);
        },
      );

      await tester.pumpWidget(
        wrapDialog(
          repo: repo,
          child: const AutoScheduleDialog(projectId: 'proj-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppErrorView), findsOneWidget);

      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('Design API contract'), findsOneWidget);
    });

    testWidgets('Apply Schedule saves batch and closes dialog returning true', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _TestAutoScheduleRepository(
        onPreview: (_, mode, _) async => _samplePreview(mode: mode),
      );
      bool? dialogResult;

      await tester.pumpWidget(
        wrapDialog(
          repo: repo,
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                dialogResult = await AutoScheduleDialog.show(
                  context,
                  projectId: 'proj-1',
                );
              },
              child: const Text('Open Modal'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      expect(find.text('Design API contract'), findsOneWidget);

      await tester.tap(find.text('Apply Schedule'));
      await tester.pumpAndSettle();

      expect(repo.applyCalls, 1);
      expect(dialogResult, isTrue);
      expect(find.byType(AutoScheduleDialog), findsNothing);
    });

    testWidgets(
      'disables Apply Schedule and hides stale warning when mode switch fails',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _TestAutoScheduleRepository(
          onPreview: (_, mode, _) async {
            if (mode == AutoScheduleMode.rescheduleIncomplete) {
              throw const AppException(message: 'Server error on reschedule');
            }
            return _samplePreview(
              mode: mode,
              warnings: const [
                CircularDependencyWarningModel(
                  issueIds: ['issue-1', 'issue-2'],
                  issueKeys: ['OVS-1', 'OVS-2'],
                  message: 'Circular dependency detected (OVS-1 -> OVS-2).',
                ),
              ],
            );
          },
        );

        await tester.pumpWidget(
          wrapDialog(
            repo: repo,
            child: const AutoScheduleDialog(projectId: 'proj-1'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Circular dependency detected'), findsOneWidget);

        await tester.tap(find.text('Reschedule all incomplete'));
        await tester.pumpAndSettle();

        expect(find.byType(AppErrorView), findsOneWidget);
        expect(find.textContaining('Circular dependency detected'), findsNothing);

        await tester.tap(find.text('Apply Schedule'));
        await tester.pumpAndSettle();
        expect(repo.applyCalls, 0);
      },
    );
  });

  group('BoardFilterToolbar Auto Schedule Button', () {
    testWidgets('shows Auto Schedule button when projectId is set and opens dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _TestAutoScheduleRepository(
        onPreview: (_, mode, _) async => _samplePreview(mode: mode),
      );

      await tester.pumpWidget(
        wrapDialog(
          repo: repo,
          child: BoardFilterToolbar(
            filter: const IssueFilterState(),
            onFilterChanged: (_) {},
            workspaceId: 'ws-1',
            projectId: 'proj-1',
            activeView: 'issues',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Auto Schedule'), findsOneWidget);

      await tester.tap(find.text('Auto Schedule'));
      await tester.pumpAndSettle();

      expect(find.byType(AutoScheduleDialog), findsOneWidget);
      expect(find.text('Design API contract'), findsOneWidget);
    });

    testWidgets('hides Auto Schedule button when projectId is null', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardFilterToolbar(
              filter: const IssueFilterState(),
              onFilterChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Auto Schedule'), findsNothing);
    });
  });
}
