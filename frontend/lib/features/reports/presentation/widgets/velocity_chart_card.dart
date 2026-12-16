import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/reports/domain/report_models.dart';

class VelocityChartCard extends StatelessWidget {
  final List<VelocitySprintModel> sprints;

  const VelocityChartCard({super.key, required this.sprints});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);
    final success = AppColors.successFor(isDark);
    final muted = AppColors.textMutedFor(isDark);

    double maxY = 5.0;
    for (final s in sprints) {
      maxY = math.max(maxY, math.max(s.committedPoints, s.completedPoints));
    }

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
                      'Sprint Velocity',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Committed vs completed story points per sprint',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondaryFor(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              _LegendDot(color: accent.withValues(alpha: 0.45), label: 'Committed'),
              const SizedBox(width: 12),
              _LegendDot(color: success, label: 'Completed'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 230,
            child: sprints.isEmpty
                ? Center(
                    child: Text(
                      'No sprints recorded yet',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: (maxY * 1.2).ceilToDouble(),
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
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= sprints.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  sprints[idx].sprintName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.mono(isDark, fontSize: 10, color: muted),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(sprints.length, (i) {
                        final sp = sprints[i];
                        return BarChartGroupData(
                          x: i,
                          barsSpace: 4,
                          barRods: [
                            BarChartRodData(
                              toY: sp.committedPoints,
                              width: 12,
                              color: accent.withValues(alpha: 0.45),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                            ),
                            BarChartRodData(
                              toY: sp.completedPoints,
                              width: 12,
                              color: success,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: AppColors.textSecondaryFor(isDark)),
        ),
      ],
    );
  }
}
