import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/features/chat/application/chat_provider.dart';
import 'package:frontend/features/chat/data/chat_repository.dart';
import 'package:frontend/features/chat/data/chat_socket_client.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';

class _FakeChatSocketClient implements ChatSocketClient {
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();
  bool connected = false;

  @override
  Stream<Map<String, dynamic>> get events => _controller.stream;

  @override
  Future<void> connect(Future<String?> Function() tokenProvider) async {
    final token = await tokenProvider();
    connected = token != null && token.isNotEmpty;
  }

  void emit(Map<String, dynamic> event) {
    _controller.add(event);
  }

  @override
  void disconnect() {
    connected = false;
  }

  @override
  void dispose() {
    connected = false;
    _controller.close();
  }
}

class _FakeChatRepository implements ChatRepository {
  List<ChatConversationModel> conversations = [];
  Map<String, List<ChatMessageModel>> messagesByConversation = {};
  Map<String, List<ChatParticipantModel>> participantsByConversation = {};
  List<CitableItemModel> citables = [];
  int sendCalls = 0;
  int readCalls = 0;

  @override
  Future<List<ChatConversationModel>> listConversations(
    String workspaceId,
  ) async {
    return conversations;
  }

  @override
  Future<ChatConversationModel> createOrGetDirect(
    String workspaceId,
    String targetUserId,
  ) async {
    final existing = conversations.where(
      (c) =>
          c.type == ChatConversationType.direct &&
          c.peerUser?.id == targetUserId,
    );
    if (existing.isNotEmpty) return existing.first;
    final dm = ChatConversationModel(
      id: 'dm-$targetUserId',
      workspaceId: workspaceId,
      type: ChatConversationType.direct,
      name: 'Direct Peer',
      canSend: true,
      canManagePermissions: false,
      unreadCount: 0,
      participantCount: 2,
      peerUser: ChatUserSummary(
        id: targetUserId,
        email: 'peer@example.com',
        fullName: 'Direct Peer',
      ),
    );
    conversations = [...conversations, dm];
    return dm;
  }

  @override
  Future<ChatMessagePageModel> listMessages(
    String conversationId, {
    int limit = 50,
    String? beforeId,
  }) async {
    return ChatMessagePageModel(
      items: messagesByConversation[conversationId] ?? const [],
      hasMore: false,
    );
  }

  @override
  Future<ChatMessageModel> sendMessage(
    String conversationId, {
    String? content,
    String? replyToMessageId,
    List<ChatAttachmentModel> attachments = const [],
    List<ChatReferenceInputModel> references = const [],
  }) async {
    sendCalls += 1;
    return ChatMessageModel(
      id: 'msg-sent-$sendCalls',
      conversationId: conversationId,
      senderId: 'user-1',
      sender: const ChatUserSummary(
        id: 'user-1',
        email: 'alice@example.com',
        fullName: 'Alice',
      ),
      content: content,
      attachments: attachments,
      references: references
          .map(
            (r) => ChatReferenceModel(
              id: 'ref-1',
              refType: r.refType,
              issueId: r.issueId,
              documentId: r.documentId,
              snapshotKey: 'OVS-1',
              snapshotTitle: 'Cited Item',
              quoteText: r.quoteText,
            ),
          )
          .toList(),
      createdAt: DateTime.utc(2026, 12, 16, 10, 0),
    );
  }

  @override
  Future<void> markRead(String conversationId) async {
    readCalls += 1;
  }

  @override
  Future<List<ChatParticipantModel>> listParticipants(
    String conversationId,
  ) async {
    return participantsByConversation[conversationId] ?? const [];
  }

  @override
  Future<ChatParticipantModel> updateParticipantPermission(
    String conversationId,
    String userId, {
    required bool canSend,
  }) async {
    final list = participantsByConversation[conversationId] ?? const [];
    final existing = list.firstWhere((p) => p.userId == userId);
    final updated = ChatParticipantModel(
      userId: existing.userId,
      user: existing.user,
      role: existing.role,
      canSend: canSend,
      lastReadAt: existing.lastReadAt,
    );
    participantsByConversation[conversationId] = [
      for (final p in list) p.userId == userId ? updated : p,
    ];
    return updated;
  }

