import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/chat/data/chat_repository.dart';
import 'package:frontend/features/chat/data/chat_socket_client.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/features/chat/presentation/chat_overlay.dart';

class _TestChatSocketClient implements ChatSocketClient {
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => _controller.stream;

  @override
  Future<void> connect(Future<String?> Function() tokenProvider) async {}

  @override
  void disconnect() {}

  @override
  void dispose() {
    _controller.close();
  }
}

class _TestChatRepository implements ChatRepository {
  List<ChatConversationModel> conversations;
  Map<String, List<ChatMessageModel>> messagesByConversation;
  Map<String, List<ChatParticipantModel>> participantsByConversation;
  List<CitableItemModel> citables = const [];
  int permissionUpdates = 0;
  bool? lastUpdatedCanSend;

  _TestChatRepository({
    required this.conversations,
    required this.messagesByConversation,
    required this.participantsByConversation,
  });

  @override
  Future<List<ChatConversationModel>> listConversations(String workspaceId) async {
    return conversations;
  }

  @override
  Future<ChatConversationModel> createOrGetDirect(
    String workspaceId,
    String targetUserId,
  ) async {
    return ChatConversationModel(
      id: 'dm-$targetUserId',
      workspaceId: workspaceId,
      type: ChatConversationType.direct,
      name: 'Direct Peer',
      canSend: true,
      canManagePermissions: false,
      participantCount: 2,
    );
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
    final msg = ChatMessageModel(
      id: 'sent-${DateTime.now().microsecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: 'user-owner',
      sender: const ChatUserSummary(
        id: 'user-owner',
        email: 'owner@example.com',
        fullName: 'Alice Owner',
      ),
      content: content,
      attachments: attachments,
      references: references
          .map(
            (r) => ChatReferenceModel(
              id: 'ref-new',
              refType: r.refType,
              issueId: r.issueId,
              documentId: r.documentId,
              snapshotKey: r.key,
              snapshotTitle: r.title,
              quoteText: r.quoteText,
            ),
          )
          .toList(),
      createdAt: DateTime.utc(2026, 12, 16, 12, 0),
    );
    messagesByConversation[conversationId] = [
      ...(messagesByConversation[conversationId] ?? const []),
      msg,
    ];
    return msg;
  }

  @override
  Future<void> markRead(String conversationId) async {}

  @override
  Future<List<ChatParticipantModel>> listParticipants(String conversationId) async {
    return participantsByConversation[conversationId] ?? const [];
  }

