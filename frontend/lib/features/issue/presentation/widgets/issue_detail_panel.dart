import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/utils/responsive_breakpoints.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/application/backlog_provider.dart';
import 'package:frontend/features/issue/application/issue_detail_provider.dart';
import 'package:frontend/features/issue/application/project_issues_provider.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_activity_tabs.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_attachments_section.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_description_editor.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_properties_sidebar.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_sidesheet_header.dart';
import 'package:frontend/features/issue/presentation/widgets/issue_subtasks_section.dart';
import 'package:frontend/features/sprint/application/kanban_board_provider.dart';
import 'package:frontend/shared/widgets/app_dialog.dart';

/// Renovated Issue Detail SideSheet matching Figma node `25:1673`:
/// - Desktop/Web ~970px slide-in two-column drawer (expandable to full width)
/// - Tablet/Mobile responsive single-column layout / bottom sheet
/// - Auto-saving inline title, framed Markdown description editor, subtasks,
///   attachments, comments/activity/links tabs, and 240px properties sidebar
class IssueDetailPanel extends ConsumerStatefulWidget {
  final String projectId;
  final String projectKey;
  final IssueModel issue;
  final List<IssueModel>? siblingIssues;
  final VoidCallback? onIssueUpdated;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;

  const IssueDetailPanel({
    super.key,
    required this.projectId,
    required this.projectKey,
    required this.issue,
    this.siblingIssues,
    this.onIssueUpdated,
    this.isExpanded = false,
    this.onToggleExpand,
  });

  /// Opens the detail SideSheet adaptively based on screen size.
  static Future<void> show(
    BuildContext context, {
    required String projectId,
    required String projectKey,
    required IssueModel issue,
    List<IssueModel>? siblingIssues,
    VoidCallback? onIssueUpdated,
  }) async {
    final isMobile = ResponsiveBreakpoints.isMobile(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isMobile) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        sheetAnimationStyle: kAppPopupAnimationStyle,
        backgroundColor: AppColors.surfaceFor(isDark),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (ctx) => SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.92,
          child: IssueDetailPanel(
            projectId: projectId,
            projectKey: projectKey,
            issue: issue,
            siblingIssues: siblingIssues,
            onIssueUpdated: onIssueUpdated,
          ),
        ),
      );
    } else {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Issue Details',
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.35),
        transitionDuration: kAppPopupAnimationDuration,
        pageBuilder: (ctx, anim1, anim2) {
          return _ExpandableDesktopSideSheet(
            projectId: projectId,
            projectKey: projectKey,
            issue: issue,
            siblingIssues: siblingIssues,
            onIssueUpdated: onIssueUpdated,
          );
        },
        transitionBuilder: (ctx, anim, secondaryAnim, child) {
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeInOutCubic);
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      );
    }
  }

  @override
  ConsumerState<IssueDetailPanel> createState() => _IssueDetailPanelState();
}

class _ExpandableDesktopSideSheet extends StatefulWidget {
  final String projectId;
  final String projectKey;
  final IssueModel issue;
  final List<IssueModel>? siblingIssues;
  final VoidCallback? onIssueUpdated;

  const _ExpandableDesktopSideSheet({
    required this.projectId,
    required this.projectKey,
    required this.issue,
    this.siblingIssues,
    this.onIssueUpdated,
  });

  @override
  State<_ExpandableDesktopSideSheet> createState() => _ExpandableDesktopSideSheetState();
}

class _ExpandableDesktopSideSheetState extends State<_ExpandableDesktopSideSheet> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final targetWidth = _isExpanded ? screenWidth : (screenWidth * 0.94).clamp(580.0, 970.0);

    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: targetWidth,
          height: double.infinity,
          child: IssueDetailPanel(
            projectId: widget.projectId,
            projectKey: widget.projectKey,
            issue: widget.issue,
            siblingIssues: widget.siblingIssues,
            onIssueUpdated: widget.onIssueUpdated,
            isExpanded: _isExpanded,
            onToggleExpand: () => setState(() => _isExpanded = !_isExpanded),
          ),
        ),
      ),
    );
  }
}

class _IssueDetailPanelState extends ConsumerState<IssueDetailPanel> {
  late IssueModel _activeIssue;
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late final TextEditingController _estimateController;
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _descFocusNode = FocusNode();
  final FocusNode _estimateFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _activeIssue = widget.issue;
    _titleController = TextEditingController(text: _activeIssue.title);
    _descController = TextEditingController(text: _activeIssue.description ?? '');
    _estimateController = TextEditingController(
      text: _formatEstimate(_activeIssue.estimate),
    );

