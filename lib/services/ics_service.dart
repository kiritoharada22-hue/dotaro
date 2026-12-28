import 'package:uuid/uuid.dart';

import '../domain/models.dart';

/// Offline RFC 5545 iCalendar (.ics) Exporter & Importer.
/// Works seamlessly with Apple Calendar, Google Calendar, Outlook, and
/// university LMS timetables — zero OAuth tokens required.
class IcsService {
  const IcsService._();
  static const _uuid = Uuid();

  static String exportToIcs(List<TempoItemModel> items) {
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//Dotaro//Dotaro Studio 2.0//EN')
      ..writeln('CALSCALE:GREGORIAN')
      ..writeln('X-WR-CALNAME:Dotaro');

    final nowStamp = _fmtUtc(DateTime.now().toUtc());

    for (final item in items) {
      if (item.isDeleted || item.status == ItemStatus.archived) continue;
      final start = item.primaryTime;
      if (start == null) continue;
      final end = item.type == ItemType.schedule
          ? (item.endAt ?? start.add(const Duration(minutes: 45)))
          : start.add(const Duration(minutes: 30));

      buf.writeln('BEGIN:VEVENT');
      buf.writeln('UID:${item.id}@dotaro.app');
      buf.writeln('DTSTAMP:$nowStamp');
      if (item.isAllDay) {
        buf.writeln('DTSTART;VALUE=DATE:${_fmtDateOnly(start)}');
        buf.writeln(
          'DTEND;VALUE=DATE:${_fmtDateOnly(start.add(const Duration(days: 1)))}',
        );
      } else {
        buf.writeln('DTSTART:${_fmtUtc(start.toUtc())}');
        buf.writeln('DTEND:${_fmtUtc(end.toUtc())}');
      }
      buf.writeln('SUMMARY:${_escape(item.title)}');
      if (item.notes.isNotEmpty) {
        buf.writeln('DESCRIPTION:${_escape(item.notes)}');
      }
      if (item.tag != null && item.tag!.isNotEmpty) {
        buf.writeln('CATEGORIES:${_escape(item.tag!.toUpperCase())}');
      }
      final rrule = _toRRule(item.repeatRule);
      if (rrule != null) buf.writeln('RRULE:$rrule');
      buf.writeln('END:VEVENT');
    }

    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static List<TempoItemModel> importFromIcs(String rawIcs) {
    // Unfold RFC 5545 folded lines (CRLF/LF followed by space or tab)
    final unfolded = rawIcs.replaceAll(RegExp(r'\r?\n[ \t]'), '');
    final lines = unfolded.split(RegExp(r'\r?\n'));
    final result = <TempoItemModel>[];
    final now = DateTime.now();

    var inEvent = false;
    String? summary;
    String? description;
    DateTime? start;
    DateTime? end;
    bool allDay = false;
    RepeatRule rule = const RepeatRule();
    String? uid;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line == 'BEGIN:VEVENT') {
        inEvent = true;
        summary = null;
        description = null;
        start = null;
        end = null;
        allDay = false;
        rule = const RepeatRule();
        uid = null;
        continue;
      }
      if (line == 'END:VEVENT') {
        if (inEvent && summary != null && summary.isNotEmpty && start != null) {
          result.add(
            TempoItemModel(
              id: _uuid.v4(),
              type: ItemType.schedule,
              title: _unescape(summary),
              notes: description != null ? _unescape(description) : '',
              startAt: start,
              endAt: end ?? start.add(const Duration(minutes: 60)),
              repeatRule: rule,
              isAllDay: allDay,
              externalCalendarId: uid,
              updatedAt: now,
            ),
          );
        }
        inEvent = false;
        continue;
      }
      if (!inEvent) continue;

      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final keyPart = line.substring(0, colon).toUpperCase();
      final val = line.substring(colon + 1).trim();

      if (keyPart == 'SUMMARY') {
        summary = val;
      } else if (keyPart == 'DESCRIPTION') {
        description = val;
      } else if (keyPart == 'UID') {
        uid = val;
      } else if (keyPart.startsWith('DTSTART')) {
        if (keyPart.contains('VALUE=DATE') || val.length == 8) {
          allDay = true;
        }
        start = _parseIcsDate(val);
      } else if (keyPart.startsWith('DTEND')) {
        end = _parseIcsDate(val);
      } else if (keyPart == 'RRULE') {
        rule = _parseRRule(val);
      }
    }

