import 'package:uuid/uuid.dart';

import 'models.dart';

class QuickAddResult {
  const QuickAddResult({
    required this.type,
    required this.title,
    this.startAt,
    this.endAt,
    this.dueAt,
    this.repeatRule = const RepeatRule(),
    this.priority = ItemPriority.medium,
  });

  final ItemType type;
  final String title;
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? dueAt;
  final RepeatRule repeatRule;
  final ItemPriority priority;
}

/// Fast natural-language parser for Quick Add & Voice Input (< 10s capture).
class QuickAddParser {
  const QuickAddParser._();

  static const _dayMap = <String, int>{
    'mon': DateTime.monday,
    'monday': DateTime.monday,
    'tue': DateTime.tuesday,
    'tues': DateTime.tuesday,
    'tuesday': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'wednesday': DateTime.wednesday,
    'thu': DateTime.thursday,
    'thur': DateTime.thursday,
    'thurs': DateTime.thursday,
    'thursday': DateTime.thursday,
    'fri': DateTime.friday,
    'friday': DateTime.friday,
    'sat': DateTime.saturday,
    'saturday': DateTime.saturday,
    'sun': DateTime.sunday,
    'sunday': DateTime.sunday,
  };

  static QuickAddResult parse(String input, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    var text = input.trim();
    final lower = text.toLowerCase();

    // Priority
    var priority = ItemPriority.medium;
    if (lower.contains('!urgent') || lower.contains('urgent')) {
      priority = ItemPriority.urgent;
      text = text.replaceAll(RegExp(r'!urgent\b', caseSensitive: false), '');
    } else if (lower.contains('!high') || lower.contains('high priority')) {
      priority = ItemPriority.high;
      text = text.replaceAll(RegExp(r'!high\b', caseSensitive: false), '');
    } else if (lower.contains('!low')) {
      priority = ItemPriority.low;
      text = text.replaceAll(RegExp(r'!low\b', caseSensitive: false), '');
    }

    // Repeat detection
    var freq = RepeatFrequency.none;
    var interval = 1;
    final weekdays = <int>[];

    if (RegExp(r'\b(every\s*2\s*weeks?|biweekly|alternating(\s*weeks?)?)\b')
        .hasMatch(lower)) {
      freq = RepeatFrequency.biweekly;
      interval = 2;
    } else if (RegExp(r'\b(daily|every\s*day)\b').hasMatch(lower)) {
      freq = RepeatFrequency.daily;
    } else if (RegExp(r'\b(weekdays?|mon-fri)\b').hasMatch(lower)) {
      freq = RepeatFrequency.weekdays;
    } else if (RegExp(r'\b(weekly|every\s*week)\b').hasMatch(lower)) {
      freq = RepeatFrequency.weekly;
    } else if (RegExp(r'\b(monthly|every\s*month)\b').hasMatch(lower)) {
      freq = RepeatFrequency.monthly;
    }

    // Weekday tokens
    for (final entry in _dayMap.entries) {
      if (RegExp('\\b${entry.key}\\b', caseSensitive: false).hasMatch(lower)) {
        if (!weekdays.contains(entry.value)) {
          weekdays.add(entry.value);
        }
      }
    }

    // ItemType detection (avoid false-positive Routine on e.g. "Read design brief tomorrow 2pm")
    final hasExplicitDateAnchor = lower.contains('tomorrow') ||
        lower.contains('tmr') ||
        RegExp(r'\bin\s+\d+\s+days?\b').hasMatch(lower) ||
        weekdays.length == 1;
    var type = ItemType.schedule;
    if (RegExp(r'\b(due|deadline|submit|assignment|exam|pay|bill)\b')
        .hasMatch(lower)) {
      type = ItemType.deadline;
    } else if (RegExp(r'\b(routine|habit|daily|every\s*day)\b').hasMatch(lower) ||
        freq == RepeatFrequency.daily ||
        (!hasExplicitDateAnchor &&
            RegExp(r'\b(stretch|meditate|workout)\b').hasMatch(lower))) {
      type = ItemType.routine;
    }

    // Date resolution
    var targetDate = DateTime(clock.year, clock.month, clock.day);
    final inDaysMatch =
        RegExp(r'\bin\s+(\d+)\s+days?\b', caseSensitive: false).firstMatch(lower);
    if (lower.contains('tomorrow') || lower.contains('tmr')) {
      targetDate = targetDate.add(const Duration(days: 1));
    } else if (inDaysMatch != null) {
      final n = int.tryParse(inDaysMatch.group(1)!) ?? 1;
      targetDate = targetDate.add(Duration(days: n));
    } else if (weekdays.isNotEmpty) {
      final firstWd = weekdays.first;
      var delta = (firstWd - targetDate.weekday) % 7;
      if (delta == 0 && !lower.contains('today')) delta = 7;
      targetDate = targetDate.add(Duration(days: delta));
    } else if (type == ItemType.deadline && !lower.contains('today')) {
      targetDate = targetDate.add(const Duration(days: 2));
    }

    // Time resolution (e.g. "9am", "14:30", "7:30 pm", "09:00-10:30")
    int hour = type == ItemType.deadline ? 18 : (clock.hour + 1).clamp(8, 21);
    int minute = 0;
    int? endHour;
    int? endMinute;

    final rangeMatch = RegExp(
      r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*[-–to]+\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b',
      caseSensitive: false,
    ).firstMatch(lower);

    if (rangeMatch != null) {
      final s = _to24h(
        int.parse(rangeMatch.group(1)!),
        int.tryParse(rangeMatch.group(2) ?? '0') ?? 0,
        rangeMatch.group(3) ?? rangeMatch.group(6),
      );
      final e = _to24h(
        int.parse(rangeMatch.group(4)!),
        int.tryParse(rangeMatch.group(5) ?? '0') ?? 0,
        rangeMatch.group(6) ?? rangeMatch.group(3),
      );
      hour = s.$1;
      minute = s.$2;
      endHour = e.$1;
      endMinute = e.$2;
    } else {
      final singleMatch = RegExp(
        r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|\b([01]?\d|2[0-3]):([0-5]\d)\b',
        caseSensitive: false,
      ).firstMatch(lower);
      if (singleMatch != null) {
        if (singleMatch.group(1) != null) {
          final parsed = _to24h(
            int.parse(singleMatch.group(1)!),
            int.tryParse(singleMatch.group(2) ?? '0') ?? 0,
            singleMatch.group(3),
          );
          hour = parsed.$1;
          minute = parsed.$2;
        } else if (singleMatch.group(4) != null) {
          hour = int.parse(singleMatch.group(4)!);
          minute = int.parse(singleMatch.group(5)!);
        }
      }
    }

    // Clean title: strip schedule/date/time/priority tokens cleanly
    final cleanedTitle = text
        .replaceAll(
          RegExp(
            r'\b(today|tomorrow|tmr|daily|every\s*day|weekly|every\s*week|every\s*2\s*weeks?|biweekly|alternating(\s*weeks?)?|weekdays?|monthly|in\s+\d+\s+days?)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\b(mon(day)?|tue(s|sday)?|wed(nesday)?|thu(r|rs|rsday)?|fri(day)?|sat(urday)?|sun(day)?)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*[-–to]+\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|\b([01]?\d|2[0-3]):([0-5]\d)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(r'\b(due|by|at|on)\s*$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\b(due)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final finalTitle = cleanedTitle.isEmpty ? input.trim() : cleanedTitle;
    final start =
        DateTime(targetDate.year, targetDate.month, targetDate.day, hour, minute);
    final end = endHour != null
        ? DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            endHour,
            endMinute ?? 0,
          )
        : start.add(const Duration(minutes: 60));

    final effectiveRule = RepeatRule(
      frequency: freq == RepeatFrequency.none && type == ItemType.routine
          ? RepeatFrequency.daily
          : (freq == RepeatFrequency.none && weekdays.length > 1
              ? RepeatFrequency.weekly
              : freq),
      interval: interval,
      weekdays: weekdays,
    );

    return QuickAddResult(
      type: type,
      title: finalTitle,
      startAt: type == ItemType.deadline ? null : start,
      endAt: type == ItemType.schedule ? end : null,
      dueAt: type == ItemType.deadline ? start : null,
      repeatRule: effectiveRule,
      priority: priority,
    );
  }

  static (int, int) _to24h(int h, int m, String? meridiem) {
    var hour = h;
    final mer = meridiem?.toLowerCase();
    if (mer == 'pm' && hour < 12) hour += 12;
    if (mer == 'am' && hour == 12) hour = 0;
    return (hour.clamp(0, 23), m.clamp(0, 59));
  }
}

/// Parses recognized timetable text (from photo scan / OCR / paste) into repeating schedules.
class TimetableParser {
  const TimetableParser._();

