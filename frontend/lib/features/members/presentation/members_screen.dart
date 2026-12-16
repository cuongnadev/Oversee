import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/members/application/members_directory_provider.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Dedicated Members management directory with search, role filtering, active task counts,
/// email invitation dialog, and optimistic role change / member removal.
class MembersScreen extends ConsumerStatefulWidget {
  final String workspaceId;
  final String projectId;

  const MembersScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  final _searchCtrl = TextEditingController();

  MembersDirectoryArgs get _args => MembersDirectoryArgs(
        workspaceId: widget.workspaceId,
        projectId: widget.projectId,
      );

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showInviteDialog(
    MembersDirectoryState state,
    MembersDirectoryNotifier notifier,
  ) async {
    final emailCtrl = TextEditingController();
    RoleType role = RoleType.member;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setModalState) => Dialog(
            backgroundColor: AppColors.surfaceFor(isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppColors.radiusXl),
              side: BorderSide(color: AppColors.borderFor(isDark)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.l10n.tr('Invite Member', 'Mời thành viên'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryFor(isDark),
                        ),
                      ),
                      const SizedBox(height: 14),
                      AppTextFormField(
                        key: const Key('invite_member_email_field'),
                        controller: emailCtrl,
                        label: context.l10n.tr('Email address', 'Địa chỉ Email'),
                        isRequired: true,
                        hintText: 'teammate@company.com',
                        validator: (v) {
                          if (v == null || !v.contains('@')) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<RoleType>(
                        initialValue: role,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.l10n.tr('Role', 'Vai trò'),
                          isDense: true,
                        ),
                        items: RoleType.values
                            .where((r) => state.isOwner || r != RoleType.owner)
                            .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => role = v);
                        },
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          AppSecondaryButton(
                            label: context.l10n.tr('Cancel', 'Hủy'),
                            onPressed: () => Navigator.of(ctx).pop(false),
                          ),
                          const SizedBox(width: 8),
                          AppPrimaryButton(
                            key: const Key('invite_member_submit_button'),
                            label: context.l10n.tr('Send Invite', 'Mời'),
                            onPressed: () {
                              if (!formKey.currentState!.validate()) return;
                              Navigator.of(ctx).pop(true);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    if (confirmed == true) {
      final ok = await notifier.inviteMember(
        email: emailCtrl.text.trim(),
        role: role,
      );
      if (ok && mounted) {
        AppFeedback.showSuccess(context, 'Member added successfully.');
      }
    }
    emailCtrl.dispose();
  }

  Future<void> _confirmRemove(
    DirectoryMemberItem member,
    MembersDirectoryNotifier notifier,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Remove ${member.displayName}?',
      message: 'This member will lose access immediately.',
      confirmText: 'Remove',
      isDestructive: true,
    );
    if (confirmed == true) {
      final ok = await notifier.removeMember(member.userId);
      if (ok && mounted) {
        AppFeedback.showSuccess(context, '${member.displayName} removed.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(membersDirectoryProvider(_args));
    final notifier = ref.read(membersDirectoryProvider(_args).notifier);
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    ref.listen<MembersDirectoryState>(membersDirectoryProvider(_args), (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    final filtered = state.filteredMembers;

    return ProjectScreenScaffold(
      workspaceId: widget.workspaceId,
      projectId: widget.projectId,
      currentRoute: 'members',
      title: l10n.navLabel('members'),
      body: RefreshIndicator(
        onRefresh: () => notifier.load(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.tr('CONFIGURATION', 'CẤU HÌNH'),
                            style: AppTypography.eyebrow(isDark),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.navLabel('members'),
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.6,
                                  color: AppColors.textPrimaryFor(isDark),
                                ),
                              ),
                              const SizedBox(width: 10),
                              AppBadge(
                                label: '${state.members.length}',
                                color: AppColors.accentFor(isDark),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.membersSubtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondaryFor(isDark),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: AppColors.surface2For(isDark),
                              borderRadius: BorderRadius.circular(AppColors.radiusMd),
                              border: Border.all(color: AppColors.borderFor(isDark)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _ScopeChip(
                                  label: l10n.scopeProject,
                                  selected: state.scope == MembersScope.project,
                                  onTap: () => notifier.setScope(MembersScope.project),
                                ),
                                _ScopeChip(
                                  label: l10n.scopeWorkspace,
                                  selected: state.scope == MembersScope.workspace,
                                  onTap: () => notifier.setScope(MembersScope.workspace),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (state.canManage)
                            AppPrimaryButton(
                              key: const Key('invite_member_button'),
                              label: l10n.tr('Invite Member', 'Mời thành viên'),
                              icon: Icons.person_add_alt_1_rounded,
                              height: 36,
                              onPressed: () => _showInviteDialog(state, notifier),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        height: 36,
                        child: TextField(
                          key: const Key('members_search_field'),
                          controller: _searchCtrl,
                          onChanged: notifier.setSearch,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimaryFor(isDark),
                          ),
                          decoration: InputDecoration(
                            hintText: l10n.tr('Search by name or email...', 'Tìm theo tên hoặc email...'),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 16,
                              color: AppColors.textMutedFor(isDark),
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.surfaceFor(isDark),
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
                      ),
                      ChoiceChip(
                        label: Text(l10n.tr('All Roles', 'Tất cả vai trò')),
                        selected: state.roleFilter == null,
                        onSelected: (_) => notifier.setRoleFilter(null),
                      ),
                      ...RoleType.values.map(
                        (r) => ChoiceChip(
                          label: Text(r.label),
                          selected: state.roleFilter == r,
                          onSelected: (_) => notifier.setRoleFilter(r),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (state.isLoading)
                    const MemberListSkeleton()
                  else if (state.errorMessage != null)
                    AppErrorView(
                      error: state.errorMessage!,
                      onRetry: () => notifier.load(),
                    )
                  else if (state.members.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState.noMembers(
                        onInviteMember: state.canManage
                            ? () => _showInviteDialog(state, notifier)
                            : null,
                      ),
                    )
                  else if (filtered.isEmpty)
                    AppEmptyState.noSearchResults(
                      onClearFilters: () {
                        _searchCtrl.clear();
                        notifier.setSearch('');
                        notifier.setRoleFilter(null);
                      },
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: Column(
                        children: [
                          if (isWide)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppColors.surface2For(isDark),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(AppColors.radiusLg),
                                ),
                                border: Border(
                                  bottom: BorderSide(color: AppColors.borderFor(isDark)),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Text('MEMBER', style: AppTypography.eyebrow(isDark)),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text('EMAIL', style: AppTypography.eyebrow(isDark)),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text('WORKLOAD', style: AppTypography.eyebrow(isDark)),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text('ROLE', style: AppTypography.eyebrow(isDark)),
                                  ),
                                  const SizedBox(width: 40),
                                ],
                              ),
                            ),
                          ...filtered.map(
                            (m) => _MemberRow(
                              member: m,
                              isWide: isWide,
                              canManage: state.canManage,
                              isOwner: state.isOwner,
                              isSelf: m.userId == state.currentUserId,
                              onRoleChanged: (r) => notifier.updateRole(m.userId, r),
                              onRemove: () => _confirmRemove(m, notifier),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(AppColors.radiusSm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceFor(isDark) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppColors.radiusSm),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? AppColors.textPrimaryFor(isDark)
                : AppColors.textSecondaryFor(isDark),
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  final DirectoryMemberItem member;
  final bool isWide;
  final bool canManage;
  final bool isOwner;
  final bool isSelf;
  final ValueChanged<RoleType> onRoleChanged;
  final VoidCallback onRemove;

  const _MemberRow({
    required this.member,
    required this.isWide,
    required this.canManage,
    required this.isOwner,
    required this.isSelf,
    required this.onRoleChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canEditThisMember =
        canManage && !isSelf && (isOwner || member.role != RoleType.owner);

    final roleWidget = canEditThisMember
        ? PopupMenuButton<RoleType>(
            key: Key('member_role_menu_${member.userId}'),
            onSelected: onRoleChanged,
            itemBuilder: (_) => RoleType.values
                .where((r) => isOwner || r != RoleType.owner)
                .map(
                  (r) => PopupMenuItem<RoleType>(
                    key: Key('member_role_option_${r.value}'),
                    value: r,
                    child: Text(r.label),
                  ),
                )
                .toList(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoleBadge(role: member.role),
                const SizedBox(width: 4),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 16,
                  color: AppColors.textMutedFor(isDark),
                ),
              ],
            ),
          )
        : RoleBadge(role: member.role);

    final workloadPill = AppBadge(
      label: '${member.activeTaskCount} active',
      color: member.activeTaskCount > 0
          ? AppColors.accentFor(isDark)
          : AppColors.textMutedFor(isDark),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderSoftFor(isDark))),
      ),
      child: isWide
          ? Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      UserAvatar(
                        name: member.displayName,
                        imageUrl: member.user?.avatarUrl,
                        size: UserAvatarSize.sm,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          member.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimaryFor(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    member.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondaryFor(isDark),
                    ),
                  ),
                ),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: workloadPill)),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: roleWidget)),
                SizedBox(
                  width: 40,
                  child: canEditThisMember
                      ? IconButton(
                          key: Key('member_remove_${member.userId}'),
                          tooltip: 'Remove member',
                          icon: Icon(
                            Icons.person_remove_outlined,
                            size: 17,
                            color: AppColors.errorFor(isDark),
                          ),
                          onPressed: onRemove,
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    UserAvatar(
                      name: member.displayName,
                      imageUrl: member.user?.avatarUrl,
                      size: UserAvatarSize.sm,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.displayName,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimaryFor(isDark),
                            ),
                          ),
                          Text(
                            member.email,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondaryFor(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canEditThisMember)
                      IconButton(
                        icon: Icon(
                          Icons.person_remove_outlined,
                          size: 17,
                          color: AppColors.errorFor(isDark),
                        ),
                        onPressed: onRemove,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [workloadPill, roleWidget],
                ),
              ],
            ),
    );
  }
}