    _titleFocusNode.addListener(() {
      if (!_titleFocusNode.hasFocus) _handleSaveTitle();
    });
    _estimateFocusNode.addListener(() {
      if (!_estimateFocusNode.hasFocus) _handleSaveEstimate();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _estimateController.dispose();
    _titleFocusNode.dispose();
    _descFocusNode.dispose();
    _estimateFocusNode.dispose();
    super.dispose();
  }

  String _formatEstimate(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble() ? value.toInt().toString() : value.toString();
  }

  ({String projectId, IssueModel initialIssue}) get _providerKey => (
        projectId: widget.projectId,
        initialIssue: _activeIssue,
      );

  IssueDetailNotifier get _notifier => ref.read(issueDetailProvider(_providerKey).notifier);

  IssueModel _currentIssue() => ref.read(issueDetailProvider(_providerKey)).issue;

  void _syncWithBoardAndBacklog(IssueModel updatedIssue) {
    try {
      if (ref.exists(backlogNotifierProvider(widget.projectId))) {
        ref.read(backlogNotifierProvider(widget.projectId).notifier).updateIssueInState(updatedIssue);
      }
    } catch (_) {}

    try {
      if (ref.exists(kanbanBoardProvider(widget.projectId))) {
        ref.read(kanbanBoardProvider(widget.projectId).notifier).updateIssueInState(updatedIssue);
      }
    } catch (_) {}

    try {
      if (ref.exists(projectIssuesProvider(widget.projectId))) {
        ref.read(projectIssuesProvider(widget.projectId).notifier).updateIssueInState(updatedIssue);
      }
    } catch (_) {}

    widget.onIssueUpdated?.call();
  }

  void _switchToSibling(IssueModel next) {
    setState(() {
      _activeIssue = next;
      _titleController.text = next.title;
      _descController.text = next.description ?? '';
      _estimateController.text = _formatEstimate(next.estimate);
    });
  }

  Future<void> _handleSaveTitle() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final ok = await _notifier.updateTitle(title);
    if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
  }

  Future<void> _handleSaveDescription() async {
    final desc = _descController.text.trim();
    final ok = await _notifier.updateDescription(desc);
    if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
  }

  Future<void> _handleSaveEstimate() async {
    final text = _estimateController.text.trim();
    final double? estimate = text.isNotEmpty ? double.tryParse(text) : null;
    final ok = await _notifier.updateEstimate(estimate);
    if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
  }

