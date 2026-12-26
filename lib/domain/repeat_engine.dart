import 'models.dart';

/// Pure-Dart recurrence, holiday-mode, and clash detection engine.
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
    final rule = item.repeatRule;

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

    if (item.type == ItemType.deadline) {
      if (item.dueAt == null) return false;
      return dateOnly(item.dueAt!) == target;
    }

    final anchor = item.startAt != null ? dateOnly(item.startAt!) : target;

    if (target.isBefore(anchor)) return false;
    if (rule.endDate != null && target.isAfter(dateOnly(rule.endDate!))) {
      return false;
    }

    switch (rule.frequency) {
      case RepeatFrequency.none:
        return target == anchor;
      case RepeatFrequency.daily:
        final diff = daysBetween(anchor, target);
        return diff >= 0 && diff % rule.interval == 0;
      case RepeatFrequency.weekdays:
        return target.weekday >= DateTime.monday &&
            target.weekday <= DateTime.friday;
      case RepeatFrequency.weekly:
        final allowedDays =
            rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
        if (!allowedDays.contains(target.weekday)) return false;
        final weeks =
            daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(target)) ~/ 7;
        return weeks >= 0 && weeks % rule.interval == 0;
      case RepeatFrequency.biweekly:
        final allowedDays =
            rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
        if (!allowedDays.contains(target.weekday)) return false;
        final weeks =
            daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(target)) ~/ 7;
        final step = rule.interval < 2 ? 2 : rule.interval;
        return weeks >= 0 && weeks % step == 0;
      case RepeatFrequency.monthly:
        final maxDay = DateTime(target.year, target.month + 1, 0).day;
        final expectedDay = anchor.day > maxDay ? maxDay : anchor.day;
        final monthDiff =
            (target.year - anchor.year) * 12 + (target.month - anchor.month);
        return monthDiff >= 0 &&
            monthDiff % rule.interval == 0 &&
            target.day == expectedDay;
      case RepeatFrequency.custom:
        final allowedDays =
            rule.weekdays.isEmpty ? [anchor.weekday] : rule.weekdays;
        if (!allowedDays.contains(target.weekday)) return false;
        final weeks =
            daysBetween(_mondayOfWeek(anchor), _mondayOfWeek(target)) ~/ 7;
        return weeks >= 0 && weeks % rule.interval == 0;
    }
  }

  /// Projects a schedule item's start/end onto [day].
  static ScheduledOccurrence occurrenceForDay(
    TempoItemModel item,
    DateTime day,
  ) {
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
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }

  /// Detects overlapping schedule pairs on the same day.
  static List<ClashPair> detectClashes(List<ScheduledOccurrence> occurrences) {
    final sorted = [...occurrences]..sort((a, b) => a.start.compareTo(b.start));
    final clashes = <ClashPair>[];
    for (var i = 0; i < sorted.length; i++) {
      for (var j = i + 1; j < sorted.length; j++) {
        final a = sorted[i];
        final b = sorted[j];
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

  /// Finds the next occurrence date-time for a repeating/single item after [from].
  static DateTime? nextOccurrenceAfter(
    TempoItemModel item,
    DateTime from, {
    int lookaheadDays = 60,
    bool holidayMode = false,
    DateTime? holidayStart,
    DateTime? holidayEnd,
  }) {
    if (item.isDeleted || item.status != ItemStatus.active) return null;
    if (item.type == ItemType.deadline) {
      if (item.dueAt != null && item.dueAt!.isAfter(from)) return item.dueAt;
      return null;
    }
    final startDay = dateOnly(from);
    for (var offset = 0; offset <= lookaheadDays; offset++) {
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
      if (occ.start.isAfter(from)) return occ.start;
    }
    return null;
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
