import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/shared/widgets/app_empty_state.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';
import 'package:frontend/shared/widgets/user_avatar.dart';

/// Conversation list grouping Workspace/Project group chats and 1-1 direct messages.
class ChatConversationList extends StatelessWidget {
  final List<ChatConversationModel> conversations;
  final String? activeConversationId;
  final bool isLoading;
  final ValueChanged<ChatConversationModel> onSelect;
  final VoidCallback? onNewDirectChat;

  const ChatConversationList({
    super.key,
    required this.conversations,
    required this.activeConversationId,
    required this.isLoading,
    required this.onSelect,
    this.onNewDirectChat,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);

    if (isLoading && conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: AppSkeleton(height: 46),
            ),
          ),
        ),
      );
    }

    if (conversations.isEmpty) {
      return const SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: AppEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'No Conversations Yet',
          description: 'Workspace and project chats appear here automatically.',
        ),
      );
    }

    final groups = conversations
        .where((c) => c.type != ChatConversationType.direct)
        .toList();
    final directs = conversations
        .where((c) => c.type == ChatConversationType.direct)
        .toList();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      children: [
        if (groups.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
            child: Text(
              'GROUPS',
              style: AppTypography.eyebrow(isDark).copyWith(fontSize: 10),
            ),
          ),
          ...groups.map(
            (c) => _buildTile(
              c,
              isSelected: c.id == activeConversationId,
              accent: accent,
              accentSoft: accentSoft,
              textPrimary: textPrimary,
              textMuted: textMuted,
            ),
          ),
          Divider(height: 16, color: borderSoft),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'DIRECT MESSAGES',
                  style: AppTypography.eyebrow(isDark).copyWith(fontSize: 10),
                ),
              ),
              if (onNewDirectChat != null)
                IconButton(
                  icon: Icon(Icons.add_comment_outlined, size: 15, color: accent),
                  tooltip: 'New 1-1 Direct Message',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  onPressed: onNewDirectChat,
                ),
            ],
          ),
        ),
        if (directs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(
              'Start a 1-1 chat from any group member list.',
              style: TextStyle(fontSize: 11.5, color: textMuted),
            ),
          )
        else
          ...directs.map(
            (c) => _buildTile(
              c,
              isSelected: c.id == activeConversationId,
              accent: accent,
              accentSoft: accentSoft,
              textPrimary: textPrimary,
              textMuted: textMuted,
            ),
          ),
      ],
    );
  }

  Widget _buildTile(
    ChatConversationModel conv, {
    required bool isSelected,
    required Color accent,
    required Color accentSoft,
    required Color textPrimary,
    required Color textMuted,
  }) {
    final isDirect = conv.type == ChatConversationType.direct;
    return Material(
      color: isSelected ? accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(AppColors.radiusMd),
      child: InkWell(
        onTap: () => onSelect(conv),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              if (isDirect)
                UserAvatar(
                  name: conv.name,
                  imageUrl: conv.peerUser?.avatarUrl,
                  size: UserAvatarSize.xs,
                  showTooltip: false,
                )
              else
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  ),
                  child: Icon(
                    conv.type == ChatConversationType.workspaceGroup
                        ? Icons.workspaces_outline
                        : Icons.tag_rounded,
                    size: 14,
                    color: accent,
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conv.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            isSelected || conv.unreadCount > 0
                                ? FontWeight.w600
                                : FontWeight.w500,
                        color: textPrimary,
                      ),
                    ),
                    if (conv.lastMessagePreview != null &&
                        conv.lastMessagePreview!.isNotEmpty)
                      Text(
                        conv.lastMessagePreview!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                  ],
                ),
              ),
              if (conv.unreadCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    conv.unreadCount > 99 ? '99+' : '${conv.unreadCount}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
