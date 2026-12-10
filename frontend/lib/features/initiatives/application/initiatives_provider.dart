import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/roadmap/data/roadmap_repository.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';

class InitiativesState extends Equatable {
  final InitiativesHierarchyModel? hierarchy;
  final InitiativeStatus? statusFilter;
  final String searchQuery;
  final bool isLoading;
  final String? errorMessage;
  final String? toastError;

  const InitiativesState({
    this.hierarchy,
    this.statusFilter,
    this.searchQuery = '',
    this.isLoading = false,
    this.errorMessage,
    this.toastError,
  });

  InitiativesState copyWith({
    InitiativesHierarchyModel? hierarchy,
    InitiativeStatus? statusFilter,
    bool clearStatusFilter = false,
    String? searchQuery,
    bool? isLoading,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return InitiativesState(
      hierarchy: hierarchy ?? this.hierarchy,
      statusFilter: clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [
        hierarchy,
        statusFilter,
        searchQuery,
        isLoading,
        errorMessage,
        toastError,
      ];
}

class InitiativesNotifier extends StateNotifier<InitiativesState> {
  final String projectId;
  final RoadmapRepository _roadmapRepo;
  final IssueRepository _issueRepo;

  InitiativesNotifier({
    required this.projectId,
    required RoadmapRepository roadmapRepo,
    required IssueRepository issueRepo,
  })  : _roadmapRepo = roadmapRepo,
        _issueRepo = issueRepo,
        super(const InitiativesState(isLoading: true));

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final data = await _roadmapRepo.getInitiativesHierarchy(projectId);
      state = state.copyWith(hierarchy: data, isLoading: false, errorMessage: () => null);
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load initiatives: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  void setStatusFilter(InitiativeStatus? status) {
    state = state.copyWith(
      statusFilter: status,
      clearStatusFilter: status == null,
    );
  }

  void setSearch(String q) => state = state.copyWith(searchQuery: q);

  void clearToastError() => state = state.copyWith(toastError: () => null);

  Future<bool> createInitiative({
    required String name,
    String? description,
    InitiativeStatus status = InitiativeStatus.planned,
    DateTime? targetDate,
  }) async {
    try {
      await _roadmapRepo.createInitiative(
        projectId,
        name: name,
        description: description,
        status: status,
        targetDate: targetDate,
      );
      await load();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> deleteInitiative(String initiativeId) async {
    final prev = state.hierarchy;
    if (prev == null) return false;
    final nextInits = prev.initiatives.where((i) => i.id != initiativeId).toList();
    state = state.copyWith(
      hierarchy: InitiativesHierarchyModel(
        projectId: prev.projectId,
        projectKey: prev.projectKey,
        initiatives: nextInits,
        unassignedEpics: prev.unassignedEpics,
      ),
    );
    try {
      await _roadmapRepo.deleteInitiative(initiativeId);
      await load();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(hierarchy: prev, toastError: () => msg);
      return false;
    }
  }

  /// Optimistically updates a child issue's status and immediately recalculates
  /// both its parent Epic and Initiative progress percentages.
  Future<bool> updateChildStatus(String issueId, IssueStatus newStatus) async {
    final prev = state.hierarchy;
    if (prev == null) return false;

    EpicTreeModel updateEpic(EpicTreeModel epic) {
      final idx = epic.children.indexWhere((c) => c.id == issueId);
      if (idx == -1) return epic;
      final prevChild = epic.children[idx];
      if (prevChild.status == newStatus) return epic;
      final nextChildren = List<ChildIssueNodeModel>.from(epic.children);
      nextChildren[idx] = prevChild.copyWith(status: newStatus);
      final delta = (newStatus == IssueStatus.done ? 1 : 0) -
          (prevChild.status == IssueStatus.done ? 1 : 0);
      final total = epic.totalIssues > 0 ? epic.totalIssues : nextChildren.length;
      final done = (epic.completedIssues + delta).clamp(0, total);
      final pct = total > 0 ? double.parse(((done / total) * 100).toStringAsFixed(1)) : 0.0;
      return epic.copyWith(
        children: nextChildren,
        totalIssues: total,
        completedIssues: done,
        progressPercentage: pct,
      );
    }

    final nextInits = prev.initiatives.map((init) {
      final nextEpics = init.epics.map(updateEpic).toList();
      final total = nextEpics.fold<int>(0, (s, e) => s + e.totalIssues);
      final done = nextEpics.fold<int>(0, (s, e) => s + e.completedIssues);
      final pct = total > 0 ? double.parse(((done / total) * 100).toStringAsFixed(1)) : 0.0;
      return init.copyWith(
        epics: nextEpics,
        totalIssues: total,
        completedIssues: done,
        progressPercentage: pct,
      );
    }).toList();

    final nextUnassigned = prev.unassignedEpics.map(updateEpic).toList();

    state = state.copyWith(
      hierarchy: InitiativesHierarchyModel(
        projectId: prev.projectId,
        projectKey: prev.projectKey,
        initiatives: nextInits,
        unassignedEpics: nextUnassigned,
      ),
      toastError: () => null,
    );

    try {
      await _issueRepo.updateIssueStatus(issueId, status: newStatus);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(hierarchy: prev, toastError: () => msg);
      return false;
    }
  }
}

final initiativesProvider = StateNotifierProvider.autoDispose
    .family<InitiativesNotifier, InitiativesState, String>((ref, projectId) {
  final roadmapRepo = ref.watch(roadmapRepositoryProvider);
  final issueRepo = ref.watch(issueRepositoryProvider);
  final notifier = InitiativesNotifier(
    projectId: projectId,
    roadmapRepo: roadmapRepo,
    issueRepo: issueRepo,
  );
  notifier.load();
  return notifier;
});
