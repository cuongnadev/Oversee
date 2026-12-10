import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/workspace/data/workspace_repository.dart';

enum MembersScope { project, workspace }

class MembersDirectoryArgs extends Equatable {
  final String workspaceId;
  final String projectId;

  const MembersDirectoryArgs({required this.workspaceId, required this.projectId});

  @override
  List<Object?> get props => [workspaceId, projectId];
}

class DirectoryMemberItem extends Equatable {
  final String membershipId;
  final String userId;
  final RoleType role;
  final UserModel? user;
  final int activeTaskCount;
  final int completedTaskCount;

  const DirectoryMemberItem({
    required this.membershipId,
    required this.userId,
    required this.role,
    this.user,
    this.activeTaskCount = 0,
    this.completedTaskCount = 0,
  });

  String get displayName => user?.fullName ?? 'Unknown User';
  String get email => user?.email ?? '';

  DirectoryMemberItem copyWith({RoleType? role}) {
    return DirectoryMemberItem(
      membershipId: membershipId,
      userId: userId,
      role: role ?? this.role,
      user: user,
      activeTaskCount: activeTaskCount,
      completedTaskCount: completedTaskCount,
    );
  }

  @override
  List<Object?> get props => [
        membershipId,
        userId,
        role,
        user,
        activeTaskCount,
        completedTaskCount,
      ];
}

class MembersDirectoryState extends Equatable {
  final List<DirectoryMemberItem> members;
  final MembersScope scope;
  final String searchQuery;
  final RoleType? roleFilter;
  final RoleType? currentUserRole;
  final String? currentUserId;
  final bool isLoading;
  final String? errorMessage;
  final String? toastError;

  const MembersDirectoryState({
    this.members = const [],
    this.scope = MembersScope.project,
    this.searchQuery = '',
    this.roleFilter,
    this.currentUserRole,
    this.currentUserId,
    this.isLoading = false,
    this.errorMessage,
    this.toastError,
  });

  bool get canManage =>
      currentUserRole == RoleType.owner || currentUserRole == RoleType.admin;
  bool get isOwner => currentUserRole == RoleType.owner;

