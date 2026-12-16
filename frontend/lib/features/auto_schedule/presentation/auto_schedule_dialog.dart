import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/auto_schedule/application/auto_schedule_provider.dart';
import 'package:frontend/features/auto_schedule/domain/auto_schedule_models.dart';
import 'package:frontend/features/issue/application/backlog_provider.dart';
import 'package:frontend/features/issue/application/project_issues_provider.dart';
import 'package:frontend/features/sprint/application/kanban_board_provider.dart';
import 'package:frontend/shared/widgets/app_buttons.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';
import 'package:frontend/shared/widgets/app_empty_state.dart';
import 'package:frontend/shared/widgets/app_error_state.dart';
import 'package:frontend/shared/widgets/app_feedback.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';
import 'package:frontend/shared/widgets/user_avatar.dart';

/// Preview Changes Modal for Project Auto Schedule.
class AutoScheduleDialog extends ConsumerStatefulWidget {
  final String projectId;

  const AutoScheduleDialog({
    super.key,
    required this.projectId,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String projectId,
  }) {
    return showAnimatedDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AutoScheduleDialog(projectId: projectId),
    );
  }

  @override
  ConsumerState<AutoScheduleDialog> createState() => _AutoScheduleDialogState();
}

class _AutoScheduleDialogState extends ConsumerState<AutoScheduleDialog> {
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatDate(DateTime dt) {
    return '${_months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatRange(DateTime? start, DateTime? end) {
    if (start == null && end == null) return 'Not set';
    if (start != null && end != null) {
      if (start.year == end.year &&
          start.month == end.month &&
          start.day == end.day) {
        return _formatDate(start);
      }
      return '${_formatDate(start)} – ${_formatDate(end)}';
    }
    return _formatDate(start ?? end!);
  }

  String _formatHours(double hours) {
    if (hours == hours.roundToDouble()) {
      return '${hours.toInt()}h';
    }
    return '${hours.toStringAsFixed(1)}h';
  }

