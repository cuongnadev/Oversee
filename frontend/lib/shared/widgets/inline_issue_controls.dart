import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/shared/widgets/app_badge.dart';

/// Mirrors backend `VALID_STATUS_TRANSITIONS` so inline menus highlight legal workflow transitions.
Set<IssueStatus> validNextStatusesFor(
  IssueStatus current, {
  IssueType type = IssueType.task,
}) {
  if (type == IssueType.subtask) {
    return IssueStatus.values.toSet();
  }
  switch (current) {
    case IssueStatus.backlog:
      return {IssueStatus.backlog, IssueStatus.todo, IssueStatus.canceled};
    case IssueStatus.todo:
      return {
        IssueStatus.todo,
        IssueStatus.backlog,
        IssueStatus.inProgress,
        IssueStatus.canceled,
      };
    case IssueStatus.inProgress:
      return {
        IssueStatus.inProgress,
        IssueStatus.todo,
        IssueStatus.inReview,
        IssueStatus.canceled,
      };
    case IssueStatus.inReview:
      return {
        IssueStatus.inReview,
        IssueStatus.inProgress,
        IssueStatus.done,
        IssueStatus.canceled,
      };
    case IssueStatus.done:
      return {
        IssueStatus.done,
        IssueStatus.inProgress,
        IssueStatus.todo,
        IssueStatus.backlog,
        IssueStatus.canceled,
      };
    case IssueStatus.canceled:
      return {IssueStatus.canceled, IssueStatus.backlog, IssueStatus.todo};
  }
}

/// Reusable inline workflow status picker with valid-transition hints.
class InlineStatusMenu extends StatelessWidget {
  final String issueId;
  final IssueStatus status;
  final IssueType type;
  final ValueChanged<IssueStatus> onChanged;
  final bool compact;

  const InlineStatusMenu({
    super.key,
    required this.issueId,
    required this.status,
    this.type = IssueType.task,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final valid = validNextStatusesFor(status, type: type);

    return PopupMenuButton<IssueStatus>(
      key: Key('inline_status_$issueId'),
      tooltip: 'Change status',
      padding: EdgeInsets.zero,
      onSelected: onChanged,
      color: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      itemBuilder: (context) {
        return IssueStatus.values.map((option) {
          final isAllowed = valid.contains(option);
          final color = option.colorFor(brightness);
          return PopupMenuItem<IssueStatus>(
            key: Key('inline_status_option_${option.value}'),
            value: option,
            enabled: isAllowed,
            child: Opacity(
              opacity: isAllowed ? 1.0 : 0.42,
              child: Row(
                children: [
                  Icon(option.icon, size: 15, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: option == status ? FontWeight.w600 : FontWeight.w400,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                  ),
                  if (option == status)
                    Icon(Icons.check_rounded, size: 15, color: AppColors.accentFor(isDark)),
                ],
              ),
            ),
          );
        }).toList();
      },
      child: IssueStatusBadge(status: status),
    );
  }
}

/// Reusable inline priority picker.
class InlinePriorityMenu extends StatelessWidget {
  final String issueId;
  final IssuePriority priority;
  final ValueChanged<IssuePriority> onChanged;
  final bool showLabel;

  const InlinePriorityMenu({
    super.key,
    required this.issueId,
    required this.priority,
    required this.onChanged,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    return PopupMenuButton<IssuePriority>(
      key: Key('inline_priority_$issueId'),
      tooltip: 'Change priority',
      padding: EdgeInsets.zero,
      onSelected: onChanged,
      color: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      itemBuilder: (context) {
        return IssuePriority.values.map((option) {
          return PopupMenuItem<IssuePriority>(
            key: Key('inline_priority_option_${option.value}'),
            value: option,
            child: Row(
              children: [
                Icon(option.icon, size: 15, color: option.colorFor(brightness)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: option == priority ? FontWeight.w600 : FontWeight.w400,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                ),
                if (option == priority)
                  Icon(Icons.check_rounded, size: 15, color: AppColors.accentFor(isDark)),
              ],
            ),
          );
        }).toList();
      },
      child: IssuePriorityBadge(priority: priority, showLabel: showLabel),
    );
  }
}

/// Reusable inline due-date chip with date picker + quick clear action.
class InlineDueDateButton extends StatelessWidget {
  final String issueId;
  final DateTime? dueDate;
  final bool isDone;
  final ValueChanged<DateTime?> onChanged;

  const InlineDueDateButton({
    super.key,
    required this.issueId,
    required this.dueDate,
    this.isDone = false,
    required this.onChanged,
  });

  bool get _isOverdue {
    if (dueDate == null || isDone) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    return d.isBefore(today);
  }

  bool get _isToday {
    if (dueDate == null) return false;
    final now = DateTime.now();
    return dueDate!.year == now.year &&
        dueDate!.month == now.month &&
        dueDate!.day == now.day;
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: dueDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      onChanged(DateTime(picked.year, picked.month, picked.day, 17, 0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = _isOverdue
        ? AppColors.errorFor(isDark)
        : _isToday
            ? AppColors.warningFor(isDark)
            : (dueDate != null
                ? AppColors.textSecondaryFor(isDark)
                : AppColors.textMutedFor(isDark));

    final label = dueDate == null
        ? 'No due date'
        : _isToday
            ? 'Today'
            : DateFormat('MMM d').format(dueDate!);

    return InkWell(
      key: Key('inline_due_$issueId'),
      borderRadius: BorderRadius.circular(AppColors.radiusSm),
      onTap: () => _pickDate(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: _isOverdue
              ? AppColors.dangerSoftFor(isDark)
              : _isToday
                  ? AppColors.warningSoftFor(isDark)
                  : AppColors.surface2For(isDark),
          borderRadius: BorderRadius.circular(AppColors.radiusSm),
          border: Border.all(
            color: _isOverdue
                ? AppColors.errorFor(isDark).withValues(alpha: 0.35)
                : AppColors.borderFor(isDark),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today_outlined, size: 12, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTypography.mono(isDark, fontSize: 11.5, color: fg),
            ),
            if (dueDate != null) ...[
              const SizedBox(width: 4),
              InkWell(
                key: Key('inline_due_clear_$issueId'),
                onTap: () => onChanged(null),
                child: Icon(Icons.close_rounded, size: 12, color: fg),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