  @override
  Future<ChatParticipantModel> updateParticipantPermission(
    String conversationId,
    String userId, {
    required bool canSend,
  }) async {
    permissionUpdates += 1;
    lastUpdatedCanSend = canSend;
    final list = participantsByConversation[conversationId] ?? const [];
    final existing = list.firstWhere((p) => p.userId == userId);
    final updated = ChatParticipantModel(
      userId: existing.userId,
      user: existing.user,
      role: existing.role,
      canSend: canSend,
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

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(UserModel user)
      : super(
          _InMemorySecureStorage(),
          initialState: AuthState(
            status: AuthStatus.authenticated,
            user: user,
          ),
        );
}

class _InMemorySecureStorage extends SecureStorageService {
  @override
  Future<String?> getAccessToken() async => null;
}

void main() {
  Widget buildHarness({
    required _TestChatRepository repo,
    required UserModel currentUser,
    required Size viewportSize,
  }) {
    return ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(repo),
        chatSocketClientProvider.overrideWithValue(_TestChatSocketClient()),
        secureStorageServiceProvider.overrideWithValue(_InMemorySecureStorage()),
        authNotifierProvider.overrideWith((ref) => _FakeAuthNotifier(currentUser)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: viewportSize.width,
            height: viewportSize.height,
            child: const Stack(
              children: [
                Center(child: Text('Workspace Content')),
                ChatOverlay(workspaceId: 'ws-1', projectId: 'proj-1'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  const ownerUser = UserModel(
    id: 'user-owner',
    email: 'owner@example.com',
    fullName: 'Alice Owner',
  );
  const memberUser = UserModel(
    id: 'user-member',
    email: 'member@example.com',
    fullName: 'Bob Member',
  );

  _TestChatRepository createSampleRepo({
    required bool canSend,
    required bool canManagePermissions,
  }) {
    return _TestChatRepository(
      conversations: [
        ChatConversationModel(
          id: 'conv-proj',
          workspaceId: 'ws-1',
          projectId: 'proj-1',
          type: ChatConversationType.projectGroup,
          name: 'Alpha (ALP)',
          canSend: canSend,
          canManagePermissions: canManagePermissions,
          unreadCount: 2,
          participantCount: 2,
          lastMessagePreview: 'Check this spec',
        ),
        const ChatConversationModel(
          id: 'conv-dm',
          workspaceId: 'ws-1',
          type: ChatConversationType.direct,
          name: 'Bob Member',
          canSend: true,
          canManagePermissions: false,
          unreadCount: 1,
          participantCount: 2,
          peerUser: ChatUserSummary(
            id: 'user-member',
            email: 'member@example.com',
            fullName: 'Bob Member',
          ),
        ),
      ],
      messagesByConversation: {
        'conv-proj': [
          ChatMessageModel(
            id: 'msg-1',
            conversationId: 'conv-proj',
            senderId: 'user-owner',
            sender: const ChatUserSummary(
              id: 'user-owner',
              email: 'owner@example.com',
              fullName: 'Alice Owner',
            ),
            content: 'Check this issue and document',
            references: const [
              ChatReferenceModel(
                id: 'ref-1',
                refType: ChatReferenceType.issue,
                issueId: 'iss-1',
                projectId: 'proj-1',
                snapshotKey: 'ALP-1',
                snapshotTitle: 'Mobile Chat Responsive Layout',
                quoteText: 'Must fit 375px cleanly',
              ),
              ChatReferenceModel(
                id: 'ref-2',
                refType: ChatReferenceType.document,
                documentId: 'doc-1',
                projectId: 'proj-1',
                snapshotKey: 'ALP',
                snapshotTitle: 'Chat Architecture RFC',
              ),
            ],
            createdAt: DateTime.utc(2026, 12, 16, 10, 0),
          ),
        ],
      },
      participantsByConversation: {
        'conv-proj': const [
          ChatParticipantModel(
            userId: 'user-owner',
            user: ChatUserSummary(
              id: 'user-owner',
              email: 'owner@example.com',
              fullName: 'Alice Owner',
            ),
            role: RoleType.owner,
            canSend: true,
          ),
          ChatParticipantModel(
            userId: 'user-member',
            user: ChatUserSummary(
              id: 'user-member',
              email: 'member@example.com',
              fullName: 'Bob Member',
            ),
            role: RoleType.member,
            canSend: false,
          ),
        ],
      },
    );
  }

  group('ChatOverlay Widget Tests', () {
    testWidgets(
      'desktop renders draggable trigger with unread badge, Floating Panel, and toggles to Side Sheet',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = createSampleRepo(canSend: true, canManagePermissions: true);
        await tester.pumpWidget(
          buildHarness(repo: repo, currentUser: ownerUser, viewportSize: size),
        );
        await tester.pumpAndSettle();

        // Trigger shows total unread badge (2 + 1 = 3)
        expect(find.byKey(const Key('chat_floating_trigger')), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        // Tap trigger -> opens Floating Panel with citations visible
        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chat_floating_panel')), findsOneWidget);
        expect(find.text('ALP-1'), findsOneWidget);
        expect(find.text('Mobile Chat Responsive Layout'), findsOneWidget);
        expect(find.text('Chat Architecture RFC'), findsOneWidget);
        expect(find.text('Must fit 375px cleanly'), findsOneWidget);

        // Toggle to Side Sheet mode
        await tester.tap(find.byTooltip('Switch to Side Sheet'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chat_side_sheet')), findsOneWidget);
        expect(find.byKey(const Key('chat_floating_panel')), findsNothing);

        // Toggle back to Floating mode
        await tester.tap(find.byTooltip('Switch to Floating Panel'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chat_floating_panel')), findsOneWidget);
      },
    );

    testWidgets(
      'unpermitted member sees read-only notice in group chat',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final memberRepo =
            createSampleRepo(canSend: false, canManagePermissions: false);
        await tester.pumpWidget(
          buildHarness(
            repo: memberRepo,
            currentUser: memberUser,
            viewportSize: size,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('leaders or permitted members can send'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'leader can open permissions drawer and toggle member send permission',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final ownerRepo =
            createSampleRepo(canSend: true, canManagePermissions: true);
        await tester.pumpWidget(
          buildHarness(
            repo: ownerRepo,
            currentUser: ownerUser,
            viewportSize: size,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Members & Permissions'));
        await tester.pumpAndSettle();

        expect(find.text('Bob Member'), findsOneWidget);
        final memberSwitch = find.byKey(const Key('chat_can_send_user-member'));
        expect(memberSwitch, findsOneWidget);

        await tester.tap(memberSwitch);
        await tester.pumpAndSettle();

        expect(ownerRepo.permissionUpdates, 1);
        expect(ownerRepo.lastUpdatedCanSend, isTrue);
      },
    );

    testWidgets(
      'mobile 375x812 renders responsive bottom sheet with list/thread navigation and zero overflow',
      (tester) async {
        const mobileSize = Size(375, 812);
        tester.view.physicalSize = mobileSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = createSampleRepo(canSend: true, canManagePermissions: true);
        await tester.pumpWidget(
          buildHarness(
            repo: repo,
            currentUser: ownerUser,
            viewportSize: mobileSize,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chat_mobile_sheet')), findsOneWidget);
        expect(find.text('Alpha (ALP)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly as a sibling of Scaffold (no outer Material) even with empty conversations',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final emptyRepo = _TestChatRepository(
          conversations: const [],
          messagesByConversation: const {},
          participantsByConversation: const {},
        );

        // Mirrors ResponsiveAppShell: ChatOverlay sits in Stack beside Scaffold
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatRepositoryProvider.overrideWithValue(emptyRepo),
              chatSocketClientProvider.overrideWithValue(_TestChatSocketClient()),
              secureStorageServiceProvider.overrideWithValue(_InMemorySecureStorage()),
              authNotifierProvider
                  .overrideWith((ref) => _FakeAuthNotifier(ownerUser)),
            ],
            child: const MaterialApp(
              home: Stack(
                children: [
                  Scaffold(body: Center(child: Text('App Body'))),
                  ChatOverlay(workspaceId: 'ws-1', projectId: 'proj-1'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chat_floating_panel')), findsOneWidget);
        expect(find.text('No Conversations Yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders active thread TextField and Side Sheet cleanly as a sibling of Scaffold (no outer Material)',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = createSampleRepo(canSend: true, canManagePermissions: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatRepositoryProvider.overrideWithValue(repo),
              chatSocketClientProvider.overrideWithValue(_TestChatSocketClient()),
              secureStorageServiceProvider.overrideWithValue(_InMemorySecureStorage()),
              authNotifierProvider
                  .overrideWith((ref) => _FakeAuthNotifier(ownerUser)),
            ],
            child: const MaterialApp(
              home: Stack(
                children: [
                  Scaffold(body: Center(child: Text('App Body'))),
                  ChatOverlay(workspaceId: 'ws-1', projectId: 'proj-1'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chat_floating_panel')), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'paints floating trigger underneath Side Sheet and animates message items on entrance',
      (tester) async {
        const size = Size(1280, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = createSampleRepo(canSend: true, canManagePermissions: true);
        await tester.pumpWidget(
          buildHarness(repo: repo, currentUser: ownerUser, viewportSize: size),
        );
        await tester.pumpAndSettle();

        // Open Floating Panel -> message bubble animates in via TweenAnimationBuilder
        await tester.tap(find.byKey(const Key('chat_floating_trigger')));
        await tester.pump();
        expect(
          find.byKey(const Key('chat_message_entrance_msg-1')),
          findsOneWidget,
        );
        await tester.pumpAndSettle();

        // Switch to Side Sheet -> verify trigger is painted BEFORE (under) Side Sheet in Stack
        await tester.tap(find.byTooltip('Switch to Side Sheet'));
        await tester.pumpAndSettle();

        final overlayStack = tester.widget<Stack>(
          find.descendant(
            of: find.byType(ChatOverlay),
            matching: find.byType(Stack),
          ).first,
        );

        int triggerIndex = -1;
        int sheetIndex = -1;
        for (var i = 0; i < overlayStack.children.length; i++) {
          final childFinder = find.byWidget(overlayStack.children[i]);
          if (find
              .descendant(
                of: childFinder,
                matching: find.byKey(const Key('chat_floating_trigger')),
              )
              .evaluate()
              .isNotEmpty) {
            triggerIndex = i;
          }
          if (find
              .descendant(
                of: childFinder,
                matching: find.byKey(const Key('chat_side_sheet')),
              )
              .evaluate()
              .isNotEmpty) {
            sheetIndex = i;
          }
        }

        expect(sheetIndex, greaterThanOrEqualTo(0));
        expect(triggerIndex, greaterThanOrEqualTo(0));
        expect(triggerIndex, lessThan(sheetIndex));
      },
    );
  });
}
