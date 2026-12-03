import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/api_constants.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';

final Provider<AiAssistantRepository> aiAssistantRepositoryProvider =
    Provider<AiAssistantRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return AiAssistantRepository(client);
});

/// Repository for project-scoped AI Assistant endpoints.
/// Uses an extended receive timeout (90s) to accommodate local Ollama inference.
class AiAssistantRepository {
  static const Duration _aiReceiveTimeout = Duration(seconds: 90);

  final ApiClient _client;

  AiAssistantRepository(this._client);

  Future<AiStatusModel> getStatus(String projectId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '${ApiConstants.projects}/$projectId/ai/status',
    );
    return AiStatusModel.fromJson(response.data!);
  }

  Future<AiChatResponseModel> chat(
    String projectId, {
    required String message,
    List<AiChatMessage> history = const [],
    String locale = 'en',
  }) async {
    final trimmedHistory = history.length > 16 ? history.sublist(history.length - 16) : history;
    final payload = <String, dynamic>{
      'message': message.trim(),
      'history': trimmedHistory
          .map((m) => {'role': m.role, 'content': m.content})
          .toList(),
      'locale': locale == 'vi' ? 'vi' : 'en',
    };
    final response = await _client.post<Map<String, dynamic>>(
      '${ApiConstants.projects}/$projectId/ai/chat',
      data: payload,
      options: Options(receiveTimeout: _aiReceiveTimeout),
    );
    return AiChatResponseModel.fromJson(response.data!);
  }

  Future<AiTriageResponseModel> triageNotes(
    String projectId, {
    required String rawText,
    String? sprintId,
    String locale = 'en',
  }) async {
    final payload = <String, dynamic>{
      'raw_text': rawText.trim(),
      if (sprintId != null && sprintId.isNotEmpty) 'sprint_id': sprintId,
      'locale': locale == 'vi' ? 'vi' : 'en',
    };
    final response = await _client.post<Map<String, dynamic>>(
      '${ApiConstants.projects}/$projectId/ai/triage',
      data: payload,
      options: Options(receiveTimeout: _aiReceiveTimeout),
    );
    return AiTriageResponseModel.fromJson(response.data!);
  }

  Future<AiBacklogAuditResponseModel> auditBacklog(
    String projectId, {
    int maxItems = 8,
    String locale = 'en',
  }) async {
    final payload = <String, dynamic>{
      'max_items': maxItems,
      'locale': locale == 'vi' ? 'vi' : 'en',
    };
    final response = await _client.post<Map<String, dynamic>>(
      '${ApiConstants.projects}/$projectId/ai/backlog-audit',
      data: payload,
      options: Options(receiveTimeout: _aiReceiveTimeout),
    );
    return AiBacklogAuditResponseModel.fromJson(response.data!);
  }
}
