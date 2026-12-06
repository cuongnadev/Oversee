import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/shared/widgets/app_badge.dart';
import 'package:frontend/shared/widgets/inline_issue_controls.dart';

/// Collapsible section rendering a group of My Tasks with inline status, priority & due date edits.
class MyTasksGroupSection extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final List<IssueModel> tasks;
  final String fallbackProjectKey;
  final bool showProjectPill;
  final ValueChanged<IssueModel> onTapIssue;
  final void Function(String issueId, IssueStatus status) onStatusChanged;
  final void Function(String issueId, IssuePriority priority) onPriorityChanged;
  final void Function(String issueId, DateTime? dueDate) onDueDateChanged;

  const MyTasksGroupSection({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.tasks,
    required this.fallbackProjectKey,
    required this.showProjectPill,
    required this.onTapIssue,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onDueDateChanged,
  });

  @override
  State<MyTasksGroupSection> createState() => _MyTasksGroupSectionState();
}

class _MyTasksGroupSectionState extends State<MyTasksGroupSection> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCompact = MediaQuery.sizeOf(context).width < 760;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(AppColors.radiusLg),
              bottom: _collapsed
                  ? const Radius.circular(AppColors.radiusLg)
                  : Radius.zero,
            ),
            onTap: () => setState(() => _collapsed = !_collapsed),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    _collapsed
                        ? Icons.chevron_right_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: AppColors.textMutedFor(isDark),
                  ),
                  const SizedBox(width: 6),
                  Icon(widget.icon, size: 16, color: widget.accentColor),
                  const SizedBox(width: 8),
                  Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${widget.tasks.length}',
                      style: AppTypography.mono(
                        isDark,
                        fontSize: 11,
                        color: widget.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!_collapsed)
            ...widget.tasks.map((task) {
              return _MyTaskRow(
                task: task,
                fallbackProjectKey: widget.fallbackProjectKey,
                showProjectPill: widget.showProjectPill,
                isCompact: isCompact,
                onTap: () => widget.onTapIssue(task),
                onStatusChanged: (s) => widget.onStatusChanged(task.id, s),
                onPriorityChanged: (p) => widget.onPriorityChanged(task.id, p),
                onDueDateChanged: (d) => widget.onDueDateChanged(task.id, d),
              );
            }),
        ],
      ),
    );
  }
}

class _MyTaskRow extends StatelessWidget {
  final IssueModel task;
  final String fallbackProjectKey;
  final bool showProjectPill;
  final bool isCompact;
  final VoidCallback onTap;
  final ValueChanged<IssueStatus> onStatusChanged;
  final ValueChanged<IssuePriority> onPriorityChanged;
  final ValueChanged<DateTime?> onDueDateChanged;

  const _MyTaskRow({
    required this.task,
    required this.fallbackProjectKey,
    required this.showProjectPill,
    required this.isCompact,
    required this.onTap,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onDueDateChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final issueKey = task.formattedKey(fallbackProjectKey);
    final isDone = task.status == IssueStatus.done;

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderSoftFor(isDark))),
      ),
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.hoverFor(isDark),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: isCompact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IssueTypeBadge(type: task.type),
                        const SizedBox(width: 8),
                        Text(
                          issueKey,
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 12,
                            color: AppColors.textMutedFor(isDark),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimaryFor(isDark),
                              decoration: isDone ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InlineStatusMenu(
                          issueId: task.id,
                          status: task.status,
                          type: task.type,
                          onChanged: onStatusChanged,
                          compact: true,
                        ),
                        InlinePriorityMenu(
                          issueId: task.id,
                          priority: task.priority,
                          onChanged: onPriorityChanged,
                        ),
                        InlineDueDateButton(
                          issueId: task.id,
                          dueDate: task.endDate,
                          isDone: isDone,
                          onChanged: onDueDateChanged,
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    IssueTypeBadge(type: task.type),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 68,
                      child: Text(
                        issueKey,
                        style: AppTypography.mono(
                          isDark,
                          fontSize: 12,
                          color: AppColors.textMutedFor(isDark),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimaryFor(isDark),
                                decoration: isDone ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          if (showProjectPill && task.projectName != null) ...[
                            const SizedBox(width: 8),
                            AppBadge(
                              label: task.projectName!,
                              color: AppColors.accentFor(isDark),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    InlineStatusMenu(
                      issueId: task.id,
                      status: task.status,
                      type: task.type,
                      onChanged: onStatusChanged,
                      compact: true,
                    ),
                    const SizedBox(width: 10),
                    InlinePriorityMenu(
                      issueId: task.id,
                      priority: task.priority,
                      onChanged: onPriorityChanged,
                    ),
                    const SizedBox(width: 10),
                    InlineDueDateButton(
                      issueId: task.id,
                      dueDate: task.endDate,
                      isDone: isDone,
                      onChanged: onDueDateChanged,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
