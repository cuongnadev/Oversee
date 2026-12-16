import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/chat/data/chat_repository.dart';
import 'package:frontend/features/chat/data/chat_socket_client.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';

class ChatState extends Equatable {
  final bool isOpen;
  final ChatDisplayMode displayMode;
  final bool isLoadingConversations;
  final bool isLoadingMessages;
  final bool isSending;
  final bool isUploadingImage;
  final String? errorMessage;
  final String? actionError;
  final List<ChatConversationModel> conversations;
  final String? activeConversationId;
  final Map<String, List<ChatMessageModel>> messagesByConversation;
  final Map<String, List<ChatParticipantModel>> participantsByConversation;
  final List<ChatAttachmentModel> pendingAttachments;
  final List<ChatReferenceInputModel> pendingReferences;
  final ChatMessageModel? replyingTo;
  final String? lastIncomingBanner;

  const ChatState({
    this.isOpen = false,
    this.displayMode = ChatDisplayMode.floating,
    this.isLoadingConversations = false,
    this.isLoadingMessages = false,
    this.isSending = false,
    this.isUploadingImage = false,
    this.errorMessage,
    this.actionError,
    this.conversations = const [],
    this.activeConversationId,
    this.messagesByConversation = const {},
    this.participantsByConversation = const {},
    this.pendingAttachments = const [],
    this.pendingReferences = const [],
    this.replyingTo,
    this.lastIncomingBanner,
  });

  ChatConversationModel? get activeConversation {
    if (activeConversationId == null) return null;
    for (final c in conversations) {
      if (c.id == activeConversationId) return c;
    }
    return null;
  }

  List<ChatMessageModel> get activeMessages {
    if (activeConversationId == null) return const [];
    return messagesByConversation[activeConversationId!] ?? const [];
  }

  List<ChatParticipantModel> get activeParticipants {
    if (activeConversationId == null) return const [];
    return participantsByConversation[activeConversationId!] ?? const [];
  }

  int get totalUnreadCount =>
      conversations.fold<int>(0, (sum, c) => sum + c.unreadCount);

  ChatState copyWith({
    bool? isOpen,
    ChatDisplayMode? displayMode,
    bool? isLoadingConversations,
    bool? isLoadingMessages,
    bool? isSending,
    bool? isUploadingImage,
    String? Function()? errorMessage,
    String? Function()? actionError,
    List<ChatConversationModel>? conversations,
    String? Function()? activeConversationId,
    Map<String, List<ChatMessageModel>>? messagesByConversation,
    Map<String, List<ChatParticipantModel>>? participantsByConversation,
    List<ChatAttachmentModel>? pendingAttachments,
    List<ChatReferenceInputModel>? pendingReferences,
    ChatMessageModel? Function()? replyingTo,
    String? Function()? lastIncomingBanner,
  }) {
    return ChatState(
      isOpen: isOpen ?? this.isOpen,
      displayMode: displayMode ?? this.displayMode,
      isLoadingConversations:
          isLoadingConversations ?? this.isLoadingConversations,
      isLoadingMessages: isLoadingMessages ?? this.isLoadingMessages,
      isSending: isSending ?? this.isSending,
      isUploadingImage: isUploadingImage ?? this.isUploadingImage,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      actionError: actionError != null ? actionError() : this.actionError,
      conversations: conversations ?? this.conversations,
      activeConversationId: activeConversationId != null
          ? activeConversationId()
          : this.activeConversationId,
      messagesByConversation:
          messagesByConversation ?? this.messagesByConversation,
      participantsByConversation:
          participantsByConversation ?? this.participantsByConversation,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      pendingReferences: pendingReferences ?? this.pendingReferences,
      replyingTo: replyingTo != null ? replyingTo() : this.replyingTo,
      lastIncomingBanner: lastIncomingBanner != null
          ? lastIncomingBanner()
          : this.lastIncomingBanner,
    );
  }

  @override
  List<Object?> get props => [
        isOpen,
        displayMode,
        isLoadingConversations,
        isLoadingMessages,
        isSending,
        isUploadingImage,
        errorMessage,
        actionError,
        conversations,
        activeConversationId,
        messagesByConversation,
        participantsByConversation,
        pendingAttachments,
        pendingReferences,
        replyingTo,
        lastIncomingBanner,
      ];
}

