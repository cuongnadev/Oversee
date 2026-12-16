import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/inbox/presentation/inbox_screen.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/notifications/data/notification_repository.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';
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
  Future<IssueModel> getIssue(String issueId) async => IssueModel(
        id: issueId,
        projectId: 'p-1',
        projectKey: 'ALP',
        issueNumber: 7,
        title: 'Selected Inbox Issue',
        status: IssueStatus.inProgress,
        priority: IssuePriority.high,
        reporterId: 'u-2',
        assigneeId: 'u-1',
      );
}

class _FakeNotificationRepo implements NotificationRepository {
  List<NotificationModel> items = [];
  bool failLoad = false;
  bool failUpdate = false;
  String lastTab = 'all';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<NotificationPageModel> listNotifications({
    String tab = 'all',
    String? workspaceId,
    String? projectId,
    int page = 1,
    int pageSize = 30,
  }) async {
    lastTab = tab;
    if (failLoad) throw const NetworkException(message: 'Offline');
    final now = DateTime.now();
    final filtered = items.where((n) {
      final isSnoozed = n.snoozedUntil != null && n.snoozedUntil!.isAfter(now);
      if (tab == 'archived') return n.isArchived;
      if (tab == 'snoozed') return !n.isArchived && isSnoozed;
      if (n.isArchived || isSnoozed) return false;
      if (tab == 'unread') return !n.isRead;
      if (tab == 'mentioned') return n.type == NotificationEventType.mentioned;
      if (tab == 'assigned') return n.type == NotificationEventType.assigned;
      return true;
    }).toList();
    final unreadCount = items
        .where((n) =>
            !n.isArchived &&
            !n.isRead &&
            (n.snoozedUntil == null || !n.snoozedUntil!.isAfter(now)))
        .length;
    return NotificationPageModel(
      items: filtered,
      total: filtered.length,
      unreadCount: unreadCount,
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<NotificationModel> updateNotification(
    String notificationId, {
    bool? isRead,
    bool? isArchived,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
  }) async {
    if (failUpdate) throw const ServerException(message: 'Update failed');
    final idx = items.indexWhere((i) => i.id == notificationId);
    final cur = items[idx];
    final updated = cur.copyWith(
      isRead: isRead ?? cur.isRead,
      isArchived: isArchived ?? cur.isArchived,
      snoozedUntil: snoozedUntil,
      clearSnooze: clearSnooze,
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<int> markAllRead({String? workspaceId, String? projectId}) async {
    int count = 0;
    items = items.map((n) {
      if (!n.isRead && !n.isArchived) {
        count++;
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();
    return count;
  }
}

void main() {
  const user = UserModel(id: 'u-1', email: 'dev@oversee.app', fullName: 'Dev User');

  Widget buildApp(_FakeNotificationRepo repo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(status: AuthStatus.authenticated, user: user),
          ),
        ),
        notificationRepositoryProvider.overrideWithValue(repo),
        issueRepositoryProvider.overrideWithValue(_FakeIssueRepo()),
        projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
        workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
      ],
      child: const MaterialApp(
        home: InboxScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('renders split-view list, filters, optimistic read/archive/snooze & rollback',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeNotificationRepo()
      ..items = [
        NotificationModel(
          id: 'n-1',
          recipientId: 'u-1',
          projectId: 'p-1',
          issueId: 'i-7',
          type: NotificationEventType.mentioned,
          title: 'Alice mentioned you in ALP-7',
          body: 'Please review the PR',
          isRead: false,
          createdAt: DateTime.now(),
          issue: const NotificationIssueSummary(
            id: 'i-7',
            projectId: 'p-1',
            projectKey: 'ALP',
            issueNumber: 7,
            title: 'Selected Inbox Issue',
            status: IssueStatus.inProgress,
            priority: IssuePriority.high,
          ),
        ),
        NotificationModel(
          id: 'n-2',
          recipientId: 'u-1',
          projectId: 'p-1',
          type: NotificationEventType.assigned,
          title: 'Bob assigned you to ALP-8',
          isRead: false,
          createdAt: DateTime.now(),
        ),
      ];

    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Alice mentioned you in ALP-7'), findsOneWidget);
    expect(find.text('Bob assigned you to ALP-8'), findsOneWidget);

    // Filter to Mentioned tab
    await tester.tap(find.byKey(const Key('inbox_tab_mentioned')));
    await tester.pumpAndSettle();
    expect(repo.lastTab, 'mentioned');
    expect(find.text('Alice mentioned you in ALP-7'), findsOneWidget);
    expect(find.text('Bob assigned you to ALP-8'), findsNothing);

    // Archive n-1 optimistically
    await tester.tap(find.byKey(const Key('inbox_archive_n-1')));
    await tester.pumpAndSettle();
    expect(find.text('Alice mentioned you in ALP-7'), findsNothing);

    // Switch back to All -> n-2 remains, force error on mark read to verify rollback toast
    await tester.tap(find.byKey(const Key('inbox_tab_all')));
    await tester.pumpAndSettle();
    expect(find.text('Bob assigned you to ALP-8'), findsOneWidget);

    repo.failUpdate = true;
    await tester.tap(find.byKey(const Key('inbox_toggle_read_n-2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Update failed'), findsOneWidget);
  });

  testWidgets('shows error view with retry and empty state when clear', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeNotificationRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);
    repo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('Your inbox is clear'), findsOneWidget);
  });
}
