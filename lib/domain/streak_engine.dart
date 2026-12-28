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
    this.weeklyDoneCount = 0,
  });

  final int currentStreak;
  final int longestStreak;
  final int totalDone;
  final int totalSkipped;
  final double completionRate30d;
  final int weeklyDoneCount;

  /// Science-backed 60-repetition habit mastery progress (0.0 .. 1.0, guilt-free).
  double get mastery60Progress => (totalDone / 60.0).clamp(0.0, 1.0);
  int get mastery60Reps => totalDone.clamp(0, 60);
}

class PeakRhythmInsight {
  const PeakRhythmInsight({
    required this.summary,
    required this.bestWeekdayLabel,
    required this.bestWindowLabel,
    required this.totalLogged,
  });

  final String summary;
  final String bestWeekdayLabel;
  final String bestWindowLabel;
  final int totalLogged;
}

class StreakEngine {
  const StreakEngine._();

  /// Computes streak, 30-day rate, weekly quota count, and 60-rep mastery for a routine.
  /// Skipped days and Holiday Mode days preserve the streak without penalty.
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

    final todayOnly = RepeatEngine.dateOnly(today);
    final weekStart =
        todayOnly.subtract(Duration(days: todayOnly.weekday - DateTime.monday));
    var weeklyDoneCount = 0;

    for (final c in completions) {
      if (c.itemId != routine.id || c.state == CompletionState.removed) continue;
      byDate[c.dateKey] = c.state;
      if (c.state == CompletionState.done) {
        totalDone++;
        final cDay = RepeatEngine.parseDateKey(c.dateKey);
        if (!cDay.isBefore(weekStart) && !cDay.isAfter(todayOnly)) {
          weeklyDoneCount++;
        }
      } else if (c.state == CompletionState.skipped) {
        totalSkipped++;
      }
    }

    final anchor = routine.startAt != null
        ? RepeatEngine.dateOnly(routine.startAt!)
        : todayOnly.subtract(const Duration(days: 60));