  Future<void> _pickDate(IssueDetailState state, {required bool isStart}) async {
    final initial = isStart
        ? (state.issue.startDate ?? DateTime.now())
        : (state.issue.endDate ?? state.issue.startDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final ok = await _notifier.updateDates(
      startDate: isStart ? picked : null,
      endDate: isStart ? null : picked,
    );
    if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
  }

  Future<void> _confirmAndDeleteIssue() async {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceFor(isDark),
        title: Text(
          l10n.deleteIssueAction,
          style: TextStyle(color: AppColors.textPrimaryFor(isDark), fontSize: 15, fontWeight: FontWeight.w600),
        ),
        content: Text(
          l10n.deleteIssueConfirm,
          style: TextStyle(color: AppColors.textSecondaryFor(isDark), fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.cancel)),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorFor(isDark),
              foregroundColor: Colors.white,
            ),
            child: Text(l10n.deleteIssueAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deleted = await _notifier.deleteCurrentIssue();
    if (deleted && mounted) {
      widget.onIssueUpdated?.call();
      Navigator.of(context).pop();
    }
  }

  UserModel? _safeCurrentUser() {
    try {
      if (ref.exists(authNotifierProvider)) {
        return ref.watch(authNotifierProvider.select((s) => s.user));
      }
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final surfaceColor = AppColors.surfaceFor(isDark);
    final borderColor = AppColors.borderFor(isDark);
    final accentColor = AppColors.accentFor(isDark);
    final errorColor = AppColors.errorFor(isDark);

    final state = ref.watch(issueDetailProvider(_providerKey));
    final currentUser = _safeCurrentUser();

    // Sync controllers when fresh server data loads (only when unfocused)
    if (!_titleFocusNode.hasFocus && _titleController.text != state.issue.title) {
      _titleController.text = state.issue.title;
    }
    if (!_descFocusNode.hasFocus && _descController.text != (state.issue.description ?? '')) {
      _descController.text = state.issue.description ?? '';
    }
    final formattedEst = _formatEstimate(state.issue.estimate);
    if (!_estimateFocusNode.hasFocus && _estimateController.text != formattedEst) {
      _estimateController.text = formattedEst;
    }

    // Sibling prev/next navigation
    final siblings = widget.siblingIssues;
    final currentIdx = siblings?.indexWhere((i) => i.id == _activeIssue.id) ?? -1;
    final prevIssue = (siblings != null && currentIdx > 0) ? siblings[currentIdx - 1] : null;
    final nextIssue = (siblings != null && currentIdx >= 0 && currentIdx < siblings.length - 1)
        ? siblings[currentIdx + 1]
        : null;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(left: BorderSide(color: borderColor, width: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.14),
            blurRadius: 28,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          IssueSideSheetHeader(
            projectKey: widget.projectKey,
            issue: state.issue,
            isSaving: state.isSaving,
            isExpanded: widget.isExpanded,
            showExpandButton: widget.onToggleExpand != null,
            onPrevious: prevIssue != null ? () => _switchToSibling(prevIssue) : null,
            onNext: nextIssue != null ? () => _switchToSibling(nextIssue) : null,
            onCopyLink: () {
              final text = '${state.issue.formattedKey(widget.projectKey)}: ${state.issue.title}';
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.linkCopied), duration: const Duration(seconds: 1)),
              );
            },
            onToggleExpand: widget.onToggleExpand ?? () {},
            onDeleteIssue: _confirmAndDeleteIssue,
            onClose: () => Navigator.of(context).pop(),
          ),

          if (state.errorMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              color: errorColor.withValues(alpha: 0.12),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, size: 16, color: errorColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(color: errorColor, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          Expanded(
            child: state.isLoading
                ? Center(child: CircularProgressIndicator(color: accentColor))
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final useTwoColumns = constraints.maxWidth >= 760;
                      final mainColumn = _buildMainContent(state, currentUser, isDark);
                      final sidebar = _buildPropertiesSidebar(
                        state,
                        isStandaloneColumn: !useTwoColumns,
                      );

                      if (useTwoColumns) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(28, 24, 28, 36),
                                child: mainColumn,
                              ),
                            ),
                            SingleChildScrollView(child: sidebar),
                          ],
                        );
                      }

                      return SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                              child: mainColumn,
                            ),
                            sidebar,
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(IssueDetailState state, UserModel? currentUser, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 22px Borderless Inline Title
        TextField(
          controller: _titleController,
          focusNode: _titleFocusNode,
          style: TextStyle(
            color: AppColors.textPrimaryFor(isDark),
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.5,
            height: 1.35,
          ),
          decoration: InputDecoration(
            hintText: 'Issue title',
            hintStyle: TextStyle(color: AppColors.textMutedFor(isDark)),
            border: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
          ),
          onSubmitted: (_) => _handleSaveTitle(),
        ),
        const SizedBox(height: 18),

        // Framed Markdown Description Editor
        IssueDescriptionEditor(
          controller: _descController,
          focusNode: _descFocusNode,
          isSaving: state.isSaving,
          onSave: _handleSaveDescription,
        ),
        const SizedBox(height: 22),

        // Subtasks Checklist
        IssueSubtasksSection(
          subIssues: state.subIssues,
          completedCount: state.completedSubIssues,
          totalCount: state.totalSubIssues,
          progress: state.subIssuesProgress,
          isCreating: state.isCreatingSubTask,
          onCreateSubTask: (title) async {
            final ok = await _notifier.createSubTask(title);
            if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
          },
          onToggleSubTask: (subId, isDone) async {
            final ok = await _notifier.toggleSubTaskStatus(subId, isDone);
            if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
          },
          onDeleteSubTask: (subId) async {
            final ok = await _notifier.deleteSubTask(subId);
            if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
          },
        ),
        const SizedBox(height: 22),

        // Attachments
        IssueAttachmentsSection(
          attachments: state.attachments,
          onAddAttachment: ({required fileName, required fileUrl}) => _notifier.addAttachment(
            fileName: fileName,
            fileUrl: fileUrl,
          ),
          onDeleteAttachment: (id) async {
            await _notifier.deleteAttachment(id);
          },
        ),
        const SizedBox(height: 20),

        // Comments / Activity / Links Tabs
        IssueActivityTabs(
          projectKey: widget.projectKey,
          issue: state.issue,
          currentUser: currentUser,
          comments: state.comments,
          activities: state.activities,
          links: state.links,
          projectIssues: state.projectIssues,
          isPostingComment: state.isPostingComment,
          onPostComment: (body) => _notifier.addComment(body),
          onDeleteComment: (id) async {
            await _notifier.deleteComment(id);
          },
          onAddLink: ({required linkType, targetIssueId, url, title}) => _notifier.addLink(
            linkType: linkType,
            targetIssueId: targetIssueId,
            url: url,
            title: title,
          ),
          onDeleteLink: (id) async {
            await _notifier.deleteLink(id);
          },
        ),
      ],
    );
  }

  Widget _buildPropertiesSidebar(IssueDetailState state, {required bool isStandaloneColumn}) {
    return IssuePropertiesSidebar(
      state: state,
      estimateController: _estimateController,
      estimateFocusNode: _estimateFocusNode,
      isStandaloneColumn: isStandaloneColumn,
      onStatusChanged: (newStatus) async {
        final ok = await _notifier.updateStatus(newStatus);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onAssigneeChanged: (assigneeId) async {
        final ok = await _notifier.updateAssignee(assigneeId);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onPriorityChanged: (priority) async {
        final ok = await _notifier.updatePriority(priority);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onEpicChanged: (epicId) async {
        final ok = await _notifier.updateEpic(epicId);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onSprintChanged: (sprintId) async {
        final ok = await _notifier.updateSprint(sprintId);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onEstimateSubmitted: _handleSaveEstimate,
      onLabelChanged: (label) async {
        final ok = await _notifier.updateLabel(label);
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onPickDate: ({required isStart}) => _pickDate(state, isStart: isStart),
      onClearDate: ({required isStart}) async {
        final ok = await _notifier.updateDates(
          clearStartDate: isStart,
          clearEndDate: !isStart,
        );
        if (ok && mounted) _syncWithBoardAndBacklog(_currentIssue());
      },
      onToggleWatch: () async {
        await _notifier.toggleWatch();
      },
    );
  }
}
