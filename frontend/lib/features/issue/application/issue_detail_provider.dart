import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_activity_model.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';
import 'package:frontend/features/sprint/data/sprint_repository.dart';
import 'package:frontend/features/sprint/domain/sprint_model.dart';

/// State for the Issue Detail SideSheet and inline editing forms.
class IssueDetailState extends Equatable {
  final IssueModel issue;
  final List<IssueModel> subIssues;
  final List<IssueActivityModel> activities;
  final List<ProjectMemberModel> members;
  final List<SprintModel> sprints;
  final List<IssueModel> epics;
  final List<IssueModel> projectIssues;
  final List<IssueCommentModel> comments;
  final List<IssueLinkModel> links;
  final List<IssueAttachmentModel> attachments;
  final bool isLoading;
  final bool isSaving;
  final bool isCreatingSubTask;
  final bool isPostingComment;
  final bool isTogglingWatch;
  final String? errorMessage;

  const IssueDetailState({
    required this.issue,
    this.subIssues = const [],
    this.activities = const [],
    this.members = const [],
    this.sprints = const [],
    this.epics = const [],
    this.projectIssues = const [],
    this.comments = const [],
    this.links = const [],
    this.attachments = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.isCreatingSubTask = false,
    this.isPostingComment = false,
    this.isTogglingWatch = false,
    this.errorMessage,
  });

  int get totalSubIssues => subIssues.length;
  int get completedSubIssues =>
      subIssues.where((s) => s.status == IssueStatus.done || s.status == IssueStatus.canceled).length;
  double get subIssuesProgress =>
      totalSubIssues > 0 ? (completedSubIssues / totalSubIssues) : 0.0;

  IssueDetailState copyWith({
    IssueModel? issue,
    List<IssueModel>? subIssues,
    List<IssueActivityModel>? activities,
    List<ProjectMemberModel>? members,
    List<SprintModel>? sprints,
    List<IssueModel>? epics,
    List<IssueModel>? projectIssues,
    List<IssueCommentModel>? comments,
    List<IssueLinkModel>? links,
    List<IssueAttachmentModel>? attachments,
    bool? isLoading,
    bool? isSaving,
    bool? isCreatingSubTask,
    bool? isPostingComment,
    bool? isTogglingWatch,
    String? Function()? errorMessage,
  }) {
    return IssueDetailState(
      issue: issue ?? this.issue,
      subIssues: subIssues ?? this.subIssues,
      activities: activities ?? this.activities,
      members: members ?? this.members,
      sprints: sprints ?? this.sprints,
      epics: epics ?? this.epics,
      projectIssues: projectIssues ?? this.projectIssues,
      comments: comments ?? this.comments,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      isCreatingSubTask: isCreatingSubTask ?? this.isCreatingSubTask,
      isPostingComment: isPostingComment ?? this.isPostingComment,
      isTogglingWatch: isTogglingWatch ?? this.isTogglingWatch,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        issue,
        subIssues,
        activities,
        members,
        sprints,
        epics,
        projectIssues,
        comments,
        links,
        attachments,
        isLoading,
        isSaving,
        isCreatingSubTask,
        isPostingComment,
        isTogglingWatch,
        errorMessage,
      ];
}

class IssueDetailNotifier extends StateNotifier<IssueDetailState> {
  final String projectId;
  final IssueRepository _issueRepository;
  final ProjectRepository _projectRepository;
  final SprintRepository? _sprintRepository;

  IssueDetailNotifier({
    required this.projectId,
    required IssueModel initialIssue,
    required IssueRepository issueRepository,
    required ProjectRepository projectRepository,
    SprintRepository? sprintRepository,
  })  : _issueRepository = issueRepository,
        _projectRepository = projectRepository,
        _sprintRepository = sprintRepository,
        super(IssueDetailState(issue: initialIssue, isLoading: true));

