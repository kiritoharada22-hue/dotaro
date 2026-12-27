import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

/// Structured / Tiimo-inspired Proportional Visual Day Timeline 2.0:
/// - Renders schedule blocks physically scaled to their real duration
/// - Renders warm prep/travel Buffer caps above buffered blocks
/// - Splits clashing blocks cleanly into side-by-side columns
/// - Draws a glowing warm terracotta "Now Line" across Today
/// - Supports Drag-to-Schedule (`DragTarget<TempoItemModel>`) snapping cleanly
///   to 15-minute increments with a live glowing target time guide!
class ProportionalDayTimeline extends StatefulWidget {
  const ProportionalDayTimeline({
    super.key,
    required this.day,
    required this.occurrences,
    required this.clashIds,
    required this.onTapOccurrence,
    this.onShiftLate,
    this.onDropItemAtSlot,
  });

  final DateTime day;
  final List<ScheduledOccurrence> occurrences;
  final Set<String> clashIds;
  final void Function(BuildContext blockCtx, ScheduledOccurrence occ)
      onTapOccurrence;
  final void Function(Duration delta)? onShiftLate;
  final void Function(TempoItemModel item, DateTime slotStart)?
      onDropItemAtSlot;

  @override
  State<ProportionalDayTimeline> createState() =>
      _ProportionalDayTimelineState();
}

class _ProportionalDayTimelineState extends State<ProportionalDayTimeline> {
  static const double _hourHeight = 64.0;
  static const double _gutterWidth = 48.0;

  final GlobalKey _trackKey = GlobalKey();
  double? _hoverY;
  DateTime? _hoverSlot;

