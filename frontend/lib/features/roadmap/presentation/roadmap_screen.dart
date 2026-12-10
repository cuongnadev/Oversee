import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/features/roadmap/application/roadmap_provider.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';
import 'package:frontend/features/roadmap/presentation/widgets/milestone_form_dialog.dart';
import 'package:frontend/features/roadmap/presentation/widgets/roadmap_gantt_bar.dart';
import 'package:frontend/features/roadmap/presentation/widgets/roadmap_skeleton.dart';
import 'package:frontend/shared/widgets/widgets.dart';

/// Interactive Roadmap screen (Gantt-style Week/Month/Quarter view) displaying Epics & Milestones.
class RoadmapScreen extends ConsumerStatefulWidget {
  final String workspaceId;
  final String projectId;

  const RoadmapScreen({
    super.key,
    required this.workspaceId,
    required this.projectId,
  });

  @override
  ConsumerState<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends ConsumerState<RoadmapScreen> {
  late DateTime _windowStart;
  final ScrollController _hScroll = ScrollController();
  final ScrollController _leftVScroll = ScrollController();
  final ScrollController _rightVScroll = ScrollController();
  bool _syncingScroll = false;

  static const double _leftColWidth = 240.0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _windowStart = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
    _leftVScroll.addListener(() {
      if (_syncingScroll || !_rightVScroll.hasClients) return;
      _syncingScroll = true;
      _rightVScroll.jumpTo(_leftVScroll.offset);
      _syncingScroll = false;
    });
    _rightVScroll.addListener(() {
      if (_syncingScroll || !_leftVScroll.hasClients) return;
      _syncingScroll = true;
      _leftVScroll.jumpTo(_rightVScroll.offset);
      _syncingScroll = false;
    });
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _leftVScroll.dispose();
    _rightVScroll.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  void _shiftWindow(int days) {
    setState(() => _windowStart = _windowStart.add(Duration(days: days)));
  }

  void _jumpToday() {
    final now = DateTime.now();
    setState(() => _windowStart = _dateOnly(now).subtract(const Duration(days: 7)));
  }

  Future<void> _editEpicDates(EpicTreeModel epic, RoadmapNotifier notifier) async {
    final now = _dateOnly(DateTime.now());
    final initialStart = epic.startDate ?? now;
    final initialEnd = epic.endDate ?? initialStart.add(const Duration(days: 14));

    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: DateTimeRange(
        start: _dateOnly(initialStart),
        end: _dateOnly(initialEnd.isBefore(initialStart) ? initialStart : initialEnd),
      ),
    );
    if (range != null) {
      await notifier.updateEpicDates(
        epic.id,
        startDate: range.start,
        endDate: range.end,
      );
    }
  }

