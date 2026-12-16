import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/chat/domain/chat_models.dart';
import 'package:frontend/shared/widgets/app_buttons.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';
import 'package:frontend/shared/widgets/app_empty_state.dart';
import 'package:frontend/shared/widgets/app_skeleton.dart';

/// Modal picker allowing users to search and cite/quote a project Issue or Document in chat.
class ChatCitationPickerDialog extends StatefulWidget {
  final Future<List<CitableItemModel>> Function({String? query}) onSearch;

  const ChatCitationPickerDialog({
    super.key,
    required this.onSearch,
  });

  static Future<ChatReferenceInputModel?> show(
    BuildContext context, {
    required Future<List<CitableItemModel>> Function({String? query}) onSearch,
  }) {
    return showAnimatedDialog<ChatReferenceInputModel>(
      context: context,
      builder: (_) => ChatCitationPickerDialog(onSearch: onSearch),
    );
  }

  @override
  State<ChatCitationPickerDialog> createState() =>
      _ChatCitationPickerDialogState();
}

class _ChatCitationPickerDialogState extends State<ChatCitationPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _quoteController = TextEditingController();
  Timer? _debounce;
  ChatReferenceType? _filterType;
  List<CitableItemModel> _items = const [];
  CitableItemModel? _selected;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _quoteController.dispose();
    super.dispose();
  }

  Future<void> _load([String? query]) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await widget.onSearch(query: query);
      if (!mounted) return;
      setState(() {
        _items = results;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _load(val.trim().isEmpty ? null : val.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surfaceFor(isDark);
    final surface2 = AppColors.surface2For(isDark);
    final border = AppColors.borderFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final accent = AppColors.accentFor(isDark);
    final accentSoft = AppColors.accentSoftFor(isDark);
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);

    final filtered = _filterType == null
        ? _items
        : _items.where((i) => i.refType == _filterType).toList();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 580),
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            border: Border.all(color: border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
                child: Row(
                  children: [
                    Icon(Icons.format_quote_rounded, size: 18, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cite Issue or Document',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 18, color: textMuted),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: borderSoft),

              // Search & Filter Tabs
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        style: TextStyle(fontSize: 13, color: textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search issues or documents...',
                          hintStyle: TextStyle(fontSize: 12.5, color: textMuted),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: textMuted,
                          ),
                          filled: true,
                          fillColor: surface2,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 10),
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppColors.radiusMd),
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppColors.radiusMd),
                            borderSide: BorderSide(color: border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        _buildFilterChip(
                          label: 'All',
                          selected: _filterType == null,
                          accent: accent,
                          accentSoft: accentSoft,
                          surface2: surface2,
                          border: border,
                          textSecondary: textSecondary,
                          onTap: () => setState(() => _filterType = null),
                        ),
                        _buildFilterChip(
                          label: 'Issues',
                          selected: _filterType == ChatReferenceType.issue,
                          accent: accent,
                          accentSoft: accentSoft,
                          surface2: surface2,
                          border: border,
                          textSecondary: textSecondary,
                          onTap: () => setState(
                            () => _filterType = ChatReferenceType.issue,
                          ),
                        ),
                        _buildFilterChip(
                          label: 'Documents',
                          selected: _filterType == ChatReferenceType.document,
                          accent: accent,
                          accentSoft: accentSoft,
                          surface2: surface2,
                          border: border,
                          textSecondary: textSecondary,
                          onTap: () => setState(
                            () => _filterType = ChatReferenceType.document,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Results
              Flexible(
                child: _isLoading
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(
                            3,
                            (_) => const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: AppSkeleton(height: 44),
                            ),
                          ),
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.errorFor(isDark),
                                ),
                              ),
                            ),
                          )
                        : filtered.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(20),
                                child: AppEmptyState(
                                  icon: Icons.find_in_page_outlined,
                                  title: 'No matching items',
                                  description:
                                      'Try a different keyword to find Issues or Documents.',
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    Divider(height: 1, color: borderSoft),
                                itemBuilder: (context, idx) {
                                  final item = filtered[idx];
                                  final isSelected = _selected == item;
                                  final isIssue =
                                      item.refType == ChatReferenceType.issue;
                                  return Material(
                                    color: isSelected
                                        ? accentSoft
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(
                                      AppColors.radiusMd,
                                    ),
                                    child: ListTile(
                                      dense: true,
                                      onTap: () =>
                                          setState(() => _selected = item),
                                      leading: Icon(
                                        isIssue
                                            ? Icons.task_alt_rounded
                                            : Icons.description_outlined,
                                        size: 18,
                                        color: isSelected ? accent : textSecondary,
                                      ),
                                      title: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: textPrimary,
                                        ),
                                      ),
                                      subtitle: Row(
                                        children: [
                                          if (item.key != null) ...[
                                            Text(
                                              item.key!,
                                              style: AppTypography.mono(
                                                isDark,
                                                fontSize: 10.5,
                                                color: accent,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          if (item.subtitle != null)
                                            Expanded(
                                              child: Text(
                                                item.subtitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: textMuted,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      trailing: isSelected
                                          ? Icon(
                                              Icons.check_circle_rounded,
                                              size: 18,
                                              color: accent,
                                            )
                                          : null,
                                    ),
                                  );
                                },
                              ),
              ),

              // Optional quote field when an item is selected
              if (_selected != null) ...[
                Divider(height: 1, color: borderSoft),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: TextField(
                    controller: _quoteController,
                    maxLines: 2,
                    style: TextStyle(fontSize: 12.5, color: textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Optional quote or excerpt to highlight...',
                      hintStyle: TextStyle(fontSize: 12, color: textMuted),
                      filled: true,
                      fillColor: surface2,
                      contentPadding: const EdgeInsets.all(10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
                ),
              ],

              Divider(height: 1, color: borderSoft),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppSecondaryButton(
                      label: 'Cancel',
                      height: 34,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    AppPrimaryButton(
                      label: 'Attach Citation',
                      icon: Icons.format_quote_rounded,
                      height: 34,
                      onPressed: _selected == null
                          ? null
                          : () {
                              final s = _selected!;
                              Navigator.of(context).pop(
                                ChatReferenceInputModel(
                                  refType: s.refType,
                                  issueId: s.refType == ChatReferenceType.issue
                                      ? s.id
                                      : null,
                                  documentId:
                                      s.refType == ChatReferenceType.document
                                          ? s.id
                                          : null,
                                  key: s.key,
                                  title: s.title,
                                  quoteText:
                                      _quoteController.text.trim().isEmpty
                                          ? null
                                          : _quoteController.text.trim(),
                                ),
                              );
                            },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required Color accent,
    required Color accentSoft,
    required Color surface2,
    required Color border,
    required Color textSecondary,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? accent : textSecondary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: accentSoft,
      backgroundColor: surface2,
      side: BorderSide(
        color: selected ? accent.withValues(alpha: 0.45) : border,
      ),
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }
}
