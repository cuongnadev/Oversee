import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/routing/route_names.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/notifications/application/notifications_provider.dart';

/// Live Riverpod-backed Notification Bell popover button for AppHeader.
class NotificationBellButton extends ConsumerStatefulWidget {
  final String? workspaceId;
  final String? projectId;

  const NotificationBellButton({
    super.key,
    this.workspaceId,
    this.projectId,
  });

  @override
  ConsumerState<NotificationBellButton> createState() => _NotificationBellButtonState();
}

class _NotificationBellButtonState extends ConsumerState<NotificationBellButton> {
  final MenuController _menuController = MenuController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final state = ref.read(notificationsProvider);
      if (!state.hasLoaded && !state.isLoading) {
        ref.read(notificationsProvider.notifier).loadBell();
      }
    });
  }

  void _navigateIfPossible(BuildContext context, String path) {
    _menuController.close();
    final router = GoRouter.maybeOf(context);
    router?.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(notificationsProvider);
    final notifier = ref.read(notificationsProvider.notifier);
    final accent = AppColors.accentFor(isDark);
    final unread = state.unreadCount;

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(-280, 8),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppColors.surfaceFor(isDark)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            side: BorderSide(color: AppColors.borderFor(isDark)),
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        l10n.notifications,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                    ),
                    if (unread > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoftFor(isDark),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$unread',
                          style: AppTypography.mono(isDark, fontSize: 10.5, color: accent),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    TextButton(
                      key: const Key('bell_mark_all_read'),
                      onPressed: unread > 0 ? () => notifier.markAllRead() : null,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        l10n.markAllRead,
                        style: TextStyle(fontSize: 11.5, color: accent),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.borderFor(isDark)),
              if (state.bellItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                  child: Column(
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        size: 28,
                        color: AppColors.textMutedFor(isDark),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.allCaughtUp,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondaryFor(isDark),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int idx = 0;
                            idx < (state.bellItems.length > 6 ? 6 : state.bellItems.length);
                            idx++) ...[
                          if (idx > 0)
                            Divider(height: 1, color: AppColors.borderSoftFor(isDark)),
                          () {
                            final item = state.bellItems[idx];
                            return InkWell(
                              onTap: () {
                                notifier.toggleRead(item.id, isRead: true);
                                if (widget.workspaceId != null && widget.projectId != null) {
                                  _navigateIfPossible(
                                    context,
                                    AppRoutes.projectInboxPath(
                                      widget.workspaceId!,
                                      widget.projectId!,
                                    ),
                                  );
                                } else {
                                  _menuController.close();
                                }
                              },
                              child: Container(
                                color: item.isRead
                                    ? Colors.transparent
                                    : AppColors.accentSoftFor(isDark)
                                        .withValues(alpha: 0.45),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(item.type.icon, size: 16, color: accent),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: item.isRead
                                                  ? FontWeight.w400
                                                  : FontWeight.w600,
                                              color: AppColors.textPrimaryFor(isDark),
                                            ),
                                          ),
                                          if (item.body != null &&
                                              item.body!.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              item.body!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textSecondaryFor(isDark),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (!item.isRead)
                                      Container(
                                        width: 7,
                                        height: 7,
                                        margin: const EdgeInsets.only(top: 4, left: 6),
                                        decoration: BoxDecoration(
                                          color: accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }(),
                        ],
                      ],
                    ),
                  ),
                ),
              Divider(height: 1, color: AppColors.borderFor(isDark)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (widget.workspaceId != null && widget.projectId != null)
                      TextButton(
                        onPressed: () => _navigateIfPossible(
                          context,
                          AppRoutes.projectInboxPath(widget.workspaceId!, widget.projectId!),
                        ),
                        child: Text(
                          l10n.tr('Open Inbox', 'Mở Hộp thư'),
                          style: TextStyle(fontSize: 12, color: accent),
                        ),
                      ),
                    if (widget.workspaceId != null && widget.projectId != null)
                      TextButton.icon(
                        key: const Key('bell_open_settings'),
                        onPressed: () => _navigateIfPossible(
                          context,
                          AppRoutes.projectNotificationsPath(
                            widget.workspaceId!,
                            widget.projectId!,
                          ),
                        ),
                        icon: Icon(
                          Icons.settings_outlined,
                          size: 14,
                          color: AppColors.textSecondaryFor(isDark),
                        ),
                        label: Text(
                          l10n.tr('Settings', 'Cài đặt'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondaryFor(isDark),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      child: Tooltip(
        message: l10n.notifications,
        child: InkWell(
          key: const Key('topbar_notifications_bell'),
          borderRadius: BorderRadius.circular(AppColors.radiusMd),
          onTap: () {
            if (_menuController.isOpen) {
              _menuController.close();
            } else {
              notifier.loadBell();
              _menuController.open();
            }
          },
          child: SizedBox(
            width: 30,
            height: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  size: 18,
                  color: AppColors.textSecondaryFor(isDark),
                ),
                if (unread > 0)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        unread > 99 ? '99+' : '$unread',
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
