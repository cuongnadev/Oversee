import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/notifications/application/notification_preferences_provider.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Notification Preferences page: configure In-app & Email channels and event triggers optimistically.
class NotificationSettingsScreen extends ConsumerWidget {
  final String workspaceId;
  final String projectId;

  const NotificationSettingsScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(notificationPreferencesProvider);
    final notifier = ref.read(notificationPreferencesProvider.notifier);

    ref.listen<NotificationPreferencesState>(notificationPreferencesProvider, (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    return ProjectScreenScaffold(
      workspaceId: workspaceId,
      projectId: projectId,
      currentRoute: 'notifications',
      title: l10n.navLabel('notifications'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.tr('CONFIGURATION', 'CẤU HÌNH'), style: AppTypography.eyebrow(isDark)),
                const SizedBox(height: 4),
                Text(
                  l10n.tr('Notification Settings', 'Cài đặt thông báo'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.6,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.tr(
                    'Control how Oversee notifies you via In-app alerts and Email digests.',
                    'Tùy chỉnh cách Oversee gửi thông báo trong ứng dụng và qua Email.',
                  ),
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondaryFor(isDark)),
                ),
                const SizedBox(height: 20),
                if (state.isLoading)
                  const MemberListSkeleton()
                else if (state.errorMessage != null)
                  AppErrorView(
                    error: state.errorMessage!,
                    onRetry: () => notifier.load(),
                  )
                else ...[
                  _SettingsCard(
                    title: l10n.tr('Delivery Channels', 'Kênh nhận thông báo'),
                    children: [
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_in_app_enabled'),
                        icon: Icons.notifications_active_outlined,
                        title: l10n.tr('In-app notifications', 'Thông báo trong ứng dụng'),
                        subtitle: l10n.tr(
                          'Show live alerts in the notification bell and Inbox.',
                          'Hiển thị cảnh báo trực tiếp ở chuông thông báo và Hộp thư.',
                        ),
                        value: state.prefs.inAppEnabled,
                        onChanged: (v) => notifier.toggleField('in_app_enabled', v),
                      ),
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_email_enabled'),
                        icon: Icons.mail_outline_rounded,
                        title: l10n.tr('Email notifications', 'Thông báo qua Email'),
                        subtitle: l10n.tr(
                          'Receive email summaries for mentions, assignments, and blockers.',
                          'Nhận email tóm tắt khi có lượt nhắc đến, giao việc hoặc thay đổi.',
                        ),
                        value: state.prefs.emailEnabled,
                        onChanged: (v) => notifier.toggleField('email_enabled', v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SettingsCard(
                    title: l10n.tr('Event Triggers', 'Sự kiện kích hoạt'),
                    children: [
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_on_assigned'),
                        icon: Icons.person_add_alt_1_outlined,
                        title: l10n.tr('Task assigned to me', 'Khi được giao công việc'),
                        subtitle: l10n.tr(
                          'Notify when someone assigns an issue or epic to you.',
                          'Thông báo khi có người giao issue hoặc epic cho bạn.',
                        ),
                        value: state.prefs.onAssigned,
                        onChanged: (v) => notifier.toggleField('on_assigned', v),
                      ),
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_on_mentioned'),
                        icon: Icons.alternate_email_rounded,
                        title: l10n.tr('Mentions (@you)', 'Nhắc đến (@bạn)'),
                        subtitle: l10n.tr(
                          'Notify whenever someone @mentions you in comments.',
                          'Thông báo mỗi khi bạn được @nhắc đến trong bình luận.',
                        ),
                        value: state.prefs.onMentioned,
                        onChanged: (v) => notifier.toggleField('on_mentioned', v),
                      ),
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_on_comment'),
                        icon: Icons.chat_bubble_outline_rounded,
                        title: l10n.tr('New comments', 'Bình luận mới'),
                        subtitle: l10n.tr(
                          'Notify on new comments for issues you reported, own, or watch.',
                          'Thông báo bình luận mới trên các issue bạn tạo, phụ trách hoặc theo dõi.',
                        ),
                        value: state.prefs.onComment,
                        onChanged: (v) => notifier.toggleField('on_comment', v),
                      ),
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_on_status_change'),
                        icon: Icons.sync_alt_rounded,
                        title: l10n.tr('Status changes', 'Thay đổi trạng thái'),
                        subtitle: l10n.tr(
                          'Notify when watched or assigned issues move across workflow stages.',
                          'Thông báo khi issue thay đổi trạng thái trong quy trình.',
                        ),
                        value: state.prefs.onStatusChange,
                        onChanged: (v) => notifier.toggleField('on_status_change', v),
                      ),
                      _PrefSwitchTile(
                        switchKey: const Key('pref_toggle_on_sprint_change'),
                        icon: Icons.bolt_rounded,
                        title: l10n.tr('Sprint updates', 'Cập nhật Sprint'),
                        subtitle: l10n.tr(
                          'Notify when sprints start, complete, or change scope.',
                          'Thông báo khi sprint bắt đầu, hoàn thành hoặc thay đổi phạm vi.',
                        ),
                        value: state.prefs.onSprintChange,
                        onChanged: (v) => notifier.toggleField('on_sprint_change', v),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: AppColors.surfaceFor(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        side: BorderSide(color: AppColors.borderFor(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryFor(isDark),
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _PrefSwitchTile extends StatelessWidget {
  final Key switchKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PrefSwitchTile({
    required this.switchKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderSoftFor(isDark))),
      ),
      child: SwitchListTile(
        key: switchKey,
        secondary: Icon(icon, size: 19, color: AppColors.accentFor(isDark)),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimaryFor(isDark),
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondaryFor(isDark),
          ),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
