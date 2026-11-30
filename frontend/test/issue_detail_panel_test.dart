import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/application/issue_detail_provider.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_activity_model.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_panel.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';
import 'package:frontend/features/project/domain/project_model.dart';

class FakeDetailIssueRepository implements IssueRepository {
  late IssueModel mockIssue;
  List<IssueModel> mockSubIssues = [];
  List<IssueModel> mockEpics = [];
  List<IssueActivityModel> mockActivities = [];
  List<IssueCommentModel> mockComments = [];
  List<IssueLinkModel> mockLinks = [];
  List<IssueAttachmentModel> mockAttachments = [];
  bool shouldThrowOnUpdate = false;
  int updateIssueCallCount = 0;
  int updateStatusCallCount = 0;
  int updateAssigneeCallCount = 0;
  int updatePriorityCallCount = 0;
  int createSubIssueCallCount = 0;
  int deleteIssueCallCount = 0;
  int watchCallCount = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<IssueModel> getIssue(String issueId) async => mockIssue;

  @override
  Future<List<IssueModel>> listSubIssues(String issueId) async => List.from(mockSubIssues);

  @override
  Future<List<IssueActivityModel>> listIssueActivities(String issueId) async =>
      List.from(mockActivities);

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
    final items = type == IssueType.epic ? mockEpics : [mockIssue, ...mockEpics];
    return IssuePageModel(
      items: items,
      total: items.length,
      page: 1,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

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
    String? parentId,
    bool clearParent = false,
    double? estimate,
    String? assigneeId,
    String? sprintId,
    bool clearSprint = false,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
  }) async {
    updateIssueCallCount++;
    if (shouldThrowOnUpdate) {
      throw const AppException(message: 'Failed to update issue');
    }
    mockIssue = mockIssue.copyWith(
      title: title ?? mockIssue.title,
      description: description ?? mockIssue.description,
      type: type ?? mockIssue.type,
      status: status ?? mockIssue.status,
      priority: priority ?? mockIssue.priority,
      label: label,
      clearLabel: clearLabel,
      parentId: parentId,
      clearParent: clearParent,
      estimate: estimate ?? mockIssue.estimate,
      assigneeId: assigneeId ?? mockIssue.assigneeId,
      sprintId: sprintId,
      clearSprint: clearSprint,
      startDate: startDate,
      clearStartDate: clearStartDate,
      endDate: endDate,
      clearEndDate: clearEndDate,
    );
    return mockIssue;
  }

  @override
  Future<IssueModel> updateIssueStatus(
    String issueId, {
    required IssueStatus status,
    bool? allowOpenSubissues,
  }) async {
    updateStatusCallCount++;
    if (shouldThrowOnUpdate) {
      throw const AppException(message: 'Failed to update status');
    }
    final subIdx = mockSubIssues.indexWhere((s) => s.id == issueId);
    if (subIdx != -1) {
      mockSubIssues[subIdx] = mockSubIssues[subIdx].copyWith(status: status);
      return mockSubIssues[subIdx];
    }
    mockIssue = mockIssue.copyWith(status: status);
    return mockIssue;
  }

  @override
  Future<IssueModel> updateIssueAssignee(String issueId, String? assigneeId) async {
    updateAssigneeCallCount++;
    mockIssue = mockIssue.copyWith(assigneeId: assigneeId, clearAssignee: assigneeId == null);
    return mockIssue;
  }

  @override
  Future<IssueModel> updateIssuePriority(String issueId, IssuePriority priority) async {
    updatePriorityCallCount++;
    mockIssue = mockIssue.copyWith(priority: priority);
    return mockIssue;
  }

  @override
  Future<IssueModel> createSubIssue(
    String projectId,
    String parentIssueId, {
    required String title,
    IssuePriority priority = IssuePriority.medium,
    double? estimate,
    String? assigneeId,
  }) async {
    createSubIssueCallCount++;
    final sub = IssueModel(
      id: 'sub-${mockSubIssues.length + 1}',
      projectId: projectId,
      issueNumber: 200 + mockSubIssues.length + 1,
      title: title,
      type: IssueType.subtask,
      status: IssueStatus.todo,
      priority: priority,
      estimate: estimate,
      parentId: parentIssueId,
      reporterId: 'u-1',
    );
    mockSubIssues.add(sub);
    return sub;
  }

  @override
  Future<void> deleteIssue(String issueId) async {
    deleteIssueCallCount++;
    mockSubIssues.removeWhere((s) => s.id == issueId);
  }

  @override
  Future<List<IssueCommentModel>> listIssueComments(String issueId) async =>
      List.from(mockComments);

  @override
  Future<IssueCommentModel> createIssueComment(String issueId, String body) async {
    final c = IssueCommentModel(
      id: 'c-${mockComments.length + 1}',
      issueId: issueId,
      authorId: 'u-alice',
      body: body,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      author: const UserModel(id: 'u-alice', email: 'alice@oversee.local', fullName: 'Alice Dev'),
    );
    mockComments.add(c);
    return c;
  }

  @override
  Future<void> deleteIssueComment(String issueId, String commentId) async {
    mockComments.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<({bool isWatching, int watcherCount})> watchIssue(String issueId) async {
    watchCallCount++;
    mockIssue = mockIssue.copyWith(isWatching: true, watcherCount: mockIssue.watcherCount + 1);
    return (isWatching: true, watcherCount: mockIssue.watcherCount);
  }

  @override
  Future<({bool isWatching, int watcherCount})> unwatchIssue(String issueId) async {
    watchCallCount++;
    final next = (mockIssue.watcherCount - 1).clamp(0, 999);
    mockIssue = mockIssue.copyWith(isWatching: false, watcherCount: next);
    return (isWatching: false, watcherCount: next);
  }

  @override
  Future<List<IssueLinkModel>> listIssueLinks(String issueId) async => List.from(mockLinks);

  @override
  Future<IssueLinkModel> createIssueLink(
    String issueId, {
    required IssueLinkType linkType,
    String? targetIssueId,
    String? url,
    String? title,
  }) async {
    final l = IssueLinkModel(
      id: 'l-${mockLinks.length + 1}',
      issueId: issueId,
      targetIssueId: targetIssueId,
      linkType: linkType,
      url: url,
      title: title,
      createdBy: 'u-alice',
      createdAt: DateTime.now(),
    );
    mockLinks.add(l);
    return l;
  }

  @override
  Future<void> deleteIssueLink(String issueId, String linkId) async {
    mockLinks.removeWhere((l) => l.id == linkId);
  }

  @override
  Future<List<IssueAttachmentModel>> listIssueAttachments(String issueId) async =>
      List.from(mockAttachments);

  @override
  Future<IssueAttachmentModel> createIssueAttachment(
    String issueId, {
    required String fileName,
    required String fileUrl,
    String? mimeType,
    int? fileSize,
  }) async {
    final a = IssueAttachmentModel(
      id: 'a-${mockAttachments.length + 1}',
      issueId: issueId,
      uploadedBy: 'u-alice',
      fileName: fileName,
      fileUrl: fileUrl,
      mimeType: mimeType,
      fileSize: fileSize,
      createdAt: DateTime.now(),
    );
    mockAttachments.add(a);
    return a;
  }

  @override
  Future<void> deleteIssueAttachment(String issueId, String attachmentId) async {
    mockAttachments.removeWhere((a) => a.id == attachmentId);
  }
}

