import 'package:equatable/equatable.dart';
import 'package:frontend/core/enums/app_enums.dart';

enum ChatConversationType {
  workspaceGroup('workspace_group'),
  projectGroup('project_group'),
  direct('direct');

  final String apiValue;
  const ChatConversationType(this.apiValue);

  static ChatConversationType fromString(String? value) {
    switch (value) {
      case 'project_group':
        return ChatConversationType.projectGroup;
      case 'direct':
        return ChatConversationType.direct;
      case 'workspace_group':
      default:
        return ChatConversationType.workspaceGroup;
    }
  }
}

enum ChatReferenceType {
  issue('issue'),
  document('document');

  final String apiValue;
  const ChatReferenceType(this.apiValue);

  static ChatReferenceType fromString(String? value) {
    return value == 'document'
        ? ChatReferenceType.document
        : ChatReferenceType.issue;
  }
}

enum ChatDisplayMode {
  floating,
  sheet,
}

class ChatUserSummary extends Equatable {
  final String id;
  final String email;
  final String? fullName;
  final String? avatarUrl;

  const ChatUserSummary({
    required this.id,
    required this.email,
    this.fullName,
    this.avatarUrl,
  });

  String get displayName =>
      (fullName != null && fullName!.trim().isNotEmpty) ? fullName!.trim() : email;

