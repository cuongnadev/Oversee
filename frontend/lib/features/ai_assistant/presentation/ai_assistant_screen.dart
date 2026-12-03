import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/ai_assistant/application/ai_assistant_provider.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/features/ai_assistant/domain/ai_slash_command.dart';
import 'package:frontend/features/ai_assistant/presentation/widgets/ai_backlog_audit_view.dart';
import 'package:frontend/features/ai_assistant/presentation/widgets/ai_copilot_chat_view.dart';
import 'package:frontend/features/ai_assistant/presentation/widgets/ai_triage_view.dart';
import 'package:frontend/features/issue/application/backlog_provider.dart';
import 'package:frontend/features/issue/application/project_issues_provider.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_detail_dialog.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';

class AiAssistantScreen extends ConsumerWidget {
  final String workspaceId;
  final String projectId;

  const AiAssistantScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final localeCode = l10n.isVi ? 'vi' : 'en';
    final state = ref.watch(aiAssistantProvider(projectId));
    final notifier = ref.read(aiAssistantProvider(projectId).notifier);

    Future<void> openIssueById(String issueId) async {
      final issue = await notifier.fetchIssueForDialog(issueId);
      if (issue == null || !context.mounted) return;
      await IssueDetailDialog.show(
        context,
        projectId: projectId,
        projectKey: state.projectKey,
        issue: issue,
        onIssueUpdated: () {
          notifier.loadContext();
          ref.invalidate(backlogNotifierProvider(projectId));
          ref.invalidate(projectIssuesProvider(projectId));
        },
      );
    }

    void invalidateIssueCaches() {
      ref.invalidate(backlogNotifierProvider(projectId));
      ref.invalidate(projectIssuesProvider(projectId));
    }

    Future<void> handleCopilotInput(String rawInput) async {
      final parsed = AiSlashCommand.parse(rawInput);
      if (parsed == null) {
        await notifier.sendChatMessage(rawInput, locale: localeCode);
        return;
      }

      String withArgs(String basePrompt) {
        return parsed.arguments.isEmpty ? basePrompt : '$basePrompt\n${parsed.arguments}';
      }

      switch (parsed.command.id) {
        case AiSlashCommandId.risk:
          await notifier.sendChatMessage(
            withArgs(l10n.aiPromptSprintRisk),
            locale: localeCode,
          );
        case AiSlashCommandId.standup:
          await notifier.sendChatMessage(
            withArgs(l10n.aiPromptStandup),
            locale: localeCode,
          );
        case AiSlashCommandId.workload:
          await notifier.sendChatMessage(
            withArgs(l10n.aiPromptWorkload),
            locale: localeCode,
          );
        case AiSlashCommandId.docs:
          await notifier.sendChatMessage(
            withArgs(l10n.aiPromptDocs),
            locale: localeCode,
          );
        case AiSlashCommandId.triage:
          notifier.setMode(AiWorkspaceMode.triage);
          if (parsed.arguments.length >= 5) {
            await notifier.generateTriageProposals(parsed.arguments, locale: localeCode);
          }
        case AiSlashCommandId.audit:
          notifier.setMode(AiWorkspaceMode.audit);
          await notifier.runBacklogAudit(locale: localeCode);
        case AiSlashCommandId.clear:
          notifier.clearActiveSession();
      }
    }

