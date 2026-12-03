import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/ai_assistant/data/ai_assistant_repository.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/sprint/data/sprint_repository.dart';
import 'package:frontend/features/sprint/domain/sprint_model.dart';
import 'package:frontend/features/workspace/application/workspace_provider.dart';

class AiAssistantState extends Equatable {
  final AiWorkspaceMode activeMode;
  final bool isLoadingContext;
  final AiStatusModel? status;
  final ProjectModel? project;
  final List<SprintModel> sprints;
  final RoleType effectiveRole;

  // Mode 1: Copilot Chat
  final List<AiChatMessage> messages;
  final bool isSendingChat;

  // Mode 2: Triage Notes
  final String? selectedSprintId;
  final bool isGeneratingProposals;
  final String? triageSummary;
  final String? triageMode;
  final String? triageModel;
  final List<AiIssueProposal> proposals;

  // Mode 3: Backlog Audit
  final bool isAuditing;
  final bool hasRunAudit;
  final String? auditSummary;
  final String? auditMode;
  final String? auditModel;
  final int auditedCount;
  final List<AiBacklogAuditSuggestion> auditSuggestions;

  final String? errorMessage;

  const AiAssistantState({
    this.activeMode = AiWorkspaceMode.copilot,
    this.isLoadingContext = false,
    this.status,
    this.project,
    this.sprints = const [],
    this.effectiveRole = RoleType.viewer,
    this.messages = const [],
    this.isSendingChat = false,
    this.selectedSprintId,
    this.isGeneratingProposals = false,
    this.triageSummary,
    this.triageMode,
    this.triageModel,
    this.proposals = const [],
    this.isAuditing = false,
    this.hasRunAudit = false,
    this.auditSummary,
    this.auditMode,
    this.auditModel,
    this.auditedCount = 0,
    this.auditSuggestions = const [],
    this.errorMessage,
  });

  bool get canWriteIssues => effectiveRole != RoleType.viewer;
  String get projectKey => project?.key ?? 'OVS';

  List<SprintModel> get assignableSprints => sprints
      .where((s) => s.status == SprintStatus.active || s.status == SprintStatus.planned)
      .toList();

