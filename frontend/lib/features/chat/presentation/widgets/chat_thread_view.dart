import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/chat/application/chat_provider.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/features/chat/presentation/widgets/chat_citation_picker.dart';
import 'package:frontend/features/chat/presentation/widgets/chat_message_bubble.dart';
import 'package:frontend/shared/widgets/app_empty_state.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

/// Active chat message list + composer (image-only Cloudinary upload, Issue/Document citations, send permission guard).
class ChatThreadView extends StatefulWidget {
  final ChatState chatState;
  final ChatNotifier notifier;
  final String? currentUserId;
  final String? activeProjectId;
  final VoidCallback? onBack;
  final VoidCallback? onOpenPermissions;
  final VoidCallback? onToggleDisplayMode;
  final VoidCallback? onClose;
  final ValueChanged<ChatReferenceModel>? onOpenReference;

  const ChatThreadView({
    super.key,
    required this.chatState,
    required this.notifier,
    required this.currentUserId,
    this.activeProjectId,
    this.onBack,
    this.onOpenPermissions,
    this.onToggleDisplayMode,
    this.onClose,
    this.onOpenReference,
  });

  @override
  State<ChatThreadView> createState() => _ChatThreadViewState();
}

class _ChatThreadViewState extends State<ChatThreadView> {
  final TextEditingController _composerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatThreadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatState.activeMessages.length !=
        widget.chatState.activeMessages.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Future<void> _pickAndUploadImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );
    if (!mounted || result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;

    await widget.notifier.uploadImageAttachment(
      bytes: bytes,
      fileName: file.name,
    );
  }

  Future<void> _pickCitation() async {
    final conv = widget.chatState.activeConversation;
    final picked = await ChatCitationPickerDialog.show(
      context,
      onSearch: ({query}) => widget.notifier.searchCitable(
        projectId: conv?.projectId ?? widget.activeProjectId,
        query: query,
      ),
    );
    if (!mounted || picked == null) return;
    widget.notifier.addPendingReference(picked);
  }

  Future<void> _handleSend() async {
    final text = _composerController.text;
    final ok = await widget.notifier.sendMessage(content: text);
    if (ok && mounted) {
      _composerController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = widget.chatState;
    final conv = state.activeConversation;
    final surface = AppColors.surfaceFor(isDark);
    final surface2 = AppColors.surface2For(isDark);
    final border = AppColors.borderFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Thread Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: borderSoft)),
          ),
          child: Row(
            children: [
              if (widget.onBack != null)
                IconButton(
                  icon: Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                    color: textSecondary,
                  ),
                  tooltip: 'Conversations',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: widget.onBack,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conv?.name ?? 'Team Chat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    if (conv != null)
                      Text(
                        conv.type == ChatConversationType.direct
                            ? 'Direct Message · 1-1'
                            : '${conv.participantCount} members · ${conv.canSend ? 'Can send' : 'View only'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                  ],
                ),
              ),
              if (conv != null &&
                  conv.type != ChatConversationType.direct &&
                  widget.onOpenPermissions != null)
                IconButton(
                  icon: Icon(
                    Icons.group_outlined,
                    size: 18,
                    color: conv.canManagePermissions ? accent : textSecondary,
                  ),
                  tooltip: 'Members & Permissions',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: widget.onOpenPermissions,
                ),
              if (widget.onToggleDisplayMode != null)
                IconButton(
                  icon: Icon(
                    state.displayMode == ChatDisplayMode.floating
                        ? Icons.view_sidebar_outlined
                        : Icons.picture_in_picture_alt_rounded,
                    size: 17,
                    color: textSecondary,
                  ),
                  tooltip: state.displayMode == ChatDisplayMode.floating
                      ? 'Switch to Side Sheet'
                      : 'Switch to Floating Panel',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: widget.onToggleDisplayMode,
                ),
              if (widget.onClose != null)
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: textMuted),
                  tooltip: 'Close chat',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: widget.onClose,
                ),
            ],
          ),
        ),

        // Inline action error banner
        if (state.actionError != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: AppColors.dangerSoftFor(isDark),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 15,
                  color: AppColors.errorFor(isDark),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    state.actionError!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.errorFor(isDark),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: AppColors.errorFor(isDark),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: widget.notifier.clearActionError,
                ),
              ],
            ),
          ),

        // Message Feed
        Expanded(
          child: conv == null
              ? const Center(
                  child: AppEmptyState(
                    icon: Icons.forum_outlined,
                    title: 'Select a Conversation',
                    description:
                        'Choose a group chat or start a 1-1 message.',
                  ),
                )
              : state.isLoadingMessages && state.activeMessages.isEmpty
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: List.generate(
                          4,
                          (_) => const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: AppSkeleton(height: 52),
                          ),
                        ),
                      ),
                    )
                  : state.activeMessages.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: AppEmptyState(
                              icon: Icons.chat_outlined,
                              title: 'No Messages Yet',
                              description:
                                  'Send a message, share an image, or cite an Issue or Document.',
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: state.activeMessages.length,
                          itemBuilder: (context, index) {
                            final msg = state.activeMessages[index];
                            return ChatMessageBubble(
                              key: ValueKey(msg.id),
                              message: msg,
                              isMine: msg.senderId == widget.currentUserId,
                              onReply: () => widget.notifier.setReplyingTo(msg),
                              onOpenReference: widget.onOpenReference,
                            );
                          },
                        ),
        ),

        // Reply / Pending Attachments / Pending Citations Bar
        if (conv != null &&
            conv.canSend &&
            (state.replyingTo != null ||
                state.pendingAttachments.isNotEmpty ||
                state.pendingReferences.isNotEmpty))
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            decoration: BoxDecoration(
              color: surface2.withValues(alpha: 0.65),
              border: Border(top: BorderSide(color: borderSoft)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.replyingTo != null)
                  Row(
                    children: [
                      Icon(Icons.reply_rounded, size: 13, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Replying to ${state.replyingTo!.sender.displayName}: ${state.replyingTo!.previewText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: textSecondary),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, size: 14, color: textMuted),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 24,
                          minHeight: 24,
                        ),
                        onPressed: () => widget.notifier.setReplyingTo(null),
                      ),
                    ],
                  ),
                if (state.pendingAttachments.isNotEmpty ||
                    state.pendingReferences.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < state.pendingAttachments.length; i++)
                        InputChip(
                          avatar: Icon(
                            Icons.image_outlined,
                            size: 14,
                            color: accent,
                          ),
                          label: Text(
                            state.pendingAttachments[i].fileName,
                            style: TextStyle(fontSize: 11, color: textPrimary),
                          ),
                          backgroundColor: accentSoft,
                          onDeleted: () =>
                              widget.notifier.removePendingAttachment(i),
                          visualDensity: VisualDensity.compact,
                        ),
                      for (var i = 0; i < state.pendingReferences.length; i++)
                        InputChip(
                          avatar: Icon(
                            state.pendingReferences[i].refType ==
                                    ChatReferenceType.issue
                                ? Icons.task_alt_rounded
                                : Icons.description_outlined,
                            size: 14,
                            color: accent,
                          ),
                          label: Text(
                            state.pendingReferences[i].key != null
                                ? '${state.pendingReferences[i].key}: ${state.pendingReferences[i].title}'
                                : state.pendingReferences[i].title,
                            style: TextStyle(fontSize: 11, color: textPrimary),
                          ),
                          backgroundColor: accentSoft,
                          onDeleted: () =>
                              widget.notifier.removePendingReference(i),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
              ],
            ),
          ),

        // Composer OR Read-only permission bar
        if (conv != null)
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: surface,
              border: Border(top: BorderSide(color: borderSoft)),
            ),
            child: !conv.canSend
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: surface2,
                      borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 15, color: textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Only workspace/project leaders or permitted members can send messages in this group.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: state.isUploadingImage
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent,
                                ),
                              )
                            : Icon(
                                Icons.image_outlined,
                                size: 19,
                                color: textSecondary,
                              ),
                        tooltip: 'Attach image (PNG, JPG, WebP, GIF)',
                        onPressed:
                            state.isUploadingImage ? null : _pickAndUploadImage,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.format_quote_rounded,
                          size: 19,
                          color: textSecondary,
                        ),
                        tooltip: 'Cite Issue or Document',
                        onPressed: _pickCitation,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _composerController,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _handleSend(),
                          style: TextStyle(fontSize: 13, color: textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Write a message...',
                            hintStyle: TextStyle(fontSize: 12.5, color: textMuted),
                            isDense: true,
                            filled: true,
                            fillColor: surface2,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(AppColors.radiusMd),
                              borderSide: BorderSide(color: border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(AppColors.radiusMd),
                              borderSide: BorderSide(color: border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: FilledButton(
                          onPressed: state.isSending ? null : _handleSend,
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: AppColors.accentSolidFor(isDark),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppColors.radiusMd),
                            ),
                          ),
                          child: state.isSending
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}
