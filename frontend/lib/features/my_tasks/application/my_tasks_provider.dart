import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_model.dart';

enum MyTasksScope { project, workspace }

enum MyTasksGroupBy { status, dueDate }

enum DueDateBucket { overdue, today, upcoming, noDate }

class MyTasksArgs extends Equatable {
  final String workspaceId;
  final String projectId;

  const MyTasksArgs({required this.workspaceId, required this.projectId});

  @override
  List<Object?> get props => [workspaceId, projectId];
}

class MyTasksState extends Equatable {
  final ProjectModel? project;
  final List<IssueModel> tasks;
  final MyTasksScope scope;
  final MyTasksGroupBy groupBy;
  final String searchQuery;
  final IssuePriority? priorityFilter;
  final IssueStatus? statusFilter;
  final bool showCompleted;
  final bool isLoading;
  final bool isUpdating;
  final String? errorMessage;
  final String? toastError;

  const MyTasksState({
    this.project,
    this.tasks = const [],
    this.scope = MyTasksScope.project,
    this.groupBy = MyTasksGroupBy.status,
    this.searchQuery = '',
    this.priorityFilter,
    this.statusFilter,
    this.showCompleted = true,
    this.isLoading = false,
    this.isUpdating = false,
    this.errorMessage,
    this.toastError,
  });

  String get fallbackProjectKey => project?.key ?? 'OVS';

