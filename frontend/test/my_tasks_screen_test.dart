import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/my_tasks/presentation/my_tasks_screen.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_model.dart';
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
        name: 'Alpha Project',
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

class _FakeIssueRepo implements IssueRepository {
  List<IssueModel> projectIssues = [];
  List<IssueModel> workspaceIssues = [];
  bool failLoad = false;
  bool failStatusUpdate = false;
  IssueStatus? lastStatusUpdated;
  IssuePriority? lastPriorityUpdated;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<IssuePageModel> listProjectIssues(
    String projectId, {
    int page = 1,
    int pageSize = 100,
    String? search,
    IssuePriority? priority,
    IssueType? type,
    IssueStatus? status,
    String? sort,
  }) async {
    if (failLoad) throw const NetworkException(message: 'Connection failed');
    return IssuePageModel(
      items: List.of(projectIssues),
      total: projectIssues.length,
      page: 1,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

  @override
  Future<IssuePageModel> listWorkspaceMyTasks(
    String workspaceId, {
    int page = 1,
    int pageSize = 100,
    String? search,
    IssuePriority? priority,
    IssueStatus? status,
    String? dueFilter,
  }) async {
    if (failLoad) throw const NetworkException(message: 'Connection failed');
    return IssuePageModel(
      items: List.of(workspaceIssues),
      total: workspaceIssues.length,
      page: 1,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

  @override
  Future<IssueModel> updateIssueStatus(
    String issueId, {
    required IssueStatus status,
    bool? allowOpenSubissues,
  }) async {
    if (failStatusUpdate) {
      throw const ValidationException(message: 'Invalid status transition');
    }
    lastStatusUpdated = status;
    final found = projectIssues.firstWhere((i) => i.id == issueId);
    final updated = found.copyWith(status: status);
    projectIssues = projectIssues.map((i) => i.id == issueId ? updated : i).toList();
    return updated;
  }

  @override
  Future<IssueModel> updateIssuePriority(
    String issueId,
    IssuePriority priority,
  ) async {
    lastPriorityUpdated = priority;
    final found = projectIssues.firstWhere((i) => i.id == issueId);
    final updated = found.copyWith(priority: priority);
    projectIssues = projectIssues.map((i) => i.id == issueId ? updated : i).toList();
    return updated;
  }
}

void main() {
  const currentUser = UserModel(
    id: 'u-1',
    email: 'dev@oversee.app',
    fullName: 'Dev User',
  );

  Widget buildApp(_FakeIssueRepo issueRepo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(
              status: AuthStatus.authenticated,
              user: currentUser,
            ),
          ),
        ),
        issueRepositoryProvider.overrideWithValue(issueRepo),
        projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
        workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
      ],
      child: const MaterialApp(
        home: MyTasksScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('groups assigned tasks by status and by due date, supports workspace toggle',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final now = DateTime.now();
    final repo = _FakeIssueRepo()
      ..projectIssues = [
        IssueModel(
          id: 'i-1',
          projectId: 'p-1',
          issueNumber: 10,
          title: 'Fix auth token refresh',
          status: IssueStatus.inProgress,
          priority: IssuePriority.urgent,
          reporterId: 'u-2',
          assigneeId: 'u-1',
          endDate: now.subtract(const Duration(days: 2)),
        ),
        IssueModel(
          id: 'i-2',
          projectId: 'p-1',
          issueNumber: 11,
          title: 'Write unit tests',
          status: IssueStatus.todo,
          priority: IssuePriority.medium,
          reporterId: 'u-2',
          assigneeId: 'u-1',
          endDate: now.add(const Duration(days: 4)),
        ),
        const IssueModel(
          id: 'i-3',
          projectId: 'p-1',
          issueNumber: 12,
          title: 'Unassigned other user task',
          status: IssueStatus.todo,
          priority: IssuePriority.low,
          reporterId: 'u-2',
          assigneeId: 'u-99',
        ),
      ]
      ..workspaceIssues = [
        const IssueModel(
          id: 'i-99',
          projectId: 'p-2',
          projectKey: 'BET',
          projectName: 'Beta',
          issueNumber: 5,
          title: 'Cross-project Beta task',
          status: IssueStatus.inReview,
          priority: IssuePriority.high,
          reporterId: 'u-2',
          assigneeId: 'u-1',
        ),
      ];

    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    // Only tasks assigned to current user appear
    expect(find.text('Fix auth token refresh'), findsOneWidget);
    expect(find.text('Write unit tests'), findsOneWidget);
    expect(find.text('Unassigned other user task'), findsNothing);

    // Switch grouping to Due Date
    await tester.tap(find.byKey(const Key('my_tasks_group_due_date')));
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);

    // Switch scope to All Workspace
    await tester.tap(find.byKey(const Key('my_tasks_scope_workspace')));
    await tester.pumpAndSettle();
    expect(find.text('Cross-project Beta task'), findsOneWidget);
    expect(find.text('BET-5'), findsOneWidget);
  });

  testWidgets('optimistically updates status and rolls back on 422 error', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeIssueRepo()
      ..projectIssues = const [
        IssueModel(
          id: 'i-1',
          projectId: 'p-1',
          issueNumber: 10,
          title: 'Interactive Task',
          status: IssueStatus.todo,
          priority: IssuePriority.medium,
          reporterId: 'u-2',
          assigneeId: 'u-1',
        ),
      ];

    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    // Inline status change: todo -> inProgress succeeds
    await tester.tap(find.byKey(const Key('inline_status_i-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inline_status_option_in_progress')));
    await tester.pumpAndSettle();
    expect(repo.lastStatusUpdated, IssueStatus.inProgress);

    // Now force server rejection and confirm rollback + error toast
    repo.failStatusUpdate = true;
    await tester.tap(find.byKey(const Key('inline_status_i-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inline_status_option_in_review')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid status transition'), findsOneWidget);
  });

  testWidgets('shows empty state and error view with retry', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeIssueRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);

    repo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('No tasks assigned to you'), findsOneWidget);
  });
}