  static const _uuid = Uuid();

  static List<TempoItemModel> parseLines(String rawText, {DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final items = <TempoItemModel>[];
    for (final line in lines) {
      final parsed = QuickAddParser.parse(line, now: now);
      final isBiweekly =
          RegExp(r'\b(alt|biweekly|2w|week\s*[ab])\b', caseSensitive: false)
              .hasMatch(line);
      final weekdays = parsed.repeatRule.weekdays.isNotEmpty
          ? parsed.repeatRule.weekdays
          : [parsed.startAt?.weekday ?? now.weekday];

      final start = parsed.startAt ??
          DateTime(now.year, now.month, now.day, 9, 0);
      final end = parsed.endAt ?? start.add(const Duration(minutes: 60));

      items.add(
        TempoItemModel(
          id: _uuid.v4(),
          type: ItemType.schedule,
          title: parsed.title,
          notes: 'Imported from timetable scan',
          startAt: start,
          endAt: end,
          repeatRule: RepeatRule(
            frequency:
                isBiweekly ? RepeatFrequency.biweekly : RepeatFrequency.weekly,
            interval: isBiweekly ? 2 : 1,
            weekdays: weekdays,
          ),
          priority: ItemPriority.medium,
          updatedAt: now,
        ),
      );
    }
    return items;
  }
}
