import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/features/sprint/domain/sprint_model.dart';
import 'package:frontend/shared/widgets/app_card.dart';

const List<IssueType> _kTopLevelProposalTypes = [
  IssueType.task,
  IssueType.story,
  IssueType.bug,
  IssueType.epic,
];

class AiTriageView extends StatefulWidget {
  final List<SprintModel> assignableSprints;
  final String? selectedSprintId;
  final bool isGenerating;
  final String? summary;
  final String? mode;
  final String? model;
  final List<AiIssueProposal> proposals;
  final bool canWriteIssues;
  final ValueChanged<String?> onSelectSprint;
  final Future<void> Function(String rawText) onGenerate;
  final ValueChanged<AiIssueProposal> onUpdateProposal;
  final ValueChanged<String> onDismissProposal;
  final Future<void> Function(String localId) onApproveProposal;
  final Future<void> Function() onApproveAll;
  final Future<void> Function(String issueId) onOpenIssue;

  const AiTriageView({
    super.key,
    required this.assignableSprints,
    required this.selectedSprintId,
    required this.isGenerating,
    this.summary,
    this.mode,
    this.model,
    required this.proposals,
    required this.canWriteIssues,
    required this.onSelectSprint,
    required this.onGenerate,
    required this.onUpdateProposal,
    required this.onDismissProposal,
    required this.onApproveProposal,
    required this.onApproveAll,
    required this.onOpenIssue,
  });

  @override
  State<AiTriageView> createState() => _AiTriageViewState();
}

