import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../domain/models.dart';

class GoogleCalendarSyncResult {
  const GoogleCalendarSyncResult({
    required this.success,
    required this.message,
    this.imported = const [],
    this.pushedCount = 0,
    this.pushedEventIds = const {},
  });

  final bool success;
  final String message;
  final List<TempoItemModel> imported;
  final int pushedCount;
  final Map<String, String> pushedEventIds;
}

/// Real Google Calendar v3 REST integration (works on Android, iOS & Web
/// using an OAuth 2.0 Bearer Access Token from Google Cloud Console / OAuth Playground).
class GoogleCalendarService {
  GoogleCalendarService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _uuid = Uuid();

  void dispose() => _client.close();

  Future<GoogleCalendarSyncResult> importUpcomingEvents(
    AppSettings settings,
  ) async {
    final token = settings.googleCalendarToken.trim();
    if (token.isEmpty) {
      return const GoogleCalendarSyncResult(
        success: false,
        message: 'Add a Google Calendar OAuth Access Token in Settings first.',
      );
    }

    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final until =
          DateTime.now().add(const Duration(days: 30)).toUtc().toIso8601String();
      final uri = Uri.parse(
        'https://www.googleapis.com/calendar/v3/calendars/primary/events'
        '?singleEvents=true&orderBy=startTime'
        '&timeMin=${Uri.encodeComponent(now)}'
        '&timeMax=${Uri.encodeComponent(until)}&maxResults=40',
      );
      final res = await _client
          .get(
            uri,
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return GoogleCalendarSyncResult(
          success: false,
          message:
              'Google Calendar API error (${res.statusCode}). Check token scopes (calendar.events).',
        );
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final rawEvents = body['items'] as List<dynamic>? ?? [];
      final imported = <TempoItemModel>[];

      for (final raw in rawEvents) {
        final e = Map<String, dynamic>.from(raw as Map);
        final startMap = e['start'] as Map<String, dynamic>? ?? {};
        final endMap = e['end'] as Map<String, dynamic>? ?? {};
        final isAllDayEvent =
            startMap['dateTime'] == null && startMap['date'] != null;
        final startStr =
            (startMap['dateTime'] ?? startMap['date']) as String?;
        final endStr = (endMap['dateTime'] ?? endMap['date']) as String?;
        final start =
            startStr != null ? DateTime.tryParse(startStr)?.toLocal() : null;
        final end =
            endStr != null ? DateTime.tryParse(endStr)?.toLocal() : null;

        imported.add(
          TempoItemModel(
            id: _uuid.v4(),
            type: ItemType.schedule,
            title: (e['summary'] as String?)?.trim().isNotEmpty == true
                ? e['summary'] as String
                : 'Calendar Event',
            notes: e['description'] as String? ?? '',
            startAt: start ?? DateTime.now(),
            endAt: isAllDayEvent
                ? null
                : (end ?? (start ?? DateTime.now()).add(const Duration(hours: 1))),
            isAllDay: isAllDayEvent,
            externalCalendarId: e['id'] as String?,
            updatedAt: DateTime.now(),
          ),
        );
      }

      return GoogleCalendarSyncResult(
        success: true,
        message: 'Imported ${imported.length} events from Google Calendar.',
        imported: imported,
      );
    } catch (e) {
      return GoogleCalendarSyncResult(
        success: false,
        message: 'Google Calendar sync failed: $e',
      );
    }
  }

  Future<GoogleCalendarSyncResult> pushSchedules({
    required AppSettings settings,
    required List<TempoItemModel> schedules,
  }) async {
    final token = settings.googleCalendarToken.trim();
    if (token.isEmpty) {
      return const GoogleCalendarSyncResult(
        success: false,
        message: 'Add a Google Calendar OAuth Access Token in Settings first.',
      );
    }

    var pushed = 0;
    final pushedIds = <String, String>{};
    try {
      for (final item in schedules) {
        if (item.externalCalendarId != null || item.startAt == null) continue;
        final start = item.startAt!.toUtc();
        final end =
            (item.endAt ?? item.startAt!.add(const Duration(hours: 1))).toUtc();
        final rrule = _buildRRule(item.repeatRule);
        final res = await _client
            .post(
              Uri.parse(
                'https://www.googleapis.com/calendar/v3/calendars/primary/events',
              ),
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'summary': item.title,
                'description': item.notes,
                'start': {'dateTime': start.toIso8601String()},
                'end': {'dateTime': end.toIso8601String()},
                if (rrule != null) 'recurrence': [rrule],
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          pushed++;
          try {
            final created = jsonDecode(res.body) as Map<String, dynamic>;
            final extId = created['id'] as String?;
            if (extId != null && extId.isNotEmpty) {
              pushedIds[item.id] = extId;
            }
          } catch (_) {}
        }
      }
      return GoogleCalendarSyncResult(
        success: true,
        message: 'Pushed $pushed schedules to Google Calendar.',
        pushedCount: pushed,
        pushedEventIds: pushedIds,
      );
    } catch (e) {
      return GoogleCalendarSyncResult(
        success: false,
        message: 'Push failed: $e',
      );
    }
  }

  static String? _buildRRule(RepeatRule rule) {
    if (!rule.isRepeating) return null;
    const byDayNames = {
      1: 'MO',
      2: 'TU',
      3: 'WE',
      4: 'TH',
      5: 'FR',
      6: 'SA',
      7: 'SU',
    };
    final untilPart = rule.endDate != null
        ? ';UNTIL=${rule.endDate!.toUtc().year}${rule.endDate!.toUtc().month.toString().padLeft(2, '0')}${rule.endDate!.toUtc().day.toString().padLeft(2, '0')}T235959Z'
        : '';
    switch (rule.frequency) {
      case RepeatFrequency.none:
        return null;
      case RepeatFrequency.daily:
        return 'RRULE:FREQ=DAILY;INTERVAL=${rule.interval}$untilPart';
      case RepeatFrequency.weekdays:
        return 'RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR$untilPart';
      case RepeatFrequency.weekly:
      case RepeatFrequency.custom:
        final days = rule.weekdays
            .map((d) => byDayNames[d])
            .whereType<String>()
            .join(',');
        return 'RRULE:FREQ=WEEKLY;INTERVAL=${rule.interval}${days.isNotEmpty ? ';BYDAY=$days' : ''}$untilPart';
      case RepeatFrequency.biweekly:
        final days = rule.weekdays
            .map((d) => byDayNames[d])
            .whereType<String>()
            .join(',');
        final iv = rule.interval < 2 ? 2 : rule.interval;
        return 'RRULE:FREQ=WEEKLY;INTERVAL=$iv${days.isNotEmpty ? ';BYDAY=$days' : ''}$untilPart';
      case RepeatFrequency.monthly:
        return 'RRULE:FREQ=MONTHLY;INTERVAL=${rule.interval}$untilPart';
      case RepeatFrequency.yearly:
        return 'RRULE:FREQ=YEARLY;INTERVAL=${rule.interval}$untilPart';
      case RepeatFrequency.nthWeekday:
        final wd = rule.weekdays.isNotEmpty
            ? (byDayNames[rule.weekdays.first] ?? 'MO')
            : 'MO';
        final nth = rule.nthWeek ?? 1;
        return 'RRULE:FREQ=MONTHLY;BYDAY=$nth$wd$untilPart';
      case RepeatFrequency.timesPerWeek:
        return null;
    }
  }
}
