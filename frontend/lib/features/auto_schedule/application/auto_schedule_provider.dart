import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auto_schedule/data/auto_schedule_repository.dart';
import 'package:frontend/features/auto_schedule/domain/auto_schedule_models.dart';

class AutoScheduleState extends Equatable {
  final AutoScheduleMode mode;
  final DateTime? customStartDate;
  final AutoSchedulePreviewResult? preview;
  final bool isLoading;
  final bool isApplying;
  final String? errorMessage;
  final String? applyErrorMessage;
  final int? appliedCount;

  const AutoScheduleState({
    this.mode = AutoScheduleMode.unscheduledOnly,
    this.customStartDate,
    this.preview,
    this.isLoading = false,
    this.isApplying = false,
    this.errorMessage,
    this.applyErrorMessage,
    this.appliedCount,
  });

  List<AutoScheduleChange> get changes => preview?.changes ?? const [];
  List<CircularDependencyWarningModel> get circularDependencies =>
      preview?.circularDependencies ?? const [];

  AutoScheduleState copyWith({
    AutoScheduleMode? mode,
    DateTime? Function()? customStartDate,
    AutoSchedulePreviewResult? Function()? preview,
    bool? isLoading,
    bool? isApplying,
    String? Function()? errorMessage,
    String? Function()? applyErrorMessage,
    int? Function()? appliedCount,
  }) {
    return AutoScheduleState(
      mode: mode ?? this.mode,
      customStartDate:
          customStartDate != null ? customStartDate() : this.customStartDate,
      preview: preview != null ? preview() : this.preview,
      isLoading: isLoading ?? this.isLoading,
      isApplying: isApplying ?? this.isApplying,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      applyErrorMessage: applyErrorMessage != null
          ? applyErrorMessage()
          : this.applyErrorMessage,
      appliedCount: appliedCount != null ? appliedCount() : this.appliedCount,
    );
  }

  @override
  List<Object?> get props => [
        mode,
        customStartDate,
        preview,
        isLoading,
        isApplying,
        errorMessage,
        applyErrorMessage,
        appliedCount,
      ];
}

class AutoScheduleNotifier extends StateNotifier<AutoScheduleState> {
  final String projectId;
  final AutoScheduleRepository _repository;
  int _requestToken = 0;

  AutoScheduleNotifier({
    required this.projectId,
    required AutoScheduleRepository repository,
  })  : _repository = repository,
        super(const AutoScheduleState(isLoading: true));

  Future<void> loadPreview() async {
    final token = ++_requestToken;
    state = state.copyWith(
      preview: () => null,
      isLoading: true,
      errorMessage: () => null,
      applyErrorMessage: () => null,
    );

    try {
      final result = await _repository.previewSchedule(
        projectId,
        mode: state.mode,
        startDate: state.customStartDate,
      );
      if (!mounted || token != _requestToken) return;
      state = state.copyWith(
        preview: () => result,
        isLoading: false,
        errorMessage: () => null,
      );
    } catch (e) {
      if (!mounted || token != _requestToken) return;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        preview: () => null,
        isLoading: false,
        errorMessage: () => msg,
      );
    }
  }

  Future<void> setMode(AutoScheduleMode mode) async {
    if (state.mode == mode && state.preview != null && state.errorMessage == null) {
      return;
    }
    state = state.copyWith(mode: mode);
    await loadPreview();
  }

  Future<void> setStartDate(DateTime? startDate) async {
    state = state.copyWith(customStartDate: () => startDate);
    await loadPreview();
  }

  Future<bool> applySchedule() async {
    final items = state.changes;
    if (items.isEmpty ||
        state.isLoading ||
        state.isApplying ||
        state.errorMessage != null) {
      return false;
    }

    state = state.copyWith(
      isApplying: true,
      applyErrorMessage: () => null,
    );

    try {
      final result = await _repository.applySchedule(
        projectId,
        changes: items,
      );
      if (!mounted) return true;
      state = state.copyWith(
        isApplying: false,
        appliedCount: () => result.updatedCount,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isApplying: false,
        applyErrorMessage: () => msg,
      );
      return false;
    }
  }
}

final AutoDisposeStateNotifierProviderFamily<AutoScheduleNotifier,
        AutoScheduleState, String> autoScheduleProvider =
    StateNotifierProvider.autoDispose
        .family<AutoScheduleNotifier, AutoScheduleState, String>(
  (ref, projectId) {
    final repository = ref.watch(autoScheduleRepositoryProvider);
    final notifier = AutoScheduleNotifier(
      projectId: projectId,
      repository: repository,
    );
    notifier.loadPreview();
    return notifier;
  },
);
