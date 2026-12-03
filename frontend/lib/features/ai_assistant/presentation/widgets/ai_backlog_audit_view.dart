import 'package:flutter/material.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/shared/widgets/app_card.dart';

class AiBacklogAuditView extends StatelessWidget {
  final bool isAuditing;
  final bool hasRunAudit;
  final String? summary;
  final int auditedCount;
  final List<AiBacklogAuditSuggestion> suggestions;
  final bool canWriteIssues;
  final Future<void> Function() onRunAudit;
  final ValueChanged<AiBacklogAuditSuggestion> onUpdateSuggestion;
  final Future<void> Function(String issueId) onApplyPatch;
  final Future<void> Function(String issueId) onOpenIssue;

  const AiBacklogAuditView({
    super.key,
    required this.isAuditing,
    required this.hasRunAudit,
    this.summary,
    required this.auditedCount,
    required this.suggestions,
    required this.canWriteIssues,
    required this.onRunAudit,
    required this.onUpdateSuggestion,
    required this.onApplyPatch,
    required this.onOpenIssue,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      children: [
        if (!canWriteIssues) ...[
          Container(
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
          ),
          const SizedBox(height: 12),
        ],
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.aiAuditDescription,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondaryFor(isDark),
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              FilledButton.icon(
                key: const Key('ai_scan_backlog_btn'),
                onPressed: isAuditing ? null : onRunAudit,
                icon: isAuditing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.fact_check_outlined, size: 16),
                label: Text(isAuditing ? l10n.aiScanningBacklog : l10n.aiScanBacklog),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentSolidFor(isDark),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ],
          ),
        ),
        if (hasRunAudit) ...[
          const SizedBox(height: 14),
          if (summary != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                summary!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimaryFor(isDark),
                ),
              ),
            ),
          if (suggestions.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.verified_rounded,
                    color: AppColors.successFor(isDark),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    l10n.aiNoAuditGaps,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                ],
              ),
            )
          else
            ...suggestions.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _AiAuditSuggestionCard(
                  key: ValueKey(item.issueId),
                  suggestion: item,
                  canWriteIssues: canWriteIssues,
                  onChanged: onUpdateSuggestion,
                  onApply: () => onApplyPatch(item.issueId),
                  onOpenIssue: () => onOpenIssue(item.issueId),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _AiAuditSuggestionCard extends StatefulWidget {
  final AiBacklogAuditSuggestion suggestion;
  final bool canWriteIssues;
  final ValueChanged<AiBacklogAuditSuggestion> onChanged;
  final Future<void> Function() onApply;
  final Future<void> Function() onOpenIssue;

  const _AiAuditSuggestionCard({
    super.key,
    required this.suggestion,
    required this.canWriteIssues,
    required this.onChanged,
    required this.onApply,
    required this.onOpenIssue,
  });

  @override
  State<_AiAuditSuggestionCard> createState() => _AiAuditSuggestionCardState();
}

class _AiAuditSuggestionCardState extends State<_AiAuditSuggestionCard> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _estCtrl;
  late final TextEditingController _labelCtrl;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.suggestion.suggestedDescription ?? '');
    _estCtrl = TextEditingController(
      text: widget.suggestion.suggestedEstimate != null
          ? widget.suggestion.suggestedEstimate!.toString()
          : '',
    );
    _labelCtrl = TextEditingController(text: widget.suggestion.suggestedLabel ?? '');
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _estCtrl.dispose();
    _labelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final s = widget.suggestion;
    final editable = !s.isApplied && !s.isApplying;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ActionChip(
                label: Text(
                  s.issueKey,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accentFor(isDark),
                  ),
                ),
                backgroundColor: AppColors.accentSoftFor(isDark),
                side: BorderSide.none,
                onPressed: widget.onOpenIssue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                ),
              ),
              if (s.isApplied)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.greenSoftFor(isDark),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 14,
                        color: AppColors.successFor(isDark),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l10n.aiAppliedBadge,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.successFor(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: s.gaps.map((gap) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.warningSoftFor(isDark),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.aiGapLabel(gap),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.warningFor(isDark),
                  ),
                ),
              );
            }).toList(),
          ),
          if (s.currentDescription != null &&
              s.currentDescription!.trim().isNotEmpty &&
              s.suggestedDescription != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surface2For(isDark),
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                border: Border.all(color: AppColors.borderSoftFor(isDark)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.aiCurrentDescriptionLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMutedFor(isDark),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.currentDescription!,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondaryFor(isDark),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (s.suggestedDescription != null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              enabled: editable,
              minLines: 3,
              maxLines: 7,
              style: TextStyle(fontSize: 12.5, color: AppColors.textPrimaryFor(isDark)),
              decoration: InputDecoration(
                labelText: l10n.aiSuggestedDescriptionLabel,
                alignLabelWithHint: true,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => widget.onChanged(
                v.trim().isEmpty
                    ? s.copyWith(clearSuggestedDescription: true)
                    : s.copyWith(suggestedDescription: v),
              ),
            ),
          ],
          if (s.suggestedEstimate != null || s.suggestedLabel != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (s.suggestedEstimate != null)
                  SizedBox(
                    width: 140,
                    child: TextField(
                      controller: _estCtrl,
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
                              ? s.copyWith(clearSuggestedEstimate: true)
                              : s.copyWith(suggestedEstimate: parsed),
                        );
                      },
                    ),
                  ),
                if (s.suggestedLabel != null)
                  SizedBox(
                    width: 160,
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
                              ? s.copyWith(clearSuggestedLabel: true)
                              : s.copyWith(suggestedLabel: trimmed),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ],
          if (!s.isApplied) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: Key('ai_apply_patch_${s.issueId}'),
                onPressed: (widget.canWriteIssues && !s.isApplying) ? widget.onApply : null,
                icon: s.isApplying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: Text(l10n.aiApplyPatch),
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
