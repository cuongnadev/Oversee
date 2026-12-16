import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

class InitiativesSkeleton extends StatelessWidget {
  const InitiativesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: List.generate(3, (idx) {
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceFor(isDark),
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            border: Border.all(color: AppColors.borderFor(isDark)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppSkeleton(width: 220, height: 16),
                  Spacer(),
                  AppSkeleton(width: 110, height: 14),
                ],
              ),
              SizedBox(height: 12),
              AppSkeleton(height: 6),
              SizedBox(height: 14),
              Padding(
                padding: EdgeInsets.only(left: 20),
                child: Column(
                  children: [
                    AppSkeleton(height: 14),
                    SizedBox(height: 8),
                    AppSkeleton(height: 14),
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
