import 'package:equatable/equatable.dart';

class ReportSummaryModel extends Equatable {
  final int totalIssues;
  final int completedIssues;
  final double completionRate;
  final double avgVelocity;
  final double activeStoryPoints;
  final int overdueIssues;

  const ReportSummaryModel({
    this.totalIssues = 0,
    this.completedIssues = 0,
    this.completionRate = 0.0,
    this.avgVelocity = 0.0,
    this.activeStoryPoints = 0.0,
    this.overdueIssues = 0,
  });

  factory ReportSummaryModel.fromJson(Map<String, dynamic> json) {
    return ReportSummaryModel(
      totalIssues: (json['total_issues'] as int?) ?? 0,
      completedIssues: (json['completed_issues'] as int?) ?? 0,
      completionRate: ((json['completion_rate'] as num?) ?? 0).toDouble(),
      avgVelocity: ((json['avg_velocity'] as num?) ?? 0).toDouble(),
      activeStoryPoints: ((json['active_story_points'] as num?) ?? 0).toDouble(),
      overdueIssues: (json['overdue_issues'] as int?) ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        totalIssues,
        completedIssues,
        completionRate,
        avgVelocity,
        activeStoryPoints,
        overdueIssues,
      ];
}

class BurndownPointModel extends Equatable {
  final String date;
  final double idealRemaining;
  final double? actualRemaining;

  const BurndownPointModel({
    required this.date,
    required this.idealRemaining,
    this.actualRemaining,
  });

  factory BurndownPointModel.fromJson(Map<String, dynamic> json) {
    return BurndownPointModel(
      date: (json['date'] as String?) ?? '',
      idealRemaining: ((json['ideal_remaining'] as num?) ?? 0).toDouble(),
      actualRemaining: json['actual_remaining'] != null
          ? (json['actual_remaining'] as num).toDouble()
          : null,
    );
  }

  @override
  List<Object?> get props => [date, idealRemaining, actualRemaining];
}

class BurnupPointModel extends Equatable {
  final String date;
  final double totalScope;
  final double completedScope;

  const BurnupPointModel({
    required this.date,
    required this.totalScope,
    required this.completedScope,
  });

  factory BurnupPointModel.fromJson(Map<String, dynamic> json) {
    return BurnupPointModel(
      date: (json['date'] as String?) ?? '',
      totalScope: ((json['total_scope'] as num?) ?? 0).toDouble(),
      completedScope: ((json['completed_scope'] as num?) ?? 0).toDouble(),
    );
  }

  @override
  List<Object?> get props => [date, totalScope, completedScope];
}

class VelocitySprintModel extends Equatable {
  final String sprintId;
  final String sprintName;
  final String status;
  final double committedPoints;
  final double completedPoints;
  final int committedIssues;
  final int completedIssues;

  const VelocitySprintModel({
    required this.sprintId,
    required this.sprintName,
    required this.status,
    this.committedPoints = 0.0,
    this.completedPoints = 0.0,
    this.committedIssues = 0,
    this.completedIssues = 0,
  });

  factory VelocitySprintModel.fromJson(Map<String, dynamic> json) {
    return VelocitySprintModel(
      sprintId: (json['sprint_id'] as String?) ?? '',
      sprintName: (json['sprint_name'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'planned',
      committedPoints: ((json['committed_points'] as num?) ?? 0).toDouble(),
      completedPoints: ((json['completed_points'] as num?) ?? 0).toDouble(),
      committedIssues: (json['committed_issues'] as int?) ?? 0,
      completedIssues: (json['completed_issues'] as int?) ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        sprintId,
        sprintName,
        status,
        committedPoints,
        completedPoints,
        committedIssues,
        completedIssues,
      ];
}

class MemberWorkloadModel extends Equatable {
  final String userId;
  final String fullName;
  final String email;
  final String? avatarUrl;
  final int openCount;
  final int inProgressCount;
  final int doneCount;
  final int overdueCount;
  final double storyPoints;

  const MemberWorkloadModel({
    required this.userId,
    required this.fullName,
    required this.email,
    this.avatarUrl,
    this.openCount = 0,
    this.inProgressCount = 0,
    this.doneCount = 0,
    this.overdueCount = 0,
    this.storyPoints = 0.0,
  });

  int get totalTasks => openCount + inProgressCount + doneCount;

  factory MemberWorkloadModel.fromJson(Map<String, dynamic> json) {
    return MemberWorkloadModel(
      userId: (json['user_id'] as String?) ?? '',
      fullName: (json['full_name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      avatarUrl: json['avatar_url'] as String?,
      openCount: (json['open_count'] as int?) ?? 0,
      inProgressCount: (json['in_progress_count'] as int?) ?? 0,
      doneCount: (json['done_count'] as int?) ?? 0,
      overdueCount: (json['overdue_count'] as int?) ?? 0,
      storyPoints: ((json['story_points'] as num?) ?? 0).toDouble(),
    );
  }

  @override
  List<Object?> get props => [
        userId,
        fullName,
        email,
        avatarUrl,
        openCount,
        inProgressCount,
        doneCount,
        overdueCount,
        storyPoints,
      ];
}

class ProjectReportsModel extends Equatable {
  final String projectId;
  final String range;
  final String? activeSprintName;
  final ReportSummaryModel summary;
  final List<BurndownPointModel> burndown;
  final List<BurnupPointModel> burnup;
  final List<VelocitySprintModel> velocity;
  final List<MemberWorkloadModel> workload;

  const ProjectReportsModel({
    required this.projectId,
    required this.range,
    this.activeSprintName,
    this.summary = const ReportSummaryModel(),
    this.burndown = const [],
    this.burnup = const [],
    this.velocity = const [],
    this.workload = const [],
  });

  bool get isEmpty =>
      summary.totalIssues == 0 &&
      burndown.isEmpty &&
      burnup.isEmpty &&
      velocity.isEmpty &&
      workload.isEmpty;

  factory ProjectReportsModel.fromJson(Map<String, dynamic> json) {
    return ProjectReportsModel(
      projectId: (json['project_id'] as String?) ?? '',
      range: (json['range'] as String?) ?? 'current_sprint',
      activeSprintName: json['active_sprint_name'] as String?,
      summary: json['summary'] != null
          ? ReportSummaryModel.fromJson(json['summary'] as Map<String, dynamic>)
          : const ReportSummaryModel(),
      burndown: ((json['burndown'] as List?) ?? const [])
          .map((e) => BurndownPointModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      burnup: ((json['burnup'] as List?) ?? const [])
          .map((e) => BurnupPointModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      velocity: ((json['velocity'] as List?) ?? const [])
          .map((e) => VelocitySprintModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      workload: ((json['workload'] as List?) ?? const [])
          .map((e) => MemberWorkloadModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [
        projectId,
        range,
        activeSprintName,
        summary,
        burndown,
        burnup,
        velocity,
        workload,
      ];
}