  DateTime _slotForLocalY(double localY, int startHour, int totalHours) {
    final clampedY = localY.clamp(0.0, totalHours * _hourHeight - 16.0);
    final rawMins = (clampedY / _hourHeight) * 60.0;
    final snapped15 = ((rawMins / 15.0).round() * 15).clamp(0, totalHours * 60 - 15);
    final hour = (startHour + snapped15 ~/ 60).clamp(0, 23);
    final min = snapped15 % 60;
    return DateTime(widget.day.year, widget.day.month, widget.day.day, hour, min);
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final now = DateTime.now();
    final isToday =
        RepeatEngine.dateOnly(widget.day) == RepeatEngine.dateOnly(now);
    final tf = DateFormat('HH:mm');

    final timedOccs =
        widget.occurrences.where((o) => !o.item.isAllDay).toList();
    final allDayOccs =
        widget.occurrences.where((o) => o.item.isAllDay).toList();

    var startHour = 8;
    var endHour = 21;
    for (final occ in timedOccs) {
      startHour = math.min(startHour, occ.start.hour);
      final endH = occ.end.minute > 0 ? occ.end.hour + 1 : occ.end.hour;
      endHour = math.max(endHour, endH.clamp(startHour + 2, 24));
    }
    if (isToday) {
      startHour = math.min(startHour, now.hour.clamp(6, 20));
      endHour = math.max(endHour, (now.hour + 2).clamp(10, 24));
    }

    final totalHours = (endHour - startHour).clamp(4, 24);
    final canvasHeight = totalHours * _hourHeight;
    final layoutBlocks = _assignColumns(timedOccs);

    final nowOffsetMinutes =
        isToday ? ((now.hour - startHour) * 60 + now.minute) : -1;
    final showNowLine = isToday &&
        nowOffsetMinutes >= 0 &&
        nowOffsetMinutes <= totalHours * 60;
    final nowY = nowOffsetMinutes / 60.0 * _hourHeight;

    final trackBody = SizedBox(
      key: _trackKey,
      height: canvasHeight,
      child: LayoutBuilder(
        builder: (context, c) {
          final trackWidth =
              (c.maxWidth - _gutterWidth - 4).clamp(120.0, 1000.0);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              // 1. Calm horizontal hour gridlines & time gutter
              for (var h = 0; h <= totalHours; h++)
                Positioned(
                  left: 0,
                  right: 0,
                  top: h * _hourHeight - 7,
                  child: Row(
                    children: [
                      SizedBox(
                        width: _gutterWidth - 6,
                        child: Opacity(
                          opacity: (showNowLine &&
                                  (h * _hourHeight - nowY).abs() < 18)
                              ? 0.0
                              : 1.0,
                          child: Text(
                            '${(startHour + h).toString().padLeft(2, '0')}:00',
                            textAlign: TextAlign.right,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  fontSize: 10.5,
                                  color: p.textMuted,
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 1,
                          color: p.clayBorder.withValues(
                            alpha: p.isDark ? 0.5 : 0.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // 2. Proportional ceramic schedule blocks + subtle prep buffer caps
              ...layoutBlocks.expand((b) {
                final startMins =
                    (b.occ.start.hour - startHour) * 60 + b.occ.start.minute;
                final durMins = b.occ.end
                    .difference(b.occ.start)
                    .inMinutes
                    .clamp(25, 12 * 60);
                final top = (startMins / 60.0 * _hourHeight)
                    .clamp(0.0, canvasHeight - 54);
                final rawHeight = math.max(
                  54.0,
                  (durMins / 60.0 * _hourHeight) - 3.0,
                );
                final height = math.min(
                  rawHeight,
                  math.max(54.0, canvasHeight - top),
                );
                final colW =
                    (trackWidth - (b.colCount - 1) * 6) / b.colCount;
                final left = _gutterWidth + 4 + b.colIndex * (colW + 6);

                final isNarrow = b.colCount >= 2;
                final isClash = widget.clashIds.contains(b.occ.item.id);
                final accent = isClash ? p.danger : p.schedule;
                final fill = isClash ? p.deadlineCard : p.scheduleCard;
                final bufMins = b.occ.item.bufferMinutes;
                final bufH = bufMins > 0
                    ? (bufMins / 60.0 * _hourHeight).clamp(20.0, 42.0)
                    : 0.0;

                return <Widget>[
                  if (bufH > 0 && top - bufH >= 0)
                    Positioned(
                      left: left + 4,
                      top: top - bufH,
                      width: colW - 8,
                      height: bufH - 1,
                      child: Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(
                          color: p.sunshine.withValues(
                            alpha: p.isDark ? 0.18 : 0.22,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(10),
                          ),
                          border: Border.all(
                            color: p.sunshine.withValues(alpha: 0.5),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          '+${bufMins}m prep',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                fontSize: 9.5,
                                height: 1.0,
                                color: p.warning,
                              ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: left,
                    top: top,
                    width: colW,
                    height: height,
                    child: Builder(
                      builder: (blockCtx) => GestureDetector(
                        onTap: () {
                          SoundHaptics.squish();
                          widget.onTapOccurrence(blockCtx, b.occ);
                        },
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isNarrow ? 7 : 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(
                              isNarrow ? 14 : 16,
                            ),
                            border: Border.all(
                              color: accent.withValues(
                                alpha: isClash ? 0.65 : 0.35,
                              ),
                              width: isClash ? 1.5 : 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: p.clayShadow.withValues(
                                  alpha: p.isDark ? 0.35 : 0.14,
                                ),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                                spreadRadius: -2,
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  if (!isNarrow) ...[
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      b.occ.item.title,
                                      maxLines: height >= 50 ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontSize: isNarrow ? 11.0 : 12.5,
                                            height: 1.12,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              if (height >= 44) ...[
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    if (isClash) ...[
                                      Icon(
                                        LucideIcons.triangleAlert,
                                        size: 10.5,
                                        color: p.danger,
                                      ),
                                      const SizedBox(width: 3),
                                    ],
                                    Expanded(
                                      child: Text(
                                        '${tf.format(b.occ.start)}–${tf.format(b.occ.end)}${(!isNarrow && isClash) ? ' · Overlap' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              fontSize: isNarrow ? 10.0 : 10.5,
                                              color: isClash
                                                  ? p.danger
                                                  : p.textMuted,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ];
              }),

              // 3. Live Terracotta "Now Line"
              if (showNowLine)
                Positioned(
                  left: 0,
                  right: 0,
                  top: nowY - 9,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.deadline,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            tf.format(now),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: p.deadline,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: p.deadline,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // 4. Drag-to-Schedule glowing 15-min snap preview
              if (_hoverY != null && _hoverSlot != null)
                Positioned(
                  left: _gutterWidth + 4,
                  right: 0,
                  top: (_hoverY! - 18).clamp(0.0, canvasHeight - 44),
                  height: 44,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: p.routine.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: p.routine,
                          width: 1.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.clock, size: 14, color: p.routine),
                          const SizedBox(width: 6),
                          Text(
                            'Drop at ${tf.format(_hoverSlot!)} (45m block)',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: p.routine,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );

    return ClayCard(
      borderRadius: 28,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.clock, size: 17, color: p.schedule),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Visual Day Flow',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontSize: 14.5),
                ),
              ),
              if (isToday &&
                  widget.onShiftLate != null &&
                  timedOccs.isNotEmpty) ...[
                _MiniShiftPill(
                  label: '+15m',
                  color: p.warning,
                  onTap: () {
                    SoundHaptics.tap();
                    widget.onShiftLate!(const Duration(minutes: 15));
                  },
                ),
                const SizedBox(width: 6),
                _MiniShiftPill(
                  label: '+30m',
                  color: p.deadline,
                  onTap: () {
                    SoundHaptics.tap();
                    widget.onShiftLate!(const Duration(minutes: 30));
                  },
                ),
              ],
            ],
          ),
          if (allDayOccs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: allDayOccs.map((occ) {
                return Builder(
                  builder: (bCtx) => ClayChip(
                    label: 'All-day: ${occ.item.title}',
                    icon: LucideIcons.sun,
                    selected: true,
                    color: p.sunshine,
                    onTap: () => widget.onTapOccurrence(bCtx, occ),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          if (widget.onDropItemAtSlot != null)
            DragTarget<TempoItemModel>(
              onMove: (details) {
                final box =
                    _trackKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null) return;
                final local = box.globalToLocal(details.offset);
                final slot = _slotForLocalY(local.dy, startHour, totalHours);
                setState(() {
                  _hoverY = local.dy;
                  _hoverSlot = slot;
                });
              },
              onLeave: (_) => setState(() {
                _hoverY = null;
                _hoverSlot = null;
              }),
              onAcceptWithDetails: (details) {
                final slot = _hoverSlot ??
                    DateTime(
                      widget.day.year,
                      widget.day.month,
                      widget.day.day,
                      startHour + 1,
                      0,
                    );
                setState(() {
                  _hoverY = null;
                  _hoverSlot = null;
                });
                SoundHaptics.checkDone();
                widget.onDropItemAtSlot!(details.data, slot);
              },
              builder: (context, _, _) => trackBody,
            )
          else if (timedOccs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Open schedule all day — generous room for deep focus.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          else
            trackBody,
        ],
      ),
    );
  }

  List<_TimelineBlockLayout> _assignColumns(List<ScheduledOccurrence> occs) {
    final sorted = [...occs]..sort((a, b) => a.start.compareTo(b.start));
    final result = <_TimelineBlockLayout>[];
    var i = 0;
    while (i < sorted.length) {
      final cluster = <ScheduledOccurrence>[sorted[i]];
      var clusterEnd = sorted[i].end;
      var j = i + 1;
      while (j < sorted.length && sorted[j].start.isBefore(clusterEnd)) {
        cluster.add(sorted[j]);
        if (sorted[j].end.isAfter(clusterEnd)) {
          clusterEnd = sorted[j].end;
        }
        j++;
      }

      final colEnds = <DateTime>[];
      final assignments = <(ScheduledOccurrence, int)>[];
      for (final occ in cluster) {
        var placedCol = -1;
        for (var c = 0; c < colEnds.length; c++) {
          if (!occ.start.isBefore(colEnds[c])) {
            placedCol = c;
            colEnds[c] = occ.end;
            break;
          }
        }
        if (placedCol == -1) {
          placedCol = colEnds.length;
          colEnds.add(occ.end);
        }
        assignments.add((occ, placedCol));
      }
      final cols = math.max(1, colEnds.length);
      for (final (occ, col) in assignments) {
        result.add(_TimelineBlockLayout(occ: occ, colIndex: col, colCount: cols));
      }
      i = j;
    }
    return result;
  }
}

class _TimelineBlockLayout {
  const _TimelineBlockLayout({
    required this.occ,
    required this.colIndex,
    required this.colCount,
  });

  final ScheduledOccurrence occ;
  final int colIndex;
  final int colCount;
}

class _MiniShiftPill extends StatelessWidget {
  const _MiniShiftPill({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
      ),
    );
  }
}
