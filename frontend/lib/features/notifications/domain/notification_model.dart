import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/features/auth/domain/user_model.dart';

enum NotificationEventType {
  assigned('assigned', 'Assigned', Icons.person_add_alt_1_rounded),
  mentioned('mentioned', 'Mentioned', Icons.alternate_email_rounded),
  commented('commented', 'Commented', Icons.chat_bubble_outline_rounded),
  statusChanged('status_changed', 'Status Changed', Icons.sync_alt_rounded),
  sprintChanged('sprint_changed', 'Sprint Changed', Icons.bolt_rounded),
  chatMessage('chat_message', 'Chat', Icons.forum_outlined);

  final String value;
  final String label;
  final IconData icon;

  const NotificationEventType(this.value, this.label, this.icon);

  static NotificationEventType fromString(String? raw) {
    final normalized = (raw ?? '').toLowerCase();
    return NotificationEventType.values.firstWhere(
      (e) => e.value == normalized,
      orElse: () => NotificationEventType.commented,
    );
  }
}

class NotificationIssueSummary extends Equatable {
  final String id;
  final String projectId;
  final String? projectKey;
  final int issueNumber;
  final String title;
  final IssueStatus status;
  final IssuePriority priority;

  const NotificationIssueSummary({
    required this.id,
    required this.projectId,
    this.projectKey,
    required this.issueNumber,
    required this.title,
    required this.status,
    required this.priority,
  });

  String get formattedKey => '${(projectKey ?? 'OVS').toUpperCase()}-$issueNumber';

  factory NotificationIssueSummary.fromJson(Map<String, dynamic> json) {
    return NotificationIssueSummary(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      projectKey: json['project_key'] as String?,
      issueNumber: (json['issue_number'] as int?) ?? 0,
      title: (json['title'] as String?) ?? '',
      status: IssueStatus.fromString(json['status'] as String?),
      priority: IssuePriority.fromString(json['priority'] as String?),
    );
  }

  @override
  List<Object?> get props => [id, projectId, projectKey, issueNumber, title, status, priority];
}

class NotificationModel extends Equatable {
  final String id;
  final String recipientId;
  final String? actorId;
  final String? workspaceId;
  final String? projectId;
  final String? issueId;
  final NotificationEventType type;
  final String title;
  final String? body;
  final bool isRead;
  final DateTime? readAt;
  final bool isArchived;
  final DateTime? snoozedUntil;
  final DateTime createdAt;
  final UserModel? actor;
  final NotificationIssueSummary? issue;

  const NotificationModel({
    required this.id,
    required this.recipientId,
    this.actorId,
    this.workspaceId,
    this.projectId,
    this.issueId,
    required this.type,
    required this.title,
    this.body,
    this.isRead = false,
    this.readAt,
    this.isArchived = false,
    this.snoozedUntil,
    required this.createdAt,
    this.actor,
    this.issue,
  });

  bool get isSnoozed => snoozedUntil != null && snoozedUntil!.isAfter(DateTime.now());

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'] as String,
      recipientId: (json['recipient_id'] as String?) ?? '',
      actorId: json['actor_id'] as String?,
      workspaceId: json['workspace_id'] as String?,
      projectId: json['project_id'] as String?,
      issueId: json['issue_id'] as String?,
      type: NotificationEventType.fromString(json['type'] as String?),
      title: (json['title'] as String?) ?? '',
      body: json['body'] as String?,
      isRead: (json['is_read'] as bool?) ?? false,
      readAt: json['read_at'] != null ? DateTime.tryParse(json['read_at'] as String) : null,
      isArchived: (json['is_archived'] as bool?) ?? false,
      snoozedUntil: json['snoozed_until'] != null
          ? DateTime.tryParse(json['snoozed_until'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'] as String) ?? DateTime.now())
          : DateTime.now(),
      actor: json['actor'] != null
          ? UserModel.fromJson(json['actor'] as Map<String, dynamic>)
          : null,
      issue: json['issue'] != null
          ? NotificationIssueSummary.fromJson(json['issue'] as Map<String, dynamic>)
          : null,
    );
  }

