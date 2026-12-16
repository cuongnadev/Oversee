import 'package:equatable/equatable.dart';
import 'package:frontend/core/enums/app_enums.dart';

enum AutoScheduleMode {
  unscheduledOnly('unscheduled_only', 'Unscheduled tasks only'),
  rescheduleIncomplete('reschedule_incomplete', 'Reschedule all incomplete');

  final String apiValue;
  final String label;

  const AutoScheduleMode(this.apiValue, this.label);

  static AutoScheduleMode fromString(String? value) {
    switch (value) {
      case 'reschedule_incomplete':
        return AutoScheduleMode.rescheduleIncomplete;
      case 'unscheduled_only':
      default:
        return AutoScheduleMode.unscheduledOnly;
    }
  }
}

class AutoScheduleChange extends Equatable {
  final String issueId;
  final String issueKey;
  final String title;
  final IssuePriority priority;
  final double estimatedHours;
  final String? assigneeId;
  final String? assigneeName;
  final DateTime? oldStartDate;
  final DateTime? oldEndDate;
  final DateTime newStartDate;
  final DateTime newEndDate;

  const AutoScheduleChange({
    required this.issueId,
    required this.issueKey,
    required this.title,
    required this.priority,
    required this.estimatedHours,
    this.assigneeId,
    this.assigneeName,
    this.oldStartDate,
    this.oldEndDate,
    required this.newStartDate,
    required this.newEndDate,
  });

  factory AutoScheduleChange.fromJson(Map<String, dynamic> json) {
    return AutoScheduleChange(
      issueId: json['issue_id'] as String,
      issueKey: (json['issue_key'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      priority: IssuePriority.fromString(json['priority'] as String?),
      estimatedHours: (json['estimated_hours'] as num?)?.toDouble() ?? 4.0,
      assigneeId: json['assignee_id'] as String?,
      assigneeName: json['assignee_name'] as String?,
      oldStartDate: json['old_start_date'] != null
          ? DateTime.tryParse(json['old_start_date'] as String)
          : null,
      oldEndDate: json['old_end_date'] != null
          ? DateTime.tryParse(json['old_end_date'] as String)
          : null,
      newStartDate: DateTime.parse(json['new_start_date'] as String),
      newEndDate: DateTime.parse(json['new_end_date'] as String),
    );
  }

  Map<String, dynamic> toApplyJson() {
    return {
      'issue_id': issueId,
      'start_date': newStartDate.toUtc().toIso8601String(),
      'end_date': newEndDate.toUtc().toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        issueId,
        issueKey,
        title,
        priority,
        estimatedHours,
        assigneeId,
        assigneeName,
        oldStartDate,
        oldEndDate,
        newStartDate,
        newEndDate,
      ];
}

class CircularDependencyWarningModel extends Equatable {
  final List<String> issueIds;
  final List<String> issueKeys;
  final String message;

  const CircularDependencyWarningModel({
    required this.issueIds,
    required this.issueKeys,
    required this.message,
  });

  factory CircularDependencyWarningModel.fromJson(Map<String, dynamic> json) {
    return CircularDependencyWarningModel(
      issueIds: (json['issue_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      issueKeys: (json['issue_keys'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      message: (json['message'] as String?) ?? '',
    );
  }

  @override
  List<Object?> get props => [issueIds, issueKeys, message];
}

class AutoSchedulePreviewResult extends Equatable {
  final AutoScheduleMode mode;
  final DateTime anchorDate;
  final List<AutoScheduleChange> changes;
  final int skippedCount;
  final List<CircularDependencyWarningModel> circularDependencies;

  const AutoSchedulePreviewResult({
    required this.mode,
    required this.anchorDate,
    required this.changes,
    required this.skippedCount,
    required this.circularDependencies,
  });

  factory AutoSchedulePreviewResult.fromJson(Map<String, dynamic> json) {
    final anchorRaw = json['anchor_date'] as String;
    final parts = anchorRaw.split('-');
    final anchor = parts.length == 3
        ? DateTime.utc(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          )
        : DateTime.parse(anchorRaw).toUtc();

    return AutoSchedulePreviewResult(
      mode: AutoScheduleMode.fromString(json['mode'] as String?),
      anchorDate: anchor,
      changes: (json['changes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AutoScheduleChange.fromJson)
          .toList(),
      skippedCount: (json['skipped_count'] as int?) ?? 0,
      circularDependencies:
          (json['circular_dependencies'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(CircularDependencyWarningModel.fromJson)
              .toList(),
    );
  }

  @override
  List<Object?> get props => [
        mode,
        anchorDate,
        changes,
        skippedCount,
        circularDependencies,
      ];
}

class AutoScheduleApplyResult extends Equatable {
  final int updatedCount;
  final List<String> updatedIssueIds;

  const AutoScheduleApplyResult({
    required this.updatedCount,
    required this.updatedIssueIds,
  });

  factory AutoScheduleApplyResult.fromJson(Map<String, dynamic> json) {
    return AutoScheduleApplyResult(
      updatedCount: (json['updated_count'] as int?) ?? 0,
      updatedIssueIds: (json['updated_issue_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  @override
  List<Object?> get props => [updatedCount, updatedIssueIds];
}
