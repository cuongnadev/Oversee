import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/reports/application/reports_provider.dart';
import 'package:frontend/features/reports/domain/report_models.dart';

class BurnupBurndownChartCard extends StatelessWidget {
  final BurnChartMode mode;
  final List<BurndownPointModel> burndown;
  final List<BurnupPointModel> burnup;
  final ValueChanged<BurnChartMode> onModeChanged;

  const BurnupBurndownChartCard({
    super.key,
    required this.mode,
    required this.burndown,
    required this.burnup,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);
    final success = AppColors.successFor(isDark);
    final muted = AppColors.textMutedFor(isDark);
    final isDown = mode == BurnChartMode.burndown;

    final List<FlSpot> lineA = [];
    final List<FlSpot> lineB = [];
    double maxY = 5.0;

    if (isDown) {
      for (int i = 0; i < burndown.length; i++) {
        final pt = burndown[i];
        lineA.add(FlSpot(i.toDouble(), pt.idealRemaining));
        maxY = math.max(maxY, pt.idealRemaining);
        if (pt.actualRemaining != null) {
          lineB.add(FlSpot(i.toDouble(), pt.actualRemaining!));
          maxY = math.max(maxY, pt.actualRemaining!);
        }
      }
    } else {
      for (int i = 0; i < burnup.length; i++) {
        final pt = burnup[i];
        lineA.add(FlSpot(i.toDouble(), pt.totalScope));
        lineB.add(FlSpot(i.toDouble(), pt.completedScope));
        maxY = math.max(maxY, math.max(pt.totalScope, pt.completedScope));
      }
    }

    final dates = isDown
        ? burndown.map((e) => e.date).toList()
        : burnup.map((e) => e.date).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDown ? 'Burn-down' : 'Burn-up',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDown
                          ? 'Ideal trajectory vs actual remaining work'
                          : 'Total scope vs completed work over time',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondaryFor(isDark),
                      ),
                    ),
                  ],
                ),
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
                  children: [
                    _ModeTab(
                      key: const Key('reports_chart_mode_burndown'),
                      label: 'Burn-down',
                      selected: isDown,
                      onTap: () => onModeChanged(BurnChartMode.burndown),
                    ),
                    _ModeTab(
                      key: const Key('reports_chart_mode_burnup'),
                      label: 'Burn-up',
                      selected: !isDown,
                      onTap: () => onModeChanged(BurnChartMode.burnup),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 230,
            child: dates.isEmpty
                ? Center(
                    child: Text(
                      'No trend data in this period',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: (maxY * 1.15).ceilToDouble(),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: AppColors.chartGridFor(isDark),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 34,
                            getTitlesWidget: (v, _) => Text(
                              v.toInt().toString(),
                              style: AppTypography.mono(isDark, fontSize: 10, color: muted),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: math.max(1, (dates.length / 5).floorToDouble()),
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= dates.length) return const SizedBox.shrink();
                              final raw = dates[idx];
                              final short = raw.length >= 10 ? raw.substring(5) : raw;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  short,
                                  style: AppTypography.mono(isDark, fontSize: 10, color: muted),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: lineA,
                          isCurved: false,
                          color: muted,
                          barWidth: 2,
                          dashArray: isDown ? [5, 5] : null,
                          dotData: const FlDotData(show: false),
                        ),
                        if (lineB.isNotEmpty)
                          LineChartBarData(
                            spots: lineB,
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: isDown ? accent : success,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: (isDown ? accent : success).withValues(alpha: 0.14),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(AppColors.radiusSm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceFor(isDark) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppColors.radiusSm),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? AppColors.textPrimaryFor(isDark)
                : AppColors.textSecondaryFor(isDark),
          ),
        ),
      ),
    );
  }
}
