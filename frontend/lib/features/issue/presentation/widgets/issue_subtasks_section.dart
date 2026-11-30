import 'package:flutter/material.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';

/// Subtasks checklist section matching Figma node `25:1766`–`25:1808`.
class IssueSubtasksSection extends StatefulWidget {
  final List<IssueModel> subIssues;
  final int completedCount;
  final int totalCount;
  final double progress;
  final bool isCreating;
  final Future<void> Function(String title) onCreateSubTask;
  final Future<void> Function(String subId, bool isDone) onToggleSubTask;
  final Future<void> Function(String subId) onDeleteSubTask;

  const IssueSubtasksSection({
    super.key,
    required this.subIssues,
    required this.completedCount,
    required this.totalCount,
    required this.progress,
    required this.isCreating,
    required this.onCreateSubTask,
    required this.onToggleSubTask,
    required this.onDeleteSubTask,
  });

  @override
  State<IssueSubtasksSection> createState() => _IssueSubtasksSectionState();
}

class _IssueSubtasksSectionState extends State<IssueSubtasksSection> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isCreating) return;
    await widget.onCreateSubTask(text);
    if (mounted) {
      _controller.clear();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final borderColor = AppColors.borderFor(isDark);
    final surface2 = AppColors.surface2For(isDark);
    final surface3 = AppColors.surface3For(isDark);
    final successColor = AppColors.successFor(isDark);
    final percent = (widget.progress * 100).round();
    final hasInput = _controller.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section header: Subtasks [x/y] ... p%
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.subtasksLabel,
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: surface3,
                    borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  ),
                  child: Text(
                    '${widget.completedCount}/${widget.totalCount}',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              '$percent%',
              style: TextStyle(color: textMuted, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 4px pill progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: widget.progress,
            minHeight: 4,
            backgroundColor: surface3,
            valueColor: AlwaysStoppedAnimation<Color>(successColor),
          ),
        ),
        const SizedBox(height: 4),

        // Subtask rows
        for (final sub in widget.subIssues) _buildSubtaskRow(sub, isDark, borderSoft, textPrimary, textMuted, successColor),

        // Inline add subtask form
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.add_rounded, size: 15, color: textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _controller,
                style: TextStyle(color: textPrimary, fontSize: 11.5),
                decoration: InputDecoration(
                  hintText: l10n.addSubtaskPlaceholder,
                  hintStyle: TextStyle(color: textMuted, fontSize: 11.5),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(width: 8),
            Opacity(
              opacity: hasInput && !widget.isCreating ? 1.0 : 0.45,
              child: InkWell(
                onTap: hasInput && !widget.isCreating ? _submit : null,
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: surface2,
                    borderRadius: BorderRadius.circular(AppColors.radiusMd),
                    border: Border.all(color: borderColor, width: 0.7),
                  ),
                  child: widget.isCreating
                      ? SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: AppColors.accentFor(isDark),
                          ),
                        )
                      : Text(
                          l10n.addButton,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSubtaskRow(
    IssueModel sub,
    bool isDark,
    Color borderSoft,
    Color textPrimary,
    Color textMuted,
    Color successColor,
  ) {
    final isDone = sub.status == IssueStatus.done || sub.status == IssueStatus.canceled;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: borderSoft, width: 0.7)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Checkbox(
              value: isDone,
              activeColor: successColor,
              checkColor: Colors.white,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: textMuted, width: 1.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
              onChanged: (val) {
                if (val != null) widget.onToggleSubTask(sub.id, val);
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              sub.title,
              style: TextStyle(
                color: isDone ? textMuted : textPrimary,
                fontSize: 11.5,
                decoration: isDone ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          InkWell(
            onTap: () => widget.onDeleteSubTask(sub.id),
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            hoverColor: AppColors.hoverFor(isDark),
            child: SizedBox(
              width: 26,
              height: 26,
              child: Icon(Icons.close_rounded, size: 13, color: textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
