import 'package:equatable/equatable.dart';
import 'package:frontend/core/enums/app_enums.dart';

enum AiWorkspaceMode { copilot, triage, audit }

class AiStatusModel extends Equatable {
  final bool enabled;
  final String providerMode; // 'llm' | 'fallback'
  final String model;
  final String providerHost;
  final bool reachable;
  final String? activeSprintName;
  final int openIssuesCount;
  final int blockerCount;
  final int staleCount;
  final int unestimatedBacklogCount;

  const AiStatusModel({
    required this.enabled,
    required this.providerMode,
    required this.model,
    required this.providerHost,
    required this.reachable,
    this.activeSprintName,
    this.openIssuesCount = 0,
    this.blockerCount = 0,
    this.staleCount = 0,
    this.unestimatedBacklogCount = 0,
  });

  bool get isLlmLive => enabled && reachable && providerMode == 'llm';

  factory AiStatusModel.fromJson(Map<String, dynamic> json) {
    return AiStatusModel(
      enabled: json['enabled'] as bool? ?? false,
      providerMode: json['provider_mode'] as String? ?? 'fallback',
      model: json['model'] as String? ?? 'llama3.2',
      providerHost: json['provider_host'] as String? ?? 'localhost:11434',
      reachable: json['reachable'] as bool? ?? false,
      activeSprintName: json['active_sprint_name'] as String?,
      openIssuesCount: (json['open_issues_count'] as num?)?.toInt() ?? 0,
      blockerCount: (json['blocker_count'] as num?)?.toInt() ?? 0,
      staleCount: (json['stale_count'] as num?)?.toInt() ?? 0,
      unestimatedBacklogCount: (json['unestimated_backlog_count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        enabled,
        providerMode,
        model,
        providerHost,
        reachable,
        activeSprintName,
        openIssuesCount,
        blockerCount,
        staleCount,
        unestimatedBacklogCount,
      ];
}

class AiReferencedIssue extends Equatable {
  final String id;
  final String issueKey;
  final String title;
  final IssueStatus status;
  final IssuePriority priority;

  const AiReferencedIssue({
    required this.id,
    required this.issueKey,
    required this.title,
    required this.status,
    required this.priority,
  });

  factory AiReferencedIssue.fromJson(Map<String, dynamic> json) {
    return AiReferencedIssue(
      id: json['id']?.toString() ?? '',
      issueKey: json['issue_key'] as String? ?? '',
      title: json['title'] as String? ?? '',
      status: IssueStatus.fromString(json['status'] as String?),
      priority: IssuePriority.fromString(json['priority'] as String?),
    );
  }

  @override
  List<Object?> get props => [id, issueKey, title, status, priority];
}

class AiChatMessage extends Equatable {
  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final List<AiReferencedIssue> referencedIssues;
  final String? mode; // 'llm' | 'fallback'
  final String? model;
  final String? fallbackReason;
  final DateTime timestamp;

  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.referencedIssues = const [],
    this.mode,
    this.model,
    this.fallbackReason,
    required this.timestamp,
  });

  bool get isUser => role == 'user';

  @override
  List<Object?> get props => [
        id,
        role,
        content,
        referencedIssues,
        mode,
        model,
        fallbackReason,
        timestamp,
      ];
}

class AiChatResponseModel extends Equatable {
  final String reply;
  final List<AiReferencedIssue> referencedIssues;
  final String mode;
  final String? model;
  final String? fallbackReason;

  const AiChatResponseModel({
    required this.reply,
    this.referencedIssues = const [],
    required this.mode,
    this.model,
    this.fallbackReason,
  });

  factory AiChatResponseModel.fromJson(Map<String, dynamic> json) {
    final refsRaw = json['referenced_issues'] as List<dynamic>? ?? const [];
    return AiChatResponseModel(
      reply: json['reply'] as String? ?? '',
      referencedIssues: refsRaw
          .whereType<Map<String, dynamic>>()
          .map(AiReferencedIssue.fromJson)
          .toList(),
      mode: json['mode'] as String? ?? 'fallback',
      model: json['model'] as String?,
      fallbackReason: json['fallback_reason'] as String?,
    );
  }

