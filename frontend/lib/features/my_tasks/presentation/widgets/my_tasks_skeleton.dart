import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

/// Loading skeleton matching the grouped list layout of My Tasks.
class MyTasksSkeleton extends StatelessWidget {
  const MyTasksSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(3, (groupIndex) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceFor(isDark),
              borderRadius: BorderRadius.circular(AppColors.radiusLg),
              border: Border.all(color: AppColors.borderFor(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppSkeleton(width: 140, height: 14),
                const SizedBox(height: 12),
                ...List.generate(groupIndex == 0 ? 3 : 2, (rowIdx) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        AppSkeleton(width: 58, height: 14),
                        SizedBox(width: 12),
                        Expanded(child: AppSkeleton(height: 14)),
                        SizedBox(width: 16),
                        AppSkeleton(width: 84, height: 22),
                        SizedBox(width: 10),
                        AppSkeleton(width: 72, height: 22),
                        SizedBox(width: 10),
                        AppSkeleton(width: 78, height: 22),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      }),
    );
  }
}