  List<IssueModel> get filteredTasks {
    final q = searchQuery.trim().toLowerCase();
    return tasks.where((task) {
      if (!showCompleted &&
          (task.status == IssueStatus.done || task.status == IssueStatus.canceled)) {
        return false;
      }
      if (priorityFilter != null && task.priority != priorityFilter) return false;
      if (statusFilter != null && task.status != statusFilter) return false;
      if (q.isNotEmpty) {
        final key = task.formattedKey(fallbackProjectKey).toLowerCase();
        if (!task.title.toLowerCase().contains(q) && !key.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Map<IssueStatus, List<IssueModel>> get groupedByStatus {
    const order = [
      IssueStatus.inProgress,
      IssueStatus.inReview,
      IssueStatus.todo,
      IssueStatus.backlog,
      IssueStatus.done,
      IssueStatus.canceled,
    ];
    final filtered = filteredTasks;
    return {
      for (final s in order)
        s: filtered.where((t) => t.status == s).toList(),
    };
  }

  Map<DueDateBucket, List<IssueModel>> get groupedByDueDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final map = <DueDateBucket, List<IssueModel>>{
      DueDateBucket.overdue: [],
      DueDateBucket.today: [],
      DueDateBucket.upcoming: [],
      DueDateBucket.noDate: [],
    };
    for (final t in filteredTasks) {
      final due = t.endDate;
      if (due == null) {
        map[DueDateBucket.noDate]!.add(t);
      } else {
        final dueDay = DateTime(due.year, due.month, due.day);
        if (dueDay.isBefore(today) &&
            t.status != IssueStatus.done &&
            t.status != IssueStatus.canceled) {
          map[DueDateBucket.overdue]!.add(t);
        } else if (!dueDay.isBefore(today) && dueDay.isBefore(tomorrow)) {
          map[DueDateBucket.today]!.add(t);
        } else if (!dueDay.isBefore(tomorrow)) {
          map[DueDateBucket.upcoming]!.add(t);
        } else {
          map[DueDateBucket.noDate]!.add(t);
        }
      }
    }
    return map;
  }

  MyTasksState copyWith({
    ProjectModel? project,
    List<IssueModel>? tasks,
    MyTasksScope? scope,
    MyTasksGroupBy? groupBy,
    String? searchQuery,
    IssuePriority? priorityFilter,
    bool clearPriorityFilter = false,
    IssueStatus? statusFilter,
    bool clearStatusFilter = false,
    bool? showCompleted,
    bool? isLoading,
    bool? isUpdating,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return MyTasksState(
      project: project ?? this.project,
      tasks: tasks ?? this.tasks,
      scope: scope ?? this.scope,
      groupBy: groupBy ?? this.groupBy,
      searchQuery: searchQuery ?? this.searchQuery,
      priorityFilter: clearPriorityFilter ? null : (priorityFilter ?? this.priorityFilter),
      statusFilter: clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      showCompleted: showCompleted ?? this.showCompleted,
      isLoading: isLoading ?? this.isLoading,
      isUpdating: isUpdating ?? this.isUpdating,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [
        project,
        tasks,
        scope,
        groupBy,
        searchQuery,
        priorityFilter,
        statusFilter,
        showCompleted,
        isLoading,
        isUpdating,
        errorMessage,
        toastError,
      ];
}

class MyTasksNotifier extends StateNotifier<MyTasksState> {
  final MyTasksArgs args;
  final IssueRepository _issueRepository;
  final ProjectRepository _projectRepository;
  final String? _currentUserId;

  MyTasksNotifier({
    required this.args,
    required IssueRepository issueRepository,
    required ProjectRepository projectRepository,
    required String? currentUserId,
  })  : _issueRepository = issueRepository,
        _projectRepository = projectRepository,
        _currentUserId = currentUserId,
        super(const MyTasksState(isLoading: true));

  Future<void> load() async {
    state = state.copyWith(
      isLoading: true,
      errorMessage: () => null,
      toastError: () => null,
    );
    try {
      final projectFuture = _projectRepository
          .getProject(args.projectId)
          .then<ProjectModel?>((p) => p)
          .catchError((_) => null);

      final IssuePageModel page;
      if (state.scope == MyTasksScope.workspace) {
        page = await _issueRepository.listWorkspaceMyTasks(
          args.workspaceId,
          pageSize: 100,
        );
      } else if (_currentUserId != null) {
        page = await _issueRepository.listProjectAssignedIssues(
          args.projectId,
          assigneeId: _currentUserId,
          pageSize: 100,
        );
      } else {
        page = const IssuePageModel(
          items: [],
          total: 0,
          page: 1,
          pageSize: 100,
          totalPages: 0,
        );
      }

      final project = await projectFuture;
      final mine = state.scope == MyTasksScope.workspace
          ? page.items
          : page.items
              .where((i) => _currentUserId != null && i.assigneeId == _currentUserId)
              .toList();

      state = state.copyWith(
        project: project,
        tasks: mine,
        isLoading: false,
        errorMessage: () => null,
      );
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load your tasks: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  Future<void> setScope(MyTasksScope scope) async {
    if (state.scope == scope) return;
    state = state.copyWith(scope: scope);
    await load();
  }

  void setGroupBy(MyTasksGroupBy groupBy) {
    state = state.copyWith(groupBy: groupBy);
  }

  void setSearch(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setPriorityFilter(IssuePriority? priority) {
    state = state.copyWith(
      priorityFilter: priority,
      clearPriorityFilter: priority == null,
    );
  }

  void setStatusFilter(IssueStatus? status) {
    state = state.copyWith(
      statusFilter: status,
      clearStatusFilter: status == null,
    );
  }

  void toggleShowCompleted() {
    state = state.copyWith(showCompleted: !state.showCompleted);
  }

  void clearFilters() {
    state = state.copyWith(
      searchQuery: '',
      clearPriorityFilter: true,
      clearStatusFilter: true,
      showCompleted: true,
    );
  }

  void clearToastError() {
    state = state.copyWith(toastError: () => null);
  }

  void updateTaskLocally(IssueModel updated) {
    final idx = state.tasks.indexWhere((t) => t.id == updated.id);
    if (idx == -1) return;
    final next = List<IssueModel>.from(state.tasks);
    next[idx] = updated;
    state = state.copyWith(tasks: next);
  }

  Future<bool> updateStatus(String issueId, IssueStatus newStatus) async {
    final idx = state.tasks.indexWhere((t) => t.id == issueId);
    if (idx == -1) return false;
    final prev = List<IssueModel>.from(state.tasks);
    final current = prev[idx];
    if (current.status == newStatus) return true;

    final next = List<IssueModel>.from(prev);
    next[idx] = current.copyWith(status: newStatus);
    state = state.copyWith(tasks: next, isUpdating: true, toastError: () => null);

    try {
      final updated = await _issueRepository.updateIssueStatus(
        issueId,
        status: newStatus,
      );
      updateTaskLocally(
        updated.copyWith(
          projectKey: updated.projectKey ?? current.projectKey,
          projectName: updated.projectName ?? current.projectName,
        ),
      );
      state = state.copyWith(isUpdating: false);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        tasks: prev,
        isUpdating: false,
        toastError: () => msg,
      );
      return false;
    }
  }

  Future<bool> updatePriority(String issueId, IssuePriority priority) async {
    final idx = state.tasks.indexWhere((t) => t.id == issueId);
    if (idx == -1) return false;
    final prev = List<IssueModel>.from(state.tasks);
    final current = prev[idx];
    if (current.priority == priority) return true;

    final next = List<IssueModel>.from(prev);
    next[idx] = current.copyWith(priority: priority);
    state = state.copyWith(tasks: next, isUpdating: true, toastError: () => null);

    try {
      final updated = await _issueRepository.updateIssuePriority(issueId, priority);
      updateTaskLocally(
        updated.copyWith(
          projectKey: updated.projectKey ?? current.projectKey,
          projectName: updated.projectName ?? current.projectName,
        ),
      );
      state = state.copyWith(isUpdating: false);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        tasks: prev,
        isUpdating: false,
        toastError: () => msg,
      );
      return false;
    }
  }

  Future<bool> updateDueDate(String issueId, DateTime? dueDate) async {
    final idx = state.tasks.indexWhere((t) => t.id == issueId);
    if (idx == -1) return false;
    final prev = List<IssueModel>.from(state.tasks);
    final current = prev[idx];

    if (dueDate != null && current.startDate != null) {
      final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
      final startDay = DateTime(
        current.startDate!.year,
        current.startDate!.month,
        current.startDate!.day,
      );
      if (dueDay.isBefore(startDay)) {
        state = state.copyWith(
          toastError: () => 'Due date cannot be earlier than start date.',
        );
        return false;
      }
    }

    final next = List<IssueModel>.from(prev);
    next[idx] = current.copyWith(
      endDate: dueDate,
      clearEndDate: dueDate == null,
    );
    state = state.copyWith(tasks: next, isUpdating: true, toastError: () => null);

    try {
      final updated = await _issueRepository.updateIssue(
        issueId,
        endDate: dueDate,
        clearEndDate: dueDate == null,
      );
      updateTaskLocally(
        updated.copyWith(
          projectKey: updated.projectKey ?? current.projectKey,
          projectName: updated.projectName ?? current.projectName,
        ),
      );
      state = state.copyWith(isUpdating: false);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        tasks: prev,
        isUpdating: false,
        toastError: () => msg,
      );
      return false;
    }
  }
}

final myTasksProvider = StateNotifierProvider.autoDispose
    .family<MyTasksNotifier, MyTasksState, MyTasksArgs>((ref, args) {
  final issueRepo = ref.watch(issueRepositoryProvider);
  final projectRepo = ref.watch(projectRepositoryProvider);
  final userId = ref.watch(authNotifierProvider).user?.id;
  final notifier = MyTasksNotifier(
    args: args,
    issueRepository: issueRepo,
    projectRepository: projectRepo,
    currentUserId: userId,
  );
  notifier.load();
  return notifier;
});