  @override
  List<Object?> get props => [reply, referencedIssues, mode, model, fallbackReason];
}

class AiIssueProposal extends Equatable {
  final String localId;
  final String title;
  final String description;
  final IssueType type;
  final IssuePriority priority;
  final String? label;
  final double? estimate;
  final String? sprintId;
  final String? rationale;
  final bool isSubmitting;
  final String? createdIssueId;
  final String? createdIssueKey;

  const AiIssueProposal({
    required this.localId,
    required this.title,
    required this.description,
    this.type = IssueType.task,
    this.priority = IssuePriority.medium,
    this.label,
    this.estimate,
    this.sprintId,
    this.rationale,
    this.isSubmitting = false,
    this.createdIssueId,
    this.createdIssueKey,
  });

  bool get isCreated => createdIssueId != null;

  factory AiIssueProposal.fromJson(Map<String, dynamic> json, {required String localId}) {
    final rawType = IssueType.fromString(json['type'] as String?);
    final safeType = rawType == IssueType.subtask ? IssueType.task : rawType;
    return AiIssueProposal(
      localId: localId,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      type: safeType,
      priority: IssuePriority.fromString(json['priority'] as String?),
      label: json['label'] as String?,
      estimate: (json['estimate'] as num?)?.toDouble(),
      sprintId: json['sprint_id']?.toString(),
      rationale: json['rationale'] as String?,
    );
  }

  AiIssueProposal copyWith({
    String? title,
    String? description,
    IssueType? type,
    IssuePriority? priority,
    String? label,
    bool clearLabel = false,
    double? estimate,
    bool clearEstimate = false,
    String? sprintId,
    bool clearSprint = false,
    String? rationale,
    bool? isSubmitting,
    String? createdIssueId,
    String? createdIssueKey,
  }) {
    return AiIssueProposal(
      localId: localId,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      priority: priority ?? this.priority,
      label: clearLabel ? null : (label ?? this.label),
      estimate: clearEstimate ? null : (estimate ?? this.estimate),
      sprintId: clearSprint ? null : (sprintId ?? this.sprintId),
      rationale: rationale ?? this.rationale,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      createdIssueId: createdIssueId ?? this.createdIssueId,
      createdIssueKey: createdIssueKey ?? this.createdIssueKey,
    );
  }

  @override
  List<Object?> get props => [
        localId,
        title,
        description,
        type,
        priority,
        label,
        estimate,
        sprintId,
        rationale,
        isSubmitting,
        createdIssueId,
        createdIssueKey,
      ];
}

class AiTriageResponseModel extends Equatable {
  final String summary;
  final List<AiIssueProposal> proposals;
  final String mode;
  final String? model;
  final String? fallbackReason;

  const AiTriageResponseModel({
    required this.summary,
    this.proposals = const [],
    required this.mode,
    this.model,
    this.fallbackReason,
  });

  factory AiTriageResponseModel.fromJson(Map<String, dynamic> json) {
    final rawList = json['proposals'] as List<dynamic>? ?? const [];
    final nowMs = DateTime.now().microsecondsSinceEpoch;
    final proposals = <AiIssueProposal>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is Map<String, dynamic>) {
        proposals.add(AiIssueProposal.fromJson(item, localId: 'prop_${nowMs}_$i'));
      }
    }
    return AiTriageResponseModel(
      summary: json['summary'] as String? ?? '',
      proposals: proposals,
      mode: json['mode'] as String? ?? 'fallback',
      model: json['model'] as String?,
      fallbackReason: json['fallback_reason'] as String?,
    );
  }

  @override
  List<Object?> get props => [summary, proposals, mode, model, fallbackReason];
}

class AiBacklogAuditSuggestion extends Equatable {
  final String issueId;
  final String issueKey;
  final String title;
  final String? currentDescription;
  final IssuePriority currentPriority;
  final double? currentEstimate;
  final String? currentLabel;
  final List<String> gaps;
  final String? suggestedDescription;
  final double? suggestedEstimate;
  final IssuePriority? suggestedPriority;
  final String? suggestedLabel;
  final String? rationale;
  final bool isApplying;
  final bool isApplied;

