import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/roadmap/data/roadmap_repository.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';

enum RoadmapZoom {
  week('week', 'Week', 28.0, 42),
  month('month', 'Month', 14.0, 90),
  quarter('quarter', 'Quarter', 7.5, 180);

  final String key;
  final String label;
  final double dayWidth;
  final int visibleDays;

  const RoadmapZoom(this.key, this.label, this.dayWidth, this.visibleDays);
}

class RoadmapState extends Equatable {
  final RoadmapDataModel? data;
  final RoadmapZoom zoom;
  final bool isLoading;
  final String? errorMessage;
  final String? toastError;

  const RoadmapState({
    this.data,
    this.zoom = RoadmapZoom.week,
    this.isLoading = false,
    this.errorMessage,
    this.toastError,
  });

  RoadmapState copyWith({
    RoadmapDataModel? data,
    RoadmapZoom? zoom,
    bool? isLoading,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return RoadmapState(
      data: data ?? this.data,
      zoom: zoom ?? this.zoom,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [data, zoom, isLoading, errorMessage, toastError];
}

class RoadmapNotifier extends StateNotifier<RoadmapState> {
  final String projectId;
  final RoadmapRepository _roadmapRepo;
  final IssueRepository _issueRepo;

  RoadmapNotifier({
    required this.projectId,
    required RoadmapRepository roadmapRepo,
    required IssueRepository issueRepo,
  })  : _roadmapRepo = roadmapRepo,
        _issueRepo = issueRepo,
        super(const RoadmapState(isLoading: true));

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final rm = await _roadmapRepo.getRoadmap(projectId);
      state = state.copyWith(data: rm, isLoading: false, errorMessage: () => null);
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load roadmap: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  void setZoom(RoadmapZoom zoom) => state = state.copyWith(zoom: zoom);

  void clearToastError() => state = state.copyWith(toastError: () => null);

  /// Optimistically shifts or resizes an Epic bar on the roadmap, clamping end >= start + 1 day.
  Future<bool> updateEpicDates(
    String epicId, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final prev = state.data;
    if (prev == null) return false;
    final idx = prev.epics.indexWhere((e) => e.id == epicId);
    if (idx == -1) return false;

    final clampedEnd = endDate.isBefore(startDate) || endDate.isAtSameMomentAs(startDate)
        ? startDate.add(const Duration(days: 1))
        : endDate;

    final nextEpics = List<EpicTreeModel>.from(prev.epics);
    nextEpics[idx] = nextEpics[idx].copyWith(
      startDate: startDate,
      endDate: clampedEnd,
    );
    state = state.copyWith(
      data: RoadmapDataModel(
        projectId: prev.projectId,
        projectKey: prev.projectKey,
        epics: nextEpics,
        milestones: prev.milestones,
        sprints: prev.sprints,
      ),
      toastError: () => null,
    );

    try {
      await _issueRepo.updateIssue(
        epicId,
        startDate: startDate,
        endDate: clampedEnd,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(data: prev, toastError: () => msg);
      return false;
    }
  }

  Future<bool> createMilestone({
    required String name,
    String? description,
    required DateTime targetDate,
    MilestoneStatus status = MilestoneStatus.planned,
    String? epicId,
  }) async {
    try {
      await _roadmapRepo.createMilestone(
        projectId,
        name: name,
        description: description,
        targetDate: targetDate,
        status: status,
        epicId: epicId,
      );
      await load();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> updateMilestone(
    String milestoneId, {
    String? name,
    String? description,
    DateTime? targetDate,
    MilestoneStatus? status,
  }) async {
    final prev = state.data;
    if (prev == null) return false;
    final idx = prev.milestones.indexWhere((m) => m.id == milestoneId);
    if (idx == -1) return false;

    final nextList = List<MilestoneModel>.from(prev.milestones);
    nextList[idx] = nextList[idx].copyWith(
      name: name,
      description: description,
      targetDate: targetDate,
      status: status,
    );
    state = state.copyWith(
      data: RoadmapDataModel(
        projectId: prev.projectId,
        projectKey: prev.projectKey,
        epics: prev.epics,
        milestones: nextList,
        sprints: prev.sprints,
      ),
      toastError: () => null,
    );

    try {
      await _roadmapRepo.updateMilestone(
        milestoneId,
        name: name,
        description: description,
        targetDate: targetDate,
        status: status,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(data: prev, toastError: () => msg);
      return false;
    }
  }

  Future<bool> deleteMilestone(String milestoneId) async {
    final prev = state.data;
    if (prev == null) return false;
    final nextList = prev.milestones.where((m) => m.id != milestoneId).toList();
    state = state.copyWith(
      data: RoadmapDataModel(
        projectId: prev.projectId,
        projectKey: prev.projectKey,
        epics: prev.epics,
        milestones: nextList,
        sprints: prev.sprints,
      ),
    );
    try {
      await _roadmapRepo.deleteMilestone(milestoneId);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(data: prev, toastError: () => msg);
      return false;
    }
  }
}

final roadmapProvider = StateNotifierProvider.autoDispose
    .family<RoadmapNotifier, RoadmapState, String>((ref, projectId) {
  final roadmapRepo = ref.watch(roadmapRepositoryProvider);
  final issueRepo = ref.watch(issueRepositoryProvider);
  final notifier = RoadmapNotifier(
    projectId: projectId,
    roadmapRepo: roadmapRepo,
    issueRepo: issueRepo,
  );
  notifier.load();
  return notifier;
});
