import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/reports/data/report_repository.dart';
import 'package:frontend/features/reports/domain/report_models.dart';
import 'package:frontend/features/reports/presentation/reports_screen.dart';
import 'package:frontend/features/workspace/data/workspace_repository.dart';
import 'package:frontend/features/workspace/domain/workspace_model.dart';

class _FakeSecureStorage implements SecureStorageService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWorkspaceRepo implements WorkspaceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<WorkspaceModel>> getWorkspaces({String? currentUserId}) async => const [
        WorkspaceModel(id: 'ws-1', name: 'Core WS', slug: 'core-ws', ownerId: 'u-1'),
      ];
}

class _FakeProjectRepo implements ProjectRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<ProjectModel> getProject(String projectId) async => const ProjectModel(
        id: 'p-1',
        workspaceId: 'ws-1',
        name: 'Alpha',
        key: 'ALP',
      );

  @override
  Future<ProjectPageModel> listWorkspaceProjects(
    String workspaceId, {
    int page = 1,
    int pageSize = 20,
    bool includeArchived = false,
  }) async =>
      ProjectPageModel(
        items: [await getProject('p-1')],
        total: 1,
        page: 1,
        pageSize: pageSize,
        totalPages: 1,
      );
}

class _FakeReportRepo implements ReportRepository {
  ProjectReportsModel? response;
  bool failLoad = false;
  String lastRange = 'current_sprint';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<ProjectReportsModel> getProjectReports(
    String projectId, {
    String range = 'current_sprint',
    String? sprintId,
  }) async {
    lastRange = range;
    if (failLoad) throw const NetworkException(message: 'Reports unavailable');
    return response ??
        ProjectReportsModel(
          projectId: projectId,
          range: range,
          summary: const ReportSummaryModel(),
        );
  }
}

void main() {
  const user = UserModel(id: 'u-1', email: 'dev@oversee.app', fullName: 'Dev User');

  Widget buildApp(_FakeReportRepo reportRepo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(status: AuthStatus.authenticated, user: user),
          ),
        ),
        reportRepositoryProvider.overrideWithValue(reportRepo),
        projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
        workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
      ],
      child: const MaterialApp(
        home: ReportsScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('renders burn-down/burn-up, velocity, member workload and range switching',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeReportRepo()
      ..response = const ProjectReportsModel(
        projectId: 'p-1',
        range: 'current_sprint',
        activeSprintName: 'Sprint 4',
        summary: ReportSummaryModel(
          totalIssues: 12,
          completedIssues: 8,
          completionRate: 66.7,
          avgVelocity: 24.5,
          activeStoryPoints: 14.0,
          overdueIssues: 1,
        ),
        burndown: [
          BurndownPointModel(date: '2026-12-01', idealRemaining: 20, actualRemaining: 20),
          BurndownPointModel(date: '2026-12-05', idealRemaining: 10, actualRemaining: 12),
          BurndownPointModel(date: '2026-12-10', idealRemaining: 0, actualRemaining: 6),
        ],
        burnup: [
          BurnupPointModel(date: '2026-12-01', totalScope: 20, completedScope: 0),
          BurnupPointModel(date: '2026-12-05', totalScope: 20, completedScope: 8),
          BurnupPointModel(date: '2026-12-10', totalScope: 22, completedScope: 16),
        ],
        velocity: [
          VelocitySprintModel(
            sprintId: 's-1',
            sprintName: 'Sprint 3',
            status: 'completed',
            committedPoints: 26,
            completedPoints: 24,
            committedIssues: 10,
            completedIssues: 9,
          ),
          VelocitySprintModel(
            sprintId: 's-2',
            sprintName: 'Sprint 4',
            status: 'active',
            committedPoints: 28,
            completedPoints: 18,
            committedIssues: 12,
            completedIssues: 8,
          ),
        ],
        workload: [
          MemberWorkloadModel(
            userId: 'u-1',
            fullName: 'Dev User',
            email: 'dev@oversee.app',
            openCount: 2,
            inProgressCount: 2,
            doneCount: 6,
            overdueCount: 1,
            storyPoints: 18.0,
          ),
        ],
      );

    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('66.7%'), findsOneWidget);
    expect(find.text('24.5 SP'), findsOneWidget);
    expect(find.text('Burn-down'), findsWidgets);
    expect(find.text('Sprint Velocity'), findsOneWidget);
    expect(find.text('Member Workload'), findsOneWidget);
    expect(find.text('Dev User'), findsWidgets);

    // Toggle to Burn-up mode
    await tester.tap(find.byKey(const Key('reports_chart_mode_burnup')));
    await tester.pumpAndSettle();
    expect(find.text('Burn-up'), findsWidgets);

    // Switch range to 7d and 30d
    await tester.tap(find.byKey(const Key('reports_range_7d')));
    await tester.pumpAndSettle();
    expect(repo.lastRange, '7d');

    await tester.tap(find.byKey(const Key('reports_range_30d')));
    await tester.pumpAndSettle();
    expect(repo.lastRange, '30d');
  });

  testWidgets('handles error state with retry and empty state', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeReportRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);
    repo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('No analytics data yet'), findsOneWidget);
  });
}
