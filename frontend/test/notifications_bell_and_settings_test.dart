import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/notifications/data/notification_repository.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';
import 'package:frontend/features/notifications/presentation/notification_settings_screen.dart';
import 'package:frontend/features/notifications/presentation/widgets/notification_bell_button.dart';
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

class _FakeNotifRepo implements NotificationRepository {
  NotificationPreferencesModel prefs = const NotificationPreferencesModel();
  List<NotificationModel> items = [];
  bool failUpdatePref = false;
  bool markedAllRead = false;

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
    return NotificationPageModel(
      items: items,
      total: items.length,
      unreadCount: items.where((i) => !i.isRead).length,
    );
  }

  @override
  Future<int> markAllRead({String? workspaceId, String? projectId}) async {
    markedAllRead = true;
    items = items.map((i) => i.copyWith(isRead: true)).toList();
    return items.length;
  }

  @override
  Future<NotificationPreferencesModel> getPreferences() async => prefs;

  @override
  Future<NotificationPreferencesModel> updatePreferences(
    Map<String, dynamic> patch,
  ) async {
    if (failUpdatePref) throw const ServerException(message: 'Save failed');
    prefs = prefs.copyWith(
      inAppEnabled: patch['in_app_enabled'] as bool?,
      emailEnabled: patch['email_enabled'] as bool?,
      onAssigned: patch['on_assigned'] as bool?,
      onMentioned: patch['on_mentioned'] as bool?,
      onComment: patch['on_comment'] as bool?,
      onStatusChange: patch['on_status_change'] as bool?,
      onSprintChange: patch['on_sprint_change'] as bool?,
    );
    return prefs;
  }
}

void main() {
  const user = UserModel(id: 'u-1', email: 'dev@oversee.app', fullName: 'Dev User');

  testWidgets('NotificationSettingsScreen toggles in-app/email optimistically and rolls back on error',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _FakeNotifRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            (ref) => AuthNotifier(
              _FakeSecureStorage(),
              initialState: const AuthState(status: AuthStatus.authenticated, user: user),
            ),
          ),
          notificationRepositoryProvider.overrideWithValue(repo),
          projectRepositoryProvider.overrideWithValue(_FakeProjectRepo()),
          workspaceRepositoryProvider.overrideWithValue(_FakeWorkspaceRepo()),
        ],
        child: const MaterialApp(
          home: NotificationSettingsScreen(workspaceId: 'ws-1', projectId: 'p-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pref_toggle_email_enabled')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pref_toggle_email_enabled')));
    await tester.pumpAndSettle();
    expect(repo.prefs.emailEnabled, isFalse);

    // Force failure and confirm rollback toast
    repo.failUpdatePref = true;
    await tester.tap(find.byKey(const Key('pref_toggle_in_app_enabled')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Save failed'), findsOneWidget);
    expect(repo.prefs.inAppEnabled, isTrue);
  });

  testWidgets('NotificationBellButton renders unread badge and marks all read', (tester) async {
    final repo = _FakeNotifRepo()
      ..items = [
        NotificationModel(
          id: 'n-1',
          recipientId: 'u-1',
          type: NotificationEventType.assigned,
          title: 'Assigned to ALP-1',
          isRead: false,
          createdAt: DateTime.now(),
        ),
      ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            (ref) => AuthNotifier(
              _FakeSecureStorage(),
              initialState: const AuthState(status: AuthStatus.authenticated, user: user),
            ),
          ),
          notificationRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: NotificationBellButton(
                workspaceId: 'ws-1',
                projectId: 'p-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open bell popover
    await tester.tap(find.byKey(const Key('topbar_notifications_bell')));
    await tester.pumpAndSettle();
    expect(find.text('Assigned to ALP-1'), findsOneWidget);

    // Mark all read
    await tester.tap(find.byKey(const Key('bell_mark_all_read')));
    await tester.pumpAndSettle();
    expect(repo.markedAllRead, isTrue);
  });
}
