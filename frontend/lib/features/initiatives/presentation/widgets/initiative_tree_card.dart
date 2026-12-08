import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/shared/widgets/widgets.dart';

class InitiativeTreeCard extends StatefulWidget {
  final InitiativeTreeModel initiative;
  final String projectKey;
  final void Function(String issueId, IssueStatus status) onChildStatusChanged;
  final VoidCallback onDelete;

  const InitiativeTreeCard({
    super.key,
    required this.initiative,
    required this.projectKey,
    required this.onChildStatusChanged,
    required this.onDelete,
  });

  @override
  State<InitiativeTreeCard> createState() => _InitiativeTreeCardState();
}

class _InitiativeTreeCardState extends State<InitiativeTreeCard> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final init = widget.initiative;
    final statusColor = init.status.colorFor(isDark);
    final pct = init.progressPercentage.clamp(0.0, 100.0);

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
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _expanded
                            ? Icons.expand_more_rounded
                            : Icons.chevron_right_rounded,
                        size: 20,
                        color: AppColors.textMutedFor(isDark),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.flag_circle_outlined, size: 18, color: statusColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          init.name,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryFor(isDark),
                          ),
                        ),
                      ),
                      AppBadge(label: init.status.label, color: statusColor),
                      if (init.targetDate != null) ...[
                        const SizedBox(width: 10),
                        Text(
                          DateFormat('MMM d, y').format(init.targetDate!),
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 11.5,
                            color: AppColors.textMutedFor(isDark),
                          ),
                        ),
                      ],
                      const SizedBox(width: 12),
                      Text(
                        '${pct.round()}%',
                        style: AppTypography.mono(
                          isDark,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pct >= 100
                              ? AppColors.successFor(isDark)
                              : AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Delete initiative',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                          color: AppColors.textMutedFor(isDark),
                        ),
                        onPressed: widget.onDelete,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  if (init.description != null && init.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 26),
                      child: Text(
                        init.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondaryFor(isDark),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(left: 26),
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: pct / 100.0,
                              minHeight: 6,
                              backgroundColor: AppColors.surface3For(isDark),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                pct >= 100
                                    ? AppColors.successFor(isDark)
                                    : AppColors.accentFor(isDark),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${init.completedIssues}/${init.totalIssues} tasks · ${init.epics.length} epics',
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 11,
                            color: AppColors.textMutedFor(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded && init.epics.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.borderSoftFor(isDark))),
              ),
              padding: const EdgeInsets.fromLTRB(22, 8, 14, 12),
              child: Column(
                children: init.epics
                    .map(
                      (epic) => EpicTreeSection(
                        epic: epic,
                        projectKey: widget.projectKey,
                        onChildStatusChanged: widget.onChildStatusChanged,
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class EpicTreeSection extends StatefulWidget {
  final EpicTreeModel epic;
  final String projectKey;
  final void Function(String issueId, IssueStatus status) onChildStatusChanged;

  const EpicTreeSection({
    super.key,
    required this.epic,
    required this.projectKey,
    required this.onChildStatusChanged,
  });

  @override
  State<EpicTreeSection> createState() => _EpicTreeSectionState();
}

class _EpicTreeSectionState extends State<EpicTreeSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final epic = widget.epic;
    final pct = epic.progressPercentage.clamp(0.0, 100.0);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppColors.surface2For(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: AppColors.borderSoftFor(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textMutedFor(isDark),
                  ),
                  const SizedBox(width: 6),
                  const IssueTypeBadge(type: IssueType.epic),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.projectKey.toUpperCase()}-${epic.issueNumber}',
                    style: AppTypography.mono(
                      isDark,
                      fontSize: 11.5,
                      color: AppColors.textMutedFor(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      epic.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 90,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 5,
                        backgroundColor: AppColors.surface3For(isDark),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          pct >= 100
                              ? AppColors.successFor(isDark)
                              : AppColors.accentFor(isDark),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${pct.round()}%',
                    style: AppTypography.mono(
                      isDark,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '(${epic.completedIssues}/${epic.totalIssues})',
                    style: AppTypography.mono(
                      isDark,
                      fontSize: 11,
                      color: AppColors.textMutedFor(isDark),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded && epic.children.isNotEmpty)
            ...epic.children.map((child) {
              return Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.borderSoftFor(isDark)),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(34, 8, 12, 8),
                child: Row(
                  children: [
                    IssueTypeBadge(type: child.type),
                    const SizedBox(width: 8),
                    Text(
                      '${widget.projectKey.toUpperCase()}-${child.issueNumber}',
                      style: AppTypography.mono(
                        isDark,
                        fontSize: 11,
                        color: AppColors.textMutedFor(isDark),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        child.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimaryFor(isDark),
                          decoration: child.status == IssueStatus.done
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InlineStatusMenu(
                      issueId: child.id,
                      status: child.status,
                      type: child.type,
                      onChanged: (s) => widget.onChildStatusChanged(child.id, s),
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
