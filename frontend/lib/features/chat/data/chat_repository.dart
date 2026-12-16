import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/workspace_api_endpoints.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';

final Provider<ChatRepository> chatRepositoryProvider =
    Provider<ChatRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return ChatRepository(client);
});

class ChatRepository {
  final ApiClient _client;

  ChatRepository(this._client);

  Future<List<ChatConversationModel>> listConversations(
    String workspaceId,
  ) async {
    final response = await _client.get<List<dynamic>>(
      WorkspaceApiEndpoints.chatWorkspaceConversations(workspaceId),
    );
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatConversationModel.fromJson)
        .toList();
  }

  Future<ChatConversationModel> createOrGetDirect(
    String workspaceId,
    String targetUserId,
  ) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatWorkspaceDirect(workspaceId),
      data: {'target_user_id': targetUserId},
    );
    return ChatConversationModel.fromJson(response.data!);
  }

  Future<ChatMessagePageModel> listMessages(
    String conversationId, {
    int limit = 50,
    String? beforeId,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatConversationMessages(conversationId),
      queryParameters: {
        'limit': limit,
        if (beforeId != null) 'before_id': beforeId,
      },
    );
    return ChatMessagePageModel.fromJson(response.data!);
  }

  Future<ChatMessageModel> sendMessage(
    String conversationId, {
    String? content,
    String? replyToMessageId,
    List<ChatAttachmentModel> attachments = const [],
    List<ChatReferenceInputModel> references = const [],
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatConversationMessages(conversationId),
      data: {
        if (content != null && content.trim().isNotEmpty)
          'content': content.trim(),
        if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toInputJson()).toList(),
        if (references.isNotEmpty)
          'references': references.map((r) => r.toJson()).toList(),
      },
    );
    return ChatMessageModel.fromJson(response.data!);
  }

  Future<void> markRead(String conversationId) async {
    await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatConversationRead(conversationId),
    );
  }

  Future<List<ChatParticipantModel>> listParticipants(
    String conversationId,
  ) async {
    final response = await _client.get<List<dynamic>>(
      WorkspaceApiEndpoints.chatConversationParticipants(conversationId),
    );
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatParticipantModel.fromJson)
        .toList();
  }

  Future<ChatParticipantModel> updateParticipantPermission(
    String conversationId,
    String userId, {
    required bool canSend,
  }) async {
    final response = await _client.patch<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatConversationParticipantPermission(
        conversationId,
        userId,
      ),
      data: {'can_send': canSend},
    );
    return ChatParticipantModel.fromJson(response.data!);
  }

  Future<ChatAttachmentModel> uploadImage(
    String conversationId, {
    required Uint8List bytes,
    required String fileName,
  }) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
    });
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.chatConversationImages(conversationId),
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );
    return ChatAttachmentModel.fromJson(response.data!);
  }

  Future<List<CitableItemModel>> searchCitable(
    String workspaceId, {
    String? projectId,
    String? query,
  }) async {
    final response = await _client.get<List<dynamic>>(
      WorkspaceApiEndpoints.chatWorkspaceCitable(workspaceId),
      queryParameters: {
        if (projectId != null && projectId.isNotEmpty) 'project_id': projectId,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CitableItemModel.fromJson)
        .toList();
  }
}