  Future<void> loadDetails() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final issueId = state.issue.id;
      final issueFuture = _issueRepository.getIssue(issueId);
      final subIssuesFuture = _issueRepository
          .listSubIssues(issueId)
          .catchError((_) => <IssueModel>[]);
      final activitiesFuture = _issueRepository
          .listIssueActivities(issueId)
          .catchError((_) => <IssueActivityModel>[]);
      final membersFuture = _projectRepository
          .listProjectMembers(projectId)
          .catchError((_) => <ProjectMemberModel>[]);
      final sprintsFuture = _sprintRepository != null
          ? _sprintRepository.listProjectSprints(projectId).catchError((_) => <SprintModel>[])
          : Future.value(<SprintModel>[]);
      final epicsFuture = _issueRepository
          .listProjectIssues(projectId, type: IssueType.epic, pageSize: 100)
          .then((p) => p.items)
          .catchError((_) => <IssueModel>[]);
      final projectIssuesFuture = _issueRepository
          .listProjectIssues(projectId, pageSize: 100)
          .then((p) => p.items)
          .catchError((_) => <IssueModel>[]);
      final commentsFuture = _issueRepository
          .listIssueComments(issueId)
          .catchError((_) => <IssueCommentModel>[]);
      final linksFuture = _issueRepository
          .listIssueLinks(issueId)
          .catchError((_) => <IssueLinkModel>[]);
      final attachmentsFuture = _issueRepository
          .listIssueAttachments(issueId)
          .catchError((_) => <IssueAttachmentModel>[]);

      final results = await Future.wait([
        issueFuture,
        subIssuesFuture,
        activitiesFuture,
        membersFuture,
        sprintsFuture,
        epicsFuture,
        projectIssuesFuture,
        commentsFuture,
        linksFuture,
        attachmentsFuture,
      ]);

