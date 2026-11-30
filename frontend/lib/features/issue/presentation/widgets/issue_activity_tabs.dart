import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/domain/issue_activity_model.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';

/// Bottom Comments / Activity / Links tab panel matching Figma node `25:1818`–`25:1840`.
class IssueActivityTabs extends StatefulWidget {
  final String projectKey;
  final IssueModel issue;
  final UserModel? currentUser;
  final List<IssueCommentModel> comments;
  final List<IssueActivityModel> activities;
  final List<IssueLinkModel> links;
  final List<IssueModel> projectIssues;
  final bool isPostingComment;
  final Future<bool> Function(String body) onPostComment;
  final Future<void> Function(String commentId) onDeleteComment;
  final Future<bool> Function({
    required IssueLinkType linkType,
    String? targetIssueId,
    String? url,
    String? title,
  }) onAddLink;
  final Future<void> Function(String linkId) onDeleteLink;

  const IssueActivityTabs({
    super.key,
    required this.projectKey,
    required this.issue,
    required this.currentUser,
    required this.comments,
    required this.activities,
    required this.links,
    required this.projectIssues,
    required this.isPostingComment,
    required this.onPostComment,
    required this.onDeleteComment,
    required this.onAddLink,
    required this.onDeleteLink,
  });

  @override
  State<IssueActivityTabs> createState() => _IssueActivityTabsState();
}

class _IssueActivityTabsState extends State<IssueActivityTabs> {
  int _activeTab = 0; // 0 = Comments, 1 = Activity, 2 = Links
  final TextEditingController _commentController = TextEditingController();
  late final FocusNode _commentFocusNode;

  @override
  void initState() {
    super.initState();
    _commentFocusNode = FocusNode(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.enter &&
            !HardwareKeyboard.instance.isShiftPressed) {
          _submitComment();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || widget.isPostingComment) return;
    final ok = await widget.onPostComment(text);
    if (ok && mounted) {
      _commentController.clear();
      setState(() {});
    }
  }