  List<DirectoryMemberItem> get filteredMembers {
    final q = searchQuery.trim().toLowerCase();
    return members.where((m) {
      if (roleFilter != null && m.role != roleFilter) return false;
      if (q.isNotEmpty) {
        return m.displayName.toLowerCase().contains(q) ||
            m.email.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  MembersDirectoryState copyWith({
    List<DirectoryMemberItem>? members,
    MembersScope? scope,
    String? searchQuery,
    RoleType? roleFilter,
    bool clearRoleFilter = false,
    RoleType? currentUserRole,
    bool clearCurrentUserRole = false,
    String? currentUserId,
    bool? isLoading,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return MembersDirectoryState(
      members: members ?? this.members,
      scope: scope ?? this.scope,
      searchQuery: searchQuery ?? this.searchQuery,
      roleFilter: clearRoleFilter ? null : (roleFilter ?? this.roleFilter),
      currentUserRole: clearCurrentUserRole
          ? null
          : (currentUserRole ?? this.currentUserRole),
      currentUserId: currentUserId ?? this.currentUserId,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [
        members,
        scope,
        searchQuery,
        roleFilter,
        currentUserRole,
        currentUserId,
        isLoading,
        errorMessage,
        toastError,
      ];
}

class MembersDirectoryNotifier extends StateNotifier<MembersDirectoryState> {
  final MembersDirectoryArgs args;
  final ProjectRepository _projectRepo;
  final WorkspaceRepository _workspaceRepo;
  final String? _currentUserId;

  MembersDirectoryNotifier({
    required this.args,
    required ProjectRepository projectRepo,
    required WorkspaceRepository workspaceRepo,
    required String? currentUserId,
  })  : _projectRepo = projectRepo,
        _workspaceRepo = workspaceRepo,
        _currentUserId = currentUserId,
        super(MembersDirectoryState(isLoading: true, currentUserId: currentUserId));

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final List<DirectoryMemberItem> list;
      if (state.scope == MembersScope.project) {
        final raw = await _projectRepo.listProjectMembers(args.projectId);
        list = raw
            .map(
              (m) => DirectoryMemberItem(
                membershipId: m.id,
                userId: m.userId,
                role: m.role,
                user: m.user,
                activeTaskCount: m.activeTaskCount,
                completedTaskCount: m.completedTaskCount,
              ),
            )
            .toList();
      } else {
        final raw = await _workspaceRepo.getWorkspaceMembers(args.workspaceId);
        list = raw
            .map(
              (m) => DirectoryMemberItem(
                membershipId: m.id,
                userId: m.userId,
                role: m.role,
                user: m.user,
                activeTaskCount: m.activeTaskCount,
                completedTaskCount: m.completedTaskCount,
              ),
            )
            .toList();
      }

      RoleType? myRole;
      if (_currentUserId != null) {
        for (final m in list) {
          if (m.userId == _currentUserId) {
            myRole = m.role;
            break;
          }
        }
        // Inherit Workspace OWNER/ADMIN privileges when viewing Project scope
        if (state.scope == MembersScope.project &&
            myRole != RoleType.owner) {
          try {
            final wsMembers = await _workspaceRepo.getWorkspaceMembers(args.workspaceId);
            for (final wm in wsMembers) {
              if (wm.userId == _currentUserId &&
                  (wm.role == RoleType.owner || wm.role == RoleType.admin)) {
                if (myRole == null || wm.role == RoleType.owner) {
                  myRole = wm.role;
                }
                break;
              }
            }
          } catch (_) {
            // Non-fatal fallback if workspace member query fails
          }
        }
      }

      state = state.copyWith(
        members: list,
        currentUserRole: myRole,
        clearCurrentUserRole: myRole == null,
        isLoading: false,
        errorMessage: () => null,
      );
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load members: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  Future<void> setScope(MembersScope scope) async {
    if (state.scope == scope) return;
    state = state.copyWith(scope: scope);
    await load();
  }

  void setSearch(String q) => state = state.copyWith(searchQuery: q);

  void setRoleFilter(RoleType? role) => state = state.copyWith(
        roleFilter: role,
        clearRoleFilter: role == null,
      );

  void clearToastError() => state = state.copyWith(toastError: () => null);

  Future<bool> inviteMember({required String email, required RoleType role}) async {
    try {
      if (state.scope == MembersScope.project) {
        await _projectRepo.addProjectMember(
          args.projectId,
          email: email,
          role: role,
        );
      } else {
        await _workspaceRepo.addWorkspaceMember(
          args.workspaceId,
          email: email,
          role: role,
        );
      }
      await load();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> updateRole(String userId, RoleType newRole) async {
    final idx = state.members.indexWhere((m) => m.userId == userId);
    if (idx == -1) return false;
    final prev = List<DirectoryMemberItem>.from(state.members);
    if (prev[idx].role == newRole) return true;

    final next = List<DirectoryMemberItem>.from(prev);
    next[idx] = prev[idx].copyWith(role: newRole);
    state = state.copyWith(members: next, toastError: () => null);

    try {
      if (state.scope == MembersScope.project) {
        await _projectRepo.updateProjectMemberRole(
          args.projectId,
          userId,
          role: newRole,
        );
      } else {
        await _workspaceRepo.updateWorkspaceMemberRole(
          args.workspaceId,
          userId,
          newRole,
        );
      }
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(members: prev, toastError: () => msg);
      return false;
    }
  }

  Future<bool> removeMember(String userId) async {
    final prev = List<DirectoryMemberItem>.from(state.members);
    final next = prev.where((m) => m.userId != userId).toList();
    state = state.copyWith(members: next, toastError: () => null);

    try {
      if (state.scope == MembersScope.project) {
        await _projectRepo.removeProjectMember(args.projectId, userId);
      } else {
        await _workspaceRepo.removeWorkspaceMember(args.workspaceId, userId);
      }
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(members: prev, toastError: () => msg);
      return false;
    }
  }
}

final membersDirectoryProvider = StateNotifierProvider.autoDispose
    .family<MembersDirectoryNotifier, MembersDirectoryState, MembersDirectoryArgs>(
  (ref, args) {
    final projectRepo = ref.watch(projectRepositoryProvider);
    final wsRepo = ref.watch(workspaceRepositoryProvider);
    final userId = ref.watch(authNotifierProvider).user?.id;
    final notifier = MembersDirectoryNotifier(
      args: args,
      projectRepo: projectRepo,
      workspaceRepo: wsRepo,
      currentUserId: userId,
    );
    notifier.load();
    return notifier;
  },
);
