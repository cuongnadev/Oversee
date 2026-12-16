import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_dialog.dart';
import 'package:frontend/features/my_tasks/application/my_tasks_provider.dart';
import 'package:frontend/features/my_tasks/presentation/widgets/my_tasks_group_section.dart';
import 'package:frontend/features/my_tasks/presentation/widgets/my_tasks_skeleton.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Interactive My Tasks page: groups current user's assigned issues by Status or Due Date
/// with inline optimistic Status, Priority, and Due Date edits.
class MyTasksScreen extends ConsumerStatefulWidget {
  final String workspaceId;
  final String projectId;

  const MyTasksScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  ConsumerState<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends ConsumerState<MyTasksScreen> {
  final TextEditingController _searchController = TextEditingController();

  MyTasksArgs get _args =>
      MyTasksArgs(workspaceId: widget.workspaceId, projectId: widget.projectId);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateTask(MyTasksNotifier notifier) async {
    final created = await QuickCreateDialog.show(
      context,
      projectId: widget.projectId,
      initialType: QuickCreateEntityType.issue,
    );
    if (created == true && mounted) {
      await notifier.load();
    }
  }

  Future<void> _openDetail(IssueModel task, MyTasksState state, MyTasksNotifier notifier) async {
    await IssueDetailDialog.show(
      context,
      projectId: task.projectId.isNotEmpty ? task.projectId : widget.projectId,
      projectKey: task.projectKey ?? state.fallbackProjectKey,
      issue: task,
      siblingIssues: state.tasks,
      onIssueUpdated: () => notifier.load(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(myTasksProvider(_args));
    final notifier = ref.read(myTasksProvider(_args).notifier);

    ref.listen<MyTasksState>(myTasksProvider(_args), (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    final filtered = state.filteredTasks;

    return ProjectScreenScaffold(
      workspaceId: widget.workspaceId,
      projectId: widget.projectId,
      currentRoute: 'my_tasks',
      title: l10n.navLabel('my_tasks'),
      body: RefreshIndicator(
        onRefresh: () => notifier.load(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(isDark, l10n, state, notifier),
                  const SizedBox(height: 16),
                  _buildToolbar(isDark, l10n, state, notifier),
                  const SizedBox(height: 18),
                  if (state.isLoading)
                    const MyTasksSkeleton()
                  else if (state.errorMessage != null)
                    AppErrorView(
                      error: state.errorMessage!,
                      onRetry: () => notifier.load(),
                    )
                  else if (state.tasks.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState(
                        icon: Icons.checklist_rounded,
                        title: l10n.myTasksEmptyTitle,
                        description: l10n.myTasksEmptyDesc,
                        action: AppPrimaryButton(
                          label: l10n.newIssue,
                          icon: Icons.add_rounded,
                          onPressed: () => _openCreateTask(notifier),
                        ),
                      ),
                    )
                  else if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState.noSearchResults(
                        onClearFilters: () {
                          _searchController.clear();
                          notifier.clearFilters();
                        },
                      ),
                    )
                  else
                    _buildGroups(brightness, isDark, l10n, state, notifier),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    bool isDark,
    AppLocalizations l10n,
    MyTasksState state,
    MyTasksNotifier notifier,
  ) {
    final openCount = state.tasks
        .where((t) => t.status != IssueStatus.done && t.status != IssueStatus.canceled)
        .length;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tr('WORKSPACE', 'KHÔNG GIAN LÀM VIỆC'),
              style: AppTypography.eyebrow(isDark),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.navLabel('my_tasks'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.6,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
                const SizedBox(width: 10),
                AppBadge(
                  label: '$openCount ${l10n.tr("open", "đang mở")}',
                  color: AppColors.accentFor(isDark),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.myTasksSubtitle,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondaryFor(isDark),
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SegmentToggle(
              isDark: isDark,
              items: [
                _SegmentOption(
                  key: const Key('my_tasks_scope_project'),
                  label: l10n.scopeProject,
                  selected: state.scope == MyTasksScope.project,
                  onTap: () => notifier.setScope(MyTasksScope.project),
                ),
                _SegmentOption(
                  key: const Key('my_tasks_scope_workspace'),
                  label: l10n.scopeWorkspace,
                  selected: state.scope == MyTasksScope.workspace,
                  onTap: () => notifier.setScope(MyTasksScope.workspace),
                ),
              ],
            ),
            const SizedBox(width: 10),
            AppPrimaryButton(
              label: l10n.newIssue,
              icon: Icons.add_rounded,
              height: 36,
              onPressed: () => _openCreateTask(notifier),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildToolbar(
    bool isDark,
    AppLocalizations l10n,
    MyTasksState state,
    MyTasksNotifier notifier,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 240,
            height: 36,
            child: TextField(
              controller: _searchController,
              onChanged: notifier.setSearch,
              style: TextStyle(fontSize: 13, color: AppColors.textPrimaryFor(isDark)),
              decoration: InputDecoration(
                hintText: l10n.tr('Filter tasks...', 'Tìm kiếm công việc...'),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: AppColors.textMutedFor(isDark),
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                filled: true,
                fillColor: AppColors.surface2For(isDark),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppColors.radiusMd),
                  borderSide: BorderSide(color: AppColors.borderFor(isDark)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppColors.radiusMd),
                  borderSide: BorderSide(color: AppColors.borderFor(isDark)),
                ),
              ),
            ),
          ),
          _SegmentToggle(
            isDark: isDark,
            items: [
              _SegmentOption(
                key: const Key('my_tasks_group_status'),
                label: l10n.groupByStatus,
                selected: state.groupBy == MyTasksGroupBy.status,
                onTap: () => notifier.setGroupBy(MyTasksGroupBy.status),
              ),
              _SegmentOption(
                key: const Key('my_tasks_group_due_date'),
                label: l10n.groupByDueDate,
                selected: state.groupBy == MyTasksGroupBy.dueDate,
                onTap: () => notifier.setGroupBy(MyTasksGroupBy.dueDate),
              ),
            ],
          ),
          PopupMenuButton<IssuePriority?>(
            tooltip: l10n.tr('Filter by priority', 'Lọc theo độ ưu tiên'),
            onSelected: notifier.setPriorityFilter,
            itemBuilder: (_) => [
              PopupMenuItem<IssuePriority?>(
                value: null,
                child: Text(l10n.tr('All priorities', 'Mọi độ ưu tiên')),
              ),
              ...IssuePriority.values.map(
                (p) => PopupMenuItem<IssuePriority?>(
                  value: p,
                  child: Text(p.label),
                ),
              ),
            ],
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: state.priorityFilter != null
                    ? AppColors.accentSoftFor(isDark)
                    : AppColors.surface2For(isDark),
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                border: Border.all(color: AppColors.borderFor(isDark)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 14,
                    color: AppColors.textSecondaryFor(isDark),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    state.priorityFilter?.label ?? l10n.tr('Priority', 'Ưu tiên'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                ],
              ),
            ),
          ),
          FilterChip(
            label: Text(
              l10n.tr('Show completed', 'Hiện đã hoàn thành'),
              style: const TextStyle(fontSize: 12),
            ),
            selected: state.showCompleted,
            onSelected: (_) => notifier.toggleShowCompleted(),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildGroups(
    Brightness brightness,
    bool isDark,
    AppLocalizations l10n,
    MyTasksState state,
    MyTasksNotifier notifier,
  ) {
    final showProjectPill = state.scope == MyTasksScope.workspace;

    if (state.groupBy == MyTasksGroupBy.status) {
      final groups = state.groupedByStatus;
      return Column(
        children: groups.entries
            .where((e) => e.value.isNotEmpty)
            .map(
              (entry) => MyTasksGroupSection(
                title: entry.key.label,
                icon: entry.key.icon,
                accentColor: entry.key.colorFor(brightness),
                tasks: entry.value,
                fallbackProjectKey: state.fallbackProjectKey,
                showProjectPill: showProjectPill,
                onTapIssue: (issue) => _openDetail(issue, state, notifier),
                onStatusChanged: notifier.updateStatus,
                onPriorityChanged: notifier.updatePriority,
                onDueDateChanged: notifier.updateDueDate,
              ),
            )
            .toList(),
      );
    }

    final dueGroups = state.groupedByDueDate;
    final meta = <DueDateBucket, (String, IconData, Color)>{
      DueDateBucket.overdue: (
        l10n.dueOverdue,
        Icons.warning_amber_rounded,
        AppColors.errorFor(isDark),
      ),
      DueDateBucket.today: (
        l10n.dueToday,
        Icons.today_rounded,
        AppColors.warningFor(isDark),
      ),
      DueDateBucket.upcoming: (
        l10n.dueUpcoming,
        Icons.event_rounded,
        AppColors.accentFor(isDark),
      ),
      DueDateBucket.noDate: (
        l10n.dueNoDate,
        Icons.calendar_month_outlined,
        AppColors.textMutedFor(isDark),
      ),
    };

    return Column(
      children: dueGroups.entries
          .where((e) => e.value.isNotEmpty)
          .map((entry) {
        final (label, icon, color) = meta[entry.key]!;
        return MyTasksGroupSection(
          title: label,
          icon: icon,
          accentColor: color,
          tasks: entry.value,
          fallbackProjectKey: state.fallbackProjectKey,
          showProjectPill: showProjectPill,
          onTapIssue: (issue) => _openDetail(issue, state, notifier),
          onStatusChanged: notifier.updateStatus,
          onPriorityChanged: notifier.updatePriority,
          onDueDateChanged: notifier.updateDueDate,
        );
      }).toList(),
    );
  }
}

class _SegmentOption {
  final Key key;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentOption({
    required this.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
}

class _SegmentToggle extends StatelessWidget {
  final bool isDark;
  final List<_SegmentOption> items;

  const _SegmentToggle({required this.isDark, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface2For(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: items.map((opt) {
          return InkWell(
            key: opt.key,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            onTap: opt.onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: opt.selected ? AppColors.surfaceFor(isDark) : Colors.transparent,
                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                boxShadow: opt.selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: opt.selected ? FontWeight.w600 : FontWeight.w500,
                  color: opt.selected
                      ? AppColors.textPrimaryFor(isDark)
                      : AppColors.textSecondaryFor(isDark),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
