import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

class RoadmapSkeleton extends StatelessWidget {
  const RoadmapSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Column(
        children: List.generate(5, (idx) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const AppSkeleton(width: 200, height: 16),
                const SizedBox(width: 24),
                SizedBox(width: (idx * 35).toDouble()),
                const Expanded(child: AppSkeleton(height: 24)),
                SizedBox(width: ((4 - idx) * 24).toDouble()),
              ],
            ),
          );
        }),
      ),
    );
  }
}
