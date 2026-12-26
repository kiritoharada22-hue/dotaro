import 'models.dart';

/// Pure-Dart recurrence, holiday-mode, single-day exception, overnight support,
/// and clash detection engine.
class RepeatEngine {
  const RepeatEngine._();

  static String dateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static DateTime parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return dateOnly(DateTime.now());
    return DateTime(
      int.tryParse(parts[0]) ?? DateTime.now().year,
      int.tryParse(parts[1]) ?? 1,
      int.tryParse(parts[2]) ?? 1,
    );
  }

  static DateTime _mondayOfWeek(DateTime dt) {
    final d = dateOnly(dt);
    return d.subtract(Duration(days: d.weekday - DateTime.monday));
  }

  /// Calendar days between two dates using UTC noon to remain immune to DST.
  static int daysBetween(DateTime a, DateTime b) {
    final ua = DateTime.utc(a.year, a.month, a.day, 12);
    final ub = DateTime.utc(b.year, b.month, b.day, 12);
    return ub.difference(ua).inDays;
  }

  static bool isHolidayDay(
    DateTime day, {
    required bool holidayMode,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    if (!holidayMode) return false;
    final d = dateOnly(day);
    if (holidayStart == null && holidayEnd == null) return true;
    final start = holidayStart != null ? dateOnly(holidayStart) : d;
    final end = holidayEnd != null ? dateOnly(holidayEnd) : d;
    return !d.isBefore(start) && !d.isAfter(end);
  }

  /// Checks whether [target] is the Nth weekday (1..4 or -1 for last) in its month.
  static bool _matchesNthWeekday(DateTime target, int weekday, int nth) {
    if (target.weekday != weekday) return false;
    if (nth == -1) {
      final nextWeek = target.add(const Duration(days: 7));
      return nextWeek.month != target.month;
    }
    final occurrenceIndex = ((target.day - 1) ~/ 7) + 1;
    return occurrenceIndex == nth.clamp(1, 5);
  }

  /// Whether [item] occurs on local calendar [day].
  static bool occursOn(
    TempoItemModel item,
    DateTime day, {
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    if (item.isDeleted || item.status == ItemStatus.archived) return false;

    final target = dateOnly(day);
    final targetKey = dateKey(target);
    final rule = item.repeatRule;

    // Single-occurrence skip / delete without breaking the repeating series!
    if (rule.exceptionDates.contains(targetKey)) return false;

    // Holiday Mode pauses repeating schedules & routines on holiday days.
    if (rule.isRepeating &&
        (item.type == ItemType.schedule || item.type == ItemType.routine) &&
        isHolidayDay(
          target,
          holidayMode: holidayMode,
          holidayStart: holidayStart,
          holidayEnd: holidayEnd,
        )) {
      return false;
    }

    if (item.type == ItemType.deadline && !rule.isRepeating) {
      if (item.dueAt == null) return false;
      return dateOnly(item.dueAt!) == target;
    }

    final anchorDt = item.type == ItemType.deadline ? item.dueAt : item.startAt;
    final anchor = anchorDt != null ? dateOnly(anchorDt) : target;

    if (target.isBefore(anchor)) return false;
    if (rule.endDate != null && target.isAfter(dateOnly(rule.endDate!))) {
      return false;
    }

    bool matchesPattern(DateTime d) {
      switch (rule.frequency) {
        case RepeatFrequency.none:
          return d == anchor;
        case RepeatFrequency.daily:
          final diff = daysBetween(anchor, d);
          return diff >= 0 && diff % rule.interval == 0;
        case RepeatFrequency.weekdays:
          return d.weekday >= DateTime.monday && d.weekday <= DateTime.friday;
        case RepeatFrequency.weekly:
          final allowedDays =
              rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
          if (!allowedDays.contains(d.weekday)) return false;
          final weeks =
              daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(d)) ~/ 7;
          return weeks >= 0 && weeks % rule.interval == 0;
        case RepeatFrequency.biweekly:
          final allowedDays =
              rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
          if (!allowedDays.contains(d.weekday)) return false;
          final weeks =
              daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(d)) ~/ 7;
          final step = rule.interval < 2 ? 2 : rule.interval;
          return weeks >= 0 && weeks % step == 0;
        case RepeatFrequency.monthly:
          final maxDay = DateTime(d.year, d.month + 1, 0).day;
          final expectedDay = anchor.day > maxDay ? maxDay : anchor.day;
          final monthDiff =
              (d.year - anchor.year) * 12 + (d.month - anchor.month);
          return monthDiff >= 0 &&
              monthDiff % rule.interval == 0 &&
              d.day == expectedDay;
        case RepeatFrequency.yearly:
          if (d.month != anchor.month) return false;
          final maxDay = DateTime(d.year, d.month + 1, 0).day;
          final expectedDay = anchor.day > maxDay ? maxDay : anchor.day;
          final yearDiff = d.year - anchor.year;
          return yearDiff >= 0 &&
              yearDiff % rule.interval == 0 &&
              d.day == expectedDay;
        case RepeatFrequency.nthWeekday:
          final monthDiff =
              (d.year - anchor.year) * 12 + (d.month - anchor.month);
          if (monthDiff < 0 || monthDiff % rule.interval != 0) return false;
          final wd =
              rule.weekdays.isNotEmpty ? rule.weekdays.first : anchor.weekday;
          final nth = rule.nthWeek ?? (((anchor.day - 1) ~/ 7) + 1);
          return _matchesNthWeekday(d, wd, nth);
        case RepeatFrequency.timesPerWeek:
          // Flexible X times/week routines are available any day of the week
          return true;
        case RepeatFrequency.custom:
          final allowedDays =
              rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
          if (!allowedDays.contains(d.weekday)) return false;
          final weeks =
              daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(d)) ~/ 7;
          return weeks >= 0 && weeks % rule.interval == 0;
      }
    }

    if (!matchesPattern(target)) return false;

    // Optional repeat count cap (e.g. repeat exactly 10 times)
    if (rule.count != null && rule.count! > 0 && rule.isRepeating) {
      var seen = 0;
      final maxSpan = daysBetween(anchor, target);
      if (maxSpan > 3650) return false;
      for (var i = 0; i <= maxSpan; i++) {
        final probe = anchor.add(Duration(days: i));
        if (matchesPattern(probe)) {
          seen++;
          if (seen > rule.count!) return false;
        }
      }
    }

    return true;
  }

  /// Computes the next due date-time for a recurring deadline when completed.
  static DateTime? nextDueAfterCompletion(
    TempoItemModel deadline,
    DateTime currentDue,
  ) {
    if (!deadline.repeatRule.isRepeating) return null;
    final startDay = dateOnly(currentDue).add(const Duration(days: 1));
    for (var i = 0; i < 400; i++) {
      final candidate = startDay.add(Duration(days: i));
      if (occursOn(deadline, candidate)) {
        return DateTime(
          candidate.year,
          candidate.month,
          candidate.day,
          currentDue.hour,
          currentDue.minute,
        );
      }
    }
    return null;
  }

  /// Projects a schedule item's start/end onto [day], preserving overnight
  /// durations cleanly (e.g. 23:00 -> next day 01:00).
  static ScheduledOccurrence occurrenceForDay(
    TempoItemModel item,
    DateTime day,
  ) {
    if (item.isAllDay) {
      final start = DateTime(day.year, day.month, day.day, 0, 0);
      return ScheduledOccurrence(
        item: item,
        start: start,
        end: start.add(const Duration(hours: 23, minutes: 59)),
      );
    }
    final baseStart = item.startAt ?? DateTime(day.year, day.month, day.day, 9);
    final projectedStart = DateTime(
      day.year,
      day.month,
      day.day,
      baseStart.hour,
      baseStart.minute,
    );
    Duration duration = const Duration(minutes: 45);
    if (item.startAt != null && item.endAt != null) {
      final d = item.endAt!.difference(item.startAt!);
      if (d.inMinutes > 0 && d.inHours < 24) {
        duration = d;
      }
    }
    return ScheduledOccurrence(
      item: item,
      start: projectedStart,
      end: projectedStart.add(duration),
    );
  }

  /// Returns all schedules occurring on [day], sorted chronologically.
  static List<ScheduledOccurrence> schedulesForDay(
    List<TempoItemModel> items,
    DateTime day, {
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    final result = <ScheduledOccurrence>[];
    for (final item in items) {
      if (item.type != ItemType.schedule) continue;
      if (occursOn(
        item,
        day,
        holidayMode: holidayMode,
        holidayStart: holidayStart,
        holidayEnd: holidayEnd,
      )) {
        result.add(occurrenceForDay(item, day));
      }
    }
    result.sort((a, b) {
      if (a.item.isAllDay != b.item.isAllDay) {
        return a.item.isAllDay ? -1 : 1;
      }
      return a.start.compareTo(b.start);
    });
    return result;
  }

  /// Detects overlapping timed schedule pairs on the same day (ignores all-day banners).
  static List<ClashPair> detectClashes(List<ScheduledOccurrence> occurrences) {
    final timed = occurrences.where((o) => !o.item.isAllDay).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final clashes = <ClashPair>[];
    for (var i = 0; i < timed.length; i++) {
      for (var j = i + 1; j < timed.length; j++) {
        final a = timed[i];
        final b = timed[j];
        if (b.start.isBefore(a.end)) {
          clashes.add(ClashPair(first: a, second: b));
        } else {
          break;
        }
      }
    }
    return clashes;
  }

  static Set<String> clashingItemIds(List<ScheduledOccurrence> occurrences) {
    final ids = <String>{};
    for (final clash in detectClashes(occurrences)) {
      ids.add(clash.first.item.id);
      ids.add(clash.second.item.id);
    }
    return ids;
  }

  /// Returns up to [maxCount] upcoming occurrences after [from] within [lookaheadDays]
  /// so notifications pre-schedule multi-day repeating routines & classes reliably!
  static List<DateTime> nextOccurrencesAfter(
    TempoItemModel item,
    DateTime from, {
    int maxCount = 10,
    int lookaheadDays = 45,
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    if (item.isDeleted || item.status != ItemStatus.active) return const [];
    if (item.type == ItemType.deadline && !item.repeatRule.isRepeating) {
      if (item.dueAt != null && item.dueAt!.isAfter(from)) return [item.dueAt!];
      return const [];
    }
    final hits = <DateTime>[];
    final startDay = dateOnly(from);
    for (var offset = 0; offset <= lookaheadDays && hits.length < maxCount; offset++) {
      final candidateDay = startDay.add(Duration(days: offset));
      if (!occursOn(
        item,
        candidateDay,
        holidayMode: holidayMode,
        holidayStart: holidayStart,
        holidayEnd: holidayEnd,
      )) {
        continue;
      }
      final occ = occurrenceForDay(item, candidateDay);
      final fireRef = item.isAllDay
          ? DateTime(candidateDay.year, candidateDay.month, candidateDay.day, 9, 0)
          : occ.start;
      if (fireRef.isAfter(from)) {
        hits.add(fireRef);
      }
      if (!item.repeatRule.isRepeating && hits.isNotEmpty) break;
    }
    return hits;
  }

  /// Convenience single-occurrence helper kept for compatibility.
  static DateTime? nextOccurrenceAfter(
    TempoItemModel item,
    DateTime from, {
    int lookaheadDays = 60,
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    final list = nextOccurrencesAfter(
      item,
      from,
      maxCount: 1,
      lookaheadDays: lookaheadDays,
      holidayMode: holidayMode,
      holidayStart: holidayStart,
      holidayEnd: holidayEnd,
    );
    return list.firstOrNull;
  }
}

class ScheduledOccurrence {
  const ScheduledOccurrence({
    required this.item,
    required this.start,
    required this.end,
  });

  final TempoItemModel item;
  final DateTime start;
  final DateTime end;
}

class ClashPair {
  const ClashPair({required this.first, required this.second});

  final ScheduledOccurrence first;
  final ScheduledOccurrence second;
}
