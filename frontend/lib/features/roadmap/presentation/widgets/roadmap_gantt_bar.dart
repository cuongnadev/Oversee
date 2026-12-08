import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_colors.dart';
import 'package:frontend/core/theme/app_typography.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';

/// Interactive draggable & edge-resizable Gantt bar for an Epic on the Roadmap.
class RoadmapEpicBar extends StatefulWidget {
  final EpicTreeModel epic;
  final DateTime windowStart;
  final double dayWidth;
  final int visibleDays;
  final void Function(DateTime newStart, DateTime newEnd) onDatesChanged;
  final VoidCallback onTapEditDates;

  const RoadmapEpicBar({
    super.key,
    required this.epic,
    required this.windowStart,
    required this.dayWidth,
    required this.visibleDays,
    required this.onDatesChanged,
    required this.onTapEditDates,
  });

  @override
  State<RoadmapEpicBar> createState() => _RoadmapEpicBarState();
}

class _RoadmapEpicBarState extends State<RoadmapEpicBar> {
  double _dragDeltaPx = 0.0;
  double _resizeEndDeltaPx = 0.0;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final epic = widget.epic;
    final totalWidth = widget.visibleDays * widget.dayWidth;

    if (epic.startDate == null || epic.endDate == null) {
      return SizedBox(
        width: totalWidth,
        height: 40,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: InkWell(
              onTap: widget.onTapEditDates,
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface2For(isDark),
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  border: Border.all(color: AppColors.borderFor(isDark)),
                ),
                child: Text(
                  '+ Schedule dates',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMutedFor(isDark),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final start = _dateOnly(epic.startDate!);
    final end = _dateOnly(epic.endDate!);
    final startOffsetDays = start.difference(_dateOnly(widget.windowStart)).inDays;
    final durationDays = (end.difference(start).inDays + 1).clamp(1, 365);

    final rawLeft = startOffsetDays * widget.dayWidth + _dragDeltaPx;
    final rawWidth =
        (durationDays * widget.dayWidth + _resizeEndDeltaPx).clamp(widget.dayWidth, totalWidth);
    final pct = (epic.progressPercentage / 100.0).clamp(0.0, 1.0);
    final barColor = AppColors.accentFor(isDark);

    return SizedBox(
      width: totalWidth,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: rawLeft,
            top: 6,
            width: rawWidth,
            height: 28,
            child: GestureDetector(
              onTap: widget.onTapEditDates,
              onHorizontalDragUpdate: (details) {
                setState(() => _dragDeltaPx += details.delta.dx);
              },
              onHorizontalDragEnd: (_) {
                final shiftedDays = (_dragDeltaPx / widget.dayWidth).round();
                setState(() => _dragDeltaPx = 0.0);
                if (shiftedDays != 0) {
                  widget.onDatesChanged(
                    start.add(Duration(days: shiftedDays)),
                    end.add(Duration(days: shiftedDays)),
                  );
                }
              },
              child: Container(
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  border: Border.all(color: barColor.withValues(alpha: 0.55)),
                ),
                child: Stack(
                  children: [
                    FractionallySizedBox(
                      widthFactor: pct,
                      heightFactor: 1.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: barColor.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(AppColors.radiusSm - 1),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 8, right: 14),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${epic.title} (${epic.progressPercentage.round()}%)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.mono(
                            isDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryFor(isDark),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: 10,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeLeftRight,
                        child: GestureDetector(
                          onHorizontalDragUpdate: (details) {
                            setState(() => _resizeEndDeltaPx += details.delta.dx);
                          },
                          onHorizontalDragEnd: (_) {
                            final deltaDays = (_resizeEndDeltaPx / widget.dayWidth).round();
                            setState(() => _resizeEndDeltaPx = 0.0);
                            if (deltaDays != 0) {
                              final nextEnd = end.add(Duration(days: deltaDays));
                              widget.onDatesChanged(
                                start,
                                nextEnd.isBefore(start) ? start : nextEnd,
                              );
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: barColor.withValues(alpha: 0.55),
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(AppColors.radiusSm - 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