  Future<void> _openMilestoneDialog(
    RoadmapNotifier notifier, {
    MilestoneModel? existing,
  }) async {
    final res = await MilestoneFormDialog.show(context, existing: existing);
    if (res == null) return;
    if (existing == null) {
      final ok = await notifier.createMilestone(
        name: res.name,
        description: res.description,
        targetDate: res.targetDate,
        status: res.status,
      );
      if (ok && mounted) AppFeedback.showSuccess(context, 'Milestone created.');
    } else {
      final ok = await notifier.updateMilestone(
        existing.id,
        name: res.name,
        description: res.description,
        targetDate: res.targetDate,
        status: res.status,
      );
      if (ok && mounted) AppFeedback.showSuccess(context, 'Milestone updated.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final state = ref.watch(roadmapProvider(widget.projectId));
    final notifier = ref.read(roadmapProvider(widget.projectId).notifier);

    ref.listen<RoadmapState>(roadmapProvider(widget.projectId), (prev, next) {
      if (next.toastError != null && next.toastError != prev?.toastError) {
        AppFeedback.showError(context, next.toastError!);
        notifier.clearToastError();
      }
    });

    final windowEnd = _windowStart.add(Duration(days: state.zoom.visibleDays - 1));
    final rangeText =
        '${DateFormat('MMM d').format(_windowStart)} — ${DateFormat('MMM d, y').format(windowEnd)}';

    return ProjectScreenScaffold(
      workspaceId: widget.workspaceId,
      projectId: widget.projectId,
      currentRoute: 'roadmap',
      title: l10n.navLabel('roadmap'),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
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
                    Text(l10n.tr('PLANNING', 'KẾ HOẠCH'), style: AppTypography.eyebrow(isDark)),
                    const SizedBox(height: 4),
                    Text(
                      l10n.navLabel('roadmap'),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.6,
                        color: AppColors.textPrimaryFor(isDark),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Zoom switcher: Week / Month / Quarter
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: AppColors.surface2For(isDark),
                        borderRadius: BorderRadius.circular(AppColors.radiusMd),
                        border: Border.all(color: AppColors.borderFor(isDark)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: RoadmapZoom.values.map((z) {
                          final active = state.zoom == z;
                          return InkWell(
                            key: Key('roadmap_zoom_${z.key}'),
                            borderRadius: BorderRadius.circular(AppColors.radiusSm),
                            onTap: () => notifier.setZoom(z),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.surfaceFor(isDark)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                              ),
                              child: Text(
                                z.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                  color: active
                                      ? AppColors.textPrimaryFor(isDark)
                                      : AppColors.textSecondaryFor(isDark),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Previous period',
                      onPressed: () => _shiftWindow(-14),
                    ),
                    AppSecondaryButton(
                      label: l10n.tr('Today', 'Hôm nay'),
                      height: 34,
                      onPressed: _jumpToday,
                    ),
                    AppIconButton(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Next period',
                      onPressed: () => _shiftWindow(14),
                    ),
                    Text(
                      rangeText,
                      style: AppTypography.mono(
                        isDark,
                        fontSize: 12,
                        color: AppColors.textSecondaryFor(isDark),
                      ),
                    ),
                    AppPrimaryButton(
                      key: const Key('new_milestone_button'),
                      label: l10n.tr('Add Milestone', 'Thêm Milestone'),
                      icon: Icons.flag_outlined,
                      height: 36,
                      onPressed: () => _openMilestoneDialog(notifier),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: state.isLoading
                  ? const SingleChildScrollView(child: RoadmapSkeleton())
                  : state.errorMessage != null
                      ? AppErrorView(
                          error: state.errorMessage!,
                          onRetry: () => notifier.load(),
                        )
                      : state.data == null || state.data!.isEmpty
                          ? Container(
                              decoration: BoxDecoration(
                                color: AppColors.surfaceFor(isDark),
                                borderRadius: BorderRadius.circular(AppColors.radiusLg),
                                border: Border.all(color: AppColors.borderFor(isDark)),
                              ),
                              child: AppEmptyState(
                                icon: Icons.flag_outlined,
                                title: l10n.roadmapEmptyTitle,
                                description: l10n.roadmapEmptyDesc,
                                action: AppPrimaryButton(
                                  label: l10n.tr('Add Milestone', 'Thêm Milestone'),
                                  icon: Icons.add_rounded,
                                  onPressed: () => _openMilestoneDialog(notifier),
                                ),
                              ),
                            )
                          : _buildGanttBoard(isDark, l10n, state, notifier),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGanttBoard(
    bool isDark,
    AppLocalizations l10n,
    RoadmapState state,
    RoadmapNotifier notifier,
  ) {
    final data = state.data!;
    final dayWidth = state.zoom.dayWidth;
    final visibleDays = state.zoom.visibleDays;
    final gridWidth = dayWidth * visibleDays;
    final todayOffset = _dateOnly(DateTime.now()).difference(_windowStart).inDays;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceFor(isDark),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: AppColors.borderFor(isDark)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left fixed sidebar column
            SizedBox(
              width: _leftColWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: AppColors.surface2For(isDark),
                      border: Border(
                        bottom: BorderSide(color: AppColors.borderFor(isDark)),
                        right: BorderSide(color: AppColors.borderFor(isDark)),
                      ),
                    ),
                    child: Text(
                      l10n.tr('EPICS & MILESTONES', 'EPIC & CỘT MỐC'),
                      style: AppTypography.eyebrow(isDark),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _leftVScroll,
                      children: [
                        ...data.epics.map((epic) => Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: AppColors.borderSoftFor(isDark)),
                                  right: BorderSide(color: AppColors.borderFor(isDark)),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.bolt_rounded,
                                    size: 15,
                                    color: AppColors.accentFor(isDark),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      epic.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimaryFor(isDark),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.edit_calendar_outlined,
                                      size: 15,
                                      color: AppColors.textMutedFor(isDark),
                                    ),
                                    tooltip: 'Edit dates',
                                    onPressed: () => _editEpicDates(epic, notifier),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            )),
                        ...data.milestones.map((ms) => Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: AppColors.borderSoftFor(isDark)),
                                  right: BorderSide(color: AppColors.borderFor(isDark)),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.flag_rounded,
                                    size: 15,
                                    color: ms.status.colorFor(isDark),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      ms.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimaryFor(isDark),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      size: 15,
                                      color: AppColors.textMutedFor(isDark),
                                    ),
                                    tooltip: 'Edit milestone',
                                    onPressed: () =>
                                        _openMilestoneDialog(notifier, existing: ms),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Right horizontally scrollable timeline grid
            Expanded(
              child: Scrollbar(
                controller: _hScroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _hScroll,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: gridWidth,
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildDateHeader(isDark, state.zoom, gridWidth),
                            Expanded(
                              child: ListView(
                                controller: _rightVScroll,
                                children: [
                                  ...data.epics.map((epic) => Container(
                                        decoration: BoxDecoration(
                                          border: Border(
                                            bottom: BorderSide(
                                              color: AppColors.borderSoftFor(isDark),
                                            ),
                                          ),
                                        ),
                                        child: RoadmapEpicBar(
                                          epic: epic,
                                          windowStart: _windowStart,
                                          dayWidth: dayWidth,
                                          visibleDays: visibleDays,
                                          onDatesChanged: (s, e) => notifier.updateEpicDates(
                                            epic.id,
                                            startDate: s,
                                            endDate: e,
                                          ),
                                          onTapEditDates: () =>
                                              _editEpicDates(epic, notifier),
                                        ),
                                      )),
                                  ...data.milestones.map((ms) => _buildMilestoneRow(
                                        isDark,
                                        ms,
                                        dayWidth,
                                        gridWidth,
                                        notifier,
                                      )),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (todayOffset >= 0 && todayOffset < visibleDays)
                          Positioned(
                            left: todayOffset * dayWidth + dayWidth / 2,
                            top: 44,
                            bottom: 0,
                            child: IgnorePointer(
                              child: Container(
                                width: 1.5,
                                color: AppColors.errorFor(isDark).withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateHeader(bool isDark, RoadmapZoom zoom, double gridWidth) {
    final stepDays = zoom == RoadmapZoom.week
        ? 7
        : (zoom == RoadmapZoom.month ? 14 : 30);
    final markers = <Widget>[];
    for (int d = 0; d < zoom.visibleDays; d += stepDays) {
      final dt = _windowStart.add(Duration(days: d));
      final label = zoom == RoadmapZoom.quarter
          ? DateFormat('MMM y').format(dt)
          : DateFormat('MMM d').format(dt);
      markers.add(
        Positioned(
          left: d * zoom.dayWidth,
          top: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.only(left: 6),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.borderSoftFor(isDark))),
            ),
            child: Text(
              label,
              style: AppTypography.mono(
                isDark,
                fontSize: 11,
                color: AppColors.textMutedFor(isDark),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      width: gridWidth,
      decoration: BoxDecoration(
        color: AppColors.surface2For(isDark),
        border: Border(bottom: BorderSide(color: AppColors.borderFor(isDark))),
      ),
      child: Stack(children: markers),
    );
  }

  Widget _buildMilestoneRow(
    bool isDark,
    MilestoneModel ms,
    double dayWidth,
    double gridWidth,
    RoadmapNotifier notifier,
  ) {
    final offsetDays = _dateOnly(ms.targetDate).difference(_windowStart).inDays;
    final left = offsetDays * dayWidth;
    final color = ms.status.colorFor(isDark);

    return Container(
      height: 40,
      width: gridWidth,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSoftFor(isDark))),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: left.clamp(0.0, math.max(0.0, gridWidth - 160)),
            top: 8,
            child: InkWell(
              onTap: () => _openMilestoneDialog(notifier, existing: ms),
              borderRadius: BorderRadius.circular(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${ms.name} · ${DateFormat('MMM d').format(ms.targetDate)}',
                    style: AppTypography.mono(
                      isDark,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
