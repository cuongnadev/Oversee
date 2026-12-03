import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/features/ai_assistant/domain/ai_slash_command.dart';
import 'package:frontend/features/ai_assistant/presentation/widgets/ai_slash_command_popup.dart';
import 'package:frontend/shared/widgets/app_card.dart';

class AiCopilotChatView extends StatefulWidget {
  final List<AiChatMessage> messages;
  final bool isSending;
  final Future<void> Function(String text) onSend;
  final Future<void> Function(String issueId) onOpenIssue;

  const AiCopilotChatView({
    super.key,
    required this.messages,
    required this.isSending,
    required this.onSend,
    required this.onOpenIssue,
  });

  @override
  State<AiCopilotChatView> createState() => _AiCopilotChatViewState();
}

class _AiCopilotChatViewState extends State<AiCopilotChatView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final FocusNode _inputFocusNode;
  List<AiSlashCommand> _matchedCommands = const [];
  int _selectedCommandIndex = 0;
  bool _popupDismissed = false;

  bool get _isPopupVisible =>
      !_popupDismissed && _matchedCommands.isNotEmpty && !widget.isSending;

  @override
  void initState() {
    super.initState();
    _inputFocusNode = FocusNode(onKeyEvent: _handleComposerKeyEvent);
    _controller.addListener(_handleTextChanged);
  }

  @override
  void didUpdateWidget(covariant AiCopilotChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.messages.length != oldWidget.messages.length ||
        widget.isSending != oldWidget.isSending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _controller.dispose();
    _scrollController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final nextMatches = AiSlashCommand.matchInput(_controller.text);
    final listChanged = nextMatches.length != _matchedCommands.length ||
        !_sameCommandOrder(nextMatches, _matchedCommands);

    if (listChanged || _popupDismissed) {
      setState(() {
        _matchedCommands = nextMatches;
        _popupDismissed = false;
        if (nextMatches.isEmpty) {
          _selectedCommandIndex = 0;
        } else if (listChanged) {
          _selectedCommandIndex = 0;
        } else {
          _selectedCommandIndex = _selectedCommandIndex.clamp(0, nextMatches.length - 1);
        }
      });
    }
  }

  bool _sameCommandOrder(List<AiSlashCommand> a, List<AiSlashCommand> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  void _insertCommand(AiSlashCommand cmd) {
    final inserted = cmd.insertionText;
    _controller.value = TextEditingValue(
      text: inserted,
      selection: TextSelection.collapsed(offset: inserted.length),
    );
    setState(() {
      _matchedCommands = const [];
      _selectedCommandIndex = 0;
      _popupDismissed = false;
    });
    _inputFocusNode.requestFocus();
  }

  KeyEventResult _handleComposerKeyEvent(FocusNode node, KeyEvent event) {
    final isPressOrRepeat = event is KeyDownEvent || event is KeyRepeatEvent;
    if (!isPressOrRepeat) return KeyEventResult.ignored;

    if (_isPopupVisible) {
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        setState(() {
          _selectedCommandIndex = (_selectedCommandIndex + 1) % _matchedCommands.length;
        });
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() {
          _selectedCommandIndex =
              (_selectedCommandIndex - 1 + _matchedCommands.length) % _matchedCommands.length;
        });
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.tab) {
        _insertCommand(_matchedCommands[_selectedCommandIndex]);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _popupDismissed = true);
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.enter &&
          !HardwareKeyboard.instance.isShiftPressed) {
        final selected = _matchedCommands[_selectedCommandIndex];
        _controller.clear();
        _submit(selected.commandText);
        return KeyEventResult.handled;
      }
    }

    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _submit();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> _submit([String? overrideText]) async {
    final text = (overrideText ?? _controller.text).trim();
    if (text.isEmpty || widget.isSending) return;
    if (overrideText == null) {
      _controller.clear();
    }
    await widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Column(
      children: [
        Expanded(
          child: widget.messages.isEmpty
              ? _buildEmptyStarterState(context, isDark, l10n)
              : ListView.separated(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
                  itemCount: widget.messages.length + (widget.isSending ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index >= widget.messages.length) {
                      return _buildThinkingBubble(isDark, l10n);
                    }
                    return _buildMessageBubble(context, widget.messages[index], isDark, l10n);
                  },
                ),
        ),
        const SizedBox(height: 8),
        if (_isPopupVisible)
          AiSlashCommandPopup(
            commands: _matchedCommands,
            selectedIndex: _selectedCommandIndex,
            onHoverIndex: (idx) {
              if (idx != _selectedCommandIndex) {
                setState(() => _selectedCommandIndex = idx);
              }
            },
            onSelectCommand: _insertCommand,
          ),
        _buildComposer(context, isDark, l10n),
      ],
    );
  }

  Widget _buildEmptyStarterState(BuildContext context, bool isDark, AppLocalizations l10n) {
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final starterPrompts = <(IconData, String)>[
      (Icons.warning_amber_rounded, l10n.aiPromptSprintRisk),
      (Icons.summarize_outlined, l10n.aiPromptStandup),
      (Icons.people_outline_rounded, l10n.aiPromptWorkload),
      (Icons.description_outlined, l10n.aiPromptDocs),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: AppCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.auto_awesome_rounded, color: accent, size: 24),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.aiChatWelcomeTitle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.aiChatWelcomeSubtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondaryFor(isDark),
                    height: 1.45,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: starterPrompts.map((entry) {
                    return ActionChip(
                      avatar: Icon(entry.$1, size: 16, color: accent),
                      label: Text(
                        entry.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                      backgroundColor: AppColors.surface2For(isDark),
                      side: BorderSide(color: AppColors.borderFor(isDark)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      ),
                      onPressed: widget.isSending ? null : () => _submit(entry.$2),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    BuildContext context,
    AiChatMessage msg,
    bool isDark,
    AppLocalizations l10n,
  ) {
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);

    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: BorderRadius.circular(AppColors.radiusLg),
              border: Border.all(color: accent.withValues(alpha: 0.28)),
            ),
            child: SelectableText(
              msg.content,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textPrimaryFor(isDark),
                height: 1.45,
              ),
            ),
          ),
        ),
      );
    }

    final isLlm = msg.mode == 'llm';
    final modeText = isLlm
        ? (msg.model != null && msg.model!.isNotEmpty ? msg.model! : l10n.aiLlmBadge)
        : l10n.aiModeFallbackTag;
    final badgeColor = isLlm ? AppColors.successFor(isDark) : AppColors.warningFor(isDark);
    final badgeBg = isLlm ? AppColors.greenSoftFor(isDark) : AppColors.warningSoftFor(isDark);

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    l10n.aiAssistantTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryFor(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      modeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MarkdownBody(
                data: msg.content,
                selectable: true,
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textPrimaryFor(isDark),
                    height: 1.5,
                  ),
                  h3: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                  h4: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                  listBullet: TextStyle(color: AppColors.textSecondaryFor(isDark)),
                  code: TextStyle(
                    fontSize: 12,
                    color: accent,
                    backgroundColor: AppColors.surface2For(isDark),
                  ),
                  tableHead: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryFor(isDark),
                  ),
                  tableBody: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondaryFor(isDark),
                  ),
                  tableBorder: TableBorder.all(
                    color: AppColors.borderFor(isDark),
                    width: 0.8,
                  ),
                  blockquoteDecoration: BoxDecoration(
                    color: AppColors.surface2For(isDark),
                    border: Border(left: BorderSide(color: accent, width: 3)),
                  ),
                ),
              ),
              if (msg.referencedIssues.isNotEmpty) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: AppColors.borderSoftFor(isDark)),
                const SizedBox(height: 8),
                Text(
                  l10n.aiReferencedIssues,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMutedFor(isDark),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: msg.referencedIssues.map((refIssue) {
                    return ActionChip(
                      key: Key('ai_ref_chip_${refIssue.issueKey}'),
                      avatar: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: refIssue.priority.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(
                        '${refIssue.issueKey} · ${refIssue.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                      backgroundColor: AppColors.surface2For(isDark),
                      side: BorderSide(color: AppColors.borderFor(isDark)),
                      onPressed: () => widget.onOpenIssue(refIssue.id),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThinkingBubble(bool isDark, AppLocalizations l10n) {
    return Align(
      alignment: Alignment.centerLeft,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accentFor(isDark),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              l10n.aiThinking,
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondaryFor(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(BuildContext context, bool isDark, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const Key('ai_chat_input'),
              focusNode: _inputFocusNode,
              controller: _controller,
              enabled: !widget.isSending,
              minLines: 1,
              maxLines: 4,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textPrimaryFor(isDark),
              ),
              decoration: InputDecoration(
                hintText: l10n.aiChatInputHint,
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: AppColors.textMutedFor(isDark),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('ai_chat_send_btn'),
            onPressed: widget.isSending ? null : () => _submit(),
            icon: widget.isSending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded, size: 15),
            label: Text(l10n.aiSend),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentSolidFor(isDark),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
