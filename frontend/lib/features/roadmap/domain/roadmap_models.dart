import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/auth/domain/user_model.dart';

enum InitiativeStatus {
  planned('planned', 'Planned'),
  inProgress('in_progress', 'In Progress'),
  completed('completed', 'Completed'),
  onHold('on_hold', 'On Hold'),
  canceled('canceled', 'Canceled');

  final String value;
  final String label;

  const InitiativeStatus(this.value, this.label);

  static InitiativeStatus fromString(String? raw) {
    final norm = (raw ?? '').toLowerCase();
    return InitiativeStatus.values.firstWhere(
      (s) => s.value == norm,
      orElse: () => InitiativeStatus.planned,
    );
  }

  Color colorFor(bool isDark) {
    switch (this) {
      case InitiativeStatus.planned:
        return AppColors.textMutedFor(isDark);
      case InitiativeStatus.inProgress:
        return AppColors.accentFor(isDark);
      case InitiativeStatus.completed:
        return AppColors.successFor(isDark);
      case InitiativeStatus.onHold:
        return AppColors.warningFor(isDark);
      case InitiativeStatus.canceled:
        return AppColors.errorFor(isDark);
    }
  }
}

enum MilestoneStatus {
  planned('planned', 'Planned'),
  reached('reached', 'Reached'),
  missed('missed', 'Missed');

  final String value;
  final String label;

  const MilestoneStatus(this.value, this.label);

  static MilestoneStatus fromString(String? raw) {
    final norm = (raw ?? '').toLowerCase();
    return MilestoneStatus.values.firstWhere(
      (s) => s.value == norm,
      orElse: () => MilestoneStatus.planned,
    );
  }

  Color colorFor(bool isDark) {
    switch (this) {
      case MilestoneStatus.planned:
        return AppColors.accentFor(isDark);
      case MilestoneStatus.reached:
        return AppColors.successFor(isDark);
      case MilestoneStatus.missed:
        return AppColors.errorFor(isDark);
    }
  }
}

class ChildIssueNodeModel extends Equatable {
  final String id;
  final String projectId;
  final int issueNumber;
  final String title;
  final IssueType type;
  final IssueStatus status;
  final IssuePriority priority;
  final double? estimate;
  final String? assigneeId;
  final UserModel? assignee;
  final DateTime? startDate;
  final DateTime? endDate;

  const ChildIssueNodeModel({
    required this.id,
    required this.projectId,
    required this.issueNumber,
    required this.title,
    required this.type,
    required this.status,
    required this.priority,
    this.estimate,
    this.assigneeId,
    this.assignee,
    this.startDate,
    this.endDate,
  });

  factory ChildIssueNodeModel.fromJson(Map<String, dynamic> json) {
    return ChildIssueNodeModel(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      issueNumber: (json['issue_number'] as int?) ?? 0,
      title: (json['title'] as String?) ?? '',
      type: IssueType.fromString(json['type'] as String?),
      status: IssueStatus.fromString(json['status'] as String?),
      priority: IssuePriority.fromString(json['priority'] as String?),
      estimate: json['estimate'] != null ? (json['estimate'] as num).toDouble() : null,
      assigneeId: json['assignee_id'] as String?,
      assignee: json['assignee'] != null
          ? UserModel.fromJson(json['assignee'] as Map<String, dynamic>)
          : null,
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'] as String)
          : null,
      endDate:
          json['end_date'] != null ? DateTime.tryParse(json['end_date'] as String) : null,
    );
  }

  ChildIssueNodeModel copyWith({IssueStatus? status}) {
    return ChildIssueNodeModel(
      id: id,
      projectId: projectId,
      issueNumber: issueNumber,
      title: title,
      type: type,
      status: status ?? this.status,
      priority: priority,
      estimate: estimate,
      assigneeId: assigneeId,
      assignee: assignee,
      startDate: startDate,
      endDate: endDate,
    );
  }

  @override
  List<Object?> get props => [
        id,
        projectId,
        issueNumber,
        title,
        type,
        status,
        priority,
        estimate,
        assigneeId,
        assignee,
        startDate,
        endDate,
      ];
}

class EpicTreeModel extends Equatable {
  final String id;
  final String projectId;
  final int issueNumber;
  final String title;
  final String? description;
  final IssueStatus status;
  final IssuePriority priority;
  final String? initiativeId;
  final String? assigneeId;
  final UserModel? assignee;
  final DateTime? startDate;
  final DateTime? endDate;
  final int totalIssues;
  final int completedIssues;
  final double totalStoryPoints;
  final double completedStoryPoints;
  final double progressPercentage;
  final List<ChildIssueNodeModel> children;

  const EpicTreeModel({
    required this.id,
    required this.projectId,
    required this.issueNumber,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.initiativeId,
    this.assigneeId,
    this.assignee,
    this.startDate,
    this.endDate,
    this.totalIssues = 0,
    this.completedIssues = 0,
    this.totalStoryPoints = 0.0,
    this.completedStoryPoints = 0.0,
    this.progressPercentage = 0.0,
    this.children = const [],
  });