  @override
  Future<ChatAttachmentModel> uploadImage(
    String conversationId, {
    required Uint8List bytes,
    required String fileName,
  }) async {
    return ChatAttachmentModel(
      fileName: fileName,
      url: 'https://res.cloudinary.com/demo/image/upload/v1/$fileName',
      publicId: 'oversee/chat/$fileName',
      mimeType: 'image/png',
      fileSize: bytes.length,
    );
  }

  @override
  Future<List<CitableItemModel>> searchCitable(
    String workspaceId, {
    String? projectId,
    String? query,
  }) async {
    return citables;
  }
}

void main() {
  group('Chat Models JSON Parsing', () {
    test('parses message with Cloudinary image attachment and citation reference', () {
      final json = {
        'id': 'm-1',
        'conversation_id': 'c-1',
        'sender_id': 'u-1',
        'sender': {
          'id': 'u-1',
          'email': 'alice@example.com',
          'full_name': 'Alice Leader',
        },
        'content': 'Check this out',
        'attachments': [
          {
            'id': 'att-1',
            'file_name': 'ui.png',
            'url': 'https://res.cloudinary.com/demo/image/upload/v1/ui.png',
            'public_id': 'oversee/chat/ui',
            'mime_type': 'image/png',
            'file_size': 2048,
            'width': 640,
            'height': 480,
          },
        ],
        'references': [
          {
            'id': 'ref-1',
            'ref_type': 'issue',
            'issue_id': 'iss-1',
            'project_id': 'proj-1',
            'snapshot_key': 'OVS-12',
            'snapshot_title': 'Realtime Chat',
            'quote_text': 'Must work on mobile',
          },
        ],
        'created_at': '2026-12-16T09:00:00Z',
      };

      final msg = ChatMessageModel.fromJson(json);
      expect(msg.id, 'm-1');
      expect(msg.sender.displayName, 'Alice Leader');
      expect(msg.attachments, hasLength(1));
      expect(msg.attachments.first.url, contains('cloudinary.com'));
      expect(msg.references, hasLength(1));
      expect(msg.references.first.refType, ChatReferenceType.issue);
      expect(msg.references.first.snapshotKey, 'OVS-12');
      expect(msg.references.first.quoteText, 'Must work on mobile');
    });
  });

  group('ChatNotifier', () {
    test('loads conversations, deduplicates WS echoes, updates unread and live canSend',
        () async {
      final repo = _FakeChatRepository()
        ..conversations = [
          const ChatConversationModel(
            id: 'conv-group',
            workspaceId: 'ws-1',
            projectId: 'proj-1',
            type: ChatConversationType.projectGroup,
            name: 'Alpha (ALP)',
            canSend: false,
            canManagePermissions: false,
            unreadCount: 0,
            participantCount: 2,
          ),
          const ChatConversationModel(
            id: 'conv-dm',
            workspaceId: 'ws-1',
            type: ChatConversationType.direct,
            name: 'Bob',
            canSend: true,
            canManagePermissions: false,
            unreadCount: 0,
            participantCount: 2,
          ),
        ]
        ..participantsByConversation = {
          'conv-group': const [
            ChatParticipantModel(
              userId: 'user-1',
              user: ChatUserSummary(
                id: 'user-1',
                email: 'alice@example.com',
                fullName: 'Alice',
              ),
              role: RoleType.member,
              canSend: false,
            ),
          ],
        };
      final socket = _FakeChatSocketClient();

      final notifier = ChatNotifier(
        workspaceId: 'ws-1',
        repository: repo,
        socketClient: socket,
        currentUserId: 'user-1',
        readToken: () async => 'jwt-token',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize(preferredProjectId: 'proj-1');
      expect(socket.connected, isTrue);
      expect(notifier.state.activeConversationId, 'conv-group');
      expect(notifier.state.activeConversation?.canSend, isFalse);

      // Realtime permission grant unlocks composer immediately
      socket.emit({
        'event': 'chat.participant_updated',
        'conversation_id': 'conv-group',
        'participant': {
          'user_id': 'user-1',
          'user': {
            'id': 'user-1',
            'email': 'alice@example.com',
            'full_name': 'Alice',
          },
          'role': 'member',
          'can_send': true,
        },
      });
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.activeConversation?.canSend, isTrue);

      // Send message + duplicate WS echo should appear only once
      final sent = await notifier.sendMessage(content: 'Hello live!');
      expect(sent, isTrue);
      expect(notifier.state.activeMessages, hasLength(1));
      final sentId = notifier.state.activeMessages.first.id;

      socket.emit({
        'event': 'chat.message_created',
        'conversation_id': 'conv-group',
        'message': {
          'id': sentId,
          'conversation_id': 'conv-group',
          'sender_id': 'user-1',
          'sender': {
            'id': 'user-1',
            'email': 'alice@example.com',
            'full_name': 'Alice',
          },
          'content': 'Hello live!',
          'attachments': const <dynamic>[],
          'references': const <dynamic>[],
          'created_at': '2026-12-16T10:00:00Z',
        },
      });
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.activeMessages, hasLength(1));

      // Incoming message on inactive DM increments unread badge
      socket.emit({
        'event': 'chat.message_created',
        'conversation_id': 'conv-dm',
        'message': {
          'id': 'msg-dm-1',
          'conversation_id': 'conv-dm',
          'sender_id': 'user-2',
          'sender': {
            'id': 'user-2',
            'email': 'bob@example.com',
            'full_name': 'Bob',
          },
          'content': 'Hey Alice!',
          'attachments': const <dynamic>[],
          'references': const <dynamic>[],
          'created_at': '2026-12-16T10:05:00Z',
        },
      });
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.totalUnreadCount, 1);

      // Display mode toggle Floating <-> Sheet
      expect(notifier.state.displayMode, ChatDisplayMode.floating);
      notifier.toggleDisplayMode();
      expect(notifier.state.displayMode, ChatDisplayMode.sheet);
    });

    test('refreshes conversations when WS message arrives for an unknown new DM',
        () async {
      final repo = _FakeChatRepository()
        ..conversations = [
          const ChatConversationModel(
            id: 'conv-group',
            workspaceId: 'ws-1',
            projectId: 'proj-1',
            type: ChatConversationType.projectGroup,
            name: 'Alpha (ALP)',
            canSend: true,
            canManagePermissions: false,
            unreadCount: 0,
            participantCount: 2,
          ),
        ];
      final socket = _FakeChatSocketClient();
      final notifier = ChatNotifier(
        workspaceId: 'ws-1',
        repository: repo,
        socketClient: socket,
        currentUserId: 'user-1',
        readToken: () async => 'jwt-token',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize(preferredProjectId: 'proj-1');
      expect(notifier.state.conversations, hasLength(1));

      // Backend now includes a brand-new DM started by another user
      repo.conversations = [
        ...repo.conversations,
        const ChatConversationModel(
          id: 'conv-new-dm',
          workspaceId: 'ws-1',
          type: ChatConversationType.direct,
          name: 'Charlie',
          canSend: true,
          canManagePermissions: false,
          unreadCount: 1,
          participantCount: 2,
          lastMessagePreview: 'Brand new DM!',
        ),
      ];

      socket.emit({
        'event': 'chat.message_created',
        'conversation_id': 'conv-new-dm',
        'message': {
          'id': 'msg-brand-new',
          'conversation_id': 'conv-new-dm',
          'sender_id': 'user-3',
          'sender': {
            'id': 'user-3',
            'email': 'charlie@example.com',
            'full_name': 'Charlie',
          },
          'content': 'Brand new DM!',
          'attachments': const <dynamic>[],
          'references': const <dynamic>[],
          'created_at': '2026-12-16T11:00:00Z',
        },
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        notifier.state.conversations.any((c) => c.id == 'conv-new-dm'),
        isTrue,
      );
      expect(notifier.state.totalUnreadCount, 1);
    });
  });
}