class ChatNotifier extends StateNotifier<ChatState> {
  final String workspaceId;
  final ChatRepository _repository;
  final ChatSocketClient _socketClient;
  final String? _currentUserId;
  final Future<String?> Function() _readToken;
  StreamSubscription<Map<String, dynamic>>? _socketSub;
  bool _initialized = false;

  ChatNotifier({
    required this.workspaceId,
    required ChatRepository repository,
    required ChatSocketClient socketClient,
    required String? currentUserId,
    required Future<String?> Function() readToken,
  })  : _repository = repository,
        _socketClient = socketClient,
        _currentUserId = currentUserId,
        _readToken = readToken,
        super(const ChatState()) {
    _socketSub = _socketClient.events.listen(_handleSocketEvent);
  }

  Future<void> initialize({String? preferredProjectId}) async {
    if (_initialized && state.conversations.isNotEmpty) return;
    _initialized = true;
    await loadConversations(preferredProjectId: preferredProjectId);
    if (mounted) {
      await _socketClient.connect(_readToken);
    }
  }

  Future<void> loadConversations({String? preferredProjectId}) async {
    if (!mounted) return;
    state = state.copyWith(
      isLoadingConversations: true,
      errorMessage: () => null,
    );
    try {
      final list = await _repository.listConversations(workspaceId);
      if (!mounted) return;

      String? selectedId = state.activeConversationId;
      if (selectedId == null || !list.any((c) => c.id == selectedId)) {
        if (preferredProjectId != null && preferredProjectId.isNotEmpty) {
          final match = list.where((c) => c.projectId == preferredProjectId);
          if (match.isNotEmpty) {
            selectedId = match.first.id;
          }
        }
        selectedId ??= list.isNotEmpty ? list.first.id : null;
      }

      state = state.copyWith(
        conversations: list,
        activeConversationId: () => selectedId,
        isLoadingConversations: false,
      );

      if (selectedId != null) {
        await selectConversation(selectedId, markAsRead: state.isOpen);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isLoadingConversations: false,
        errorMessage: () => msg,
      );
    }
  }

  void openChat({ChatDisplayMode? mode}) {
    state = state.copyWith(
      isOpen: true,
      displayMode: mode ?? state.displayMode,
      lastIncomingBanner: () => null,
    );
    final activeId = state.activeConversationId;
    if (activeId != null) {
      _markReadQuietly(activeId);
    }
  }

  void closeChat() {
    state = state.copyWith(isOpen: false);
  }

  void toggleDisplayMode() {
    final next = state.displayMode == ChatDisplayMode.floating
        ? ChatDisplayMode.sheet
        : ChatDisplayMode.floating;
    state = state.copyWith(displayMode: next);
  }

  void setDisplayMode(ChatDisplayMode mode) {
    state = state.copyWith(displayMode: mode);
  }

  void clearIncomingBanner() {
    state = state.copyWith(lastIncomingBanner: () => null);
  }

  void clearActionError() {
    state = state.copyWith(actionError: () => null);
  }

  Future<void> selectConversation(
    String conversationId, {
    bool markAsRead = true,
  }) async {
    state = state.copyWith(
      activeConversationId: () => conversationId,
      isLoadingMessages: true,
      actionError: () => null,
      replyingTo: () => null,
      pendingAttachments: const [],
      pendingReferences: const [],
    );

    try {
      final results = await Future.wait([
        _repository.listMessages(conversationId),
        _repository
            .listParticipants(conversationId)
            .catchError((_) => <ChatParticipantModel>[]),
      ]);
      if (!mounted) return;

      final page = results[0] as ChatMessagePageModel;
      final participants = results[1] as List<ChatParticipantModel>;

      final updatedMsgs = Map<String, List<ChatMessageModel>>.from(
        state.messagesByConversation,
      )..[conversationId] = page.items;
      final updatedParts = Map<String, List<ChatParticipantModel>>.from(
        state.participantsByConversation,
      )..[conversationId] = participants;

      state = state.copyWith(
        messagesByConversation: updatedMsgs,
        participantsByConversation: updatedParts,
        isLoadingMessages: false,
      );

      if (markAsRead) {
        await _markReadQuietly(conversationId);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isLoadingMessages: false,
        actionError: () => msg,
      );
    }
  }

