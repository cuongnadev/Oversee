import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';

/// Framed Markdown Description editor matching Figma node `25:1722`–`25:1765`.
class IssueDescriptionEditor extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isSaving;
  final VoidCallback onSave;

  const IssueDescriptionEditor({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isSaving,
    required this.onSave,
  });

  @override
  State<IssueDescriptionEditor> createState() => _IssueDescriptionEditorState();
}

class _IssueDescriptionEditorState extends State<IssueDescriptionEditor> {
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (!widget.focusNode.hasFocus && _isEditing) {
      widget.onSave();
    }
  }

  void _enterEditMode() {
    if (!_isEditing) {
      setState(() => _isEditing = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.focusNode.requestFocus();
      });
    }
  }

  void _toggleMode() {
    if (_isEditing) {
      widget.onSave();
      setState(() => _isEditing = false);
    } else {
      _enterEditMode();
    }
  }

  void _applyMarkdown(String prefix, {String suffix = '', bool linePrefix = false}) {
    _enterEditMode();
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    if (linePrefix) {
      final needsNewline = start > 0 && text[start - 1] != '\n';
      final insert = '${needsNewline ? '\n' : ''}$prefix';
      final nextText = text.replaceRange(start, end, insert);
      widget.controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + insert.length),
      );
    } else {
      final selected = start < end ? text.substring(start, end) : 'text';
      final replacement = '$prefix$selected$suffix';
      final nextText = text.replaceRange(start, end, replacement);
      widget.controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection(
          baseOffset: start + prefix.length,
          extentOffset: start + prefix.length + selected.length,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final surfaceColor = AppColors.surfaceFor(isDark);
    final bodyBg = isDark ? AppColors.surface2For(isDark) : AppColors.bgLight;
    final borderColor = AppColors.borderFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.issueDescription,
              style: TextStyle(
                color: textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              widget.isSaving ? l10n.savingEllipsis : l10n.autoSaved,
              style: TextStyle(color: textMuted, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: bodyBg,
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            border: Border.all(color: borderColor, width: 0.7),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Formatting toolbar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  border: Border(bottom: BorderSide(color: borderColor, width: 0.7)),
                ),
                child: Row(
                  children: [
                    _ToolbarButton(
                      isDark: isDark,
                      tooltip: 'Heading 2',
                      onTap: () => _applyMarkdown('## ', linePrefix: true),
                      child: Text(
                        'H2',
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _ToolbarButton(
                      isDark: isDark,
                      tooltip: 'Bold',
                      onTap: () => _applyMarkdown('**', suffix: '**'),
                      child: Text(
                        'B',
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _ToolbarButton(
                      isDark: isDark,
                      tooltip: 'Bullet list',
                      onTap: () => _applyMarkdown('- ', linePrefix: true),
                      child: Icon(Icons.format_list_bulleted_rounded, size: 14, color: textSecondary),
                    ),
                    _ToolbarButton(
                      isDark: isDark,
                      tooltip: 'Checklist',
                      onTap: () => _applyMarkdown('- [ ] ', linePrefix: true),
                      child: Icon(Icons.check_box_outlined, size: 13.5, color: textSecondary),
                    ),
                    _ToolbarButton(
                      isDark: isDark,
                      tooltip: 'Inline code',
                      onTap: () => _applyMarkdown('`', suffix: '`'),
                      child: Icon(Icons.code_rounded, size: 14, color: textSecondary),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: _toggleMode,
                      borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      hoverColor: AppColors.hoverFor(isDark),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isEditing ? Icons.visibility_outlined : Icons.edit_outlined,
                              size: 12,
                              color: textSecondary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _isEditing ? l10n.previewLabel : l10n.editLabel,
                              style: TextStyle(
                                color: textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Editor / Markdown body
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 136),
                child: _isEditing
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: widget.focusNode,
                          minLines: 5,
                          maxLines: null,
                          style: TextStyle(color: textPrimary, fontSize: 12.5, height: 1.65),
                          decoration: InputDecoration(
                            hintText: l10n.descriptionPlaceholder,
                            hintStyle: TextStyle(color: textMuted, fontSize: 12.5),
                            border: InputBorder.none,
                            isCollapsed: true,
                          ),
                        ),
                      )
                    : InkWell(
                        onTap: _enterEditMode,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: widget.controller.text.trim().isEmpty
                              ? Text(
                                  l10n.noDescriptionYet,
                                  style: TextStyle(color: textMuted, fontSize: 12.5, height: 1.6),
                                )
                              : MarkdownBody(
                                  data: widget.controller.text,
                                  styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                                    p: TextStyle(color: textSecondary, fontSize: 12.5, height: 1.75),
                                    h1: TextStyle(
                                      color: textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    h2: TextStyle(
                                      color: textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    h3: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    code: TextStyle(
                                      backgroundColor: surfaceColor,
                                      color: AppColors.infoFor(isDark),
                                      fontSize: 11.5,
                                      fontFamily: 'Consolas',
                                    ),
                                  ),
                                ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final bool isDark;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  const _ToolbarButton({
    required this.isDark,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        hoverColor: AppColors.hoverFor(isDark),
        child: SizedBox(
          width: 24,
          height: 24,
          child: Center(child: child),
        ),
      ),
    );
  }
}
