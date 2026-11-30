import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/application/issue_detail_provider.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';

/// Right 240px Properties Sidebar matching Figma node `25:1849`.
class IssuePropertiesSidebar extends StatelessWidget {
  final IssueDetailState state;
  final TextEditingController estimateController;
  final FocusNode estimateFocusNode;
  final bool isStandaloneColumn;
  final Future<void> Function(IssueStatus status) onStatusChanged;
  final Future<void> Function(String? assigneeId) onAssigneeChanged;
  final Future<void> Function(IssuePriority priority) onPriorityChanged;
  final Future<void> Function(String? epicId) onEpicChanged;
  final Future<void> Function(String? sprintId) onSprintChanged;
  final VoidCallback onEstimateSubmitted;
  final Future<void> Function(String? label) onLabelChanged;
  final Future<void> Function({required bool isStart}) onPickDate;
  final Future<void> Function({required bool isStart}) onClearDate;
  final Future<void> Function() onToggleWatch;

  const IssuePropertiesSidebar({
    super.key,
    required this.state,
    required this.estimateController,
    required this.estimateFocusNode,
    this.isStandaloneColumn = false,
    required this.onStatusChanged,
    required this.onAssigneeChanged,
    required this.onPriorityChanged,
    required this.onEpicChanged,
    required this.onSprintChanged,
    required this.onEstimateSubmitted,
    required this.onLabelChanged,
    required this.onPickDate,
    required this.onClearDate,
    required this.onToggleWatch,
  });

