import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

/// Loading skeleton matching the Inbox split-view list pane.
class InboxSkeleton extends StatelessWidget {
  const InboxSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, __) {
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceFor(isDark),
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            border: Border.all(color: AppColors.borderSoftFor(isDark)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton.circle(size: 32),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSkeleton(height: 13, width: 180),
                    SizedBox(height: 6),
                    AppSkeleton(height: 11),
                    SizedBox(height: 8),
                    AppSkeleton(height: 10, width: 90),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