    return ProjectScreenScaffold(
      workspaceId: workspaceId,
      projectId: projectId,
      currentRoute: 'ai_assistant',
      title: l10n.aiAssistantTitle,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context, isDark, l10n, state, notifier),
            if (state.status != null) ...[
              const SizedBox(height: 12),
              _buildContextMetricStrip(isDark, l10n, state.status!),
            ],
            if (state.errorMessage != null) ...[
              const SizedBox(height: 10),
              _buildErrorBanner(isDark, state.errorMessage!, () {
                notifier.setMode(state.activeMode);
              }),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: switch (state.activeMode) {
                AiWorkspaceMode.copilot => AiCopilotChatView(
                    messages: state.messages,
                    isSending: state.isSendingChat,
                    onSend: handleCopilotInput,
                    onOpenIssue: openIssueById,
                  ),
                AiWorkspaceMode.triage => AiTriageView(
                    assignableSprints: state.assignableSprints,
                    selectedSprintId: state.selectedSprintId,
                    isGenerating: state.isGeneratingProposals,
                    summary: state.triageSummary,
                    mode: state.triageMode,
                    model: state.triageModel,
                    proposals: state.proposals,
                    canWriteIssues: state.canWriteIssues,
                    onSelectSprint: notifier.setTargetSprint,
                    onGenerate: (raw) => notifier.generateTriageProposals(raw, locale: localeCode),
                    onUpdateProposal: notifier.updateProposal,
                    onDismissProposal: notifier.dismissProposal,
                    onApproveProposal: (localId) async {
                      final created = await notifier.approveAndCreateProposal(localId);
                      if (created != null) invalidateIssueCaches();
                    },
                    onApproveAll: () async {
                      final count = await notifier.approveAllPendingProposals();
                      if (count > 0) invalidateIssueCaches();
                    },
                    onOpenIssue: openIssueById,
                  ),
                AiWorkspaceMode.audit => AiBacklogAuditView(
                    isAuditing: state.isAuditing,
                    hasRunAudit: state.hasRunAudit,
                    summary: state.auditSummary,
                    auditedCount: state.auditedCount,
                    suggestions: state.auditSuggestions,
                    canWriteIssues: state.canWriteIssues,
                    onRunAudit: () => notifier.runBacklogAudit(locale: localeCode),
                    onUpdateSuggestion: notifier.updateAuditSuggestion,
                    onApplyPatch: (issueId) async {
                      final updated = await notifier.applyAuditPatch(issueId);
                      if (updated != null) invalidateIssueCaches();
                    },
                    onOpenIssue: openIssueById,
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    AppLocalizations l10n,
    AiAssistantState state,
    AiAssistantNotifier notifier,
  ) {
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final status = state.status;
    final isLive = status?.isLlmLive ?? false;
    final statusColor = isLive ? AppColors.successFor(isDark) : AppColors.warningFor(isDark);
    final statusBg = isLive ? AppColors.greenSoftFor(isDark) : AppColors.warningSoftFor(isDark);
    final statusLabel = status == null
        ? l10n.aiLocalFallbackBadge
        : (isLive ? '${status.model} · ${status.providerHost}' : l10n.aiLocalFallbackBadge);

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, color: accent, size: 22),
            const SizedBox(width: 8),
            Text(
              l10n.aiAssistantTitle,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimaryFor(isDark),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: accentSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'BETA',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              key: const Key('ai_provider_status_pill'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<AiWorkspaceMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: AiWorkspaceMode.copilot,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                  label: Text(l10n.aiTabCopilot),
                ),
                ButtonSegment(
                  value: AiWorkspaceMode.triage,
                  icon: const Icon(Icons.playlist_add_rounded, size: 16),
                  label: Text(l10n.aiTabTriage),
                ),
                ButtonSegment(
                  value: AiWorkspaceMode.audit,
                  icon: const Icon(Icons.fact_check_outlined, size: 15),
                  label: Text(l10n.aiTabAudit),
                ),
              ],
              selected: {state.activeMode},
              onSelectionChanged: (selected) => notifier.setMode(selected.first),
            ),
            OutlinedButton.icon(
              onPressed: notifier.clearActiveSession,
              icon: const Icon(Icons.delete_sweep_outlined, size: 16),
              label: Text(l10n.aiClearSession),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondaryFor(isDark),
                side: BorderSide(color: AppColors.borderFor(isDark)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildContextMetricStrip(
    bool isDark,
    AppLocalizations l10n,
    AiStatusModel status,
  ) {
    Widget chip(String label, String value, {Color? highlight}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceFor(isDark),
          borderRadius: BorderRadius.circular(AppColors.radiusMd),
          border: Border.all(color: AppColors.borderSoftFor(isDark)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label: ',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMutedFor(isDark)),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: highlight ?? AppColors.textPrimaryFor(isDark),
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(
          l10n.aiMetricSprint,
          status.activeSprintName ?? l10n.aiMetricNoSprint,
        ),
        chip(l10n.aiMetricOpen, '${status.openIssuesCount}'),
        chip(
          l10n.aiMetricBlockers,
          '${status.blockerCount}',
          highlight: status.blockerCount > 0 ? AppColors.errorFor(isDark) : null,
        ),
        chip(
          l10n.aiMetricStale,
          '${status.staleCount}',
          highlight: status.staleCount > 0 ? AppColors.warningFor(isDark) : null,
        ),
        chip(l10n.aiMetricUnestimated, '${status.unestimatedBacklogCount}'),
      ],
    );
  }

  Widget _buildErrorBanner(bool isDark, String message, VoidCallback onDismiss) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.dangerSoftFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: AppColors.errorFor(isDark).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: AppColors.errorFor(isDark)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: AppColors.textPrimaryFor(isDark)),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 16, color: AppColors.textMutedFor(isDark)),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
