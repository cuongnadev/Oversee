import 'package:equatable/equatable.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/features/auth/domain/user_model.dart';

/// Curated issue category labels matching the Figma design system.
const List<String> kDefaultIssueLabels = [
  'Frontend',
  'Backend',
  'Design',
  'Docs',
  'DevOps',
  'Testing',
  'Security',
  'Infra',
];

/// Relation types for internal issue-to-issue links and external URL references.
enum IssueLinkType {
  relatesTo('relates_to', 'Relates to', 'Liên quan đến'),
  blocks('blocks', 'Blocks', 'Chặn'),
  blockedBy('blocked_by', 'Blocked by', 'Bị chặn bởi'),
  duplicates('duplicates', 'Duplicates', 'Trùng lặp'),
  external('external', 'External link', 'Liên kết ngoài');

  final String value;
  final String labelEn;
  final String labelVi;

  const IssueLinkType(this.value, this.labelEn, this.labelVi);

  static IssueLinkType fromString(String? raw) {
    if (raw == null) return IssueLinkType.relatesTo;
    return IssueLinkType.values.firstWhere(
      (e) => e.value == raw.toLowerCase(),
      orElse: () => IssueLinkType.relatesTo,
    );
  }
}

/// Compact representation of a parent or linked issue (`IssueHierarchySummary`).
class IssueParentSummary extends Equatable {
  final String id;
  final String projectId;
  final int issueNumber;
  final String title;
  final IssueType type;
  final IssueStatus status;
  final IssuePriority priority;

  const IssueParentSummary({
    required this.id,
    required this.projectId,
    required this.issueNumber,
    required this.title,
    this.type = IssueType.task,
    this.status = IssueStatus.todo,
    this.priority = IssuePriority.medium,
  });

  String formattedKey(String projectKey) => '${projectKey.toUpperCase()}-$issueNumber';

  factory IssueParentSummary.fromJson(Map<String, dynamic> json) {
    return IssueParentSummary(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      issueNumber: (json['issue_number'] as int?) ?? 0,
      title: (json['title'] as String?) ?? '',
      type: IssueType.fromString(json['type'] as String?),
      status: IssueStatus.fromString(json['status'] as String?),
      priority: IssuePriority.fromString(json['priority'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'project_id': projectId,
        'issue_number': issueNumber,
        'title': title,
        'type': type.value,
        'status': status.value,
        'priority': priority.value,
      };

  @override
  List<Object?> get props => [id, projectId, issueNumber, title, type, status, priority];
}

/// Discussion comment on an issue (`IssueCommentResponse`).
class IssueCommentModel extends Equatable {
  final String id;
  final String issueId;
  final String authorId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
  final UserModel? author;

  const IssueCommentModel({
    required this.id,
    required this.issueId,
    required this.authorId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.author,
  });

  String get timeAgo {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }

  factory IssueCommentModel.fromJson(Map<String, dynamic> json) {
    return IssueCommentModel(
      id: json['id'] as String,
      issueId: (json['issue_id'] as String?) ?? '',
      authorId: (json['author_id'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : DateTime.now(),
      author: json['author'] != null
          ? UserModel.fromJson(json['author'] as Map<String, dynamic>)
          : null,
    );
  }

  @override
  List<Object?> get props => [id, issueId, authorId, body, createdAt, updatedAt, author];
}

/// Internal or external link attached to an issue (`IssueLinkResponse`).
class IssueLinkModel extends Equatable {
  final String id;
  final String issueId;
  final String? targetIssueId;
  final IssueLinkType linkType;
  final String? url;
  final String? title;
  final String createdBy;
  final DateTime createdAt;
  final IssueParentSummary? targetIssue;

  const IssueLinkModel({
    required this.id,
    required this.issueId,
    this.targetIssueId,
    required this.linkType,
    this.url,
    this.title,
    required this.createdBy,
    required this.createdAt,
    this.targetIssue,
  });

  bool get isExternal => linkType == IssueLinkType.external;

  factory IssueLinkModel.fromJson(Map<String, dynamic> json) {
    return IssueLinkModel(
      id: json['id'] as String,
      issueId: (json['issue_id'] as String?) ?? '',
      targetIssueId: json['target_issue_id'] as String?,
      linkType: IssueLinkType.fromString(json['link_type'] as String?),
      url: json['url'] as String?,
      title: json['title'] as String?,
      createdBy: (json['created_by'] as String?) ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      targetIssue: json['target_issue'] != null
          ? IssueParentSummary.fromJson(json['target_issue'] as Map<String, dynamic>)
          : null,
    );
  }

  @override
  List<Object?> get props =>
      [id, issueId, targetIssueId, linkType, url, title, createdBy, createdAt, targetIssue];
}

/// Attachment metadata & URL associated with an issue (`IssueAttachmentResponse`).
class IssueAttachmentModel extends Equatable {
  final String id;
  final String issueId;
  final String uploadedBy;
  final String fileName;
  final String fileUrl;
  final String? mimeType;
  final int? fileSize;
  final DateTime createdAt;
  final UserModel? uploader;

  const IssueAttachmentModel({
    required this.id,
    required this.issueId,
    required this.uploadedBy,
    required this.fileName,
    required this.fileUrl,
    this.mimeType,
    this.fileSize,
    required this.createdAt,
    this.uploader,
  });

  String? get formattedSize {
    final bytes = fileSize;
    if (bytes == null) return null;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory IssueAttachmentModel.fromJson(Map<String, dynamic> json) {
    return IssueAttachmentModel(
      id: json['id'] as String,
      issueId: (json['issue_id'] as String?) ?? '',
      uploadedBy: (json['uploaded_by'] as String?) ?? '',
      fileName: (json['file_name'] as String?) ?? '',
      fileUrl: (json['file_url'] as String?) ?? '',
      mimeType: json['mime_type'] as String?,
      fileSize: json['file_size'] as int?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      uploader: json['uploader'] != null
          ? UserModel.fromJson(json['uploader'] as Map<String, dynamic>)
          : null,
    );
  }

  @override
  List<Object?> get props =>
      [id, issueId, uploadedBy, fileName, fileUrl, mimeType, fileSize, createdAt, uploader];
}