      state = state.copyWith(
        issue: results[0] as IssueModel,
        subIssues: results[1] as List<IssueModel>,
        activities: results[2] as List<IssueActivityModel>,
        members: results[3] as List<ProjectMemberModel>,
        sprints: results[4] as List<SprintModel>,
        epics: results[5] as List<IssueModel>,
        projectIssues: results[6] as List<IssueModel>,
        comments: results[7] as List<IssueCommentModel>,
        links: results[8] as List<IssueLinkModel>,
        attachments: results[9] as List<IssueAttachmentModel>,
        isLoading: false,
        errorMessage: () => null,
      );
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => msg,
      );
    }
  }

  Future<bool> updateTitle(String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed == state.issue.title) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(title: trimmed),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(state.issue.id, title: trimmed);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateDescription(String description) async {
    final trimmed = description.trim();
    if (trimmed == (state.issue.description ?? '')) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(description: trimmed),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(state.issue.id, description: trimmed);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateStatus(IssueStatus newStatus, {bool? allowOpenSubissues}) async {
    if (newStatus == state.issue.status) return true;

    if (newStatus == IssueStatus.done && (allowOpenSubissues != true)) {
      final hasOpenSub = state.subIssues.any(
        (s) => s.status != IssueStatus.done && s.status != IssueStatus.canceled,
      );
      if (hasOpenSub) {
        state = state.copyWith(
          errorMessage: () =>
              'Cannot move to Done: Issue has open sub-tasks. Resolve all sub-tasks first.',
        );
        return false;
      }
    }

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(status: newStatus),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssueStatus(
        state.issue.id,
        status: newStatus,
        allowOpenSubissues: allowOpenSubissues,
      );
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updatePriority(IssuePriority priority) async {
    if (priority == state.issue.priority) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(priority: priority),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssuePriority(state.issue.id, priority);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateAssignee(String? assigneeId) async {
    if (assigneeId == state.issue.assigneeId) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(assigneeId: assigneeId, clearAssignee: assigneeId == null),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssueAssignee(state.issue.id, assigneeId);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateEstimate(double? estimate) async {
    if (estimate == state.issue.estimate) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(estimate: estimate),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(state.issue.id, estimate: estimate);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateType(IssueType type) async {
    if (type == state.issue.type) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(type: type),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(state.issue.id, type: type);
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateLabel(String? label) async {
    final normalized = label?.trim();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (next == state.issue.label) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(label: next, clearLabel: next == null),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(
        state.issue.id,
        label: next,
        clearLabel: next == null,
      );
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateEpic(String? epicId) async {
    if (epicId == state.issue.parentId) return true;

    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(parentId: epicId, clearParent: epicId == null),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      final updated = await _issueRepository.updateIssue(
        state.issue.id,
        parentId: epicId,
        clearParent: epicId == null,
      );
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> createSubTask(String title, {double? estimate}) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;

    state = state.copyWith(isCreatingSubTask: true, errorMessage: () => null);

    try {
      final created = await _issueRepository.createSubIssue(
        projectId,
        state.issue.id,
        title: trimmed,
        estimate: estimate,
      );

      final updatedSubIssues = List<IssueModel>.from(state.subIssues)..add(created);
      final updatedParent = state.issue.copyWith(
        subIssueCount: state.issue.subIssueCount + 1,
      );

      state = state.copyWith(
        issue: updatedParent,
        subIssues: updatedSubIssues,
        isCreatingSubTask: false,
      );
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(isCreatingSubTask: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> deleteSubTask(String subIssueId) async {
    final prevSubIssues = List<IssueModel>.from(state.subIssues);
    final remaining = prevSubIssues.where((s) => s.id != subIssueId).toList();
    final completedCount = remaining
        .where((s) => s.status == IssueStatus.done || s.status == IssueStatus.canceled)
        .length;

    state = state.copyWith(
      subIssues: remaining,
      issue: state.issue.copyWith(
        subIssueCount: remaining.length,
        completedSubIssueCount: completedCount,
      ),
      isSaving: true,
      errorMessage: () => null,
    );

    try {
      await _issueRepository.deleteIssue(subIssueId);
      state = state.copyWith(isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        subIssues: prevSubIssues,
        isSaving: false,
        errorMessage: () => msg,
      );
      return false;
    }
  }

  Future<bool> toggleSubTaskStatus(String subIssueId, bool isDone) async {
    final index = state.subIssues.indexWhere((s) => s.id == subIssueId);
    if (index == -1) return false;

    final target = state.subIssues[index];
    final newStatus = isDone ? IssueStatus.done : IssueStatus.todo;
    if (target.status == newStatus) return true;

    final prevIssue = state.issue;
    final prevSubIssues = List<IssueModel>.from(state.subIssues);
    final optimisticList = List<IssueModel>.from(state.subIssues);
    optimisticList[index] = target.copyWith(status: newStatus);

    final completedCount = optimisticList
        .where((s) => s.status == IssueStatus.done || s.status == IssueStatus.canceled)
        .length;

    state = state.copyWith(
      subIssues: optimisticList,
      issue: state.issue.copyWith(completedSubIssueCount: completedCount),
      errorMessage: () => null,
    );

    try {
      final updatedSub = await _issueRepository.updateIssueStatus(
        subIssueId,
        status: newStatus,
      );
      final finalizedList = List<IssueModel>.from(state.subIssues);
      final targetIdx = finalizedList.indexWhere((s) => s.id == subIssueId);
      if (targetIdx != -1) {
        finalizedList[targetIdx] = updatedSub;
      }
      state = state.copyWith(subIssues: finalizedList);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(
        issue: prevIssue,
        subIssues: prevSubIssues,
        errorMessage: () => msg,
      );
      return false;
    }
  }

  Future<bool> updateSprint(String? sprintId) async {
    if (sprintId == state.issue.sprintId) return true;
    final prev = state.issue;
    state = state.copyWith(
      issue: state.issue.copyWith(sprintId: sprintId, clearSprint: sprintId == null),
      isSaving: true,
      errorMessage: () => null,
    );
    try {
      final updated = await _issueRepository.updateIssue(
        state.issue.id,
        sprintId: sprintId,
        clearSprint: sprintId == null,
      );
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> updateDates({
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
  }) async {
    final prev = state.issue;
    final nextStart = clearStartDate ? null : (startDate ?? prev.startDate);
    final nextEnd = clearEndDate ? null : (endDate ?? prev.endDate);
    if (nextStart != null && nextEnd != null && nextEnd.isBefore(nextStart)) {
      state = state.copyWith(
        errorMessage: () => 'End date cannot be earlier than start date.',
      );
      return false;
    }

    state = state.copyWith(
      issue: prev.copyWith(
        startDate: startDate,
        clearStartDate: clearStartDate,
        endDate: endDate,
        clearEndDate: clearEndDate,
      ),
      isSaving: true,
      errorMessage: () => null,
    );
    try {
      final updated = await _issueRepository.updateIssue(
        state.issue.id,
        startDate: startDate,
        clearStartDate: clearStartDate,
        endDate: endDate,
        clearEndDate: clearEndDate,
      );
      state = state.copyWith(issue: updated, isSaving: false);
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  // ── SideSheet Collaboration Actions ─────────────────────────────────────────

  Future<bool> addComment(String body) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return false;

    state = state.copyWith(isPostingComment: true, errorMessage: () => null);
    try {
      final created = await _issueRepository.createIssueComment(state.issue.id, trimmed);
      state = state.copyWith(
        comments: [...state.comments, created],
        isPostingComment: false,
      );
      await _refreshActivitiesQuietly();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(isPostingComment: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> deleteComment(String commentId) async {
    final prev = List<IssueCommentModel>.from(state.comments);
    state = state.copyWith(
      comments: prev.where((c) => c.id != commentId).toList(),
      errorMessage: () => null,
    );
    try {
      await _issueRepository.deleteIssueComment(state.issue.id, commentId);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(comments: prev, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> toggleWatch() async {
    if (state.isTogglingWatch) return false;
    final prev = state.issue;
    final nextWatching = !prev.isWatching;
    final nextCount = nextWatching
        ? prev.watcherCount + 1
        : (prev.watcherCount - 1).clamp(0, 999999);

    state = state.copyWith(
      issue: prev.copyWith(isWatching: nextWatching, watcherCount: nextCount),
      isTogglingWatch: true,
      errorMessage: () => null,
    );

    try {
      final result = nextWatching
          ? await _issueRepository.watchIssue(prev.id)
          : await _issueRepository.unwatchIssue(prev.id);
      state = state.copyWith(
        issue: state.issue.copyWith(
          isWatching: result.isWatching,
          watcherCount: result.watcherCount,
        ),
        isTogglingWatch: false,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(issue: prev, isTogglingWatch: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> addLink({
    required IssueLinkType linkType,
    String? targetIssueId,
    String? url,
    String? title,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: () => null);
    try {
      final created = await _issueRepository.createIssueLink(
        state.issue.id,
        linkType: linkType,
        targetIssueId: targetIssueId,
        url: url,
        title: title,
      );
      state = state.copyWith(
        links: [...state.links, created],
        isSaving: false,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> deleteLink(String linkId) async {
    final prev = List<IssueLinkModel>.from(state.links);
    state = state.copyWith(
      links: prev.where((l) => l.id != linkId).toList(),
      errorMessage: () => null,
    );
    try {
      await _issueRepository.deleteIssueLink(state.issue.id, linkId);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(links: prev, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> addAttachment({
    required String fileName,
    required String fileUrl,
    String? mimeType,
    int? fileSize,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: () => null);
    try {
      final created = await _issueRepository.createIssueAttachment(
        state.issue.id,
        fileName: fileName,
        fileUrl: fileUrl,
        mimeType: mimeType,
        fileSize: fileSize,
      );
      state = state.copyWith(
        attachments: [...state.attachments, created],
        isSaving: false,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> deleteAttachment(String attachmentId) async {
    final prev = List<IssueAttachmentModel>.from(state.attachments);
    state = state.copyWith(
      attachments: prev.where((a) => a.id != attachmentId).toList(),
      errorMessage: () => null,
    );
    try {
      await _issueRepository.deleteIssueAttachment(state.issue.id, attachmentId);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(attachments: prev, errorMessage: () => msg);
      return false;
    }
  }

  Future<bool> deleteCurrentIssue() async {
    state = state.copyWith(isSaving: true, errorMessage: () => null);
    try {
      await _issueRepository.deleteIssue(state.issue.id);
      state = state.copyWith(isSaving: false);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(isSaving: false, errorMessage: () => msg);
      return false;
    }
  }

  Future<void> _refreshActivitiesQuietly() async {
    try {
      final activities = await _issueRepository.listIssueActivities(state.issue.id);
      state = state.copyWith(activities: activities);
    } catch (_) {}
  }
}

/// Family provider keyed by issue ID and project ID.
final issueDetailProvider = StateNotifierProvider.autoDispose
    .family<IssueDetailNotifier, IssueDetailState, ({String projectId, IssueModel initialIssue})>(
  (ref, args) {
    final issueRepo = ref.watch(issueRepositoryProvider);
    final projectRepo = ref.watch(projectRepositoryProvider);
    final sprintRepo = ref.watch(sprintRepositoryProvider);
    final notifier = IssueDetailNotifier(
      projectId: args.projectId,
      initialIssue: args.initialIssue,
      issueRepository: issueRepo,
      projectRepository: projectRepo,
      sprintRepository: sprintRepo,
    );
    notifier.loadDetails();
    return notifier;
  },
);
