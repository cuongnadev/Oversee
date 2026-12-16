import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/features/reports/application/reports_provider.dart';
import 'package:frontend/features/reports/presentation/widgets/burnup_burndown_chart_card.dart';
import 'package:frontend/features/reports/presentation/widgets/member_workload_report_card.dart';
import 'package:frontend/features/reports/presentation/widgets/velocity_chart_card.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Reports Analytics page: real Burn-down/Burn-up, Sprint Velocity, and Member Workload charts
/// filterable by 7 days, 30 days, or Current Sprint.
class ReportsScreen extends ConsumerWidget {
  final String workspaceId;
  final String projectId;

  const ReportsScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(reportsProvider(projectId));
    final notifier = ref.read(reportsProvider(projectId).notifier);
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    return ProjectScreenScaffold(
      workspaceId: workspaceId,
      projectId: projectId,
      currentRoute: 'reports',
      title: l10n.navLabel('reports'),
      body: RefreshIndicator(
        onRefresh: () => notifier.load(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.tr('KNOWLEDGE & ANALYTICS', 'PHÂN TÍCH & BÁO CÁO'),
                            style: AppTypography.eyebrow(isDark),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.navLabel('reports'),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.6,
                              color: AppColors.textPrimaryFor(isDark),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.reportsSubtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondaryFor(isDark),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surface2For(isDark),
                          borderRadius: BorderRadius.circular(AppColors.radiusMd),
                          border: Border.all(color: AppColors.borderFor(isDark)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: ReportRange.values.map((r) {
                            final active = state.range == r;
                            return InkWell(
                              key: Key('reports_range_${r.apiValue}'),
                              borderRadius: BorderRadius.circular(AppColors.radiusSm),
                              onTap: () => notifier.load(range: r),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppColors.surfaceFor(isDark)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                                ),
                                child: Text(
                                  r.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                    color: active
                                        ? AppColors.textPrimaryFor(isDark)
                                        : AppColors.textSecondaryFor(isDark),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (state.isLoading)
                    const DashboardSkeleton()
                  else if (state.errorMessage != null)
                    AppErrorView(
                      error: state.errorMessage!,
                      onRetry: () => notifier.load(),
                    )
                  else if (state.report == null || state.report!.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState(
                        icon: Icons.bar_chart_rounded,
                        title: l10n.reportsEmptyTitle,
                        description: l10n.reportsEmptyDesc,
                      ),
                    )
                  else ...[
                    _buildKpiRow(isDark, state),
                    const SizedBox(height: 18),
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: BurnupBurndownChartCard(
                              mode: state.burnMode,
                              burndown: state.report!.burndown,
                              burnup: state.report!.burnup,
                              onModeChanged: notifier.setBurnMode,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: VelocityChartCard(sprints: state.report!.velocity),
                          ),
                        ],
                      )
                    else ...[
                      BurnupBurndownChartCard(
                        mode: state.burnMode,
                        burndown: state.report!.burndown,
                        burnup: state.report!.burnup,
                        onModeChanged: notifier.setBurnMode,
                      ),
                      const SizedBox(height: 16),
                      VelocityChartCard(sprints: state.report!.velocity),
                    ],
                    const SizedBox(height: 16),
                    MemberWorkloadReportCard(workload: state.report!.workload),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKpiRow(bool isDark, ReportsState state) {
    final s = state.report!.summary;
    final cards = [
      (
        'Completion Rate',
        '${s.completionRate.toStringAsFixed(1)}%',
        '${s.completedIssues}/${s.totalIssues} tasks',
        AppColors.successFor(isDark),
      ),
      (
        'Avg Velocity',
        '${s.avgVelocity.toStringAsFixed(1)} SP',
        'Completed per sprint',
        AppColors.accentFor(isDark),
      ),
      (
        'Active Scope',
        '${s.activeStoryPoints.toStringAsFixed(1)} SP',
        'Remaining open work',
        AppColors.infoFor(isDark),
      ),
      (
        'Overdue Tasks',
        '${s.overdueIssues}',
        'Past target due date',
        s.overdueIssues > 0 ? AppColors.errorFor(isDark) : AppColors.textMutedFor(isDark),
      ),
    ];

    return LayoutBuilder(
      builder: (_, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : (constraints.maxWidth >= 560 ? 2 : 1);
        final cardWidth = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) {
            final (label, value, sub, color) = c;
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceFor(isDark),
                  borderRadius: BorderRadius.circular(AppColors.radiusLg),
                  border: Border.all(color: AppColors.borderFor(isDark)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label.toUpperCase(), style: AppTypography.eyebrow(isDark)),
                    const SizedBox(height: 8),
                    Text(
                      value,
                      style: AppTypography.mono(
                        isDark,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondaryFor(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
