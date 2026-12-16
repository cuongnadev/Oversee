import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/initiatives/application/initiatives_provider.dart';
import 'package:frontend/features/initiatives/presentation/widgets/initiative_form_dialog.dart';
import 'package:frontend/features/initiatives/presentation/widgets/initiative_tree_card.dart';
import 'package:frontend/features/initiatives/presentation/widgets/initiatives_skeleton.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Initiatives & Epics hierarchy screen: Initiative -> Epics -> Child Issues with auto-computed progress.
class InitiativesScreen extends ConsumerWidget {
  final String workspaceId;
  final String projectId;

  const InitiativesScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  Future<void> _createInitiative(
    BuildContext context,
    InitiativesNotifier notifier,
  ) async {
    final res = await InitiativeFormDialog.show(context);
    if (res == null) return;
    final ok = await notifier.createInitiative(
      name: res.name,
      description: res.description,
      status: res.status,
      targetDate: res.targetDate,
    );
    if (ok && context.mounted) {
      AppFeedback.showSuccess(context, 'Initiative created.');
    }
  }

  Future<void> _createEpic(
    BuildContext context,
    InitiativesNotifier notifier,
  ) async {
    final created = await QuickCreateDialog.show(
      context,
      projectId: projectId,
      initialType: QuickCreateEntityType.epic,
    );
    if (created == true && context.mounted) {
      await notifier.load();
    }
  }

  Future<void> _confirmDeleteInitiative(
    BuildContext context,
    InitiativeTreeModel init,
    InitiativesNotifier notifier,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete "${init.name}"?',
      message: 'Linked epics will remain in the project as unassigned epics.',
      confirmText: 'Delete',
      isDestructive: true,
    );
    if (confirmed == true) {
      final ok = await notifier.deleteInitiative(init.id);
      if (ok && context.mounted) {
        AppFeedback.showSuccess(context, 'Initiative deleted.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(initiativesProvider(projectId));
    final notifier = ref.read(initiativesProvider(projectId).notifier);

    ref.listen<InitiativesState>(initiativesProvider(projectId), (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    final hierarchy = state.hierarchy;
    final initiatives = (hierarchy?.initiatives ?? const <InitiativeTreeModel>[])
        .where((i) =>
            state.statusFilter == null || i.status == state.statusFilter)
        .toList();
    final unassigned = hierarchy?.unassignedEpics ?? const <EpicTreeModel>[];

    return ProjectScreenScaffold(
      workspaceId: workspaceId,
      projectId: projectId,
      currentRoute: 'initiatives',
      title: l10n.navLabel('initiatives'),
      body: RefreshIndicator(
        onRefresh: () => notifier.load(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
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
                            l10n.tr('PLANNING', 'KẾ HOẠCH'),
                            style: AppTypography.eyebrow(isDark),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.navLabel('initiatives'),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.6,
                              color: AppColors.textPrimaryFor(isDark),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.initiativesSubtitle,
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
                          AppSecondaryButton(
                            label: l10n.tr('New Epic', 'Tạo Epic'),
                            icon: Icons.bolt_rounded,
                            height: 36,
                            onPressed: () => _createEpic(context, notifier),
                          ),
                          const SizedBox(width: 8),
                          AppPrimaryButton(
                            key: const Key('new_initiative_button'),
                            label: l10n.tr('New Initiative', 'Tạo Initiative'),
                            icon: Icons.add_rounded,
                            height: 36,
                            onPressed: () => _createInitiative(context, notifier),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(l10n.tr('All', 'Tất cả')),
                        selected: state.statusFilter == null,
                        onSelected: (_) => notifier.setStatusFilter(null),
                      ),
                      ...InitiativeStatus.values.map(
                        (s) => ChoiceChip(
                          label: Text(s.label),
                          selected: state.statusFilter == s,
                          onSelected: (_) => notifier.setStatusFilter(s),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (state.isLoading)
                    const InitiativesSkeleton()
                  else if (state.errorMessage != null)
                    AppErrorView(
                      error: state.errorMessage!,
                      onRetry: () => notifier.load(),
                    )
                  else if (hierarchy == null || hierarchy.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState(
                        icon: Icons.account_tree_outlined,
                        title: l10n.initiativesEmptyTitle,
                        description: l10n.initiativesEmptyDesc,
                        action: AppPrimaryButton(
                          label: l10n.tr('New Initiative', 'Tạo Initiative'),
                          icon: Icons.add_rounded,
                          onPressed: () => _createInitiative(context, notifier),
                        ),
                      ),
                    )
                  else if (initiatives.isEmpty && unassigned.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceFor(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusLg),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: AppEmptyState.noSearchResults(
                        onClearFilters: () => notifier.setStatusFilter(null),
                      ),
                    )
                  else ...[
                    ...initiatives.map(
                      (init) => InitiativeTreeCard(
                        initiative: init,
                        projectKey: hierarchy.projectKey,
                        onChildStatusChanged: notifier.updateChildStatus,
                        onDelete: () => _confirmDeleteInitiative(context, init, notifier),
                      ),
                    ),
                    if (unassigned.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.tr('UNASSIGNED EPICS', 'EPIC CHƯA GẮN INITIATIVE'),
                        style: AppTypography.eyebrow(isDark),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceFor(isDark),
                          borderRadius: BorderRadius.circular(AppColors.radiusLg),
                          border: Border.all(color: AppColors.borderFor(isDark)),
                        ),
                        child: Column(
                          children: unassigned
                              .map(
                                (epic) => EpicTreeSection(
                                  epic: epic,
                                  projectKey: hierarchy.projectKey,
                                  onChildStatusChanged: notifier.updateChildStatus,
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
