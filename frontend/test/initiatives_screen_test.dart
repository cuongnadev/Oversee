import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/initiatives/presentation/initiatives_screen.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/roadmap/data/roadmap_repository.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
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

class _FakeIssueRepo implements IssueRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<IssueModel> updateIssueStatus(
    String issueId, {
    required IssueStatus status,
    bool? allowOpenSubissues,
  }) async {
    return IssueModel(
      id: issueId,
      projectId: 'p-1',
      issueNumber: 2,
      title: 'Child Task',
      status: status,
      priority: IssuePriority.medium,
      reporterId: 'u-1',
    );
  }
}

class _FakeRoadmapRepo implements RoadmapRepository {
  InitiativesHierarchyModel data = const InitiativesHierarchyModel(
    projectId: 'p-1',
    projectKey: 'ALP',
  );
  bool failLoad = false;
  String? createdInitiativeName;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<InitiativesHierarchyModel> getInitiativesHierarchy(String projectId) async {
    if (failLoad) throw const NetworkException(message: 'Network error');
    return data;
  }

  @override
  Future<void> createInitiative(
    String projectId, {
    required String name,
    String? description,
    InitiativeStatus status = InitiativeStatus.planned,
    String? color,
    DateTime? startDate,
    DateTime? targetDate,
  }) async {
    createdInitiativeName = name;
    data = InitiativesHierarchyModel(
      projectId: 'p-1',
      projectKey: 'ALP',
      initiatives: [
        ...data.initiatives,
        InitiativeTreeModel(
          id: 'init-new',
          projectId: 'p-1',
          name: name,
          description: description,
          status: status,
        ),
      ],
      unassignedEpics: data.unassignedEpics,
    );
  }
}

void main() {
  const user = UserModel(id: 'u-1', email: 'dev@oversee.app', fullName: 'Dev User');

  Widget buildApp(_FakeRoadmapRepo roadmapRepo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(status: AuthStatus.authenticated, user: user),
          ),
        ),
        roadmapRepositoryProvider.overrideWithValue(roadmapRepo),
        issueRepositoryProvider.overrideWithValue(_FakeIssueRepo()),
        projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
        workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
      ],
      child: const MaterialApp(
        home: InitiativesScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('renders Initiative -> Epic -> Issues hierarchy and recalculates progress optimistically',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeRoadmapRepo()
      ..data = const InitiativesHierarchyModel(
        projectId: 'p-1',
        projectKey: 'ALP',
        initiatives: [
          InitiativeTreeModel(
            id: 'init-1',
            projectId: 'p-1',
            name: 'Q4 Reliability',
            status: InitiativeStatus.inProgress,
            totalIssues: 2,
            completedIssues: 1,
            progressPercentage: 50.0,
            epics: [
              EpicTreeModel(
                id: 'e-1',
                projectId: 'p-1',
                issueNumber: 1,
                title: 'Observability Stack',
                status: IssueStatus.inProgress,
                priority: IssuePriority.high,
                initiativeId: 'init-1',
                totalIssues: 2,
                completedIssues: 1,
                progressPercentage: 50.0,
                children: [
                  ChildIssueNodeModel(
                    id: 'c-1',
                    projectId: 'p-1',
                    issueNumber: 2,
                    title: 'Ship tracing',
                    type: IssueType.task,
                    status: IssueStatus.done,
                    priority: IssuePriority.medium,
                  ),
                  ChildIssueNodeModel(
                    id: 'c-2',
                    projectId: 'p-1',
                    issueNumber: 3,
                    title: 'Add alert rules',
                    type: IssueType.task,
                    status: IssueStatus.inReview,
                    priority: IssuePriority.high,
                  ),
                ],
              ),
            ],
          ),
        ],
      );

    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Q4 Reliability'), findsOneWidget);
    expect(find.text('Observability Stack'), findsOneWidget);
    expect(find.text('50%'), findsWidgets);
    expect(find.text('Add alert rules'), findsOneWidget);

    // Inline change c-2 from in_review -> done => progress jumps to 100%
    await tester.tap(find.byKey(const Key('inline_status_c-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inline_status_option_done')));
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsWidgets);
  });

  testWidgets('supports creating initiative, empty state, and error retry', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeRoadmapRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);
    repo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('No initiatives or epics yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new_initiative_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('initiative_name_field')),
      'Growth 2027',
    );
    await tester.tap(find.byKey(const Key('initiative_save_button')));
    await tester.pumpAndSettle();

    expect(repo.createdInitiativeName, 'Growth 2027');
    expect(find.text('Growth 2027'), findsOneWidget);
  });
}