  const AiBacklogAuditSuggestion({
    required this.issueId,
    required this.issueKey,
    required this.title,
    this.currentDescription,
    required this.currentPriority,
    this.currentEstimate,
    this.currentLabel,
    this.gaps = const [],
    this.suggestedDescription,
    this.suggestedEstimate,
    this.suggestedPriority,
    this.suggestedLabel,
    this.rationale,
    this.isApplying = false,
    this.isApplied = false,
  });

  factory AiBacklogAuditSuggestion.fromJson(Map<String, dynamic> json) {
    final rawPriority = json['suggested_priority'] as String?;
    return AiBacklogAuditSuggestion(
      issueId: json['issue_id']?.toString() ?? '',
      issueKey: json['issue_key'] as String? ?? '',
      title: json['title'] as String? ?? '',
      currentDescription: json['current_description'] as String?,
      currentPriority: IssuePriority.fromString(json['current_priority'] as String?),
      currentEstimate: (json['current_estimate'] as num?)?.toDouble(),
      currentLabel: json['current_label'] as String?,
      gaps: (json['gaps'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
      suggestedDescription: json['suggested_description'] as String?,
      suggestedEstimate: (json['suggested_estimate'] as num?)?.toDouble(),
      suggestedPriority: rawPriority != null ? IssuePriority.fromString(rawPriority) : null,
      suggestedLabel: json['suggested_label'] as String?,
      rationale: json['rationale'] as String?,
    );
  }

  AiBacklogAuditSuggestion copyWith({
    String? suggestedDescription,
    bool clearSuggestedDescription = false,
    double? suggestedEstimate,
    bool clearSuggestedEstimate = false,
    IssuePriority? suggestedPriority,
    bool clearSuggestedPriority = false,
    String? suggestedLabel,
    bool clearSuggestedLabel = false,
    bool? isApplying,
    bool? isApplied,
  }) {
    return AiBacklogAuditSuggestion(
      issueId: issueId,
      issueKey: issueKey,
      title: title,
      currentDescription: currentDescription,
      currentPriority: currentPriority,
      currentEstimate: currentEstimate,
      currentLabel: currentLabel,
      gaps: gaps,
      suggestedDescription: clearSuggestedDescription
          ? null
          : (suggestedDescription ?? this.suggestedDescription),
      suggestedEstimate:
          clearSuggestedEstimate ? null : (suggestedEstimate ?? this.suggestedEstimate),
      suggestedPriority:
          clearSuggestedPriority ? null : (suggestedPriority ?? this.suggestedPriority),
      suggestedLabel: clearSuggestedLabel ? null : (suggestedLabel ?? this.suggestedLabel),
      rationale: rationale,
      isApplying: isApplying ?? this.isApplying,
      isApplied: isApplied ?? this.isApplied,
    );
  }

  @override
  List<Object?> get props => [
        issueId,
        issueKey,
        title,
        currentDescription,
        currentPriority,
        currentEstimate,
        currentLabel,
        gaps,
        suggestedDescription,
        suggestedEstimate,
        suggestedPriority,
        suggestedLabel,
        rationale,
        isApplying,
        isApplied,
      ];
}

class AiBacklogAuditResponseModel extends Equatable {
  final String summary;
  final int auditedCount;
  final List<AiBacklogAuditSuggestion> suggestions;
  final String mode;
  final String? model;
  final String? fallbackReason;

  const AiBacklogAuditResponseModel({
    required this.summary,
    this.auditedCount = 0,
    this.suggestions = const [],
    required this.mode,
    this.model,
    this.fallbackReason,
  });

  factory AiBacklogAuditResponseModel.fromJson(Map<String, dynamic> json) {
    final rawList = json['suggestions'] as List<dynamic>? ?? const [];
    return AiBacklogAuditResponseModel(
      summary: json['summary'] as String? ?? '',
      auditedCount: (json['audited_count'] as num?)?.toInt() ?? 0,
      suggestions: rawList
          .whereType<Map<String, dynamic>>()
          .map(AiBacklogAuditSuggestion.fromJson)
          .toList(),
      mode: json['mode'] as String? ?? 'fallback',
      model: json['model'] as String?,
      fallbackReason: json['fallback_reason'] as String?,
    );
  }

  @override
  List<Object?> get props => [summary, auditedCount, suggestions, mode, model, fallbackReason];
}