  NotificationModel copyWith({
    bool? isRead,
    DateTime? readAt,
    bool? isArchived,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
  }) {
    return NotificationModel(
      id: id,
      recipientId: recipientId,
      actorId: actorId,
      workspaceId: workspaceId,
      projectId: projectId,
      issueId: issueId,
      type: type,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      isArchived: isArchived ?? this.isArchived,
      snoozedUntil: clearSnooze ? null : (snoozedUntil ?? this.snoozedUntil),
      createdAt: createdAt,
      actor: actor,
      issue: issue,
    );
  }

  @override
  List<Object?> get props => [
        id,
        recipientId,
        actorId,
        workspaceId,
        projectId,
        issueId,
        type,
        title,
        body,
        isRead,
        readAt,
        isArchived,
        snoozedUntil,
        createdAt,
        actor,
        issue,
      ];
}

class NotificationPageModel extends Equatable {
  final List<NotificationModel> items;
  final int total;
  final int unreadCount;
  final int page;
  final int pageSize;

  const NotificationPageModel({
    this.items = const [],
    this.total = 0,
    this.unreadCount = 0,
    this.page = 1,
    this.pageSize = 30,
  });

  factory NotificationPageModel.fromJson(Map<String, dynamic> json) {
    final raw = (json['items'] as List?) ?? const [];
    return NotificationPageModel(
      items: raw
          .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as int?) ?? raw.length,
      unreadCount: (json['unread_count'] as int?) ?? 0,
      page: (json['page'] as int?) ?? 1,
      pageSize: (json['page_size'] as int?) ?? 30,
    );
  }

  @override
  List<Object?> get props => [items, total, unreadCount, page, pageSize];
}

class NotificationPreferencesModel extends Equatable {
  final bool inAppEnabled;
  final bool emailEnabled;
  final bool onAssigned;
  final bool onMentioned;
  final bool onComment;
  final bool onStatusChange;
  final bool onSprintChange;

  const NotificationPreferencesModel({
    this.inAppEnabled = true,
    this.emailEnabled = true,
    this.onAssigned = true,
    this.onMentioned = true,
    this.onComment = true,
    this.onStatusChange = true,
    this.onSprintChange = true,
  });

  factory NotificationPreferencesModel.fromJson(Map<String, dynamic> json) {
    return NotificationPreferencesModel(
      inAppEnabled: (json['in_app_enabled'] as bool?) ?? true,
      emailEnabled: (json['email_enabled'] as bool?) ?? true,
      onAssigned: (json['on_assigned'] as bool?) ?? true,
      onMentioned: (json['on_mentioned'] as bool?) ?? true,
      onComment: (json['on_comment'] as bool?) ?? true,
      onStatusChange: (json['on_status_change'] as bool?) ?? true,
      onSprintChange: (json['on_sprint_change'] as bool?) ?? true,
    );
  }

  NotificationPreferencesModel copyWith({
    bool? inAppEnabled,
    bool? emailEnabled,
    bool? onAssigned,
    bool? onMentioned,
    bool? onComment,
    bool? onStatusChange,
    bool? onSprintChange,
  }) {
    return NotificationPreferencesModel(
      inAppEnabled: inAppEnabled ?? this.inAppEnabled,
      emailEnabled: emailEnabled ?? this.emailEnabled,
      onAssigned: onAssigned ?? this.onAssigned,
      onMentioned: onMentioned ?? this.onMentioned,
      onComment: onComment ?? this.onComment,
      onStatusChange: onStatusChange ?? this.onStatusChange,
      onSprintChange: onSprintChange ?? this.onSprintChange,
    );
  }

  Map<String, dynamic> toJson() => {
        'in_app_enabled': inAppEnabled,
        'email_enabled': emailEnabled,
        'on_assigned': onAssigned,
        'on_mentioned': onMentioned,
        'on_comment': onComment,
        'on_status_change': onStatusChange,
        'on_sprint_change': onSprintChange,
      };

  @override
  List<Object?> get props => [
        inAppEnabled,
        emailEnabled,
        onAssigned,
        onMentioned,
        onComment,
        onStatusChange,
        onSprintChange,
      ];
}