class _AiTriageViewState extends State<AiTriageView> {
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final pendingCount = widget.proposals.where((p) => !p.isCreated).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      children: [
        if (!widget.canWriteIssues) ...[
          _buildReadOnlyBanner(isDark, l10n),
          const SizedBox(height: 12),
        ],
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.aiTriageInputLabel,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimaryFor(isDark),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ai_triage_notes_input'),
                controller: _notesController,
                minLines: 4,
                maxLines: 8,
                style: TextStyle(fontSize: 13, color: AppColors.textPrimaryFor(isDark)),
                decoration: InputDecoration(
                  hintText: l10n.aiTriageInputHint,
                  hintStyle: TextStyle(fontSize: 12.5, color: AppColors.textMutedFor(isDark)),
                  filled: true,
                  fillColor: AppColors.surface2For(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    borderSide: BorderSide(color: AppColors.borderFor(isDark)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    borderSide: BorderSide(color: AppColors.borderFor(isDark)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: widget.assignableSprints
                              .any((s) => s.id == widget.selectedSprintId)
                          ? widget.selectedSprintId
                          : null,
                      decoration: InputDecoration(
                        labelText: l10n.aiTargetSprintLabel,
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surface2For(isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        ),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(l10n.productBacklog, overflow: TextOverflow.ellipsis),
                        ),
                        ...widget.assignableSprints.map(
                          (sp) => DropdownMenuItem<String?>(
                            value: sp.id,
                            child: Text(sp.name, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: widget.onSelectSprint,
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('ai_triage_generate_btn'),
                    onPressed: widget.isGenerating
                        ? null
                        : () => widget.onGenerate(_notesController.text),
                    icon: widget.isGenerating
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: Text(
                      widget.isGenerating
                          ? l10n.aiGeneratingProposals
                          : l10n.aiGenerateProposals,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accentSolidFor(isDark),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.summary != null || widget.proposals.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.summary ?? '',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
              ),
              if (pendingCount > 1 && widget.canWriteIssues)
                FilledButton.tonalIcon(
                  key: const Key('ai_triage_create_all_btn'),
                  onPressed: widget.onApproveAll,
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: Text('${l10n.aiCreateAll} ($pendingCount)'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...widget.proposals.map(
            (proposal) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _AiProposalCard(
                key: ValueKey(proposal.localId),
                proposal: proposal,
                canWriteIssues: widget.canWriteIssues,
                onChanged: widget.onUpdateProposal,
                onDismiss: () => widget.onDismissProposal(proposal.localId),
                onApprove: () => widget.onApproveProposal(proposal.localId),
                onOpenCreated: proposal.createdIssueId != null
                    ? () => widget.onOpenIssue(proposal.createdIssueId!)
                    : null,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReadOnlyBanner(bool isDark, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSoftFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: AppColors.warningFor(isDark).withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.warningFor(isDark)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.aiViewerReadOnlyNotice,
              style: TextStyle(fontSize: 12.5, color: AppColors.textPrimaryFor(isDark)),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiProposalCard extends StatefulWidget {
  final AiIssueProposal proposal;
  final bool canWriteIssues;
  final ValueChanged<AiIssueProposal> onChanged;
  final VoidCallback onDismiss;
  final Future<void> Function() onApprove;
  final Future<void> Function()? onOpenCreated;

  const _AiProposalCard({
    super.key,
    required this.proposal,
    required this.canWriteIssues,
    required this.onChanged,
    required this.onDismiss,
    required this.onApprove,
    this.onOpenCreated,
  });

  @override
  State<_AiProposalCard> createState() => _AiProposalCardState();
}

class _AiProposalCardState extends State<_AiProposalCard> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _labelCtrl;
  late final TextEditingController _estimateCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.proposal.title);
    _descCtrl = TextEditingController(text: widget.proposal.description);
    _labelCtrl = TextEditingController(text: widget.proposal.label ?? '');
    _estimateCtrl = TextEditingController(
      text: widget.proposal.estimate != null ? widget.proposal.estimate!.toString() : '',
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _labelCtrl.dispose();
    _estimateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final p = widget.proposal;
    final editable = !p.isCreated && !p.isSubmitting;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _titleCtrl,
                  enabled: editable,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.aiTitleField,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => widget.onChanged(p.copyWith(title: v)),
                ),
              ),
              const SizedBox(width: 8),
              if (p.isCreated)
                ActionChip(
                  avatar: Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppColors.successFor(isDark),
                  ),
                  label: Text(
                    '${l10n.aiCreatedBadge} · ${p.createdIssueKey ?? ''}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.successFor(isDark),
                    ),
                  ),
                  backgroundColor: AppColors.greenSoftFor(isDark),
                  onPressed: widget.onOpenCreated,
                )
              else
                IconButton(
                  tooltip: l10n.aiDismiss,
                  onPressed: p.isSubmitting ? null : widget.onDismiss,
                  icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textMutedFor(isDark)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 145,
                child: DropdownButtonFormField<IssueType>(
                  isExpanded: true,
                  initialValue: _kTopLevelProposalTypes.contains(p.type) ? p.type : IssueType.task,
                  decoration: InputDecoration(
                    labelText: l10n.aiTypeField,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: _kTopLevelProposalTypes
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t.label, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: editable
                      ? (v) {
                          if (v != null) widget.onChanged(p.copyWith(type: v));
                        }
                      : null,
                ),
              ),
              SizedBox(
                width: 145,
                child: DropdownButtonFormField<IssuePriority>(
                  isExpanded: true,
                  initialValue: p.priority,
                  decoration: InputDecoration(
                    labelText: l10n.priorityLabelField,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: IssuePriority.values
                      .map((pr) => DropdownMenuItem(
                            value: pr,
                            child: Text(pr.label, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: editable
                      ? (v) {
                          if (v != null) widget.onChanged(p.copyWith(priority: v));
                        }
                      : null,
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _estimateCtrl,
                  enabled: editable,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: l10n.aiEstimateField,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) {
                    final parsed = double.tryParse(v.trim());
                    widget.onChanged(
                      parsed == null
                          ? p.copyWith(clearEstimate: true)
                          : p.copyWith(estimate: parsed),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _labelCtrl,
                  enabled: editable,
                  decoration: InputDecoration(
                    labelText: l10n.labelField,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) {
                    final trimmed = v.trim();
                    widget.onChanged(
                      trimmed.isEmpty
                          ? p.copyWith(clearLabel: true)
                          : p.copyWith(label: trimmed),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            enabled: editable,
            minLines: 3,
            maxLines: 6,
            style: TextStyle(fontSize: 12.5, color: AppColors.textPrimaryFor(isDark)),
            decoration: InputDecoration(
              labelText: l10n.aiDescriptionField,
              alignLabelWithHint: true,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => widget.onChanged(p.copyWith(description: v)),
          ),
          if (p.rationale != null && p.rationale!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              p.rationale!,
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: AppColors.textSecondaryFor(isDark),
              ),
            ),
          ],
          if (!p.isCreated) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: Key('ai_approve_proposal_${p.localId}'),
                onPressed: (widget.canWriteIssues && !p.isSubmitting && p.title.trim().isNotEmpty)
                    ? widget.onApprove
                    : null,
                icon: p.isSubmitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.add_task_rounded, size: 16),
                label: Text(l10n.aiApproveCreate),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentSolidFor(isDark),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
