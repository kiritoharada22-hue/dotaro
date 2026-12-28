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
    this.tag,
    this.reminderOffsetsMinutes,
  });

  final ItemType type;
  final String title;
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? dueAt;
  final RepeatRule repeatRule;
  final ItemPriority priority;
  final String? tag;
  final List<int>? reminderOffsetsMinutes;
}

/// Fast natural-language parser for Quick Add & Voice Input (< 10s capture).
/// Supports: "in 45m", "for 90m", "every 3 days", "yearly", "3x a week",
/// "1st Monday", "remind 30m before", "#study / #work / #personal / #health".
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

    // Tag detection (#work, #study, #personal, #health)
    String? tag;
    final tagMatch =
        RegExp(r'#(work|study|personal|health)\b', caseSensitive: false)
            .firstMatch(lower);
    if (tagMatch != null) {
      tag = tagMatch.group(1)!.toLowerCase();
      text = text.replaceAll(
        RegExp(r'#(work|study|personal|health)\b', caseSensitive: false),
        '',
      );
    }

    // Custom reminder offset ("remind 30m before" / "remind 2h before")
    List<int>? reminderOffsets;
    final remMatch = RegExp(
      r'\bremind\s+(\d+)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\s*(before)?\b',
      caseSensitive: false,
    ).firstMatch(lower);
    if (remMatch != null) {
      final val = int.tryParse(remMatch.group(1)!) ?? 15;
      final unit = remMatch.group(2)!.toLowerCase();
      final mins = unit.startsWith('h') ? val * 60 : val;
      reminderOffsets = [mins.clamp(0, 10080)];
      text = text.replaceAll(
        RegExp(
          r'\bremind\s+\d+\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\s*(before)?\b',
          caseSensitive: false,
        ),
        '',
      );
    }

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
    int? nthWeek;
    int? timesPerWeek;
    final weekdays = <int>[];

    final timesWkMatch = RegExp(
      r'\b([1-7])\s*(x|×|times?)\s*(a|per|\/)\s*week\b',
      caseSensitive: false,
    ).firstMatch(lower);
    final everyNDaysMatch = RegExp(
      r'\bevery\s+(\d+)\s+days?\b',
      caseSensitive: false,
    ).firstMatch(lower);
    final nthMatch = RegExp(
      r'\b(1st|2nd|3rd|4th|last)\s+(mon(day)?|tue(s|sday)?|wed(nesday)?|thu(r|rs|rsday)?|fri(day)?|sat(urday)?|sun(day)?)\b',
      caseSensitive: false,
    ).firstMatch(lower);

    if (timesWkMatch != null) {
      freq = RepeatFrequency.timesPerWeek;
      timesPerWeek = int.tryParse(timesWkMatch.group(1)!)?.clamp(1, 7) ?? 3;
    } else if (nthMatch != null) {
      freq = RepeatFrequency.nthWeekday;
      final ordStr = nthMatch.group(1)!.toLowerCase();
      nthWeek = switch (ordStr) {
        '1st' => 1,
        '2nd' => 2,
        '3rd' => 3,
        '4th' => 4,
        _ => -1,
      };
      final wdStr = nthMatch.group(2)!.toLowerCase();
      final wd = _dayMap[wdStr];
      if (wd != null) weekdays.add(wd);
    } else if (everyNDaysMatch != null) {
      freq = RepeatFrequency.daily;
      interval = (int.tryParse(everyNDaysMatch.group(1)!) ?? 2).clamp(1, 30);
    } else if (RegExp(r'\b(every\s*2\s*weeks?|biweekly|alternating(\s*weeks?)?)\b')
        .hasMatch(lower)) {
      freq = RepeatFrequency.biweekly;
      interval = 2;
    } else if (RegExp(r'\b(yearly|annually|every\s*year)\b').hasMatch(lower)) {
      freq = RepeatFrequency.yearly;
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
        RegExp(r'\bin\s+\d+\s+(days?|mins?|minutes?|hours?|hrs?)\b')
            .hasMatch(lower) ||
        weekdays.length == 1;
    var type = ItemType.schedule;
    if (RegExp(r'\b(due|deadline|submit|assignment|exam|pay|bill)\b')
        .hasMatch(lower)) {
      type = ItemType.deadline;
    } else if (RegExp(r'\b(routine|habit|daily|every\s*day)\b').hasMatch(lower) ||
        freq == RepeatFrequency.daily ||
        freq == RepeatFrequency.timesPerWeek ||
        (!hasExplicitDateAnchor &&
            RegExp(r'\b(stretch|meditate|workout)\b').hasMatch(lower))) {
      type = ItemType.routine;
    }

    // Explicit duration ("for 90m", "for 2h")
    int? explicitDurationMins;
    final durMatch = RegExp(
      r'\bfor\s+(\d+)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\b',
      caseSensitive: false,
    ).firstMatch(lower);
    if (durMatch != null) {
      final n = int.tryParse(durMatch.group(1)!) ?? 60;
      explicitDurationMins =
          durMatch.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
    }

    // Relative time ("in 45m", "in 2h")
    DateTime? relativeStart;
    final relMatch = RegExp(
      r'\bin\s+(\d+)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\b',
      caseSensitive: false,
    ).firstMatch(lower);
    if (relMatch != null) {
      final n = int.tryParse(relMatch.group(1)!) ?? 30;
      final mins = relMatch.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
      relativeStart = clock.add(Duration(minutes: mins));
    }

    // Date resolution
    var targetDate = DateTime(clock.year, clock.month, clock.day);
    final inDaysMatch =
        RegExp(r'\bin\s+(\d+)\s+days?\b', caseSensitive: false).firstMatch(lower);
    if (relativeStart != null) {
      targetDate = DateTime(
        relativeStart.year,
        relativeStart.month,
        relativeStart.day,
      );
    } else if (lower.contains('tomorrow') || lower.contains('tmr')) {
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

    // Time resolution (never schedules past-21:00 default times in the past!)
    final bool isSameDayToday = targetDate.year == clock.year &&
        targetDate.month == clock.month &&
        targetDate.day == clock.day;
    int defaultHour;
    int defaultMinute = 0;
    if (relativeStart != null) {
      defaultHour = relativeStart.hour;
      defaultMinute = relativeStart.minute;
    } else if (type == ItemType.deadline) {
      defaultHour = 18;
    } else if (isSameDayToday && clock.hour >= 21) {
      final bump = clock.add(const Duration(minutes: 30));
      final cap = DateTime(clock.year, clock.month, clock.day, 23, 55);
      final chosen = bump.isAfter(cap) ? cap : bump;
      defaultHour = chosen.hour;
      defaultMinute = chosen.minute;
    } else {
      defaultHour = (clock.hour + 1).clamp(8, 21);
    }
    int hour = defaultHour;
    int minute = defaultMinute;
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
    } else if (relativeStart == null) {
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

    // Clean title
    final cleanedTitle = text
        .replaceAll(
          RegExp(
            r'\b(today|tomorrow|tmr|daily|every\s*day|every\s+\d+\s+days?|weekly|every\s*week|every\s*2\s*weeks?|biweekly|alternating(\s*weeks?)?|weekdays?|monthly|every\s*month|yearly|annually|every\s*year|in\s+\d+\s+(days?|m|min|mins|minutes?|h|hr|hrs|hours?)|for\s+\d+\s*(m|min|mins|minutes?|h|hr|hrs|hours?)|[1-7]\s*(x|×|times?)\s*(a|per|\/)\s*week|(1st|2nd|3rd|4th|last))\b',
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
    DateTime end;
    if (endHour != null) {
      end = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        endHour,
        endMinute ?? 0,
      );
      // Support overnight spans cleanly (e.g. 23:00-01:00 -> next day 01:00)
      if (!end.isAfter(start)) {
        end = end.add(const Duration(days: 1));
      }
    } else {
      end = start.add(Duration(minutes: explicitDurationMins ?? 60));
    }

    final effectiveRule = RepeatRule(
      frequency: freq == RepeatFrequency.none && type == ItemType.routine
          ? RepeatFrequency.daily
          : (freq == RepeatFrequency.none && weekdays.length > 1
              ? RepeatFrequency.weekly
              : freq),
      interval: interval,
      weekdays: weekdays,
      nthWeek: nthWeek,
      timesPerWeek: timesPerWeek,
    );

    return QuickAddResult(
      type: type,
      title: finalTitle,
      startAt: type == ItemType.deadline ? null : start,
      endAt: type == ItemType.schedule ? end : null,
      dueAt: type == ItemType.deadline ? start : null,
      repeatRule: effectiveRule,
      priority: priority,
      tag: tag,
      reminderOffsetsMinutes: reminderOffsets,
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

      final start =
          parsed.startAt ?? DateTime(now.year, now.month, now.day, 9, 0);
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
          tag: parsed.tag,
          updatedAt: now,
        ),
      );
    }
    return items;
  }
}