  Future<void> _markReadQuietly(String conversationId) async {
    try {
      await _repository.markRead(conversationId);
      if (!mounted) return;
      state = state.copyWith(
        conversations: [
          for (final c in state.conversations)
            c.id == conversationId ? c.copyWith(unreadCount: 0) : c,
        ],
      );
    } catch (_) {
      // Non-blocking read sync
    }
  }

  Future<void> startDirectChat(String targetUserId) async {
    try {
      final dm = await _repository.createOrGetDirect(workspaceId, targetUserId);
      if (!mounted) return;
      final exists = state.conversations.any((c) => c.id == dm.id);
      final updated = exists
          ? [for (final c in state.conversations) c.id == dm.id ? dm : c]
          : [dm, ...state.conversations];
      state = state.copyWith(conversations: updated);
      await selectConversation(dm.id, markAsRead: true);
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(actionError: () => msg);
    }
  }

  void setReplyingTo(ChatMessageModel? message) {
    state = state.copyWith(replyingTo: () => message);
  }

  void addPendingReference(ChatReferenceInputModel reference) {
    if (state.pendingReferences.length >= 5) return;
    state = state.copyWith(
      pendingReferences: [...state.pendingReferences, reference],
    );
  }

  void removePendingReference(int index) {
    if (index < 0 || index >= state.pendingReferences.length) return;
    final updated = List<ChatReferenceInputModel>.from(state.pendingReferences)
      ..removeAt(index);
    state = state.copyWith(pendingReferences: updated);
  }

  void removePendingAttachment(int index) {
    if (index < 0 || index >= state.pendingAttachments.length) return;
    final updated = List<ChatAttachmentModel>.from(state.pendingAttachments)
      ..removeAt(index);
    state = state.copyWith(pendingAttachments: updated);
  }

  Future<bool> uploadImageAttachment({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final convId = state.activeConversationId;
    if (convId == null || state.isUploadingImage) return false;
    state = state.copyWith(isUploadingImage: true, actionError: () => null);
    try {
      final uploaded = await _repository.uploadImage(
        convId,
        bytes: bytes,
        fileName: fileName,
      );
      if (!mounted) return true;
      state = state.copyWith(
        isUploadingImage: false,
        pendingAttachments: [...state.pendingAttachments, uploaded],
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isUploadingImage: false,
        actionError: () => msg,
      );
      return false;
    }
  }

  Future<bool> sendMessage({String? content}) async {
    final convId = state.activeConversationId;
    if (convId == null || state.isSending) return false;

    final trimmed = (content ?? '').trim();
    if (trimmed.isEmpty &&
        state.pendingAttachments.isEmpty &&
        state.pendingReferences.isEmpty) {
      return false;
    }

    state = state.copyWith(isSending: true, actionError: () => null);
    try {
      final created = await _repository.sendMessage(
        convId,
        content: trimmed.isEmpty ? null : trimmed,
        replyToMessageId: state.replyingTo?.id,
        attachments: state.pendingAttachments,
        references: state.pendingReferences,
      );
      if (!mounted) return true;

      _appendOrDedupeMessage(created, fromSelfRest: true);
      state = state.copyWith(
        isSending: false,
        pendingAttachments: const [],
        pendingReferences: const [],
        replyingTo: () => null,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isSending: false,
        actionError: () => msg,
      );
      return false;
    }
  }

  Future<bool> toggleMemberSendPermission(
    String userId, {
    required bool canSend,
  }) async {
    final convId = state.activeConversationId;
    if (convId == null) return false;
    try {
      final updated = await _repository.updateParticipantPermission(
        convId,
        userId,
        canSend: canSend,
      );
      if (!mounted) return true;
      _applyParticipantUpdate(convId, updated);
      return true;
    } catch (e) {
      if (!mounted) return false;
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(actionError: () => msg);
      return false;
    }
  }

  Future<List<CitableItemModel>> searchCitable({
    String? projectId,
    String? query,
  }) {
    return _repository.searchCitable(
      workspaceId,
      projectId: projectId,
      query: query,
    );
  }

  void _handleSocketEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = event['event'] as String?;
    if (type == 'chat.message_created') {
      final rawMsg = event['message'];
      if (rawMsg is Map<String, dynamic>) {
        final msg = ChatMessageModel.fromJson(rawMsg);
        _appendOrDedupeMessage(msg, fromSelfRest: false);
      }
    } else if (type == 'chat.participant_updated') {
      final convId = event['conversation_id'] as String?;
      final rawPart = event['participant'];
      if (convId != null && rawPart is Map<String, dynamic>) {
        final part = ChatParticipantModel.fromJson(rawPart);
        _applyParticipantUpdate(convId, part);
      }
    } else if (type == 'chat.read_receipt') {
      final convId = event['conversation_id'] as String?;
      final userId = event['user_id'] as String?;
      if (convId != null && userId == _currentUserId) {
        state = state.copyWith(
          conversations: [
            for (final c in state.conversations)
              c.id == convId ? c.copyWith(unreadCount: 0) : c,
          ],
        );
      }
    }
  }

