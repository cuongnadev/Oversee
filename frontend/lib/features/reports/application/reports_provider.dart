import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/reports/data/report_repository.dart';
import 'package:frontend/features/reports/domain/report_models.dart';

enum ReportRange {
  last7Days('7d', 'Last 7 days'),
  last30Days('30d', 'Last 30 days'),
  currentSprint('current_sprint', 'Current Sprint');

  final String apiValue;
  final String label;
  const ReportRange(this.apiValue, this.label);
}

enum BurnChartMode { burndown, burnup }

class ReportsState extends Equatable {
  final ProjectReportsModel? report;
  final ReportRange range;
  final BurnChartMode burnMode;
  final bool isLoading;
  final String? errorMessage;

  const ReportsState({
    this.report,
    this.range = ReportRange.currentSprint,
    this.burnMode = BurnChartMode.burndown,
    this.isLoading = false,
    this.errorMessage,
  });

  ReportsState copyWith({
    ProjectReportsModel? report,
    ReportRange? range,
    BurnChartMode? burnMode,
    bool? isLoading,
    String? Function()? errorMessage,
  }) {
    return ReportsState(
      report: report ?? this.report,
      range: range ?? this.range,
      burnMode: burnMode ?? this.burnMode,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  @override
  List<Object?> get props => [report, range, burnMode, isLoading, errorMessage];
}

class ReportsNotifier extends StateNotifier<ReportsState> {
  final String projectId;
  final ReportRepository _repo;

  ReportsNotifier({
    required this.projectId,
    required ReportRepository repo,
  })  : _repo = repo,
        super(const ReportsState(isLoading: true));

  Future<void> load({ReportRange? range}) async {
    final targetRange = range ?? state.range;
    state = state.copyWith(
      range: targetRange,
      isLoading: true,
      errorMessage: () => null,
    );
    try {
      final data = await _repo.getProjectReports(
        projectId,
        range: targetRange.apiValue,
      );
      state = state.copyWith(report: data, isLoading: false, errorMessage: () => null);
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load reports: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  void setBurnMode(BurnChartMode mode) => state = state.copyWith(burnMode: mode);
}

final reportsProvider = StateNotifierProvider.autoDispose
    .family<ReportsNotifier, ReportsState, String>((ref, projectId) {
  final repo = ref.watch(reportRepositoryProvider);
  final notifier = ReportsNotifier(projectId: projectId, repo: repo);
  notifier.load();
  return notifier;
});
