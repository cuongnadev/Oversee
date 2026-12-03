import 'package:flutter/material.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/features/ai_assistant/domain/ai_slash_command.dart';

/// Floating command suggestion popup anchored directly above the Copilot chat composer.
class AiSlashCommandPopup extends StatefulWidget {
  final List<AiSlashCommand> commands;
  final int selectedIndex;
  final ValueChanged<int> onHoverIndex;
  final ValueChanged<AiSlashCommand> onSelectCommand;

  const AiSlashCommandPopup({
    super.key,
    required this.commands,
    required this.selectedIndex,
    required this.onHoverIndex,
    required this.onSelectCommand,
  });

  @override
  State<AiSlashCommandPopup> createState() => _AiSlashCommandPopupState();
}

class _AiSlashCommandPopupState extends State<AiSlashCommandPopup> {
  static const double _itemExtent = 50.0;
  final ScrollController _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant AiSlashCommandPopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex ||
        widget.commands.length != oldWidget.commands.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureSelectedVisible());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureSelectedVisible() {
    if (!_scrollController.hasClients || widget.commands.isEmpty) return;
    final itemTop = widget.selectedIndex * _itemExtent;
    final itemBottom = itemTop + _itemExtent;
    final viewTop = _scrollController.offset;
    final viewHeight = _scrollController.position.viewportDimension;
    final viewBottom = viewTop + viewHeight;

    double? target;
    if (itemTop < viewTop) {
      target = itemTop;
    } else if (itemBottom > viewBottom) {
      target = itemBottom - viewHeight;
    }
    if (target != null) {
      _scrollController.jumpTo(
        target.clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 270),
        child: Container(
          key: const Key('ai_slash_command_popup'),
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: AppColors.surfaceFor(isDark),
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            border: Border.all(color: AppColors.borderFor(isDark)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.09),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.surface2For(isDark),
                    border: Border(
                      bottom: BorderSide(color: AppColors.borderSoftFor(isDark)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.terminal_rounded, size: 13, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        l10n.aiSlashHeader,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        l10n.aiSlashHint,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMutedFor(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    controller: _scrollController,
                    shrinkWrap: true,
                    itemExtent: _itemExtent,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: widget.commands.length,
                    itemBuilder: (context, index) {
                      final cmd = widget.commands[index];
                      final isSelected = index == widget.selectedIndex;
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) => widget.onHoverIndex(index),
                        child: InkWell(
                          key: Key('ai_slash_cmd_${cmd.trigger}'),
                          onTap: () => widget.onSelectCommand(cmd),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected ? accentSoft : Colors.transparent,
                              border: Border(
                                left: BorderSide(
                                  color: isSelected ? accent : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  cmd.icon,
                                  size: 16,
                                  color: isSelected
                                      ? accent
                                      : AppColors.textSecondaryFor(isDark),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            cmd.commandText,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: isSelected
                                                  ? accent
                                                  : AppColors.textPrimaryFor(isDark),
                                            ),
                                          ),
                                          if (cmd.argumentHint != null) ...[
                                            const SizedBox(width: 5),
                                            Text(
                                              cmd.argumentHint!,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textMutedFor(isDark),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        cmd.description(l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondaryFor(isDark),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    key: Key('ai_slash_selected_${cmd.trigger}'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceFor(isDark),
                                      borderRadius:
                                          BorderRadius.circular(AppColors.radiusSm),
                                      border: Border.all(
                                        color: accent.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Text(
                                      'Tab',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
