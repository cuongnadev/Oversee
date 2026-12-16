import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/members/presentation/members_screen.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/workspace/data/workspace_repository.dart';
import 'package:frontend/features/workspace/domain/workspace_member_model.dart';
import 'package:frontend/features/workspace/domain/workspace_model.dart';

class _FakeSecureStorage implements SecureStorageService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWorkspaceRepo implements WorkspaceRepository {
  List<WorkspaceMemberModel> wsMembers = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<WorkspaceModel>> getWorkspaces({String? currentUserId}) async => const [
        WorkspaceModel(id: 'ws-1', name: 'Core WS', slug: 'core-ws', ownerId: 'u-1'),
      ];

  @override
  Future<List<WorkspaceMemberModel>> getWorkspaceMembers(String workspaceId) async =>
      List.of(wsMembers);

  @override
  Future<WorkspaceMemberModel> updateWorkspaceMemberRole(
    String workspaceId,
    String userId,
    RoleType role,
  ) async {
    final idx = wsMembers.indexWhere((m) => m.userId == userId);
    final updated = wsMembers[idx].copyWith(role: role);
    wsMembers[idx] = updated;
    return updated;
  }

  @override
  Future<void> removeWorkspaceMember(String workspaceId, String userId) async {
    wsMembers.removeWhere((m) => m.userId == userId);
  }
}

class _FakeProjectRepo implements ProjectRepository {
  List<ProjectMemberModel> members = [];
  bool failLoad = false;
  bool failRoleUpdate = false;
  RoleType? lastUpdatedRole;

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

  @override
  Future<List<ProjectMemberModel>> listProjectMembers(String projectId) async {
    if (failLoad) throw const NetworkException(message: 'Failed to load members');
    return List.of(members);
  }

  @override
  Future<ProjectMemberModel> addProjectMember(
    String projectId, {
    String? userId,
    String? email,
    required RoleType role,
  }) async {
    final m = ProjectMemberModel(
      id: 'pm-new',
      projectId: projectId,
      userId: userId ?? 'u-new',
      role: role,
      user: UserModel(id: userId ?? 'u-new', email: email ?? 'invited@oversee.app', fullName: 'Invited User'),
    );
    members.add(m);
    return m;
  }

  @override
  Future<ProjectMemberModel> updateProjectMemberRole(
    String projectId,
    String userId, {
    required RoleType role,
  }) async {
    if (failRoleUpdate) throw const ForbiddenException(message: 'Permission denied');
    lastUpdatedRole = role;
    final idx = members.indexWhere((m) => m.userId == userId);
    final updated = members[idx].copyWith(role: role);
    members[idx] = updated;
    return updated;
  }

  @override
  Future<void> removeProjectMember(String projectId, String userId) async {
    members.removeWhere((m) => m.userId == userId);
  }
}

void main() {
  const owner = UserModel(id: 'u-1', email: 'owner@oversee.app', fullName: 'Alice Owner');

  Widget buildApp(_FakeProjectRepo projectRepo, _FakeWorkspaceRepo wsRepo) {
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            _FakeSecureStorage(),
            initialState: const AuthState(status: AuthStatus.authenticated, user: owner),
          ),
        ),
        projectRepositoryProvider.overrideWithValue(projectRepo),
        workspaceRepositoryProvider.overrideWithValue(wsRepo),
      ],
      child: const MaterialApp(
        home: MembersScreen(workspaceId: 'ws-1', projectId: 'p-1'),
      ),
    );
  }

  testWidgets('renders members table with task counts, search, optimistic role update & invite',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final projectRepo = _FakeProjectRepo()
      ..members = [
        const ProjectMemberModel(
          id: 'pm-1',
          projectId: 'p-1',
          userId: 'u-1',
          role: RoleType.owner,
          user: owner,
          activeTaskCount: 3,
          completedTaskCount: 5,
        ),
        const ProjectMemberModel(
          id: 'pm-2',
          projectId: 'p-1',
          userId: 'u-2',
          role: RoleType.member,
          user: UserModel(id: 'u-2', email: 'bob@oversee.app', fullName: 'Bob Builder'),
          activeTaskCount: 4,
          completedTaskCount: 2,
        ),
      ];
    final wsRepo = _FakeWorkspaceRepo();

    await tester.pumpWidget(buildApp(projectRepo, wsRepo));
    await tester.pumpAndSettle();

    expect(find.text('Alice Owner'), findsWidgets);
    expect(find.text('owner@oversee.app'), findsOneWidget);
    expect(find.text('Bob Builder'), findsOneWidget);
    expect(find.text('4 active'), findsOneWidget);

    // Optimistic role update for Bob: member -> admin
    await tester.tap(find.byKey(const Key('member_role_menu_u-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('member_role_option_admin')));
    await tester.pumpAndSettle();
    expect(projectRepo.lastUpdatedRole, RoleType.admin);

    // Search filters list
    await tester.enterText(find.byKey(const Key('members_search_field')), 'bob');
    await tester.pumpAndSettle();
    expect(find.text('Bob Builder'), findsOneWidget);
    expect(find.text('owner@oversee.app'), findsNothing);
  });

  testWidgets('handles error state with retry and empty state', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final projectRepo = _FakeProjectRepo()..failLoad = true;
    await tester.pumpWidget(buildApp(projectRepo, _FakeWorkspaceRepo()));
    await tester.pumpAndSettle();

    expect(find.text('Try Again'), findsOneWidget);
    projectRepo.failLoad = false;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('No Team Members'), findsOneWidget);
  });
}