    return result;
  }

  static String _fmtUtc(DateTime utc) {
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${p2(utc.month)}${p2(utc.day)}T${p2(utc.hour)}${p2(utc.minute)}${p2(utc.second)}Z';
  }

  static String _fmtDateOnly(DateTime d) {
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${d.year}${p2(d.month)}${p2(d.day)}';
  }

  static DateTime? _parseIcsDate(String raw) {
    final clean = raw.trim();
    if (clean.length >= 15 && clean.contains('T')) {
      final y = int.tryParse(clean.substring(0, 4));
      final mo = int.tryParse(clean.substring(4, 6));
      final d = int.tryParse(clean.substring(6, 8));
      final h = int.tryParse(clean.substring(9, 11));
      final mi = int.tryParse(clean.substring(11, 13));
      if (y != null && mo != null && d != null && h != null && mi != null) {
        final dt = clean.endsWith('Z')
            ? DateTime.utc(y, mo, d, h, mi).toLocal()
            : DateTime(y, mo, d, h, mi);
        return dt;
      }
    } else if (clean.length == 8) {
      final y = int.tryParse(clean.substring(0, 4));
      final mo = int.tryParse(clean.substring(4, 6));
      final d = int.tryParse(clean.substring(6, 8));
      if (y != null && mo != null && d != null) {
        return DateTime(y, mo, d, 9, 0);
      }
    }
    return null;
  }

  static String? _toRRule(RepeatRule rule) {
    if (!rule.isRepeating) return null;
    const byDay = {
      1: 'MO',
      2: 'TU',
      3: 'WE',
      4: 'TH',
      5: 'FR',
      6: 'SA',
      7: 'SU',
    };
    final parts = <String>[];
    switch (rule.frequency) {
      case RepeatFrequency.none:
      case RepeatFrequency.timesPerWeek:
        return null;
      case RepeatFrequency.daily:
        parts.add('FREQ=DAILY');
        if (rule.interval > 1) parts.add('INTERVAL=${rule.interval}');
      case RepeatFrequency.weekdays:
        parts.add('FREQ=WEEKLY');
        parts.add('BYDAY=MO,TU,WE,TH,FR');
      case RepeatFrequency.weekly:
      case RepeatFrequency.custom:
        parts.add('FREQ=WEEKLY');
        if (rule.interval > 1) parts.add('INTERVAL=${rule.interval}');
        if (rule.weekdays.isNotEmpty) {
          parts.add(
            'BYDAY=${rule.weekdays.map((d) => byDay[d]).whereType<String>().join(',')}',
          );
        }
      case RepeatFrequency.biweekly:
        parts.add('FREQ=WEEKLY');
        parts.add('INTERVAL=${rule.interval < 2 ? 2 : rule.interval}');
        if (rule.weekdays.isNotEmpty) {
          parts.add(
            'BYDAY=${rule.weekdays.map((d) => byDay[d]).whereType<String>().join(',')}',
          );
        }
      case RepeatFrequency.monthly:
        parts.add('FREQ=MONTHLY');
        if (rule.interval > 1) parts.add('INTERVAL=${rule.interval}');
      case RepeatFrequency.yearly:
        parts.add('FREQ=YEARLY');
        if (rule.interval > 1) parts.add('INTERVAL=${rule.interval}');
      case RepeatFrequency.nthWeekday:
        parts.add('FREQ=MONTHLY');
        final wd = rule.weekdays.isNotEmpty ? (byDay[rule.weekdays.first] ?? 'MO') : 'MO';
        final nth = rule.nthWeek ?? 1;
        parts.add('BYDAY=$nth$wd');
    }
    if (rule.count != null && rule.count! > 0) {
      parts.add('COUNT=${rule.count}');
    } else if (rule.endDate != null) {
      parts.add('UNTIL=${_fmtUtc(rule.endDate!.toUtc())}');
    }
    return parts.join(';');
  }

  static RepeatRule _parseRRule(String rrule) {
    final map = <String, String>{};
    for (final kv in rrule.split(';')) {
      final idx = kv.indexOf('=');
      if (idx > 0) {
        map[kv.substring(0, idx).toUpperCase()] = kv.substring(idx + 1).trim();
      }
    }
    const dayLookup = {
      'MO': 1,
      'TU': 2,
      'WE': 3,
      'TH': 4,
      'FR': 5,
      'SA': 6,
      'SU': 7,
    };
    final interval = (int.tryParse(map['INTERVAL'] ?? '1') ?? 1).clamp(1, 12);
    final count = int.tryParse(map['COUNT'] ?? '');
    final until = map['UNTIL'] != null ? _parseIcsDate(map['UNTIL']!) : null;
    final weekdays = <int>[];
    int? nthWeek;
    if (map['BYDAY'] != null) {
      for (final tok in map['BYDAY']!.split(',')) {
        final trimmed = tok.trim().toUpperCase();
        final nthMatch = RegExp(r'^(-?\d+)([A-Z]{2})$').firstMatch(trimmed);
        final code = nthMatch != null
            ? nthMatch.group(2)!
            : (trimmed.length >= 2 ? trimmed.substring(trimmed.length - 2) : trimmed);
        if (nthMatch != null && nthWeek == null) {
          nthWeek = int.tryParse(nthMatch.group(1)!);
        }
        final d = dayLookup[code];
        if (d != null && !weekdays.contains(d)) weekdays.add(d);
      }
    }
    final freq = switch (map['FREQ']?.toUpperCase()) {
      'DAILY' => RepeatFrequency.daily,
      'WEEKLY' =>
        interval >= 2 ? RepeatFrequency.biweekly : RepeatFrequency.weekly,
      'MONTHLY' => nthWeek != null
          ? RepeatFrequency.nthWeekday
          : RepeatFrequency.monthly,
      'YEARLY' => RepeatFrequency.yearly,
      _ => RepeatFrequency.none,
    };
    return RepeatRule(
      frequency: freq,
      interval: interval,
      weekdays: weekdays,
      nthWeek: nthWeek,
      endDate: until,
      count: count,
    );
  }

  static String _escape(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('\n', '\\n')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');

  static String _unescape(String s) => s
      .replaceAll('\\n', '\n')
      .replaceAll('\\,', ',')
      .replaceAll('\\;', ';')
      .replaceAll('\\\\', '\\');
}
