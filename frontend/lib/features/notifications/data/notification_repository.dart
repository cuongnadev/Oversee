import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/workspace_api_endpoints.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';

final Provider<NotificationRepository> notificationRepositoryProvider =
    Provider<NotificationRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return NotificationRepository(client);
});

class NotificationRepository {
  final ApiClient _client;

  NotificationRepository(this._client);

  Future<NotificationPageModel> listNotifications({
    String tab = 'all',
    String? workspaceId,
    String? projectId,
    int page = 1,
    int pageSize = 30,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.notifications,
      queryParameters: {
        'tab': tab,
        'page': page,
        'page_size': pageSize,
        if (workspaceId != null && workspaceId.isNotEmpty) 'workspace_id': workspaceId,
        if (projectId != null && projectId.isNotEmpty) 'project_id': projectId,
      },
    );
    return NotificationPageModel.fromJson(response.data!);
  }

  Future<int> getUnreadCount({String? workspaceId, String? projectId}) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.notificationsUnreadCount,
      queryParameters: {
        if (workspaceId != null && workspaceId.isNotEmpty) 'workspace_id': workspaceId,
        if (projectId != null && projectId.isNotEmpty) 'project_id': projectId,
      },
    );
    return (response.data?['unread_count'] as int?) ?? 0;
  }

  Future<NotificationModel> updateNotification(
    String notificationId, {
    bool? isRead,
    bool? isArchived,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
  }) async {
    final payload = <String, dynamic>{
      if (isRead != null) 'is_read': isRead,
      if (isArchived != null) 'is_archived': isArchived,
      if (snoozedUntil != null) 'snoozed_until': snoozedUntil.toUtc().toIso8601String(),
      if (clearSnooze) 'clear_snooze': true,
    };
    final response = await _client.patch<Map<String, dynamic>>(
      '${WorkspaceApiEndpoints.notifications}/$notificationId',
      data: payload,
    );
    return NotificationModel.fromJson(response.data!);
  }

  Future<int> markAllRead({String? workspaceId, String? projectId}) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.notificationsMarkAllRead,
      data: {
        if (workspaceId != null && workspaceId.isNotEmpty) 'workspace_id': workspaceId,
        if (projectId != null && projectId.isNotEmpty) 'project_id': projectId,
      },
    );
    return (response.data?['updated'] as int?) ?? 0;
  }

  Future<NotificationPreferencesModel> getPreferences() async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.myNotificationPreferences,
    );
    return NotificationPreferencesModel.fromJson(response.data!);
  }

  Future<NotificationPreferencesModel> updatePreferences(
    Map<String, dynamic> patch,
  ) async {
    final response = await _client.patch<Map<String, dynamic>>(
      WorkspaceApiEndpoints.myNotificationPreferences,
      data: patch,
    );
    return NotificationPreferencesModel.fromJson(response.data!);
  }
}