  factory EpicTreeModel.fromJson(Map<String, dynamic> json) {
    final rawChildren = (json['children'] as List?) ?? const [];
    return EpicTreeModel(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      issueNumber: (json['issue_number'] as int?) ?? 0,
      title: (json['title'] as String?) ?? '',
      description: json['description'] as String?,
      status: IssueStatus.fromString(json['status'] as String?),
      priority: IssuePriority.fromString(json['priority'] as String?),
      initiativeId: json['initiative_id'] as String?,
      assigneeId: json['assignee_id'] as String?,
      assignee: json['assignee'] != null
          ? UserModel.fromJson(json['assignee'] as Map<String, dynamic>)
          : null,
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'] as String)
          : null,
      endDate:
          json['end_date'] != null ? DateTime.tryParse(json['end_date'] as String) : null,
      totalIssues: (json['total_issues'] as int?) ?? 0,
      completedIssues: (json['completed_issues'] as int?) ?? 0,
      totalStoryPoints: ((json['total_story_points'] as num?) ?? 0).toDouble(),
      completedStoryPoints: ((json['completed_story_points'] as num?) ?? 0).toDouble(),
      progressPercentage: ((json['progress_percentage'] as num?) ?? 0).toDouble(),
      children: rawChildren
          .map((e) => ChildIssueNodeModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  EpicTreeModel copyWith({
    DateTime? startDate,
    DateTime? endDate,
    String? initiativeId,
    bool clearInitiative = false,
    List<ChildIssueNodeModel>? children,
    int? totalIssues,
    int? completedIssues,
    double? progressPercentage,
  }) {
    return EpicTreeModel(
      id: id,
      projectId: projectId,
      issueNumber: issueNumber,
      title: title,
      description: description,
      status: status,
      priority: priority,
      initiativeId: clearInitiative ? null : (initiativeId ?? this.initiativeId),
      assigneeId: assigneeId,
      assignee: assignee,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      totalIssues: totalIssues ?? this.totalIssues,
      completedIssues: completedIssues ?? this.completedIssues,
      totalStoryPoints: totalStoryPoints,
      completedStoryPoints: completedStoryPoints,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      children: children ?? this.children,
    );
  }

  @override
  List<Object?> get props => [
        id,
        projectId,
        issueNumber,
        title,
        status,
        priority,
        initiativeId,
        startDate,
        endDate,
        totalIssues,
        completedIssues,
        progressPercentage,
        children,
      ];
}

class InitiativeTreeModel extends Equatable {
  final String id;
  final String projectId;
  final String? ownerId;
  final String name;
  final String? description;
  final InitiativeStatus status;
  final String? color;
  final DateTime? startDate;
  final DateTime? targetDate;
  final UserModel? owner;
  final int totalIssues;
  final int completedIssues;
  final double totalStoryPoints;
  final double completedStoryPoints;
  final double progressPercentage;
  final List<EpicTreeModel> epics;

  const InitiativeTreeModel({
    required this.id,
    required this.projectId,
    this.ownerId,
    required this.name,
    this.description,
    this.status = InitiativeStatus.planned,
    this.color,
    this.startDate,
    this.targetDate,
    this.owner,
    this.totalIssues = 0,
    this.completedIssues = 0,
    this.totalStoryPoints = 0.0,
    this.completedStoryPoints = 0.0,
    this.progressPercentage = 0.0,
    this.epics = const [],
  });

  factory InitiativeTreeModel.fromJson(Map<String, dynamic> json) {
    final rawEpics = (json['epics'] as List?) ?? const [];
    return InitiativeTreeModel(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      ownerId: json['owner_id'] as String?,
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
      status: InitiativeStatus.fromString(json['status'] as String?),
      color: json['color'] as String?,
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'] as String)
          : null,
      targetDate: json['target_date'] != null
          ? DateTime.tryParse(json['target_date'] as String)
          : null,
      owner: json['owner'] != null
          ? UserModel.fromJson(json['owner'] as Map<String, dynamic>)
          : null,
      totalIssues: (json['total_issues'] as int?) ?? 0,
      completedIssues: (json['completed_issues'] as int?) ?? 0,
      totalStoryPoints: ((json['total_story_points'] as num?) ?? 0).toDouble(),
      completedStoryPoints: ((json['completed_story_points'] as num?) ?? 0).toDouble(),
      progressPercentage: ((json['progress_percentage'] as num?) ?? 0).toDouble(),
      epics: rawEpics
          .map((e) => EpicTreeModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  InitiativeTreeModel copyWith({
    List<EpicTreeModel>? epics,
    int? totalIssues,
    int? completedIssues,
    double? progressPercentage,
  }) {
    return InitiativeTreeModel(
      id: id,
      projectId: projectId,
      ownerId: ownerId,
      name: name,
      description: description,
      status: status,
      color: color,
      startDate: startDate,
      targetDate: targetDate,
      owner: owner,
      totalIssues: totalIssues ?? this.totalIssues,
      completedIssues: completedIssues ?? this.completedIssues,
      totalStoryPoints: totalStoryPoints,
      completedStoryPoints: completedStoryPoints,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      epics: epics ?? this.epics,
    );
  }

  @override
  List<Object?> get props => [
        id,
        projectId,
        name,
        status,
        startDate,
        targetDate,
        totalIssues,
        completedIssues,
        progressPercentage,
        epics,
      ];
}

class InitiativesHierarchyModel extends Equatable {
  final String projectId;
  final String projectKey;
  final List<InitiativeTreeModel> initiatives;
  final List<EpicTreeModel> unassignedEpics;

  const InitiativesHierarchyModel({
    required this.projectId,
    required this.projectKey,
    this.initiatives = const [],
    this.unassignedEpics = const [],
  });

  factory InitiativesHierarchyModel.fromJson(Map<String, dynamic> json) {
    final rawInits = (json['initiatives'] as List?) ?? const [];
    final rawEpics = (json['unassigned_epics'] as List?) ?? const [];
    return InitiativesHierarchyModel(
      projectId: (json['project_id'] as String?) ?? '',
      projectKey: (json['project_key'] as String?) ?? 'OVS',
      initiatives: rawInits
          .map((e) => InitiativeTreeModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      unassignedEpics: rawEpics
          .map((e) => EpicTreeModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isEmpty => initiatives.isEmpty && unassignedEpics.isEmpty;

  @override
  List<Object?> get props => [projectId, projectKey, initiatives, unassignedEpics];
}

class MilestoneModel extends Equatable {
  final String id;
  final String projectId;
  final String? epicId;
  final String name;
  final String? description;
  final DateTime targetDate;
  final MilestoneStatus status;

  const MilestoneModel({
    required this.id,
    required this.projectId,
    this.epicId,
    required this.name,
    this.description,
    required this.targetDate,
    this.status = MilestoneStatus.planned,
  });

  factory MilestoneModel.fromJson(Map<String, dynamic> json) {
    return MilestoneModel(
      id: json['id'] as String,
      projectId: (json['project_id'] as String?) ?? '',
      epicId: json['epic_id'] as String?,
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
      targetDate: DateTime.tryParse((json['target_date'] as String?) ?? '') ??
          DateTime.now(),
      status: MilestoneStatus.fromString(json['status'] as String?),
    );
  }

  MilestoneModel copyWith({
    String? name,
    String? description,
    DateTime? targetDate,
    MilestoneStatus? status,
  }) {
    return MilestoneModel(
      id: id,
      projectId: projectId,
      epicId: epicId,
      name: name ?? this.name,
      description: description ?? this.description,
      targetDate: targetDate ?? this.targetDate,
      status: status ?? this.status,
    );
  }

  @override
  List<Object?> get props => [id, projectId, epicId, name, description, targetDate, status];
}

class RoadmapSprintBandModel extends Equatable {
  final String id;
  final String name;
  final SprintStatus status;
  final DateTime? startDate;
  final DateTime? endDate;

  const RoadmapSprintBandModel({
    required this.id,
    required this.name,
    required this.status,
    this.startDate,
    this.endDate,
  });

  factory RoadmapSprintBandModel.fromJson(Map<String, dynamic> json) {
    return RoadmapSprintBandModel(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      status: SprintStatus.fromString(json['status'] as String?),
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'] as String)
          : null,
      endDate:
          json['end_date'] != null ? DateTime.tryParse(json['end_date'] as String) : null,
    );
  }

  @override
  List<Object?> get props => [id, name, status, startDate, endDate];
}

class RoadmapDataModel extends Equatable {
  final String projectId;
  final String projectKey;
  final List<EpicTreeModel> epics;
  final List<MilestoneModel> milestones;
  final List<RoadmapSprintBandModel> sprints;

  const RoadmapDataModel({
    required this.projectId,
    required this.projectKey,
    this.epics = const [],
    this.milestones = const [],
    this.sprints = const [],
  });

  factory RoadmapDataModel.fromJson(Map<String, dynamic> json) {
    return RoadmapDataModel(
      projectId: (json['project_id'] as String?) ?? '',
      projectKey: (json['project_key'] as String?) ?? 'OVS',
      epics: ((json['epics'] as List?) ?? const [])
          .map((e) => EpicTreeModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      milestones: ((json['milestones'] as List?) ?? const [])
          .map((e) => MilestoneModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      sprints: ((json['sprints'] as List?) ?? const [])
          .map((e) => RoadmapSprintBandModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isEmpty => epics.isEmpty && milestones.isEmpty;

  @override
  List<Object?> get props => [projectId, projectKey, epics, milestones, sprints];
}