  Future<void> _showAddLinkDialog(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final linkableIssues = widget.projectIssues.where((i) => i.id != widget.issue.id).toList();

    IssueLinkType selectedType =
        linkableIssues.isNotEmpty ? IssueLinkType.relatesTo : IssueLinkType.external;
    String? selectedIssueId = linkableIssues.isNotEmpty ? linkableIssues.first.id : null;
    final urlCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isExternal = selectedType == IssueLinkType.external;
          return AlertDialog(
            backgroundColor: AppColors.surfaceFor(isDark),
            title: Text(
              l10n.addLinkButton,
              style: TextStyle(
                color: AppColors.textPrimaryFor(isDark),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<IssueLinkType>(
                    initialValue: selectedType,
                    decoration: InputDecoration(labelText: l10n.linkTypeLabel, isDense: true),
                    items: IssueLinkType.values
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(l10n.isVi ? t.labelVi : t.labelEn),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() {
                          selectedType = val;
                          error = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (isExternal) ...[
                    TextField(
                      controller: urlCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.fileUrlLabel,
                        hintText: 'https://...',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.linkTitleOptional,
                        isDense: true,
                      ),
                    ),
                  ] else if (linkableIssues.isEmpty)
                    Text(
                      l10n.noLinksYet,
                      style: TextStyle(color: AppColors.textMutedFor(isDark), fontSize: 12),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: selectedIssueId,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l10n.targetIssueLabel, isDense: true),
                      items: linkableIssues
                          .map(
                            (item) => DropdownMenuItem(
                              value: item.id,
                              child: Text(
                                '${item.formattedKey(widget.projectKey)} · ${item.title}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) => setModalState(() => selectedIssueId = val),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(color: AppColors.errorFor(isDark), fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.cancel),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (isExternal) {
                    final url = urlCtrl.text.trim();
                    final parsed = Uri.tryParse(url);
                    if (parsed == null ||
                        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
                        parsed.host.isEmpty) {
                      setModalState(() => error = 'Enter a valid http:// or https:// URL.');
                      return;
                    }
                    final ok = await widget.onAddLink(
                      linkType: IssueLinkType.external,
                      url: url,
                      title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
                    );
                    if (ok && ctx.mounted) Navigator.of(ctx).pop();
                  } else {
                    if (selectedIssueId == null) {
                      setModalState(() => error = 'Select a target issue.');
                      return;
                    }
                    final ok = await widget.onAddLink(
                      linkType: selectedType,
                      targetIssueId: selectedIssueId,
                    );
                    if (ok && ctx.mounted) Navigator.of(ctx).pop();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentSolidFor(isDark),
                  foregroundColor: Colors.white,
                ),
                child: Text(l10n.addButton),
              ),
            ],
          );
        },
      ),
    );
    urlCtrl.dispose();
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final borderColor = AppColors.borderFor(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Underline tab bar
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor, width: 0.7)),
          ),
          child: Row(
            children: [
              _TabButton(
                label: l10n.commentsTab,
                count: widget.comments.length,
                isActive: _activeTab == 0,
                isDark: isDark,
                onTap: () => setState(() => _activeTab = 0),
              ),
              const SizedBox(width: 4),
              _TabButton(
                label: l10n.activityTab,
                isActive: _activeTab == 1,
                isDark: isDark,
                onTap: () => setState(() => _activeTab = 1),
              ),
              const SizedBox(width: 4),
              _TabButton(
                label: l10n.linksTab,
                count: widget.links.length,
                isActive: _activeTab == 2,
                isDark: isDark,
                onTap: () => setState(() => _activeTab = 2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_activeTab == 0) _buildCommentsTab(context, isDark, l10n),
        if (_activeTab == 1) _buildActivityTab(isDark, l10n),
        if (_activeTab == 2) _buildLinksTab(context, isDark, l10n),
      ],
    );
  }

  Widget _buildCommentsTab(BuildContext context, bool isDark, AppLocalizations l10n) {
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final borderColor = AppColors.borderFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final inputBg = isDark ? AppColors.surface2For(isDark) : AppColors.bgLight;
    final accentSolid = AppColors.accentSolidFor(isDark);
    final hasText = _commentController.text.trim().isNotEmpty;
    final myInitials = widget.currentUser?.initials ?? 'ME';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.comments.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 18, top: 4),
            child: Text(
              l10n.noCommentsYet,
              style: TextStyle(color: textMuted, fontSize: 11.5),
            ),
          )
        else ...[
          for (final comment in widget.comments)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderSoft, width: 0.7)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: AppColors.avatarPalette[0],
                    child: Text(
                      comment.author?.initials ?? 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              comment.author?.fullName ?? comment.author?.email ?? 'Member',
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              comment.timeAgo,
                              style: TextStyle(color: textMuted, fontSize: 10),
                            ),
                            const Spacer(),
                            if (widget.currentUser == null ||
                                widget.currentUser!.id == comment.authorId)
                              InkWell(
                                onTap: () => widget.onDeleteComment(comment.id),
                                borderRadius: BorderRadius.circular(4),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(Icons.delete_outline_rounded, size: 13, color: textMuted),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          comment.body,
                          style: TextStyle(color: textSecondary, fontSize: 12, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
        ],

        // Composer row matching Figma `25:1833`
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: AppColors.avatarPalette[0],
              child: Text(
                myInitials,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    constraints: const BoxConstraints(minHeight: 80),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      border: Border.all(color: borderColor, width: 0.7),
                    ),
                    child: TextField(
                      controller: _commentController,
                      focusNode: _commentFocusNode,
                      minLines: 3,
                      maxLines: 6,
                      style: TextStyle(color: textPrimary, fontSize: 11.5, height: 1.6),
                      decoration: InputDecoration(
                        hintText: l10n.commentPlaceholder,
                        hintStyle: TextStyle(color: textMuted, fontSize: 11.5),
                        border: InputBorder.none,
                        isCollapsed: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Opacity(
                    opacity: hasText && !widget.isPostingComment ? 1.0 : 0.45,
                    child: ElevatedButton(
                      onPressed: hasText && !widget.isPostingComment ? _submitComment : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentSolid,
                        disabledBackgroundColor: accentSolid,
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white,
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        ),
                        elevation: 0,
                      ),
                      child: widget.isPostingComment
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 1.8, color: Colors.white),
                            )
                          : Text(
                              l10n.sendComment,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActivityTab(bool isDark, AppLocalizations l10n) {
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final surface2 = AppColors.surface2For(isDark);

    if (widget.activities.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(l10n.noActivityYet, style: TextStyle(color: textMuted, fontSize: 11.5)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final act in widget.activities)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderSoft, width: 0.7)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 10,
                  backgroundColor: AppColors.accentSoftFor(isDark),
                  child: Icon(
                    Icons.history_rounded,
                    size: 11,
                    color: AppColors.accentFor(isDark),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            act.actorName ?? 'Member',
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              act.actionLabel,
                              style: TextStyle(color: textSecondary, fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            act.timeAgo,
                            style: TextStyle(color: textMuted, fontSize: 10),
                          ),
                        ],
                      ),
                      if (act.transitionText != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: surface2,
                            borderRadius: BorderRadius.circular(AppColors.radiusSm),
                          ),
                          child: Text(
                            act.transitionText!,
                            style: AppTypography.mono(
                              isDark,
                              fontSize: 10.5,
                              color: AppColors.infoFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildLinksTab(BuildContext context, bool isDark, AppLocalizations l10n) {
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final textMuted = AppColors.textMutedFor(isDark);
    final borderSoft = AppColors.borderSoftFor(isDark);
    final surface3 = AppColors.surface3For(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.links.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 4),
            child: Text(l10n.noLinksYet, style: TextStyle(color: textMuted, fontSize: 11.5)),
          )
        else
          for (final link in widget.links)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderSoft, width: 0.7)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: surface3,
                      borderRadius: BorderRadius.circular(AppColors.radiusSm),
                    ),
                    child: Text(
                      l10n.isVi ? link.linkType.labelVi : link.linkType.labelEn,
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: link.isExternal
                        ? Text(
                            link.title ?? link.url ?? '',
                            style: TextStyle(color: AppColors.infoFor(isDark), fontSize: 11.5),
                            overflow: TextOverflow.ellipsis,
                          )
                        : Text(
                            link.targetIssue != null
                                ? '${link.targetIssue!.formattedKey(widget.projectKey)} · ${link.targetIssue!.title}'
                                : (link.targetIssueId ?? ''),
                            style: TextStyle(color: textPrimary, fontSize: 11.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                  InkWell(
                    onTap: () => widget.onDeleteLink(link.id),
                    borderRadius: BorderRadius.circular(AppColors.radiusSm),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 13, color: textMuted),
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => _showAddLinkDialog(context),
            icon: const Icon(Icons.add_link_rounded, size: 14),
            label: Text(l10n.addLinkButton, style: const TextStyle(fontSize: 11.5)),
            style: OutlinedButton.styleFrom(
              foregroundColor: textSecondary,
              side: BorderSide(color: AppColors.borderFor(isDark), width: 0.7),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 30),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final int? count;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    this.count,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.textPrimaryFor(isDark);
    final textSecondary = AppColors.textSecondaryFor(isDark);
    final accentColor = AppColors.accentFor(isDark);
    final surface3 = AppColors.surface3For(isDark);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? accentColor : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isActive ? textPrimary : textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: surface3,
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
