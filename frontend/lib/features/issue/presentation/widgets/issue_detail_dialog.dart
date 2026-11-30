import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/utils/responsive_breakpoints.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_panel.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';

/// Modal / Side drawer wrapper for viewing and editing issue details.
/// Wraps [IssueDetailPanel] for responsive ~970px desktop drawer / mobile bottom sheet.
class IssueDetailDialog extends StatelessWidget {
  final String projectId;
  final String projectKey;
  final IssueModel issue;
  final List<IssueModel>? siblingIssues;
  final VoidCallback? onIssueUpdated;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;

  const IssueDetailDialog({
    super.key,
    required this.projectId,
    required this.projectKey,
    required this.issue,
    this.siblingIssues,
    this.onIssueUpdated,
    this.isExpanded = false,
    this.onToggleExpand,
  });

  /// Opens the responsive detail SideSheet wrapped in [IssueDetailDialog].
  static Future<void> show(
    BuildContext context, {
    required String projectId,
    required String projectKey,
    required IssueModel issue,
    List<IssueModel>? siblingIssues,
    VoidCallback? onIssueUpdated,
  }) {
    final isMobile = ResponsiveBreakpoints.isMobile(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isMobile) {
      return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        sheetAnimationStyle: kAppPopupAnimationStyle,
        backgroundColor: AppColors.surfaceFor(isDark),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (ctx) => SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.92,
          child: IssueDetailDialog(
            projectId: projectId,
            projectKey: projectKey,
            issue: issue,
            siblingIssues: siblingIssues,
            onIssueUpdated: onIssueUpdated,
          ),
        ),
      );
    }

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Issue Details',
      barrierColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.35),
      transitionDuration: kAppPopupAnimationDuration,
      pageBuilder: (ctx, anim1, anim2) {
        var isExpanded = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final screenWidth = MediaQuery.sizeOf(sheetCtx).width;
            final targetWidth =
                isExpanded ? screenWidth : (screenWidth * 0.94).clamp(580.0, 970.0);
            return Align(
              alignment: Alignment.centerRight,
              child: Material(
                color: Colors.transparent,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: targetWidth,
                  height: double.infinity,
                  child: IssueDetailDialog(
                    projectId: projectId,
                    projectKey: projectKey,
                    issue: issue,
                    siblingIssues: siblingIssues,
                    onIssueUpdated: onIssueUpdated,
                    isExpanded: isExpanded,
                    onToggleExpand: () => setSheetState(() => isExpanded = !isExpanded),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim, secondaryAnim, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeInOutCubic);
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1.0, 0.0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return IssueDetailPanel(
      projectId: projectId,
      projectKey: projectKey,
      issue: issue,
      siblingIssues: siblingIssues,
      onIssueUpdated: onIssueUpdated,
      isExpanded: isExpanded,
      onToggleExpand: onToggleExpand,
    );
  }
}
