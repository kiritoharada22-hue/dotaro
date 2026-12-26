import 'models.dart';
import 'repeat_engine.dart';

class HeatmapCell {
  const HeatmapCell({
    required this.date,
    required this.dateKey,
    required this.level, // 0=none, 1=skipped/low, 2=partial, 3=high, 4=full
    required this.doneCount,
    required this.totalCount,
  });

  final DateTime date;
  final String dateKey;
  final int level;
  final int doneCount;
  final int totalCount;
}

class StreakStats {
  const StreakStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalDone,
    required this.totalSkipped,
    required this.completionRate30d,
  });

  final int currentStreak;
  final int longestStreak;
  final int totalDone;
  final int totalSkipped;
  final double completionRate30d;
}

class StreakEngine {
  const StreakEngine._();

  /// Computes streak for a routine. Skipped days and Holiday Mode days
  /// preserve the streak without incrementing or breaking it.
  static StreakStats computeRoutineStreak({
    required TempoItemModel routine,
    required List<CompletionRecord> completions,
    required DateTime today,
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    final byDate = <String, CompletionState>{};
    var totalDone = 0;
    var totalSkipped = 0;

    for (final c in completions) {
      if (c.itemId != routine.id || c.state == CompletionState.removed) continue;
      byDate[c.dateKey] = c.state;
      if (c.state == CompletionState.done) {
        totalDone++;
      } else if (c.state == CompletionState.skipped) {
        totalSkipped++;
      }
    }

    final todayOnly = RepeatEngine.dateOnly(today);
    final anchor = routine.startAt != null
        ? RepeatEngine.dateOnly(routine.startAt!)
        : todayOnly.subtract(const Duration(days: 60));

    // Current streak walking backwards from today.
    var currentStreak = 0;
    for (var offset = 0; offset < 365; offset++) {
      final day = todayOnly.subtract(Duration(days: offset));
      if (day.isBefore(anchor)) break;

      final isHoliday = RepeatEngine.isHolidayDay(
        day,
        holidayMode: holidayMode,
        holidayStart: holidayStart,
        holidayEnd: holidayEnd,
      );
      if (isHoliday) continue;

      final scheduled = RepeatEngine.occursOn(routine, day);
      if (!scheduled) continue;

      final key = RepeatEngine.dateKey(day);
      final state = byDate[key];
      if (state == CompletionState.done) {
        currentStreak++;
      } else if (state == CompletionState.skipped) {
        // Preserve streak without breaking or incrementing.
        continue;
      } else {
        // If today isn't completed yet, don't break streak before checking yesterday.
        if (offset == 0) continue;
        break;
      }
    }

    // Longest streak walking forward from earliest date to today.
    var longest = 0;
    var running = 0;
    final startScan = anchor.isBefore(todayOnly.subtract(const Duration(days: 365)))
        ? todayOnly.subtract(const Duration(days: 365))
        : anchor;

    for (var d = startScan;
        !d.isAfter(todayOnly);
        d = d.add(const Duration(days: 1))) {
      if (RepeatEngine.isHolidayDay(
        d,
        holidayMode: holidayMode,
        holidayStart: holidayStart,
        holidayEnd: holidayEnd,
      )) {
        continue;
      }
      if (!RepeatEngine.occursOn(routine, d)) continue;
      final state = byDate[RepeatEngine.dateKey(d)];
      if (state == CompletionState.done) {
        running++;
        if (running > longest) longest = running;
      } else if (state == CompletionState.skipped) {
        continue;
      } else {
        running = 0;
      }
    }

    // 30-day completion rate (Holiday Mode days safely excluded).
    var scheduled30 = 0;
    var done30 = 0;
    for (var offset = 0; offset < 30; offset++) {
      final d = todayOnly.subtract(Duration(days: offset));
      if (d.isBefore(anchor)) break;
      if (RepeatEngine.isHolidayDay(
        d,
        holidayMode: holidayMode,
        holidayStart: holidayStart,
        holidayEnd: holidayEnd,
      )) {
        continue;
      }
      if (!RepeatEngine.occursOn(routine, d)) continue;
      scheduled30++;
      if (byDate[RepeatEngine.dateKey(d)] == CompletionState.done) {
        done30++;
      }
    }
    final rate = scheduled30 == 0 ? 0.0 : done30 / scheduled30;

    return StreakStats(
      currentStreak: currentStreak,
      longestStreak: longest < currentStreak ? currentStreak : longest,
      totalDone: totalDone,
      totalSkipped: totalSkipped,
      completionRate30d: rate,
    );
  }

  /// Generates an 84-day (12-week) heatmap across all active routines (or one routine).
  static List<HeatmapCell> buildHeatmap({
    required List<TempoItemModel> routines,
    required List<CompletionRecord> completions,
    required DateTime today,
    int days = 84,
  }) {
    final routineIds = routines.map((r) => r.id).toSet();
    final doneByDate = <String, int>{};
    final skippedByDate = <String, int>{};

    for (final c in completions) {
      if (!routineIds.contains(c.itemId) || c.state == CompletionState.removed) {
        continue;
      }
      if (c.state == CompletionState.done) {
        doneByDate[c.dateKey] = (doneByDate[c.dateKey] ?? 0) + 1;
      } else if (c.state == CompletionState.skipped) {
        skippedByDate[c.dateKey] = (skippedByDate[c.dateKey] ?? 0) + 1;
      }
    }

    final todayOnly = RepeatEngine.dateOnly(today);
    final total = routines.isEmpty ? 1 : routines.length;
    final cells = <HeatmapCell>[];

    for (var i = days - 1; i >= 0; i--) {
      final d = todayOnly.subtract(Duration(days: i));
      final key = RepeatEngine.dateKey(d);
      final done = doneByDate[key] ?? 0;
      final skipped = skippedByDate[key] ?? 0;
      int level = 0;
      if (done == 0 && skipped > 0) {
        level = 1;
      } else if (done > 0) {
        final ratio = done / total;
        if (ratio >= 0.99) {
          level = 4;
        } else if (ratio >= 0.6) {
          level = 3;
        } else {
          level = 2;
        }
      }
      cells.add(
        HeatmapCell(
          date: d,
          dateKey: key,
          level: level,
          doneCount: done,
          totalCount: routines.length,
        ),
      );
    }
    return cells;
  }
}
