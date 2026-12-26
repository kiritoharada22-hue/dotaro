import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

/// Structured / Tiimo-inspired Proportional Visual Day Timeline:
/// - Renders schedule blocks physically scaled to their real duration
/// - Splits clashing blocks cleanly into side-by-side columns (zero overlap occlusion)
/// - Draws a glowing warm terracotta "Now Line" across Today
/// - Supports optional 1-tap "+15m" / "+30m" Running Late cascade shift
class ProportionalDayTimeline extends StatelessWidget {
  const ProportionalDayTimeline({
    super.key,
    required this.day,
    required this.occurrences,
    required this.clashIds,
    required this.onTapOccurrence,
    this.onShiftLate,
  });

  final DateTime day;
  final List<ScheduledOccurrence> occurrences;
  final Set<String> clashIds;
  final void Function(BuildContext blockCtx, ScheduledOccurrence occ)
      onTapOccurrence;
  final void Function(Duration delta)? onShiftLate;

  static const double _hourHeight = 64.0;
  static const double _gutterWidth = 48.0;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final now = DateTime.now();
    final isToday = RepeatEngine.dateOnly(day) == RepeatEngine.dateOnly(now);
    final tf = DateFormat('HH:mm');

    // Determine dynamic visible hour span (defaults 08:00–21:00, expands cleanly for early/late blocks)
    var startHour = 8;
    var endHour = 21;
    for (final occ in occurrences) {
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

    // Assign side-by-side columns so overlapping blocks never hide one another
    final layoutBlocks = _assignColumns(occurrences);

    final nowOffsetMinutes =
        isToday ? ((now.hour - startHour) * 60 + now.minute) : -1;
    final showNowLine = isToday &&
        nowOffsetMinutes >= 0 &&
        nowOffsetMinutes <= totalHours * 60;
    final nowY = nowOffsetMinutes / 60.0 * _hourHeight;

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
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (isToday && onShiftLate != null && occurrences.isNotEmpty) ...[
                _MiniShiftPill(
                  label: '+15m',
                  color: p.warning,
                  onTap: () {
                    SoundHaptics.tap();
                    onShiftLate!(const Duration(minutes: 15));
                  },
                ),
                const SizedBox(width: 6),
                _MiniShiftPill(
                  label: '+30m',
                  color: p.deadline,
                  onTap: () {
                    SoundHaptics.tap();
                    onShiftLate!(const Duration(minutes: 30));
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (occurrences.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Open schedule all day — generous room for deep focus.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          else
            SizedBox(
              height: canvasHeight,
              child: LayoutBuilder(
                builder: (context, c) {
                  final trackWidth =
                      (c.maxWidth - _gutterWidth - 4).clamp(120.0, 1000.0);

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1. Calm horizontal hour gridlines & time gutter
                      // Suppress hour label right behind live Now pill so they never collide!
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

                      // 2. Proportional ceramic schedule blocks
                      ...layoutBlocks.map((b) {
                        final startMins =
                            (b.occ.start.hour - startHour) * 60 +
                                b.occ.start.minute;
                        final durMins = b.occ.end
                            .difference(b.occ.start)
                            .inMinutes
                            .clamp(25, 12 * 60);
                        final top =
                            (startMins / 60.0 * _hourHeight).clamp(0.0, canvasHeight - 54);
                        final height = math.max(
                          54.0,
                          (durMins / 60.0 * _hourHeight) - 3.0,
                        );
                        final colW = (trackWidth - (b.colCount - 1) * 6) /
                            b.colCount;
                        final left =
                            _gutterWidth + 4 + b.colIndex * (colW + 6);

                        final isNarrow = b.colCount >= 2;
                        final isClash = clashIds.contains(b.occ.item.id);
                        final accent = isClash ? p.danger : p.schedule;
                        final fill =
                            isClash ? p.deadlineCard : p.scheduleCard;

                        return Positioned(
                          left: left,
                          top: top,
                          width: colW,
                          height: height,
                          child: Builder(
                            builder: (blockCtx) => GestureDetector(
                              onTap: () {
                                SoundHaptics.squish();
                                onTapOccurrence(blockCtx, b.occ);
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
                        );
                      }),

                      // 3. Live Terracotta "Now Line" cutting across Today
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
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  List<_TimelineBlockLayout> _assignColumns(List<ScheduledOccurrence> occs) {
    final sorted = [...occs]..sort((a, b) => a.start.compareTo(b.start));
    final result = <_TimelineBlockLayout>[];
    var i = 0;
    while (i < sorted.length) {
      // Group transitively overlapping blocks into one cluster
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