    // Flexible X times/week streak counts consecutive weeks meeting quota!
    if (routine.repeatRule.frequency == RepeatFrequency.timesPerWeek) {
      final quota = (routine.repeatRule.timesPerWeek ?? 3).clamp(1, 7);
      var currentWeekStreak = 0;
      var countingCurrent = true;
      var longestWeekStreak = 0;
      var runWeekStreak = 0;
      for (var w = 0; w < 52; w++) {
        final wStart = weekStart.subtract(Duration(days: w * 7));
        if (wStart.add(const Duration(days: 6)).isBefore(anchor)) break;
        var hits = 0;
        for (var d = 0; d < 7; d++) {
          final key = RepeatEngine.dateKey(wStart.add(Duration(days: d)));
          if (byDate[key] == CompletionState.done ||
              byDate[key] == CompletionState.skipped) {
            hits++;
          }
        }
        if (hits >= quota) {
          if (countingCurrent) currentWeekStreak++;
          runWeekStreak++;
          if (runWeekStreak > longestWeekStreak) {
            longestWeekStreak = runWeekStreak;
          }
        } else {
          if (w == 0) continue; // Current week still in progress
          countingCurrent = false;
          runWeekStreak = 0;
        }
      }
      final rate = (weeklyDoneCount / quota).clamp(0.0, 1.0);
      return StreakStats(
        currentStreak: currentWeekStreak,
        longestStreak: longestWeekStreak < currentWeekStreak
            ? currentWeekStreak
            : longestWeekStreak,
        totalDone: totalDone,
        totalSkipped: totalSkipped,
        completionRate30d: rate,
        weeklyDoneCount: weeklyDoneCount,
      );
    }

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
        continue;
      } else {
        if (offset == 0) continue;
        break;
      }
    }

    // Longest streak walking forward from earliest date to today.
    var longest = 0;
    var running = 0;
    final startScan =
        anchor.isBefore(todayOnly.subtract(const Duration(days: 365)))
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
      weeklyDoneCount: weeklyDoneCount,
    );
  }

  /// Generates an 84-day (12-week) heatmap using the true per-day scheduled
  /// routine count as denominator (fixes weekend false-50% bug!).
  static List<HeatmapCell> buildHeatmap({
    required List<TempoItemModel> routines,
    required List<CompletionRecord> completions,
    required DateTime today,
    int days = 84,
  }) {
    final routineIds = routines.map((r) => r.id).toSet();
    final doneByDate = <String, Set<String>>{};
    final skippedByDate = <String, Set<String>>{};

    for (final c in completions) {
      if (!routineIds.contains(c.itemId) || c.state == CompletionState.removed) {
        continue;
      }
      if (c.state == CompletionState.done) {
        (doneByDate[c.dateKey] ??= <String>{}).add(c.itemId);
      } else if (c.state == CompletionState.skipped) {
        (skippedByDate[c.dateKey] ??= <String>{}).add(c.itemId);
      }
    }

    final todayOnly = RepeatEngine.dateOnly(today);
    final cells = <HeatmapCell>[];

    for (var i = days - 1; i >= 0; i--) {
      final d = todayOnly.subtract(Duration(days: i));
      final key = RepeatEngine.dateKey(d);
      final doneSet = doneByDate[key] ?? const <String>{};
      final skippedSet = skippedByDate[key] ?? const <String>{};

      // Count routines actually scheduled on day `d` (falling back to done count if early)
      var scheduledCount = 0;
      for (final r in routines) {
        if (RepeatEngine.occursOn(r, d) || doneSet.contains(r.id)) {
          scheduledCount++;
        }
      }
      final denom = scheduledCount > 0 ? scheduledCount : 1;
      final done = doneSet.length;
      final skipped = skippedSet.length;

      int level = 0;
      if (done == 0 && skipped > 0) {
        level = 1;
      } else if (done > 0) {
        final ratio = done / denom;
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
          totalCount: scheduledCount,
        ),
      );
    }
    return cells;
  }

  /// Analyzes completion timestamps to surface the user's natural Peak Rhythm
  /// ("You're most consistent on Tue around 08:00–11:00").
  static PeakRhythmInsight? computePeakRhythm({
    required List<TempoItemModel> routines,
    required List<CompletionRecord> completions,
  }) {
    final routineIds = routines.map((r) => r.id).toSet();
    final hits = completions
        .where(
          (c) =>
              c.state == CompletionState.done && routineIds.contains(c.itemId),
        )
        .toList();
    if (hits.length < 3) return null;

    final weekdayCounts = <int, int>{};
    final bucketCounts = <int, int>{}; // 0=Morning, 1=Midday, 2=Afternoon, 3=Evening
    for (final h in hits) {
      final day = RepeatEngine.parseDateKey(h.dateKey);
      weekdayCounts[day.weekday] = (weekdayCounts[day.weekday] ?? 0) + 1;
      final hr = h.completedAt.hour;
      final bucket = hr < 11
          ? 0
          : (hr < 15 ? 1 : (hr < 19 ? 2 : 3));
      bucketCounts[bucket] = (bucketCounts[bucket] ?? 0) + 1;
    }

    const wdNames = {
      1: 'Mondays',
      2: 'Tuesdays',
      3: 'Wednesdays',
      4: 'Thursdays',
      5: 'Fridays',
      6: 'Saturdays',
      7: 'Sundays',
    };
    const bucketNames = {
      0: 'mornings (06:00–11:00)',
      1: 'midday (11:00–15:00)',
      2: 'afternoons (15:00–19:00)',
      3: 'evenings (19:00–23:00)',
    };

    final bestWd = (weekdayCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
    final bestBucket = (bucketCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;

    final wdLabel = wdNames[bestWd] ?? 'weekdays';
    final winLabel = bucketNames[bestBucket] ?? 'mornings';

    return PeakRhythmInsight(
      summary: 'Your steadiest rhythm shines on $wdLabel during $winLabel.',
      bestWeekdayLabel: wdLabel,
      bestWindowLabel: winLabel,
      totalLogged: hits.length,
    );
  }
}
