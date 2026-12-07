import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/inbox/presentation/widgets/inbox_list_tile.dart';
import 'package:frontend/features/inbox/presentation/widgets/inbox_skeleton.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_dialog.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_panel.dart';
import 'package:frontend/features/notifications/application/notifications_provider.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Split-view Inbox screen: left filterable notification queue + right live IssueDetailPanel.
class InboxScreen extends ConsumerStatefulWidget {
  final String workspaceId;
  final String projectId;

  const InboxScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  Future<IssueModel?>? _selectedIssueFuture;
  String? _loadedIssueId;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(notificationsProvider.notifier).load();
      }
    });
  }

  void _ensureIssueLoaded(NotificationModel? selected) {
    final issueId = selected?.issueId;
    if (issueId == _loadedIssueId) return;
    _loadedIssueId = issueId;
    if (issueId == null) {
      _selectedIssueFuture = null;
    } else {
      final repo = ref.read(issueRepositoryProvider);
      _selectedIssueFuture = repo
          .getIssue(issueId)
          .then<IssueModel?>((v) => v)
          .catchError((_) => null);
    }
  }

  Future<void> _openMobileDetail(NotificationModel item) async {
    if (item.issueId == null) return;
    final repo = ref.read(issueRepositoryProvider);
    try {
      final issue = await repo.getIssue(item.issueId!);
      if (!mounted) return;
      await IssueDetailDialog.show(
        context,
        projectId: issue.projectId.isNotEmpty ? issue.projectId : widget.projectId,
        projectKey: issue.projectKey ?? item.issue?.projectKey ?? 'OVS',
        issue: issue,
      );
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(context, 'Unable to open issue details.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(notificationsProvider);
    final notifier = ref.read(notificationsProvider.notifier);
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    ref.listen<NotificationsState>(notificationsProvider, (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    final selected = state.selectedNotification;
    if (isWide) {
      _ensureIssueLoaded(selected);
    }

    return ProjectScreenScaffold(
      workspaceId: widget.workspaceId,
      projectId: widget.projectId,
      currentRoute: 'inbox',
      title: l10n.navLabel('inbox'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderBar(isDark, l10n, state, notifier),
          Divider(height: 1, color: AppColors.borderFor(isDark)),
          Expanded(
            child: state.isLoading && !state.hasLoaded
                ? Row(
                    children: [
                      SizedBox(
                        width: isWide ? 380 : MediaQuery.sizeOf(context).width,
                        child: const InboxSkeleton(),
                      ),
                      if (isWide)
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(color: AppColors.borderFor(isDark)),
                              ),
                            ),
                            child: const Center(child: AppLoadingIndicator()),
                          ),
                        ),
                    ],
                  )
                : state.errorMessage != null && state.items.isEmpty
                    ? AppErrorView(
                        error: state.errorMessage!,
                        onRetry: () => notifier.load(),
                      )
                    : isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: 390,
                                child: _buildListPane(isDark, l10n, state, notifier, isWide),
                              ),
                              Container(width: 1, color: AppColors.borderFor(isDark)),
                              Expanded(
                                child: _buildDetailPane(isDark, l10n, selected),
                              ),
                            ],
                          )
                        : _buildListPane(isDark, l10n, state, notifier, isWide),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBar(
    bool isDark,
    AppLocalizations l10n,
    NotificationsState state,
    NotificationsNotifier notifier,
  ) {
    final tabs = <(InboxTab, String)>[
      (InboxTab.all, l10n.tr('All', 'Tất cả')),
      (InboxTab.unread, l10n.tr('Unread', 'Chưa đọc')),
      (InboxTab.mentioned, l10n.tr('Mentioned', 'Nhắc đến')),
      (InboxTab.assigned, l10n.tr('Assigned', 'Được giao')),
      (InboxTab.snoozed, l10n.tr('Snoozed', 'Tạm ẩn')),
      (InboxTab.archived, l10n.tr('Archived', 'Lưu trữ')),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      color: AppColors.surfaceFor(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.navLabel('inbox'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (state.unreadCount > 0)
                    AppBadge(
                      label: '${state.unreadCount} ${l10n.tr("unread", "chưa đọc")}',
                      color: AppColors.accentFor(isDark),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppSecondaryButton(
                    label: l10n.markAllRead,
                    icon: Icons.done_all_rounded,
                    height: 34,
                    onPressed: state.unreadCount > 0 ? () => notifier.markAllRead() : null,
                  ),
                  const SizedBox(width: 8),
                  AppIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: l10n.tr('Refresh', 'Làm mới'),
                    onPressed: () => notifier.load(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: tabs.map((entry) {
                final (tab, label) = entry;
                final active = state.activeTab == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    key: Key('inbox_tab_${tab.apiValue}'),
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    onTap: () => notifier.load(tab: tab),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.accentSoftFor(isDark)
                            : AppColors.surface2For(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        border: Border.all(
                          color: active
                              ? AppColors.accentFor(isDark).withValues(alpha: 0.45)
                              : AppColors.borderFor(isDark),
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                          color: active
                              ? AppColors.accentFor(isDark)
                              : AppColors.textSecondaryFor(isDark),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListPane(
    bool isDark,
    AppLocalizations l10n,
    NotificationsState state,
    NotificationsNotifier notifier,
    bool isWide,
  ) {
    if (state.isLoading) {
      return const InboxSkeleton();
    }
    if (state.items.isEmpty) {
      return Center(
        child: AppEmptyState(
          icon: Icons.inbox_outlined,
          title: l10n.inboxEmptyTitle,
          description: l10n.inboxEmptyDesc,
        ),
      );
    }

    final selectedId = state.selectedNotification?.id;
    return RefreshIndicator(
      onRefresh: () => notifier.load(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: state.items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final item = state.items[index];
          return InboxListTile(
            item: item,
            isSelected: isWide && item.id == selectedId,
            onTap: () {
              notifier.selectNotification(item.id);
              if (!isWide) {
                _openMobileDetail(item);
              }
            },
            onToggleRead: () => notifier.toggleRead(item.id),
            onToggleArchive: () => notifier.toggleArchive(item.id),
            onSnooze: (until) => notifier.snooze(item.id, until),
          );
        },
      ),
    );
  }

  Widget _buildDetailPane(
    bool isDark,
    AppLocalizations l10n,
    NotificationModel? selected,
  ) {
    if (selected == null) {
      return Center(
        child: AppEmptyState(
          icon: Icons.mark_chat_read_outlined,
          title: l10n.tr('Select a notification', 'Chọn một thông báo'),
          description: l10n.tr(
            'Pick an item on the left to inspect its related issue and take action.',
            'Chọn một mục bên trái để xem chi tiết issue liên quan và xử lý ngay.',
          ),
        ),
      );
    }

    if (selected.issueId == null || _selectedIssueFuture == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(selected.type.label.toUpperCase(), style: AppTypography.eyebrow(isDark)),
              const SizedBox(height: 8),
              Text(
                selected.title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimaryFor(isDark),
                ),
              ),
              if (selected.body != null) ...[
                const SizedBox(height: 12),
                Text(
                  selected.body!,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondaryFor(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return FutureBuilder<IssueModel?>(
      future: _selectedIssueFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: AppLoadingIndicator());
        }
        final issue = snapshot.data;
        if (issue == null) {
          return AppEmptyState(
            icon: Icons.article_outlined,
            title: selected.title,
            description: selected.body ?? l10n.tr('Related issue unavailable.', 'Không thể tải issue liên quan.'),
          );
        }
        return IssueDetailPanel(
          key: ValueKey('inbox_detail_${issue.id}'),
          projectId: issue.projectId.isNotEmpty ? issue.projectId : widget.projectId,
          projectKey: issue.projectKey ?? selected.issue?.projectKey ?? 'OVS',
          issue: issue,
        );
      },
    );
  }
}
