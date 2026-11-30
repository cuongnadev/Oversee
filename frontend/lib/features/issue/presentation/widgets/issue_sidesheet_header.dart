import 'package:flutter/material.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';

/// Top 56px header bar of the Issue SideSheet (Figma node `25:1674`).
class IssueSideSheetHeader extends StatelessWidget {
  final String projectKey;
  final IssueModel issue;
  final bool isSaving;
  final bool isExpanded;
  final bool showExpandButton;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onCopyLink;
  final VoidCallback onToggleExpand;
  final VoidCallback onDeleteIssue;
  final VoidCallback onClose;

  const IssueSideSheetHeader({
    super.key,
    required this.projectKey,
    required this.issue,
    required this.isSaving,
    required this.isExpanded,
    required this.showExpandButton,
    this.onPrevious,
    this.onNext,
    required this.onCopyLink,
    required this.onToggleExpand,
    required this.onDeleteIssue,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final borderColor = AppColors.borderFor(isDark);
    final accentColor = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final statusColor = issue.status.colorFor(brightness);
    final badgeLetter = projectKey.trim().isNotEmpty ? projectKey.trim()[0].toUpperCase() : 'P';

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        border: Border(bottom: BorderSide(color: borderColor, width: 0.7)),
      ),
      child: Row(
        children: [
          // Project initial badge
          Container(
            width: 21,
            height: 21,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              border: Border.all(color: accentColor.withValues(alpha: 0.18), width: 0.7),
            ),
            child: Text(
              badgeLetter,
              style: TextStyle(
                color: accentColor,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Monospace issue key
          Text(
            issue.formattedKey(projectKey),
            style: AppTypography.mono(
              isDark,
              fontSize: 11.5,
              color: textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 8),
          Text('/', style: TextStyle(color: textMuted, fontSize: 11.5)),
          const SizedBox(width: 8),
          // Status indicator
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(issue.status.icon, size: 14, color: statusColor),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    issue.status.label,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (isSaving)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 1.8, color: accentColor),
              ),
            ),
          _HeaderIconButton(
            icon: Icons.chevron_left_rounded,
            tooltip: l10n.previousIssueTooltip,
            onPressed: onPrevious,
            isDark: isDark,
          ),
          const SizedBox(width: 4),
          _HeaderIconButton(
            icon: Icons.chevron_right_rounded,
            tooltip: l10n.nextIssueTooltip,
            onPressed: onNext,
            isDark: isDark,
          ),
          Container(
            width: 1,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: borderColor,
          ),
          _HeaderIconButton(
            icon: Icons.link_rounded,
            tooltip: l10n.copyLinkTooltip,
            onPressed: onCopyLink,
            isDark: isDark,
          ),
          if (showExpandButton) ...[
            const SizedBox(width: 4),
            _HeaderIconButton(
              icon: isExpanded ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded,
              tooltip: isExpanded ? l10n.collapsePanelTooltip : l10n.expandPanelTooltip,
              onPressed: onToggleExpand,
              isDark: isDark,
            ),
          ],
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: l10n.moreActionsTooltip,
            color: AppColors.surfaceFor(isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: borderColor),
            ),
            onSelected: (value) {
              if (value == 'delete') {
                onDeleteIssue();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.errorFor(isDark)),
                    const SizedBox(width: 8),
                    Text(
                      l10n.deleteIssueAction,
                      style: TextStyle(color: AppColors.errorFor(isDark), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
              ),
              child: Icon(Icons.more_horiz_rounded, size: 16, color: textSecondary),
            ),
          ),
          const SizedBox(width: 4),
          _HeaderIconButton(
            icon: Icons.close_rounded,
            tooltip: l10n.close,
            onPressed: onClose,
            isDark: isDark,
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool isDark;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = enabled
        ? AppColors.textSecondaryFor(isDark)
        : AppColors.textMutedFor(isDark).withValues(alpha: 0.4);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        hoverColor: AppColors.hoverFor(isDark),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}