  Future<void> _pickStartDate(
    BuildContext context,
    AutoScheduleState state,
    AutoScheduleNotifier notifier,
  ) async {
    final initial =
        state.customStartDate ?? state.preview?.anchorDate ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      await notifier.setStartDate(
        DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _handleApply(
    BuildContext context,
    AutoScheduleNotifier notifier,
  ) async {
    final ok = await notifier.applySchedule();
    if (!mounted) return;
    if (ok) {
      final count = ref.read(autoScheduleProvider(widget.projectId)).appliedCount ?? 0;
      ref.invalidate(projectIssuesProvider(widget.projectId));
      ref.invalidate(backlogNotifierProvider(widget.projectId));
      ref.invalidate(kanbanBoardProvider(widget.projectId));

      if (context.mounted) {
        if (ScaffoldMessenger.maybeOf(context) != null) {
          AppFeedback.showSuccess(
            context,
            'Scheduled $count ${count == 1 ? 'task' : 'tasks'} successfully.',
          );
        }
        Navigator.of(context).pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(autoScheduleProvider(widget.projectId));
    final notifier = ref.read(autoScheduleProvider(widget.projectId).notifier);

    final surface = AppColors.surfaceFor(isDark);
    final surface2 = AppColors.surface2For(isDark);
    final border = AppColors.borderFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return PopScope(
      canPop: !state.isApplying,
      child: Dialog(
        backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 680),
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 16, 14),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accentSoft,
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      ),
                      child: Icon(
                        Icons.auto_fix_high_rounded,
                        size: 18,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Auto Schedule',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Preview workday dates (Mon–Fri, max 8h/day per assignee) respecting priorities and blockers.',
                            style: TextStyle(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 18, color: textMuted),
                      tooltip: 'Close',
                      onPressed: state.isApplying
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: borderSoft),

              // Controls bar: Mode toggle + Start Date selector
              Container(
                color: surface2.withValues(alpha: 0.45),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    // Mode selector
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: AutoScheduleMode.values.map((mode) {
                        final selected = state.mode == mode;
                        return ChoiceChip(
                          label: Text(
                            mode.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected ? accent : textSecondary,
                            ),
                          ),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: accentSoft,
                          backgroundColor: surface,
                          side: BorderSide(
                            color: selected
                                ? accent.withValues(alpha: 0.5)
                                : border,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppColors.radiusMd),
                          ),
                          onSelected: state.isApplying
                              ? null
                              : (_) => notifier.setMode(mode),
                        );
                      }).toList(),
                    ),

                    // Anchor Start Date Picker
                    OutlinedButton.icon(
                      onPressed: state.isApplying
                          ? null
                          : () => _pickStartDate(context, state, notifier),
                      icon: Icon(
                        Icons.calendar_today_outlined,
                        size: 14,
                        color: textSecondary,
                      ),
                      label: Text(
                        'Start: ${state.preview != null ? _formatDate(state.preview!.anchorDate) : 'Auto'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: textPrimary,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: surface,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppColors.radiusMd),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: borderSoft),

              // Circular dependency warning banner
              if (!state.isLoading &&
                  state.errorMessage == null &&
                  state.circularDependencies.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoftFor(isDark),
                    border: Border(bottom: BorderSide(color: borderSoft)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: state.circularDependencies
                              .map(
                                (w) => Text(
                                  w.message,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: textPrimary,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),

              // Inline Apply error banner
              if (state.applyErrorMessage != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoftFor(isDark),
                    border: Border(bottom: BorderSide(color: borderSoft)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: AppColors.errorFor(isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.applyErrorMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.errorFor(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Main Preview Content
              Flexible(
                child: _buildBody(
                  context,
                  state: state,
                  notifier: notifier,
                  isDark: isDark,
                ),
              ),

              Divider(height: 1, color: borderSoft),

              // Footer
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        state.isLoading
                            ? 'Calculating schedule...'
                            : state.errorMessage != null
                                ? 'Unable to preview schedule.'
                                : '${state.changes.length} ${state.changes.length == 1 ? 'task' : 'tasks'} will be updated'
                                    '${(state.preview?.skippedCount ?? 0) > 0 ? ' · ${state.preview!.skippedCount} skipped' : ''}',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ),
                    AppSecondaryButton(
                      label: 'Cancel',
                      height: 34,
                      onPressed: state.isApplying
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 10),
                    AppPrimaryButton(
                      label: 'Apply Schedule',
                      icon: Icons.check_rounded,
                      height: 34,
                      isLoading: state.isApplying,
                      onPressed: (state.isLoading ||
                              state.isApplying ||
                              state.errorMessage != null ||
                              state.changes.isEmpty)
                          ? null
                          : () => _handleApply(context, notifier),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AutoScheduleState state,
    required AutoScheduleNotifier notifier,
    required bool isDark,
  }) {
    if (state.isLoading) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            4,
            (index) => Padding(
              padding: EdgeInsets.only(bottom: index == 3 ? 0 : 12),
              child: const AppSkeleton(height: 44, width: double.infinity),
            ),
          ),
        ),
      );
    }

    if (state.errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: AppErrorView(
          error: state.errorMessage,
          onRetry: () => notifier.loadPreview(),
        ),
      );
    }

    if (state.changes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: AppEmptyState(
          icon: Icons.event_available_outlined,
          title: 'No Schedule Changes Needed',
          description: state.mode == AutoScheduleMode.unscheduledOnly
              ? 'All open tasks already have dates assigned. Switch to "Reschedule all incomplete" to recalculate existing dates.'
              : 'There are no open tasks with schedule changes in this project.',
        ),
      );
    }

    final brightness = Theme.of(context).brightness;
    final surface2 = AppColors.surface2For(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Table Header Row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
          decoration: BoxDecoration(
            color: surface2.withValues(alpha: 0.6),
            border: Border(bottom: BorderSide(color: borderSoft)),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  'TASK',
                  style: AppTypography.eyebrow(isDark).copyWith(fontSize: 10.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Text(
                  'OLD DATES → NEW DATES',
                  style: AppTypography.eyebrow(isDark).copyWith(fontSize: 10.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  'ASSIGNEE',
                  style: AppTypography.eyebrow(isDark).copyWith(fontSize: 10.5),
                ),
              ),
            ],
          ),
        ),

        // Scrollable Change Rows
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: state.changes.length,
            separatorBuilder: (_, _) => Divider(height: 1, color: borderSoft),
            itemBuilder: (context, index) {
              final item = state.changes[index];
              final priorityColor = item.priority.colorFor(brightness);
              final oldText = _formatRange(item.oldStartDate, item.oldEndDate);
              final newText = _formatRange(item.newStartDate, item.newEndDate);

              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Task Name + Key + Priority + Estimate
                    Expanded(
                      flex: 4,
                      child: Row(
                        children: [
                          Tooltip(
                            message: item.priority.label,
                            child: Icon(
                              item.priority.icon,
                              size: 14,
                              color: priorityColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.issueKey,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.mono(
                                          isDark,
                                          fontSize: 10.5,
                                          color: textMuted,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '· ${_formatHours(item.estimatedHours)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Old Dates -> New Dates
                    Expanded(
                      flex: 4,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            oldText,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textMuted,
                              decoration: (item.oldStartDate != null ||
                                      item.oldEndDate != null)
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: accent,
                          ),
                          Text(
                            newText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Assignee
                    Expanded(
                      flex: 2,
                      child: item.assigneeName != null &&
                              item.assigneeName!.isNotEmpty
                          ? Row(
                              children: [
                                UserAvatar(
                                  name: item.assigneeName!,
                                  size: UserAvatarSize.xs,
                                  showTooltip: false,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    item.assigneeName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              'Unassigned',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontStyle: FontStyle.italic,
                                color: textMuted,
                              ),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