  AiAssistantState copyWith({
    AiWorkspaceMode? activeMode,
    bool? isLoadingContext,
    AiStatusModel? status,
    ProjectModel? project,
    List<SprintModel>? sprints,
    RoleType? effectiveRole,
    List<AiChatMessage>? messages,
    bool? isSendingChat,
    String? selectedSprintId,
    bool clearSelectedSprint = false,
    bool? isGeneratingProposals,
    String? triageSummary,
    bool clearTriageSummary = false,
    String? triageMode,
    String? triageModel,
    List<AiIssueProposal>? proposals,
    bool? isAuditing,
    bool? hasRunAudit,
    String? auditSummary,
    bool clearAuditSummary = false,
    String? auditMode,
    String? auditModel,
    int? auditedCount,
    List<AiBacklogAuditSuggestion>? auditSuggestions,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AiAssistantState(
      activeMode: activeMode ?? this.activeMode,
      isLoadingContext: isLoadingContext ?? this.isLoadingContext,
      status: status ?? this.status,
      project: project ?? this.project,
      sprints: sprints ?? this.sprints,
      effectiveRole: effectiveRole ?? this.effectiveRole,
      messages: messages ?? this.messages,
      isSendingChat: isSendingChat ?? this.isSendingChat,
      selectedSprintId:
          clearSelectedSprint ? null : (selectedSprintId ?? this.selectedSprintId),
      isGeneratingProposals: isGeneratingProposals ?? this.isGeneratingProposals,
      triageSummary: clearTriageSummary ? null : (triageSummary ?? this.triageSummary),
      triageMode: triageMode ?? this.triageMode,
      triageModel: triageModel ?? this.triageModel,
      proposals: proposals ?? this.proposals,
      isAuditing: isAuditing ?? this.isAuditing,
      hasRunAudit: hasRunAudit ?? this.hasRunAudit,
      auditSummary: clearAuditSummary ? null : (auditSummary ?? this.auditSummary),
      auditMode: auditMode ?? this.auditMode,
      auditModel: auditModel ?? this.auditModel,
      auditedCount: auditedCount ?? this.auditedCount,
      auditSuggestions: auditSuggestions ?? this.auditSuggestions,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        activeMode,
        isLoadingContext,
        status,
        project,
        sprints,
        effectiveRole,
        messages,
        isSendingChat,
        selectedSprintId,
        isGeneratingProposals,
        triageSummary,
        triageMode,
        triageModel,
        proposals,
        isAuditing,
        hasRunAudit,
        auditSummary,
        auditMode,
        auditModel,
        auditedCount,
        auditSuggestions,
        errorMessage,
      ];
}

int _roleRank(RoleType role) {
  switch (role) {
    case RoleType.owner:
      return 4;
    case RoleType.admin:
      return 3;
    case RoleType.member:
      return 2;
    case RoleType.viewer:
      return 1;
  }
}

class AiAssistantNotifier extends StateNotifier<AiAssistantState> {
  final String projectId;
  final AiAssistantRepository _aiRepository;
  final IssueRepository _issueRepository;
  final ProjectRepository _projectRepository;
  final SprintRepository _sprintRepository;
  final String? _currentUserId;
  final RoleType? _workspaceRole;

  AiAssistantNotifier({
    required this.projectId,
    required AiAssistantRepository aiRepository,
    required IssueRepository issueRepository,
    required ProjectRepository projectRepository,
    required SprintRepository sprintRepository,
    String? currentUserId,
    RoleType? workspaceRole,
  })  : _aiRepository = aiRepository,
        _issueRepository = issueRepository,
        _projectRepository = projectRepository,
        _sprintRepository = sprintRepository,
        _currentUserId = currentUserId,
        _workspaceRole = workspaceRole,
        super(const AiAssistantState(isLoadingContext: true)) {
    loadContext();
  }

  Future<void> loadContext() async {
    state = state.copyWith(isLoadingContext: true, clearError: true);
    try {
      final results = await Future.wait([
        _aiRepository.getStatus(projectId).then<AiStatusModel?>((s) => s).catchError((_) => null),
        _projectRepository
            .getProject(projectId)
            .then<ProjectModel?>((p) => p)
            .catchError((_) => null),
        _projectRepository
            .listProjectMembers(projectId)
            .catchError((_) => <ProjectMemberModel>[]),
        _sprintRepository
            .listProjectSprints(projectId)
            .catchError((_) => <SprintModel>[]),
      ]);

      final statusModel = results[0] as AiStatusModel?;
      final project = results[1] as ProjectModel?;
      final members = results[2] as List<ProjectMemberModel>;
      final sprints = results[3] as List<SprintModel>;

      var resolvedRole = RoleType.viewer;
      if (_workspaceRole == RoleType.owner || _workspaceRole == RoleType.admin) {
        resolvedRole = _workspaceRole!;
      }
      if (_currentUserId != null) {
        final member = members.where((m) => m.userId == _currentUserId).firstOrNull;
        if (member != null && _roleRank(member.role) > _roleRank(resolvedRole)) {
          resolvedRole = member.role;
        }
      }

      state = state.copyWith(
        isLoadingContext: false,
        status: statusModel,
        project: project,
        sprints: sprints,
        effectiveRole: resolvedRole,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingContext: false,
        errorMessage: _formatError(e),
      );
    }
  }

  void setMode(AiWorkspaceMode mode) {
    state = state.copyWith(activeMode: mode, clearError: true);
  }

  void setTargetSprint(String? sprintId) {
    if (sprintId == null || sprintId.isEmpty) {
      state = state.copyWith(clearSelectedSprint: true);
    } else {
      state = state.copyWith(selectedSprintId: sprintId);
    }
  }

  void clearActiveSession() {
    switch (state.activeMode) {
      case AiWorkspaceMode.copilot:
        state = state.copyWith(messages: const [], clearError: true);
      case AiWorkspaceMode.triage:
        state = state.copyWith(
          proposals: const [],
          clearTriageSummary: true,
          clearError: true,
        );
      case AiWorkspaceMode.audit:
        state = state.copyWith(
          auditSuggestions: const [],
          hasRunAudit: false,
          clearAuditSummary: true,
          clearError: true,
        );
    }
  }

  Future<void> sendChatMessage(String text, {String locale = 'en'}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isSendingChat) return;

    final priorHistory = List<AiChatMessage>.from(state.messages);
    final userMsg = AiChatMessage(
      id: 'u_${DateTime.now().microsecondsSinceEpoch}',
      role: 'user',
      content: trimmed,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...priorHistory, userMsg],
      isSendingChat: true,
      clearError: true,
    );

    try {
      final res = await _aiRepository.chat(
        projectId,
        message: trimmed,
        history: priorHistory,
        locale: locale,
      );
      final assistantMsg = AiChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}',
        role: 'assistant',
        content: res.reply,
        referencedIssues: res.referencedIssues,
        mode: res.mode,
        model: res.model,
        fallbackReason: res.fallbackReason,
        timestamp: DateTime.now(),
      );
      state = state.copyWith(
        messages: [...state.messages, assistantMsg],
        isSendingChat: false,
      );
    } catch (e) {
      state = state.copyWith(
        isSendingChat: false,
        errorMessage: _formatError(e),
      );
    }
  }

  Future<void> generateTriageProposals(String rawText, {String locale = 'en'}) async {
    final trimmed = rawText.trim();
    if (trimmed.length < 5 || state.isGeneratingProposals) return;

    state = state.copyWith(isGeneratingProposals: true, clearError: true);
    try {
      final res = await _aiRepository.triageNotes(
        projectId,
        rawText: trimmed,
        sprintId: state.selectedSprintId,
        locale: locale,
      );
      state = state.copyWith(
        isGeneratingProposals: false,
        triageSummary: res.summary,
        triageMode: res.mode,
        triageModel: res.model,
        proposals: res.proposals,
      );
    } catch (e) {
      state = state.copyWith(
        isGeneratingProposals: false,
        errorMessage: _formatError(e),
      );
    }
  }

  void updateProposal(AiIssueProposal updated) {
    final next = state.proposals
        .map((p) => p.localId == updated.localId ? updated : p)
        .toList();
    state = state.copyWith(proposals: next);
  }

  void dismissProposal(String localId) {
    final next = state.proposals.where((p) => p.localId != localId).toList();
    state = state.copyWith(proposals: next);
  }

  Future<IssueModel?> approveAndCreateProposal(String localId) async {
    if (!state.canWriteIssues) return null;
    final target = state.proposals.where((p) => p.localId == localId).firstOrNull;
    if (target == null || target.isSubmitting || target.isCreated) return null;
    if (target.title.trim().isEmpty) return null;

    updateProposal(target.copyWith(isSubmitting: true));
    try {
      final created = await _issueRepository.createIssue(
        projectId,
        title: target.title.trim(),
        description: target.description.trim(),
        type: target.type == IssueType.subtask ? IssueType.task : target.type,
        priority: target.priority,
        label: target.label,
        estimate: target.estimate,
        sprintId: target.sprintId ?? state.selectedSprintId,
      );
      final key = '${state.projectKey}-${created.issueNumber}';
      updateProposal(
        target.copyWith(
          isSubmitting: false,
          createdIssueId: created.id,
          createdIssueKey: key,
        ),
      );
      unawaited(_refreshStatusSilently());
      return created;
    } catch (e) {
      updateProposal(target.copyWith(isSubmitting: false));
      state = state.copyWith(errorMessage: _formatError(e));
      return null;
    }
  }

  Future<int> approveAllPendingProposals() async {
    if (!state.canWriteIssues) return 0;
    final pendingIds = state.proposals
        .where((p) => !p.isCreated && !p.isSubmitting && p.title.trim().isNotEmpty)
        .map((p) => p.localId)
        .toList();
    var createdCount = 0;
    for (final id in pendingIds) {
      final created = await approveAndCreateProposal(id);
      if (created != null) createdCount++;
    }
    return createdCount;
  }

  Future<void> runBacklogAudit({String locale = 'en'}) async {
    if (state.isAuditing) return;
    state = state.copyWith(isAuditing: true, clearError: true);
    try {
      final res = await _aiRepository.auditBacklog(projectId, locale: locale);
      state = state.copyWith(
        isAuditing: false,
        hasRunAudit: true,
        auditSummary: res.summary,
        auditMode: res.mode,
        auditModel: res.model,
        auditedCount: res.auditedCount,
        auditSuggestions: res.suggestions,
      );
    } catch (e) {
      state = state.copyWith(
        isAuditing: false,
        errorMessage: _formatError(e),
      );
    }
  }

  void updateAuditSuggestion(AiBacklogAuditSuggestion updated) {
    final next = state.auditSuggestions
        .map((s) => s.issueId == updated.issueId ? updated : s)
        .toList();
    state = state.copyWith(auditSuggestions: next);
  }

  /// Sends a non-destructive sparse PATCH containing only fields that differ from current values.
  Future<IssueModel?> applyAuditPatch(String issueId) async {
    if (!state.canWriteIssues) return null;
    final item = state.auditSuggestions.where((s) => s.issueId == issueId).firstOrNull;
    if (item == null || item.isApplying || item.isApplied) return null;

    final String? nextDesc = (item.suggestedDescription != null &&
            item.suggestedDescription!.trim().isNotEmpty &&
            item.suggestedDescription!.trim() != (item.currentDescription ?? '').trim())
        ? item.suggestedDescription!.trim()
        : null;
    final double? nextEst =
        (item.suggestedEstimate != null && item.suggestedEstimate != item.currentEstimate)
            ? item.suggestedEstimate
            : null;
    final IssuePriority? nextPriority =
        (item.suggestedPriority != null && item.suggestedPriority != item.currentPriority)
            ? item.suggestedPriority
            : null;
    final String? nextLabel = (item.suggestedLabel != null &&
            item.suggestedLabel!.trim().isNotEmpty &&
            item.suggestedLabel!.trim() != (item.currentLabel ?? '').trim())
        ? item.suggestedLabel!.trim()
        : null;

    if (nextDesc == null && nextEst == null && nextPriority == null && nextLabel == null) {
      updateAuditSuggestion(item.copyWith(isApplied: true));
      return null;
    }

    updateAuditSuggestion(item.copyWith(isApplying: true));
    try {
      final updated = await _issueRepository.updateIssue(
        issueId,
        description: nextDesc,
        estimate: nextEst,
        priority: nextPriority,
        label: nextLabel,
      );
      updateAuditSuggestion(item.copyWith(isApplying: false, isApplied: true));
      unawaited(_refreshStatusSilently());
      return updated;
    } catch (e) {
      updateAuditSuggestion(item.copyWith(isApplying: false));
      state = state.copyWith(errorMessage: _formatError(e));
      return null;
    }
  }

  Future<IssueModel?> fetchIssueForDialog(String issueId) async {
    try {
      return await _issueRepository.getIssue(issueId);
    } catch (e) {
      state = state.copyWith(errorMessage: _formatError(e));
      return null;
    }
  }

  Future<void> _refreshStatusSilently() async {
    try {
      final fresh = await _aiRepository.getStatus(projectId);
      if (mounted) {
        state = state.copyWith(status: fresh);
      }
    } catch (_) {
      // Non-blocking status refresh
    }
  }

  String _formatError(Object e) {
    if (e is AppException) return e.message;
    return e.toString().replaceFirst('Exception: ', '');
  }
}

/// Non-autoDispose family keyed by projectId so chat and proposals survive tab switches.
final StateNotifierProviderFamily<AiAssistantNotifier, AiAssistantState, String>
    aiAssistantProvider =
    StateNotifierProvider.family<AiAssistantNotifier, AiAssistantState, String>((ref, projectId) {
  final aiRepo = ref.watch(aiAssistantRepositoryProvider);
  final issueRepo = ref.watch(issueRepositoryProvider);
  final projectRepo = ref.watch(projectRepositoryProvider);
  final sprintRepo = ref.watch(sprintRepositoryProvider);
  final authState = ref.watch(authNotifierProvider);
  final currentWorkspace = ref.watch(currentWorkspaceProvider);

  return AiAssistantNotifier(
    projectId: projectId,
    aiRepository: aiRepo,
    issueRepository: issueRepo,
    projectRepository: projectRepo,
    sprintRepository: sprintRepo,
    currentUserId: authState.user?.id,
    workspaceRole: currentWorkspace?.userRole,
  );
});