class FakeDetailProjectRepository implements ProjectRepository {
  List<ProjectMemberModel> mockMembers = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<ProjectModel> getProject(String projectId) async {
    return const ProjectModel(id: 'proj-1', workspaceId: 'ws-1', name: 'Oversee', key: 'OVS');
  }

  @override
  Future<List<ProjectMemberModel>> listProjectMembers(String projectId) async {
    return List.from(mockMembers);
  }
}

void main() {
  final testDate = DateTime(2026, 11, 16, 1, 0, 0);

  const testEpic = IssueModel(
    id: 'epic-1',
    projectId: 'proj-1',
    issueNumber: 1,
    title: 'Design System',
    type: IssueType.epic,
    reporterId: 'u-rep',
  );

  const testParentIssue = IssueModel(
    id: 'iss-parent-1',
    projectId: 'proj-1',
    issueNumber: 101,
    title: 'Implement Authentication Architecture',
    description: '### Context\nNeed to support JWT token refresh.',
    type: IssueType.story,
    status: IssueStatus.inProgress,
    priority: IssuePriority.high,
    label: 'Frontend',
    estimate: 8.0,
    parentId: 'epic-1',
    reporterId: 'u-rep',
    reporter: UserModel(id: 'u-rep', email: 'linh@oversee.local', fullName: 'Linh Phuong'),
    assignee: UserModel(id: 'u-alice', email: 'alice@oversee.local', fullName: 'Alice Dev'),
    subIssueCount: 2,
    completedSubIssueCount: 1,
  );

  final testSubIssues = [
    const IssueModel(
      id: 'sub-1',
      projectId: 'proj-1',
      issueNumber: 102,
      title: 'Build token storage',
      type: IssueType.subtask,
      status: IssueStatus.done,
      priority: IssuePriority.medium,
      estimate: 3.0,
      reporterId: 'u-rep',
      parentId: 'iss-parent-1',
    ),
    const IssueModel(
      id: 'sub-2',
      projectId: 'proj-1',
      issueNumber: 103,
      title: 'Write token rotation unit tests',
      type: IssueType.subtask,
      status: IssueStatus.todo,
      priority: IssuePriority.low,
      estimate: 2.0,
      reporterId: 'u-rep',
      parentId: 'iss-parent-1',
    ),
  ];

  final testActivities = [
    IssueActivityModel(
      id: 'act-1',
      issueId: 'iss-parent-1',
      actorId: 'u-1',
      action: 'created',
      createdAt: testDate.subtract(const Duration(hours: 3)),
      actorName: 'Cuong Nguyen',
    ),
    IssueActivityModel(
      id: 'act-2',
      issueId: 'iss-parent-1',
      actorId: 'u-1',
      action: 'status_changed',
      oldValue: 'To Do',
      newValue: 'In Progress',
      createdAt: testDate.subtract(const Duration(minutes: 45)),
      actorName: 'Cuong Nguyen',
    ),
  ];

  final testMembers = [
    const ProjectMemberModel(
      id: 'pm-1',
      projectId: 'proj-1',
      userId: 'u-alice',
      role: RoleType.member,
      user: UserModel(id: 'u-alice', email: 'alice@oversee.local', fullName: 'Alice Dev'),
    ),
    const ProjectMemberModel(
      id: 'pm-2',
      projectId: 'proj-1',
      userId: 'u-bob',
      role: RoleType.member,
      user: UserModel(id: 'u-bob', email: 'bob@oversee.local', fullName: 'Bob Dev'),
    ),
  ];

  group('IssueActivityModel Unit Tests', () {
    test('serializes and deserializes accurately from JSON', () {
      final act = testActivities[1];
      final json = act.toJson();
      expect(json['action'], 'status_changed');
      expect(json['old_value'], 'To Do');
      expect(json['new_value'], 'In Progress');

      final reconstructed = IssueActivityModel.fromJson(json);
      expect(reconstructed.id, act.id);
      expect(reconstructed.actionLabel, 'changed status');
      expect(reconstructed.transitionText, 'To Do  →  In Progress');
      expect(reconstructed.actorName, 'Cuong Nguyen');
    });

    test('generates correct actionLabel for various action types', () {
      expect(
        IssueActivityModel(id: '1', issueId: 'i', actorId: 'a', action: 'priority_changed', createdAt: testDate)
            .actionLabel,
        'changed priority',
      );
      expect(
        IssueActivityModel(id: '2', issueId: 'i', actorId: 'a', action: 'assignee_changed', createdAt: testDate)
            .actionLabel,
        'changed assignee',
      );
      expect(
        IssueActivityModel(id: '3', issueId: 'i', actorId: 'a', action: 'label_changed', createdAt: testDate)
            .actionLabel,
        'updated label',
      );
    });
  });

  group('IssueDetailNotifier Unit Tests', () {
    late FakeDetailIssueRepository issueRepo;
    late FakeDetailProjectRepository projectRepo;

    setUp(() {
      issueRepo = FakeDetailIssueRepository()
        ..mockIssue = testParentIssue
        ..mockSubIssues = List.from(testSubIssues)
        ..mockEpics = [testEpic]
        ..mockActivities = List.from(testActivities);
      projectRepo = FakeDetailProjectRepository()..mockMembers = List.from(testMembers);
    });

    test('loadDetails loads issue, sub-issues, activities, members, and epics', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );

      await notifier.loadDetails();

      expect(notifier.state.isLoading, isFalse);
      expect(notifier.state.subIssues.length, 2);
      expect(notifier.state.activities.length, 2);
      expect(notifier.state.members.length, 2);
      expect(notifier.state.epics.length, 1);
      expect(notifier.state.totalSubIssues, 2);
      expect(notifier.state.completedSubIssues, 1);
      expect(notifier.state.subIssuesProgress, 0.5);
    });

    test('updateTitle updates state and calls repository', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );

      final success = await notifier.updateTitle('Brand New Title');
      expect(success, isTrue);
      expect(notifier.state.issue.title, 'Brand New Title');
      expect(issueRepo.updateIssueCallCount, 1);
    });

    test('updateStatus blocks Done transition when open sub-issues exist', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );
      await notifier.loadDetails();

      final success = await notifier.updateStatus(IssueStatus.done);
      expect(success, isFalse);
      expect(notifier.state.errorMessage, contains('Cannot move to Done'));
      expect(notifier.state.issue.status, IssueStatus.inProgress);
    });

    test('updateStatus allows transition when allowed or sub-issues resolved', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );
      await notifier.loadDetails();

      final success = await notifier.updateStatus(IssueStatus.done, allowOpenSubissues: true);
      expect(success, isTrue);
      expect(notifier.state.issue.status, IssueStatus.done);
    });

    test('updatePriority and updateAssignee update state', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );

      await notifier.updatePriority(IssuePriority.urgent);
      expect(notifier.state.issue.priority, IssuePriority.urgent);
      expect(issueRepo.updatePriorityCallCount, 1);

      await notifier.updateAssignee('u-bob');
      expect(notifier.state.issue.assigneeId, 'u-bob');
      expect(issueRepo.updateAssigneeCallCount, 1);
    });

    test('createSubTask and toggleSubTaskStatus recalculate progress', () async {
      final notifier = IssueDetailNotifier(
        projectId: 'proj-1',
        initialIssue: testParentIssue,
        issueRepository: issueRepo,
        projectRepository: projectRepo,
      );
      await notifier.loadDetails();

      expect(await notifier.createSubTask('New third subtask', estimate: 1.0), isTrue);
      expect(notifier.state.subIssues.length, 3);
      expect(issueRepo.createSubIssueCallCount, 1);

      expect(await notifier.toggleSubTaskStatus('sub-2', true), isTrue);
      expect(notifier.state.completedSubIssues, 2);
    });
  });

  group('Renovated IssueDetailPanel Widget Tests', () {
    late FakeDetailIssueRepository fakeIssueRepo;
    late FakeDetailProjectRepository fakeProjectRepo;

    setUp(() {
      fakeIssueRepo = FakeDetailIssueRepository()
        ..mockIssue = testParentIssue
        ..mockSubIssues = List.from(testSubIssues)
        ..mockEpics = [testEpic]
        ..mockActivities = List.from(testActivities);
      fakeProjectRepo = FakeDetailProjectRepository()..mockMembers = List.from(testMembers);
    });

    Widget createTestWidget({Size size = const Size(1100, 900)}) {
      return ProviderScope(
        overrides: [
          issueRepositoryProvider.overrideWithValue(fakeIssueRepo),
          projectRepositoryProvider.overrideWithValue(fakeProjectRepo),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: const Scaffold(
              body: IssueDetailPanel(
                projectId: 'proj-1',
                projectKey: 'OVS',
                issue: testParentIssue,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('renders header, title, and two-column properties sidebar fields', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestWidget(size: const Size(1200, 1000)));
      await tester.pumpAndSettle();

      expect(find.text('OVS-101'), findsOneWidget);
      expect(find.text('Implement Authentication Architecture'), findsOneWidget);
      expect(find.text('PROPERTIES'), findsOneWidget);
      expect(find.text('In Progress'), findsWidgets);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Design System'), findsOneWidget);
      expect(find.text('Frontend'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Linh Phuong'), findsOneWidget);
      expect(find.text('Watch Issue'), findsOneWidget);
    });

    testWidgets('toggles Description between Markdown preview and Edit mode', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestWidget(size: const Size(1200, 1000)));
      await tester.pumpAndSettle();

      // Default view renders MarkdownBody and shows Edit toggle
      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.byType(MarkdownBody), findsNothing);
      expect(find.text('Preview'), findsOneWidget);

      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownBody), findsOneWidget);
    });

    testWidgets('renders subtasks badge, percentage, inline add, and delete', (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestWidget(size: const Size(1200, 1200)));
      await tester.pumpAndSettle();

      expect(find.text('Subtasks'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Build token storage'), findsOneWidget);

      final addField = find.widgetWithText(TextField, 'Add subtask...');
      expect(addField, findsOneWidget);
      await tester.enterText(addField, 'Check refreshToken expiration');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(fakeIssueRepo.createSubIssueCallCount, 1);
      expect(find.text('Check refreshToken expiration'), findsOneWidget);
    });

    testWidgets('switches between Comments, Activity, and Links tabs and posts a comment',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestWidget(size: const Size(1200, 1200)));
      await tester.pumpAndSettle();

      // Comments tab active by default
      expect(find.text('Start the first discussion.'), findsOneWidget);
      final commentField = find.widgetWithText(
        TextField,
        'Write a comment… Enter to send, Shift+Enter for new line',
      );
      await tester.enterText(commentField, 'Ship it!');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send comment'));
      await tester.pumpAndSettle();

      expect(find.text('Ship it!'), findsOneWidget);

      // Switch to Activity tab
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(find.text('Cuong Nguyen'), findsNWidgets(2));
      expect(find.text('To Do  →  In Progress'), findsOneWidget);

      // Switch to Links tab
      await tester.tap(find.text('Links'));
      await tester.pumpAndSettle();
      expect(find.text('No linked issues or external links yet.'), findsOneWidget);
      expect(find.text('Add link'), findsOneWidget);
    });

    testWidgets('toggles Watch Issue button in properties sidebar', (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestWidget(size: const Size(1200, 1200)));
      await tester.pumpAndSettle();

      expect(find.text('Watch Issue'), findsOneWidget);
      await tester.tap(find.text('Watch Issue'));
      await tester.pumpAndSettle();

      expect(fakeIssueRepo.watchCallCount, 1);
      expect(find.text('Watching (1)'), findsOneWidget);
    });

    testWidgets('IssueDetailPanel.show opens bottom sheet on mobile screens (< 768px) without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      late BuildContext capturedContext;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            issueRepositoryProvider.overrideWithValue(fakeIssueRepo),
            projectRepositoryProvider.overrideWithValue(fakeProjectRepo),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedContext = context;
                return const Scaffold(body: Text('Home'));
              },
            ),
          ),
        ),
      );

      unawaited(
        IssueDetailPanel.show(
          capturedContext,
          projectId: 'proj-1',
          projectKey: 'OVS',
          issue: testParentIssue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(IssueDetailPanel), findsOneWidget);
    });

    testWidgets('IssueDetailPanel.show opens slide-in drawer on desktop screens (>= 768px)',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      late BuildContext capturedContext;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            issueRepositoryProvider.overrideWithValue(fakeIssueRepo),
            projectRepositoryProvider.overrideWithValue(fakeProjectRepo),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedContext = context;
                return const Scaffold(body: Text('Home'));
              },
            ),
          ),
        ),
      );

      unawaited(
        IssueDetailPanel.show(
          capturedContext,
          projectId: 'proj-1',
          projectKey: 'OVS',
          issue: testParentIssue,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(SlideTransition), findsWidgets);
      expect(find.byType(IssueDetailPanel), findsOneWidget);
    });
  });
}
