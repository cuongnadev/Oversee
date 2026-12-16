import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/shared/widgets/user_avatar.dart';

/// Group chat participant list with Leader/Owner `can_send` permission management and quick 1-1 DM launch.
class ChatPermissionsDrawer extends StatelessWidget {
  final ChatConversationModel conversation;
  final List<ChatParticipantModel> participants;
  final String? currentUserId;
  final VoidCallback onClose;
  final Future<bool> Function(String userId, bool canSend) onToggleCanSend;
  final ValueChanged<String> onStartDirectMessage;

  const ChatPermissionsDrawer({
    super.key,
    required this.conversation,
    required this.participants,
    required this.currentUserId,
    required this.onClose,
    required this.onToggleCanSend,
    required this.onStartDirectMessage,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surfaceFor(isDark);
    final surface2 = AppColors.surface2For(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return Container(
      color: surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_rounded, size: 18, color: textSecondary),
                  tooltip: 'Back to chat',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: onClose,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Members & Send Permissions',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        conversation.canManagePermissions
                            ? 'Toggle which members can send messages in this group.'
                            : 'Only leaders and owners can manage group send permissions.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderSoft),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
              itemCount: participants.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: borderSoft),
              itemBuilder: (context, index) {
                final part = participants[index];
                final isSelf = part.userId == currentUserId;
                final isOwner = part.role == RoleType.owner;
                final canToggle = conversation.canManagePermissions &&
                    conversation.type != ChatConversationType.direct &&
                    !isOwner;

                return Material(
                  color: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 6,
                    ),
                    child: Row(
                      children: [
                        UserAvatar(
                          name: part.user.displayName,
                          imageUrl: part.user.avatarUrl,
                          size: UserAvatarSize.sm,
                          showTooltip: false,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      part.user.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (part.role != null) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: surface2,
                                        borderRadius: BorderRadius.circular(
                                          AppColors.radiusSm,
                                        ),
                                      ),
                                      child: Text(
                                        part.role!.name.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                          color: isOwner ? accent : textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                part.canSend ? 'Can send messages' : 'View only',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: part.canSend ? accent : textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isSelf)
                          IconButton(
                            icon: Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 16,
                              color: textSecondary,
                            ),
                            tooltip: 'Direct message ${part.user.displayName}',
                            onPressed: () => onStartDirectMessage(part.userId),
                          ),
                        if (canToggle)
                          Switch.adaptive(
                            key: Key('chat_can_send_${part.userId}'),
                            value: part.canSend,
                            activeThumbColor: accent,
                            onChanged: (val) =>
                                onToggleCanSend(part.userId, val),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