  void _appendOrDedupeMessage(
    ChatMessageModel msg, {
    required bool fromSelfRest,
  }) {
    final convId = msg.conversationId;
    final existingList = state.messagesByConversation[convId] ?? const [];
    final alreadyExists = existingList.any((m) => m.id == msg.id);

    final updatedMsgs = Map<String, List<ChatMessageModel>>.from(
      state.messagesByConversation,
    );
    if (!alreadyExists) {
      updatedMsgs[convId] = [...existingList, msg];
    }

    final isFromOther = msg.senderId != _currentUserId;
    final isViewingNow = state.isOpen && state.activeConversationId == convId;
    final shouldIncrementUnread =
        !alreadyExists && !fromSelfRest && isFromOther && !isViewingNow;
    final convKnown = state.conversations.any((c) => c.id == convId);

    final updatedConvs = [
      for (final c in state.conversations)
        if (c.id == convId)
          c.copyWith(
            lastMessagePreview: msg.previewText,
            lastMessageAt: msg.createdAt,
            unreadCount:
                shouldIncrementUnread ? c.unreadCount + 1 : c.unreadCount,
          )
        else
          c,
    ];

    String? banner = state.lastIncomingBanner;
    if (shouldIncrementUnread && !state.isOpen) {
      banner = '${msg.sender.displayName}: ${msg.previewText}';
    }

    state = state.copyWith(
      messagesByConversation: updatedMsgs,
      conversations: updatedConvs,
      lastIncomingBanner: () => banner,
    );

    if (!convKnown && !fromSelfRest) {
      // A peer created a brand-new 1-1 DM; refresh conversation list to surface it.
      unawaited(loadConversations());
    } else if (!fromSelfRest && isFromOther && isViewingNow) {
      _markReadQuietly(convId);
    }
  }

  void _applyParticipantUpdate(
    String convId,
    ChatParticipantModel updatedPart,
  ) {
    final existing = state.participantsByConversation[convId] ?? const [];
    final updatedPartsList = existing.any((p) => p.userId == updatedPart.userId)
        ? [
            for (final p in existing)
              p.userId == updatedPart.userId ? updatedPart : p,
          ]
        : [...existing, updatedPart];

    final updatedPartsMap = Map<String, List<ChatParticipantModel>>.from(
      state.participantsByConversation,
    )..[convId] = updatedPartsList;

    final updatedConvs = [
      for (final c in state.conversations)
        if (c.id == convId && updatedPart.userId == _currentUserId)
          c.copyWith(canSend: updatedPart.canSend)
        else
          c,
    ];

    state = state.copyWith(
      participantsByConversation: updatedPartsMap,
      conversations: updatedConvs,
    );
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _socketClient.disconnect();
    super.dispose();
  }
}

final AutoDisposeStateNotifierProviderFamily<ChatNotifier, ChatState, String>
    chatProvider =
    StateNotifierProvider.autoDispose.family<ChatNotifier, ChatState, String>(
  (ref, workspaceId) {
    final repo = ref.watch(chatRepositoryProvider);
    final socket = ref.watch(chatSocketClientProvider);
    final storage = ref.watch(secureStorageServiceProvider);
    final userId = ref.watch(authNotifierProvider.select((s) => s.user?.id));
    return ChatNotifier(
      workspaceId: workspaceId,
      repository: repo,
      socketClient: socket,
      currentUserId: userId,
      readToken: () => storage.getAccessToken(),
    );
  },
);