  UserModel? _resolveReporter() {
    if (state.issue.reporter != null) return state.issue.reporter;
    for (final m in state.members) {
      if (m.userId == state.issue.reporterId && m.user != null) {
        return m.user;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final borderColor = AppColors.borderFor(isDark);
    final sidebarBg = isDark
        ? AppColors.surface2For(isDark)
        : AppColors.bgLight.withValues(alpha: 0.55);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final dateFmt = DateFormat('yyyy-MM-dd');
    final reporter = _resolveReporter();

    final availableSprints = state.sprints
        .where((s) => s.status != SprintStatus.completed && s.status != SprintStatus.closed)
        .toList();
    final currentSprint = state.sprints.where((s) => s.id == state.issue.sprintId).firstOrNull;
    final currentEpic = state.epics.where((e) => e.id == state.issue.parentId).firstOrNull;

    final labelOptions = <String>[
      ...kDefaultIssueLabels,
      if (state.issue.label != null &&
          state.issue.label!.isNotEmpty &&
          !kDefaultIssueLabels.contains(state.issue.label))
        state.issue.label!,
    ];

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.propertiesEyebrow, style: AppTypography.eyebrow(isDark)),
        const SizedBox(height: 16),

        // Status
        _SidebarField(
          label: l10n.statusFieldLabel,
          isDark: isDark,
          child: _DropdownBox<IssueStatus>(
            isDark: isDark,
            value: state.issue.status,
            items: IssueStatus.values
                .map(
                  (s) => DropdownMenuItem<IssueStatus>(
                    value: s,
                    child: Text(
                      s.label,
                      style: TextStyle(color: textPrimary, fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) onStatusChanged(val);
            },
          ),
        ),
        const SizedBox(height: 14),

        // Assignee
        _SidebarField(
          label: l10n.assigneeLabel,
          isDark: isDark,
          child: _SelectMenuBox<String>(
            isDark: isDark,
            displayText: state.issue.assignee != null
                ? (state.issue.assignee!.fullName.isNotEmpty
                    ? state.issue.assignee!.fullName
                    : state.issue.assignee!.email)
                : l10n.unassignedLabel,
            isMuted: state.issue.assignee == null,
            onSelected: (val) => onAssigneeChanged(val == '__unassigned__' ? null : val),
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: '__unassigned__',
                child: Text(l10n.unassignedLabel, style: TextStyle(color: textSecondary, fontSize: 12)),
              ),
              if (state.members.isNotEmpty) const PopupMenuDivider(),
              for (final member in state.members)
                PopupMenuItem<String>(
                  value: member.userId,
                  child: Text(
                    member.user?.fullName ?? member.user?.email ?? 'Member',
                    style: TextStyle(color: textPrimary, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Priority
        _SidebarField(
          label: l10n.priorityLabelField,
          isDark: isDark,
          child: _DropdownBox<IssuePriority>(
            isDark: isDark,
            value: state.issue.priority,
            items: IssuePriority.values
                .map(
                  (p) => DropdownMenuItem<IssuePriority>(
                    value: p,
                    child: Text(
                      p.label,
                      style: TextStyle(color: textPrimary, fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) onPriorityChanged(val);
            },
          ),
        ),
        const SizedBox(height: 14),

        // Epic (hidden when issue itself is an Epic)
        if (state.issue.type != IssueType.epic) ...[
          _SidebarField(
            label: l10n.epicLabel,
            isDark: isDark,
            child: _SelectMenuBox<String>(
              isDark: isDark,
              displayText: currentEpic?.title ??
                  (state.issue.parent?.type == IssueType.epic ? state.issue.parent!.title : null) ??
                  l10n.noEpic,
              isMuted: currentEpic == null && state.issue.parent?.type != IssueType.epic,
              onSelected: (val) => onEpicChanged(val == '__none__' ? null : val),
              itemBuilder: (ctx) => [
                PopupMenuItem<String>(
                  value: '__none__',
                  child: Text(l10n.noEpic, style: TextStyle(color: textSecondary, fontSize: 12)),
                ),
                if (state.epics.isNotEmpty) const PopupMenuDivider(),
                for (final epic in state.epics)
                  PopupMenuItem<String>(
                    value: epic.id,
                    child: Text(
                      epic.title,
                      style: TextStyle(color: textPrimary, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Sprint
        _SidebarField(
          label: l10n.sprintLabel,
          isDark: isDark,
          child: _SelectMenuBox<String>(
            isDark: isDark,
            displayText: currentSprint?.name ?? l10n.productBacklog,
            isMuted: currentSprint == null,
            onSelected: (val) => onSprintChanged(val == '__backlog__' ? null : val),
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: '__backlog__',
                child: Text(l10n.productBacklog, style: TextStyle(color: textSecondary, fontSize: 12)),
              ),
              if (availableSprints.isNotEmpty) const PopupMenuDivider(),
              for (final sprint in availableSprints)
                PopupMenuItem<String>(
                  value: sprint.id,
                  child: Text(
                    sprint.isActive ? '${sprint.name} (Active)' : sprint.name,
                    style: TextStyle(color: textPrimary, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2-Column row: Points + Label
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _SidebarField(
                label: l10n.pointsLabel,
                isDark: isDark,
                child: Container(
                  height: 32,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceFor(isDark),
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    border: Border.all(color: borderColor, width: 0.7),
                  ),
                  child: TextField(
                    controller: estimateController,
                    focusNode: estimateFocusNode,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(color: textPrimary, fontSize: 11.5),
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: TextStyle(color: textMuted, fontSize: 11.5),
                      border: InputBorder.none,
                      isCollapsed: true,
                    ),
                    onSubmitted: (_) => onEstimateSubmitted(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SidebarField(
                label: l10n.labelField,
                isDark: isDark,
                child: _SelectMenuBox<String>(
                  isDark: isDark,
                  displayText: state.issue.label ?? l10n.noLabel,
                  isMuted: state.issue.label == null,
                  onSelected: (val) => onLabelChanged(val == '__none__' ? null : val),
                  itemBuilder: (ctx) => [
                    PopupMenuItem<String>(
                      value: '__none__',
                      child: Text(l10n.noLabel, style: TextStyle(color: textSecondary, fontSize: 12)),
                    ),
                    const PopupMenuDivider(),
                    for (final lbl in labelOptions)
                      PopupMenuItem<String>(
                        value: lbl,
                        child: Text(lbl, style: TextStyle(color: textPrimary, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Start Date
        _SidebarField(
          label: l10n.startDateLabel,
          isDark: isDark,
          child: _DateFieldBox(
            isDark: isDark,
            value: state.issue.startDate != null ? dateFmt.format(state.issue.startDate!) : null,
            placeholder: l10n.selectDatePlaceholder,
            onTap: () => onPickDate(isStart: true),
            onClear: () => onClearDate(isStart: true),
          ),
        ),
        const SizedBox(height: 14),

        // Due Date
        _SidebarField(
          label: l10n.dueDateLabel,
          isDark: isDark,
          child: _DateFieldBox(
            isDark: isDark,
            value: state.issue.endDate != null ? dateFmt.format(state.issue.endDate!) : null,
            placeholder: l10n.selectDatePlaceholder,
            onTap: () => onPickDate(isStart: false),
            onClear: () => onClearDate(isStart: false),
          ),
        ),
        const SizedBox(height: 14),

        // Reporter
        _SidebarField(
          label: l10n.reporterLabel,
          isDark: isDark,
          child: Row(
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: AppColors.avatarPalette[1],
                child: Text(
                  reporter?.initials ?? 'R',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  reporter != null
                      ? (reporter.fullName.isNotEmpty ? reporter.fullName : reporter.email)
                      : l10n.reporterLabel,
                  style: TextStyle(color: textSecondary, fontSize: 11.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Watch Issue Toggle Button
        InkWell(
          onTap: state.isTogglingWatch ? null : onToggleWatch,
          borderRadius: BorderRadius.circular(AppColors.radiusMd),
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: state.issue.isWatching
                  ? AppColors.accentSoftFor(isDark)
                  : AppColors.surface2For(isDark),
              borderRadius: BorderRadius.circular(AppColors.radiusMd),
              border: Border.all(
                color: state.issue.isWatching ? AppColors.accentFor(isDark) : borderColor,
                width: 0.7,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  state.issue.isWatching
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded,
                  size: 14,
                  color: state.issue.isWatching ? AppColors.accentFor(isDark) : textPrimary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    state.issue.isWatching
                        ? (state.issue.watcherCount > 0
                            ? '${l10n.watchingIssue} (${state.issue.watcherCount})'
                            : l10n.watchingIssue)
                        : (state.issue.watcherCount > 0
                            ? '${l10n.watchIssue} (${state.issue.watcherCount})'
                            : l10n.watchIssue),
                    style: TextStyle(
                      color: state.issue.isWatching ? AppColors.accentFor(isDark) : textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Subtle footer caption
        Text(
          l10n.sideSheetFooterNote,
          style: TextStyle(color: textMuted, fontSize: 10.5),
        ),
      ],
    );

    return Container(
      width: isStandaloneColumn ? double.infinity : 240,
      decoration: BoxDecoration(
        color: sidebarBg,
        border: isStandaloneColumn
            ? Border(top: BorderSide(color: borderColor, width: 0.7))
            : Border(left: BorderSide(color: borderColor, width: 0.7)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: content,
    );
  }
}

class _SidebarField extends StatelessWidget {
  final String label;
  final bool isDark;
  final Widget child;

  const _SidebarField({
    required this.label,
    required this.isDark,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondaryFor(isDark),
            fontSize: 10.5,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _DropdownBox<T> extends StatelessWidget {
  final bool isDark;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _DropdownBox({
    required this.isDark,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: AppColors.borderFor(isDark), width: 0.7),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: AppColors.surfaceFor(isDark),
          borderRadius: BorderRadius.circular(8),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: AppColors.textSecondaryFor(isDark),
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _SelectMenuBox<T> extends StatelessWidget {
  final bool isDark;
  final String displayText;
  final bool isMuted;
  final PopupMenuItemSelected<T> onSelected;
  final PopupMenuItemBuilder<T> itemBuilder;

  const _SelectMenuBox({
    required this.isDark,
    required this.displayText,
    required this.isMuted,
    required this.onSelected,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      color: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      onSelected: onSelected,
      itemBuilder: itemBuilder,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceFor(isDark),
          borderRadius: BorderRadius.circular(AppColors.radiusMd),
          border: Border.all(color: AppColors.borderFor(isDark), width: 0.7),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                displayText,
                style: TextStyle(
                  color: isMuted
                      ? AppColors.textMutedFor(isDark)
                      : AppColors.textPrimaryFor(isDark),
                  fontSize: 11.5,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: AppColors.textSecondaryFor(isDark),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateFieldBox extends StatelessWidget {
  final bool isDark;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _DateFieldBox({
    required this.isDark,
    required this.value,
    required this.placeholder,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppColors.radiusMd),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceFor(isDark),
          borderRadius: BorderRadius.circular(AppColors.radiusMd),
          border: Border.all(color: AppColors.borderFor(isDark), width: 0.7),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value ?? placeholder,
                style: TextStyle(
                  color: value != null ? textPrimary : textMuted,
                  fontSize: 11.5,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (value != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(Icons.close_rounded, size: 13, color: textMuted),
              )
            else
              Icon(Icons.calendar_today_outlined, size: 12.5, color: textMuted),
          ],
        ),
      ),
    );
  }
}
