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
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/roadmap/application/roadmap_provider.dart';
import 'package:frontend/features/roadmap/data/roadmap_repository.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/features/roadmap/presentation/roadmap_screen.dart';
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
  DateTime? lastUpdatedStart;
  DateTime? lastUpdatedEnd;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<IssueModel> updateIssue(
    String issueId, {
    String? title,
    String? description,
    IssueType? type,
    IssueStatus? status,
    IssuePriority? priority,
    String? label,
    bool clearLabel = false,
    double? estimate,
    String? assigneeId,
    bool clearAssignee = false,
    String? parentId,
    bool clearParent = false,
    String? sprintId,
    bool clearSprint = false,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
  }) async {
    lastUpdatedStart = startDate;
    lastUpdatedEnd = endDate;
    return IssueModel(
      id: issueId,
      projectId: 'p-1',
      issueNumber: 1,
      title: 'Beta Launch',
      type: IssueType.epic,
      status: IssueStatus.inProgress,
      priority: IssuePriority.high,
      reporterId: 'u-1',
      startDate: startDate,
      endDate: endDate,
    );
  }
}

class _FakeRoadmapRepo implements RoadmapRepository {
  RoadmapDataModel data = const RoadmapDataModel(projectId: 'p-1', projectKey: 'ALP');
  bool failLoad = false;
  String? createdMilestoneName;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<RoadmapDataModel> getRoadmap(String projectId) async {
    if (failLoad) throw const NetworkException(message: 'Failed to connect');
    return data;
  }

  @override
  Future<MilestoneModel> createMilestone(
    String projectId, {
    required String name,
    String? description,
    required DateTime targetDate,
    MilestoneStatus status = MilestoneStatus.planned,
    String? epicId,
  }) async {
    createdMilestoneName = name;
    final ms = MilestoneModel(
      id: 'ms-new',
      projectId: projectId,
      name: name,
      description: description,
      targetDate: targetDate,
      status: status,
      epicId: epicId,
    );
    data = RoadmapDataModel(
      projectId: data.projectId,
      projectKey: data.projectKey,
      epics: data.epics,
      milestones: [...data.milestones, ms],
      sprints: data.sprints,
    );
    return ms;
  }
}

void main() {
  const user = UserModel(id: 'u-1', email: 'dev@oversee.app', fullName: 'Dev User');

  Widget buildApp(_FakeRoadmapRepo roadmapRepo, _FakeIssueRepo issueRepo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(status: AuthStatus.authenticated, user: user),
          ),
        ),
        roadmapRepositoryProvider.overrideWithValue(roadmapRepo),
        issueRepositoryProvider.overrideWithValue(issueRepo),
        projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
        workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
      ],
      child: const MaterialApp(
        home: RoadmapScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('renders Gantt roadmap for epics and milestones with Week/Month/Quarter zoom',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final now = DateTime.now();
    final repo = _FakeRoadmapRepo()
      ..data = RoadmapDataModel(
        projectId: 'p-1',
        projectKey: 'ALP',
        epics: [
          EpicTreeModel(
            id: 'e-1',
            projectId: 'p-1',
            issueNumber: 1,
            title: 'Beta Launch Epic',
            status: IssueStatus.inProgress,
            priority: IssuePriority.high,
            startDate: now,
            endDate: now.add(const Duration(days: 14)),
            totalIssues: 4,
            completedIssues: 3,
            progressPercentage: 75.0,
          ),
        ],
        milestones: [
          MilestoneModel(
            id: 'ms-1',
            projectId: 'p-1',
            name: 'Code Freeze',
            targetDate: now.add(const Duration(days: 10)),
            status: MilestoneStatus.planned,
          ),
        ],
      );
    final issueRepo = _FakeIssueRepo();

    await tester.pumpWidget(buildApp(repo, issueRepo));
    await tester.pumpAndSettle();

    expect(find.text('Beta Launch Epic'), findsWidgets);
    expect(find.text('Code Freeze'), findsWidgets);

    // Switch zoom Week -> Month -> Quarter
    await tester.tap(find.byKey(const Key('roadmap_zoom_month')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('roadmap_zoom_quarter')));
    await tester.pumpAndSettle();
    expect(find.text('Beta Launch Epic'), findsWidgets);
  });

  test('clamps invalid epic endDate before startDate to >= 1 day', () async {
    final now = DateTime(2026, 12, 10);
    final roadmapRepo = _FakeRoadmapRepo()
      ..data = RoadmapDataModel(
        projectId: 'p-1',
        projectKey: 'ALP',
        epics: [
          EpicTreeModel(
            id: 'e-1',
            projectId: 'p-1',
            issueNumber: 1,
            title: 'Clamped Epic',
            status: IssueStatus.inProgress,
            priority: IssuePriority.medium,
            startDate: now,
            endDate: now.add(const Duration(days: 5)),
          ),
        ],
      );
    final issueRepo = _FakeIssueRepo();
    final notifier = RoadmapNotifier(
      projectId: 'p-1',
      roadmapRepo: roadmapRepo,
      issueRepo: issueRepo,
    );
    await notifier.load();

    // Pass endDate earlier than startDate -> notifier clamps endDate to startDate + 1 day
    await notifier.updateEpicDates(
      'e-1',
      startDate: now,
      endDate: now.subtract(const Duration(days: 3)),
    );
    expect(issueRepo.lastUpdatedStart, now);
    expect(issueRepo.lastUpdatedEnd!.isAfter(now), isTrue);
  });

  testWidgets('supports creating milestone, empty state, and error retry', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeRoadmapRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(repo, _FakeIssueRepo()));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);
    repo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('No roadmap items yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new_milestone_button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('milestone_name_field')), 'GA Release');
    await tester.tap(find.byKey(const Key('milestone_save_button')));
    await tester.pumpAndSettle();

    expect(repo.createdMilestoneName, 'GA Release');
    expect(find.text('GA Release'), findsWidgets);
  });
}
