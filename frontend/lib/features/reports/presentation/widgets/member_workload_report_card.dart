import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/reports/domain/report_models.dart';
import 'package:frontend/shared/widgets/widgets.dart';

class MemberWorkloadReportCard extends StatelessWidget {
  final List<MemberWorkloadModel> workload;

  const MemberWorkloadReportCard({super.key, required this.workload});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxTasks = workload.fold<int>(1, (m, w) => math.max(m, w.totalTasks));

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
          Text(
            'Member Workload',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimaryFor(isDark),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Task distribution across open, in-progress, and done states',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondaryFor(isDark),
            ),
          ),
          const SizedBox(height: 16),
          if (workload.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No team workload data available',
                  style: TextStyle(color: AppColors.textMutedFor(isDark), fontSize: 13),
                ),
              ),
            )
          else
            ...workload.map((member) {
              final total = member.totalTasks;
              final openFrac = total > 0 ? member.openCount / maxTasks : 0.0;
              final progFrac = total > 0 ? member.inProgressCount / maxTasks : 0.0;
              final doneFrac = total > 0 ? member.doneCount / maxTasks : 0.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        UserAvatar(
                          name: member.fullName,
                          imageUrl: member.avatarUrl,
                          size: UserAvatarSize.xs,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            member.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimaryFor(isDark),
                            ),
                          ),
                        ),
                        Text(
                          '${member.doneCount} done · ${member.inProgressCount} active · ${member.storyPoints.toStringAsFixed(1)} SP',
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 11,
                            color: AppColors.textMutedFor(isDark),
                          ),
                        ),
                        if (member.overdueCount > 0) ...[
                          const SizedBox(width: 8),
                          AppBadge(
                            label: '${member.overdueCount} overdue',
                            color: AppColors.errorFor(isDark),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (_, constraints) {
                        final w = constraints.maxWidth;
                        return Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.surface3For(isDark),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            children: [
                              if (doneFrac > 0)
                                Container(
                                  width: w * doneFrac,
                                  decoration: BoxDecoration(
                                    color: AppColors.successFor(isDark),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              if (progFrac > 0)
                                Container(
                                  width: w * progFrac,
                                  color: AppColors.accentFor(isDark),
                                ),
                              if (openFrac > 0)
                                Container(
                                  width: w * openFrac,
                                  color: AppColors.warningFor(isDark),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