  factory ChatUserSummary.fromJson(Map<String, dynamic> json) {
    return ChatUserSummary(
      id: json['id'] as String,
      email: (json['email'] as String?) ?? '',
      fullName: json['full_name'] as String?,
      avatarUrl: json['avatar_url'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, email, fullName, avatarUrl];
}

class ChatAttachmentModel extends Equatable {
  final String? id;
  final String fileName;
  final String url;
  final String publicId;
  final String mimeType;
  final int fileSize;
  final int? width;
  final int? height;

  const ChatAttachmentModel({
    this.id,
    required this.fileName,
    required this.url,
    required this.publicId,
    required this.mimeType,
    required this.fileSize,
    this.width,
    this.height,
  });

  factory ChatAttachmentModel.fromJson(Map<String, dynamic> json) {
    return ChatAttachmentModel(
      id: json['id'] as String?,
      fileName: (json['file_name'] as String?) ?? 'image.png',
      url: json['url'] as String,
      publicId: (json['public_id'] as String?) ?? '',
      mimeType: (json['mime_type'] as String?) ?? 'image/png',
      fileSize: (json['file_size'] as int?) ?? 0,
      width: json['width'] as int?,
      height: json['height'] as int?,
    );
  }

  Map<String, dynamic> toInputJson() {
    return {
      'file_name': fileName,
      'url': url,
      'public_id': publicId,
      'mime_type': mimeType,
      'file_size': fileSize,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
    };
  }

  @override
  List<Object?> get props => [
        id,
        fileName,
        url,
        publicId,
        mimeType,
        fileSize,
        width,
        height,
      ];
}

class ChatReferenceInputModel extends Equatable {
  final ChatReferenceType refType;
  final String? issueId;
  final String? documentId;
  final String? key;
  final String title;
  final String? quoteText;

  const ChatReferenceInputModel({
    required this.refType,
    this.issueId,
    this.documentId,
    this.key,
    required this.title,
    this.quoteText,
  });

  Map<String, dynamic> toJson() {
    return {
      'ref_type': refType.apiValue,
      if (issueId != null) 'issue_id': issueId,
      if (documentId != null) 'document_id': documentId,
      if (quoteText != null && quoteText!.trim().isNotEmpty)
        'quote_text': quoteText!.trim(),
    };
  }

  @override
  List<Object?> get props => [refType, issueId, documentId, key, title, quoteText];
}

class ChatReferenceModel extends Equatable {
  final String id;
  final ChatReferenceType refType;
  final String? issueId;
  final String? documentId;
  final String? projectId;
  final String? snapshotKey;
  final String snapshotTitle;
  final String? quoteText;

  const ChatReferenceModel({
    required this.id,
    required this.refType,
    this.issueId,
    this.documentId,
    this.projectId,
    this.snapshotKey,
    required this.snapshotTitle,
    this.quoteText,
  });

  factory ChatReferenceModel.fromJson(Map<String, dynamic> json) {
    return ChatReferenceModel(
      id: json['id'] as String,
      refType: ChatReferenceType.fromString(json['ref_type'] as String?),
      issueId: json['issue_id'] as String?,
      documentId: json['document_id'] as String?,
      projectId: json['project_id'] as String?,
      snapshotKey: json['snapshot_key'] as String?,
      snapshotTitle: (json['snapshot_title'] as String?) ?? '',
      quoteText: json['quote_text'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        refType,
        issueId,
        documentId,
        projectId,
        snapshotKey,
        snapshotTitle,
        quoteText,
      ];
}

class ChatReplySummaryModel extends Equatable {
  final String id;
  final String senderName;
  final String contentPreview;

  const ChatReplySummaryModel({
    required this.id,
    required this.senderName,
    required this.contentPreview,
  });

  factory ChatReplySummaryModel.fromJson(Map<String, dynamic> json) {
    return ChatReplySummaryModel(
      id: json['id'] as String,
      senderName: (json['sender_name'] as String?) ?? 'Member',
      contentPreview: (json['content_preview'] as String?) ?? '',
    );
  }

  @override
  List<Object?> get props => [id, senderName, contentPreview];
}

class ChatMessageModel extends Equatable {
  final String id;
  final String conversationId;
  final String senderId;
  final ChatUserSummary sender;
  final String? content;
  final String? replyToMessageId;
  final ChatReplySummaryModel? replyTo;
  final List<ChatAttachmentModel> attachments;
  final List<ChatReferenceModel> references;
  final DateTime createdAt;

  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.sender,
    this.content,
    this.replyToMessageId,
    this.replyTo,
    this.attachments = const [],
    this.references = const [],
    required this.createdAt,
  });

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String,
      senderId: json['sender_id'] as String,
      sender: ChatUserSummary.fromJson(json['sender'] as Map<String, dynamic>),
      content: json['content'] as String?,
      replyToMessageId: json['reply_to_message_id'] as String?,
      replyTo: json['reply_to'] != null
          ? ChatReplySummaryModel.fromJson(
              json['reply_to'] as Map<String, dynamic>,
            )
          : null,
      attachments: (json['attachments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatAttachmentModel.fromJson)
          .toList(),
      references: (json['references'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatReferenceModel.fromJson)
          .toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  String get previewText {
    if (content != null && content!.trim().isNotEmpty) return content!.trim();
    if (attachments.isNotEmpty) return '[Image]';
    if (references.isNotEmpty) {
      final first = references.first;
      return 'Cited ${first.snapshotKey ?? first.snapshotTitle}';
    }
    return '';
  }

  @override
  List<Object?> get props => [
        id,
        conversationId,
        senderId,
        sender,
        content,
        replyToMessageId,
        replyTo,
        attachments,
        references,
        createdAt,
      ];
}

class ChatMessagePageModel extends Equatable {
  final List<ChatMessageModel> items;
  final bool hasMore;

  const ChatMessagePageModel({
    required this.items,
    required this.hasMore,
  });

  factory ChatMessagePageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessagePageModel(
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList(),
      hasMore: (json['has_more'] as bool?) ?? false,
    );
  }

  @override
  List<Object?> get props => [items, hasMore];
}

class ChatParticipantModel extends Equatable {
  final String userId;
  final ChatUserSummary user;
  final RoleType? role;
  final bool canSend;
  final DateTime? lastReadAt;

  const ChatParticipantModel({
    required this.userId,
    required this.user,
    this.role,
    required this.canSend,
    this.lastReadAt,
  });

  factory ChatParticipantModel.fromJson(Map<String, dynamic> json) {
    return ChatParticipantModel(
      userId: json['user_id'] as String,
      user: ChatUserSummary.fromJson(json['user'] as Map<String, dynamic>),
      role: json['role'] != null
          ? RoleType.fromString(json['role'] as String?)
          : null,
      canSend: (json['can_send'] as bool?) ?? false,
      lastReadAt: json['last_read_at'] != null
          ? DateTime.tryParse(json['last_read_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [userId, user, role, canSend, lastReadAt];
}

class ChatConversationModel extends Equatable {
  final String id;
  final String workspaceId;
  final String? projectId;
  final ChatConversationType type;
  final String name;
  final bool canSend;
  final bool canManagePermissions;
  final int unreadCount;
  final int participantCount;
  final ChatUserSummary? peerUser;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;

  const ChatConversationModel({
    required this.id,
    required this.workspaceId,
    this.projectId,
    required this.type,
    required this.name,
    required this.canSend,
    required this.canManagePermissions,
    this.unreadCount = 0,
    this.participantCount = 0,
    this.peerUser,
    this.lastMessagePreview,
    this.lastMessageAt,
  });

  factory ChatConversationModel.fromJson(Map<String, dynamic> json) {
    return ChatConversationModel(
      id: json['id'] as String,
      workspaceId: json['workspace_id'] as String,
      projectId: json['project_id'] as String?,
      type: ChatConversationType.fromString(json['type'] as String?),
      name: (json['name'] as String?) ?? 'Chat',
      canSend: (json['can_send'] as bool?) ?? false,
      canManagePermissions: (json['can_manage_permissions'] as bool?) ?? false,
      unreadCount: (json['unread_count'] as int?) ?? 0,
      participantCount: (json['participant_count'] as int?) ?? 0,
      peerUser: json['peer_user'] != null
          ? ChatUserSummary.fromJson(json['peer_user'] as Map<String, dynamic>)
          : null,
      lastMessagePreview: json['last_message_preview'] as String?,
      lastMessageAt: json['last_message_at'] != null
          ? DateTime.tryParse(json['last_message_at'] as String)
          : null,
    );
  }

  ChatConversationModel copyWith({
    bool? canSend,
    int? unreadCount,
    String? lastMessagePreview,
    DateTime? lastMessageAt,
  }) {
    return ChatConversationModel(
      id: id,
      workspaceId: workspaceId,
      projectId: projectId,
      type: type,
      name: name,
      canSend: canSend ?? this.canSend,
      canManagePermissions: canManagePermissions,
      unreadCount: unreadCount ?? this.unreadCount,
      participantCount: participantCount,
      peerUser: peerUser,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        workspaceId,
        projectId,
        type,
        name,
        canSend,
        canManagePermissions,
        unreadCount,
        participantCount,
        peerUser,
        lastMessagePreview,
        lastMessageAt,
      ];
}

class CitableItemModel extends Equatable {
  final ChatReferenceType refType;
  final String id;
  final String projectId;
  final String? key;
  final String title;
  final String? subtitle;

  const CitableItemModel({
    required this.refType,
    required this.id,
    required this.projectId,
    this.key,
    required this.title,
    this.subtitle,
  });

  factory CitableItemModel.fromJson(Map<String, dynamic> json) {
    return CitableItemModel(
      refType: ChatReferenceType.fromString(json['ref_type'] as String?),
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      key: json['key'] as String?,
      title: (json['title'] as String?) ?? '',
      subtitle: json['subtitle'] as String?,
    );
  }

  @override
  List<Object?> get props => [refType, id, projectId, key, title, subtitle];
}
