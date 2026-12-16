import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';
import 'package:frontend/shared/widgets/user_avatar.dart';

/// Single chat message bubble with text, Cloudinary image thumbnails, Issue/Document citations, and reply support.
class ChatMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMine;
  final VoidCallback onReply;
  final ValueChanged<ChatReferenceModel>? onOpenReference;

  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.onReply,
    this.onOpenReference,
  });

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  void _openImageLightbox(BuildContext context, ChatAttachmentModel att) {
    showAnimatedDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Image.network(
                  att.url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white70,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface2 = AppColors.surface2For(isDark);
    final border = AppColors.borderFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    final bubbleColor = isMine ? accentSoft : surface2;
    final bubbleBorder =
        isMine ? accent.withValues(alpha: 0.32) : border;

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMine) ...[
            UserAvatar(
              name: message.sender.displayName,
              imageUrl: message.sender.avatarUrl,
              size: UserAvatarSize.xs,
              showTooltip: false,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment:
                    isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isMine) ...[
                        Flexible(
                          child: Text(
                            message.sender.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        _formatTime(message.createdAt),
                        style: TextStyle(fontSize: 10, color: textMuted),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: onReply,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.reply_rounded,
                            size: 13,
                            color: textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      border: Border.all(color: bubbleBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Reply-to preview
                        if (message.replyTo != null) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 6),
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceFor(isDark)
                                  .withValues(alpha: 0.7),
                              borderRadius:
                                  BorderRadius.circular(AppColors.radiusSm),
                              border: Border.all(color: border),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(width: 3, color: accent),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            message.replyTo!.senderName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: accent,
                                            ),
                                          ),
                                          Text(
                                            message.replyTo!.contentPreview,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        // Message text
                        if (message.content != null &&
                            message.content!.isNotEmpty)
                          SelectableText(
                            message.content!,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.38,
                              color: textPrimary,
                            ),
                          ),

                        // Image attachments (Cloudinary)
                        if (message.attachments.isNotEmpty) ...[
                          if (message.content != null &&
                              message.content!.isNotEmpty)
                            const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: message.attachments.map((att) {
                              return GestureDetector(
                                onTap: () => _openImageLightbox(context, att),
                                child: ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(AppColors.radiusSm),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 220,
                                      maxHeight: 160,
                                    ),
                                    child: Image.network(
                                      att.url,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        width: 140,
                                        height: 80,
                                        color: AppColors.surfaceFor(isDark),
                                        alignment: Alignment.center,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.image_outlined,
                                              size: 20,
                                              color: textMuted,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              att.fileName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],

                        // Issue / Document Citation Cards
                        if (message.references.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          ...message.references.map((ref) {
                            final isIssue =
                                ref.refType == ChatReferenceType.issue;
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: InkWell(
                                onTap: onOpenReference != null
                                    ? () => onOpenReference!(ref)
                                    : null,
                                borderRadius:
                                    BorderRadius.circular(AppColors.radiusSm),
                                child: Container(
                                  width: double.infinity,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceFor(isDark),
                                    borderRadius: BorderRadius.circular(
                                      AppColors.radiusSm,
                                    ),
                                    border: Border.all(color: border),
                                  ),
                                  child: IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Container(width: 3, color: accent),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Icon(
                                                      isIssue
                                                          ? Icons
                                                              .task_alt_rounded
                                                          : Icons
                                                              .description_outlined,
                                                      size: 13.5,
                                                      color: accent,
                                                    ),
                                                    const SizedBox(width: 5),
                                                    if (ref.snapshotKey !=
                                                            null &&
                                                        ref.snapshotKey!
                                                            .isNotEmpty) ...[
                                                      Text(
                                                        ref.snapshotKey!,
                                                        style: AppTypography
                                                            .mono(
                                                          isDark,
                                                          fontSize: 10.5,
                                                          color: accent,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                    ],
                                                    Expanded(
                                                      child: Text(
                                                        ref.snapshotTitle,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: textPrimary,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (ref.quoteText != null &&
                                                    ref.quoteText!
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    ref.quoteText!,
                                                    maxLines: 3,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                      color: textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return TweenAnimationBuilder<double>(
      key: Key('chat_message_entrance_${message.id}'),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: content,
      builder: (context, value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 12),
            child: Transform.scale(
              scale: 0.96 + (value * 0.04),
              alignment: isMine ? Alignment.bottomRight : Alignment.bottomLeft,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
