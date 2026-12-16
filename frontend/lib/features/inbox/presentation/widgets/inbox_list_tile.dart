import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';
import 'package:frontend/shared/widgets/user_avatar.dart';

class InboxListTile extends StatelessWidget {
  final NotificationModel item;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onToggleRead;
  final VoidCallback onToggleArchive;
  final ValueChanged<DateTime?> onSnooze;

  const InboxListTile({
    super.key,
    required this.item,
    required this.isSelected,
    required this.onTap,
    required this.onToggleRead,
    required this.onToggleArchive,
    required this.onSnooze,
  });

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('MMM d').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final accent = AppColors.accentFor(isDark);

    return Material(
      color: isSelected
          ? AppColors.accentSoftFor(isDark)
          : (item.isRead
              ? AppColors.surfaceFor(isDark)
              : AppColors.surface2For(isDark)),
      borderRadius: BorderRadius.circular(AppColors.radiusMd),
      child: InkWell(
        key: Key('inbox_item_${item.id}'),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            border: Border.all(
              color: isSelected ? accent.withValues(alpha: 0.45) : AppColors.borderSoftFor(isDark),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  UserAvatar(
                    name: item.actor?.fullName ?? item.type.label,
                    imageUrl: item.actor?.avatarUrl,
                    size: UserAvatarSize.sm,
                  ),
                  if (!item.isRead)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surfaceFor(isDark),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(item.type.icon, size: 13, color: accent),
                        const SizedBox(width: 4),
                        if (item.issue != null) ...[
                          Text(
                            item.issue!.formattedKey,
                            style: AppTypography.mono(
                              isDark,
                              fontSize: 11,
                              color: AppColors.textMutedFor(isDark),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        const Spacer(),
                        Text(
                          _relativeTime(item.createdAt),
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 10.5,
                            color: AppColors.textMutedFor(isDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: item.isRead ? FontWeight.w400 : FontWeight.w600,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                    if (item.body != null && item.body!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.body!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondaryFor(isDark),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _MiniActionButton(
                          key: Key('inbox_toggle_read_${item.id}'),
                          icon: item.isRead
                              ? Icons.mark_email_unread_outlined
                              : Icons.mark_email_read_outlined,
                          tooltip: item.isRead
                              ? l10n.tr('Mark unread', 'Đánh dấu chưa đọc')
                              : l10n.tr('Mark read', 'Đánh dấu đã đọc'),
                          onTap: onToggleRead,
                        ),
                        const SizedBox(width: 4),
                        _MiniActionButton(
                          key: Key('inbox_archive_${item.id}'),
                          icon: item.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          tooltip: item.isArchived
                              ? l10n.tr('Unarchive', 'Bỏ lưu trữ')
                              : l10n.tr('Archive', 'Lưu trữ'),
                          onTap: onToggleArchive,
                        ),
                        const SizedBox(width: 4),
                        PopupMenuButton<String>(
                          key: Key('inbox_snooze_${item.id}'),
                          tooltip: l10n.tr('Snooze', 'Tạm ẩn'),
                          padding: EdgeInsets.zero,
                          onSelected: (choice) {
                            final now = DateTime.now();
                            switch (choice) {
                              case '1h':
                                onSnooze(now.add(const Duration(hours: 1)));
                                break;
                              case 'tomorrow':
                                final t = now.add(const Duration(days: 1));
                                onSnooze(DateTime(t.year, t.month, t.day, 9, 0));
                                break;
                              case 'next_week':
                                final w = now.add(const Duration(days: 7));
                                onSnooze(DateTime(w.year, w.month, w.day, 9, 0));
                                break;
                              case 'clear':
                                onSnooze(null);
                                break;
                            }
                          },
                          itemBuilder: (_) => [
                            if (item.isSnoozed)
                              PopupMenuItem(
                                value: 'clear',
                                child: Text(l10n.tr('Unsnooze', 'Bỏ tạm ẩn')),
                              ),
                            PopupMenuItem(
                              value: '1h',
                              child: Text(l10n.tr('In 1 hour', 'Sau 1 giờ')),
                            ),
                            PopupMenuItem(
                              value: 'tomorrow',
                              child: Text(l10n.tr('Tomorrow 9:00 AM', 'Ngày mai 9:00')),
                            ),
                            PopupMenuItem(
                              value: 'next_week',
                              child: Text(l10n.tr('Next week', 'Tuần sau')),
                            ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.snooze_rounded,
                              size: 16,
                              color: item.isSnoozed
                                  ? AppColors.warningFor(isDark)
                                  : AppColors.textMutedFor(isDark),
                            ),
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
      ),
    );
  }
}

class _MiniActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _MiniActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            size: 16,
            color: AppColors.textMutedFor(isDark),
          ),
        ),
      ),
    );
  }
}
