import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_constants.dart';
import 'package:frontend/core/routing/route_names.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/chat/application/chat_provider.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/features/chat/presentation/widgets/chat_conversation_list.dart';
import 'package:frontend/features/chat/presentation/widgets/chat_permissions_drawer.dart';
import 'package:frontend/features/chat/presentation/widgets/chat_thread_view.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';
import 'package:frontend/shared/widgets/app_error_state.dart';

/// Global in-app realtime Chat overlay mounted inside ResponsiveAppShell:
/// - Draggable bottom-right trigger with live unread badge
/// - Floating Panel (~390x560) and Side Sheet (~780px two-pane matching IssueDetailPanel) on Desktop/Tablet
/// - Keyboard-aware 92%-height responsive bottom sheet on Mobile (<600px)
class ChatOverlay extends ConsumerStatefulWidget {
  final String workspaceId;
  final String projectId;

  const ChatOverlay({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  ConsumerState<ChatOverlay> createState() => _ChatOverlayState();
}

class _ChatOverlayState extends ConsumerState<ChatOverlay> {
  static const double _triggerSize = 52;

  Offset? _dragOffset;
  bool _showConversationList = false;
  bool _showPermissions = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.workspaceId.isEmpty) return;
      ref.read(chatProvider(widget.workspaceId).notifier).initialize(
            preferredProjectId: widget.projectId,
          );
    });
  }

  @override
  void didUpdateWidget(covariant ChatOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId &&
        widget.workspaceId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(chatProvider(widget.workspaceId).notifier).initialize(
              preferredProjectId: widget.projectId,
            );
      });
    }
  }

  void _openReference(ChatReferenceModel reference) {
    final targetProject = reference.projectId ?? widget.projectId;
    if (targetProject.isEmpty || widget.workspaceId.isEmpty) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;

    ref.read(chatProvider(widget.workspaceId).notifier).closeChat();
    if (reference.refType == ChatReferenceType.issue) {
      router.go(AppRoutes.projectIssuesPath(widget.workspaceId, targetProject));
    } else {
      router.go(
        AppRoutes.projectDocumentsPath(widget.workspaceId, targetProject),
      );
    }
  }

  Offset _clampedTriggerPosition(Size bounds, bool isMobile) {
    final bottomSafe = isMobile ? 84.0 : 24.0;
    final defaultOffset = Offset(
      (bounds.width - _triggerSize - 18).clamp(8.0, bounds.width),
      (bounds.height - _triggerSize - bottomSafe).clamp(8.0, bounds.height),
    );
    final raw = _dragOffset ?? defaultOffset;
    final maxX = (bounds.width - _triggerSize - 8).clamp(8.0, bounds.width);
    final maxY = (bounds.height - _triggerSize - 8).clamp(8.0, bounds.height);
    return Offset(raw.dx.clamp(8.0, maxX), raw.dy.clamp(8.0, maxY));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.workspaceId.isEmpty) return const SizedBox.shrink();

    ref.listen<String?>(
      authNotifierProvider.select((s) => s.user?.id),
      (prev, next) {
        if (prev != next && next != null && widget.workspaceId.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ref.read(chatProvider(widget.workspaceId).notifier).initialize(
                  preferredProjectId: widget.projectId,
                );
          });
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(chatProvider(widget.workspaceId));
    final notifier = ref.read(chatProvider(widget.workspaceId).notifier);
    final currentUserId =
        ref.watch(authNotifierProvider.select((s) => s.user?.id));

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounds = Size(constraints.maxWidth, constraints.maxHeight);
        final isMobile = bounds.width < AppConstants.mobileBreakpoint;
        final pos = _clampedTriggerPosition(bounds, isMobile);

        return Stack(
          children: [
            // Incoming notification pill when chat is closed
            if (!state.isOpen && state.lastIncomingBanner != null)
              Positioned(
                right: 18,
                bottom: (isMobile ? 84.0 : 24.0) + _triggerSize + 10,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => notifier.openChat(),
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: isMobile ? bounds.width - 36 : 290,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        border: Border.all(color: AppColors.accentFor(isDark)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.4 : 0.16),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_rounded,
                            size: 15,
                            color: AppColors.accentFor(isDark),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              state.lastIncomingBanner!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textPrimaryFor(isDark),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: notifier.clearIncomingBanner,
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: AppColors.textMutedFor(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Fixed Draggable Chat Trigger (painted beneath open sheet/panel surfaces)
            if (!state.isOpen || !isMobile)
              Positioned(
                left: pos.dx,
                top: pos.dy,
                child: GestureDetector(
                  onPanUpdate: (details) {
                    setState(() {
                      final next = pos + details.delta;
                      final maxX = (bounds.width - _triggerSize - 8)
                          .clamp(8.0, bounds.width);
                      final maxY = (bounds.height - _triggerSize - 8)
                          .clamp(8.0, bounds.height);
                      _dragOffset = Offset(
                        next.dx.clamp(8.0, maxX),
                        next.dy.clamp(8.0, maxY),
                      );
                    });
                  },
                  child: Tooltip(
                    message: state.isOpen
                        ? 'Close Chat'
                        : 'Open Team Chat (drag to move)',
                    child: Material(
                      key: const Key('chat_floating_trigger'),
                      color: AppColors.accentSolidFor(isDark),
                      elevation: 6,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          if (state.isOpen) {
                            setState(() => _showPermissions = false);
                            notifier.closeChat();
                          } else {
                            setState(() {
                              _showPermissions = false;
                              _showConversationList =
                                  state.activeConversationId == null;
                            });
                            notifier.openChat();
                          }
                        },
                        child: SizedBox(
                          width: _triggerSize,
                          height: _triggerSize,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                state.isOpen
                                    ? Icons.close_rounded
                                    : Icons.chat_bubble_rounded,
                                size: 22,
                                color: Colors.white,
                              ),
                              if (!state.isOpen && state.totalUnreadCount > 0)
                                Positioned(
                                  top: -3,
                                  right: -3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.errorFor(isDark),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppColors.surfaceFor(isDark),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      state.totalUnreadCount > 99
                                          ? '99+'
                                          : '${state.totalUnreadCount}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Backdrop scrim when Side Sheet or Mobile Sheet is open (above trigger)
            if (state.isOpen &&
                (isMobile || state.displayMode == ChatDisplayMode.sheet))
              Positioned.fill(
                child: GestureDetector(
                  onTap: () {
                    setState(() => _showPermissions = false);
                    notifier.closeChat();
                  },
                  child: Container(
                    color: Colors.black.withValues(alpha: isDark ? 0.52 : 0.32),
                  ),
                ),
              ),

            // Open Chat Surface: Mobile Bottom Sheet / Desktop Floating / Desktop Side Sheet (topmost)
            if (state.isOpen) ...[
              if (isMobile)
                _buildMobileSheet(
                  context,
                  bounds: bounds,
                  state: state,
                  notifier: notifier,
                  currentUserId: currentUserId,
                  isDark: isDark,
                )
              else if (state.displayMode == ChatDisplayMode.sheet)
                _buildDesktopSideSheet(
                  bounds: bounds,
                  state: state,
                  notifier: notifier,
                  currentUserId: currentUserId,
                  isDark: isDark,
                )
              else
                _buildDesktopFloatingPanel(
                  bounds: bounds,
                  state: state,
                  notifier: notifier,
                  currentUserId: currentUserId,
                  isDark: isDark,
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDesktopFloatingPanel({
    required Size bounds,
    required ChatState state,
    required ChatNotifier notifier,
    required String? currentUserId,
    required bool isDark,
  }) {
    final maxWidth = (bounds.width - 32).clamp(240.0, 390.0);
    final availableHeight = (bounds.height - 108).clamp(180.0, 560.0);
    final width = maxWidth;
    final height = availableHeight;

    return Positioned(
      right: 18,
      bottom: _triggerSize + 36,
      child: AnimatedContainer(
        key: const Key('chat_floating_panel'),
        duration: kAppPopupAnimationDuration,
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surfaceFor(isDark),
          borderRadius: BorderRadius.circular(AppColors.radiusLg),
          border: Border.all(color: AppColors.borderFor(isDark)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: _buildSinglePaneContent(
            state: state,
            notifier: notifier,
            currentUserId: currentUserId,
            allowModeToggle: true,
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopSideSheet({
    required Size bounds,
    required ChatState state,
    required ChatNotifier notifier,
    required String? currentUserId,
    required bool isDark,
  }) {
    final sheetWidth = (bounds.width * 0.92).clamp(520.0, 780.0);
    final border = AppColors.borderFor(isDark);
    final surface = AppColors.surfaceFor(isDark);

    return Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      child: AnimatedContainer(
        key: const Key('chat_side_sheet'),
        duration: kAppPopupAnimationDuration,
        width: sheetWidth,
        decoration: BoxDecoration(
          color: surface,
          border: Border(left: BorderSide(color: border)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.20),
              blurRadius: 28,
              offset: const Offset(-6, 0),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            children: [
              // Left conversation list pane
              Container(
                width: 240,
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: border)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                      child: Text(
                        'Team Chat',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderSoftFor(isDark)),
                    Expanded(
                      child: state.errorMessage != null && state.conversations.isEmpty
                          ? SingleChildScrollView(
                              padding: const EdgeInsets.all(12),
                              child: AppErrorView(
                                error: state.errorMessage,
                                onRetry: () => notifier.loadConversations(
                                  preferredProjectId: widget.projectId,
                                ),
                              ),
                            )
                          : ChatConversationList(
                              conversations: state.conversations,
                              activeConversationId: state.activeConversationId,
                              isLoading: state.isLoadingConversations,
                              onSelect: (conv) {
                                setState(() => _showPermissions = false);
                                notifier.selectConversation(
                                  conv.id,
                                  markAsRead: true,
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),

              // Right active thread / permissions pane
              Expanded(
                child: _showPermissions && state.activeConversation != null
                    ? ChatPermissionsDrawer(
                        conversation: state.activeConversation!,
                        participants: state.activeParticipants,
                        currentUserId: currentUserId,
                        onClose: () => setState(() => _showPermissions = false),
                        onToggleCanSend: (uid, canSend) =>
                            notifier.toggleMemberSendPermission(
                          uid,
                          canSend: canSend,
                        ),
                        onStartDirectMessage: (uid) {
                          setState(() => _showPermissions = false);
                          notifier.startDirectChat(uid);
                        },
                      )
                    : ChatThreadView(
                        chatState: state,
                        notifier: notifier,
                        currentUserId: currentUserId,
                        activeProjectId: widget.projectId,
                        onOpenPermissions: () =>
                            setState(() => _showPermissions = true),
                        onToggleDisplayMode: notifier.toggleDisplayMode,
                        onClose: () {
                          setState(() => _showPermissions = false);
                          notifier.closeChat();
                        },
                        onOpenReference: _openReference,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileSheet(
    BuildContext context, {
    required Size bounds,
    required ChatState state,
    required ChatNotifier notifier,
    required String? currentUserId,
    required bool isDark,
  }) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxAllowedHeight = (bounds.height - keyboardInset).clamp(160.0, bounds.height);
    final sheetHeight = (bounds.height * 0.92).clamp(160.0, maxAllowedHeight);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 120),
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Container(
          key: const Key('chat_mobile_sheet'),
          height: sheetHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.surfaceFor(isDark),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(
              top: BorderSide(color: AppColors.borderFor(isDark)),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Mobile drag handle
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.borderFor(isDark),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _buildSinglePaneContent(
                      state: state,
                      notifier: notifier,
                      currentUserId: currentUserId,
                      allowModeToggle: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSinglePaneContent({
    required ChatState state,
    required ChatNotifier notifier,
    required String? currentUserId,
    required bool allowModeToggle,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_showPermissions && state.activeConversation != null) {
      return ChatPermissionsDrawer(
        conversation: state.activeConversation!,
        participants: state.activeParticipants,
        currentUserId: currentUserId,
        onClose: () => setState(() => _showPermissions = false),
        onToggleCanSend: (uid, canSend) =>
            notifier.toggleMemberSendPermission(uid, canSend: canSend),
        onStartDirectMessage: (uid) {
          setState(() {
            _showPermissions = false;
            _showConversationList = false;
          });
          notifier.startDirectChat(uid);
        },
      );
    }

    if (_showConversationList || state.activeConversation == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Team Chat',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                ),
                if (allowModeToggle)
                  IconButton(
                    icon: Icon(
                      Icons.view_sidebar_outlined,
                      size: 17,
                      color: AppColors.textSecondaryFor(isDark),
                    ),
                    tooltip: 'Switch to Side Sheet',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: notifier.toggleDisplayMode,
                  ),
                IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.textMutedFor(isDark),
                  ),
                  tooltip: 'Close chat',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: notifier.closeChat,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.borderSoftFor(isDark)),
          Expanded(
            child: state.errorMessage != null && state.conversations.isEmpty
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: AppErrorView(
                      error: state.errorMessage,
                      onRetry: () => notifier.loadConversations(
                        preferredProjectId: widget.projectId,
                      ),
                    ),
                  )
                : ChatConversationList(
                    conversations: state.conversations,
                    activeConversationId: state.activeConversationId,
                    isLoading: state.isLoadingConversations,
                    onSelect: (conv) {
                      setState(() => _showConversationList = false);
                      notifier.selectConversation(conv.id, markAsRead: true);
                    },
                  ),
          ),
        ],
      );
    }

    return ChatThreadView(
      chatState: state,
      notifier: notifier,
      currentUserId: currentUserId,
      activeProjectId: widget.projectId,
      onBack: () => setState(() => _showConversationList = true),
      onOpenPermissions: () => setState(() => _showPermissions = true),
      onToggleDisplayMode: allowModeToggle ? notifier.toggleDisplayMode : null,
      onClose: () {
        setState(() => _showPermissions = false);
        notifier.closeChat();
      },
      onOpenReference: _openReference,
    );
  }
}
