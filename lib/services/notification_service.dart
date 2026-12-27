import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models.dart';
import '../domain/repeat_engine.dart';

class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.itemId,
    required this.notificationId,
    required this.fireAt,
    required this.kind,
    required this.title,
    required this.body,
    required this.urgent,
  });

  final String id;
  final String itemId;
  final int notificationId;
  final DateTime fireAt;
  final String kind;
  final String title;
  final String body;
  final bool urgent;
}

const String _pendingNotifActionsKey = 'tempo_pending_notif_actions_v1';

@pragma('vm:entry-point')
Future<void> tempoBackgroundNotificationHandler(
  NotificationResponse response,
) async {
  try {
    final payload = response.payload;
    final action = response.actionId?.isNotEmpty == true
        ? response.actionId!
        : 'OPEN';
    if (payload == null || payload.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(_pendingNotifActionsKey) ?? [];
    existing.add(jsonEncode({'itemId': payload, 'action': action}));
    await prefs.setStringList(_pendingNotifActionsKey, existing);
  } catch (e) {
    debugPrint('Dotaro background notification persist error: $e');
  }
}

/// Manages multi-day repeating reminders, completion-aware suppression,
/// escalating + same-day deadline alerts, per-item custom reminder offsets,
/// quiet hours, custom ceramic WAV chimes, and the iOS-safe 60-slot cap.
class NotificationService {
  NotificationService();

  static const int maxPendingSlots = 60; // Headroom under iOS 64-notification cap
  static const int focusTimerNotificationId = 900099;
  static const String actionDone = 'TEMPO_ACTION_DONE';
  static const String actionSnooze = 'TEMPO_ACTION_SNOOZE';
  static const String actionOpen = 'OPEN';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  void Function(String itemId, String actionId)? onActionReceived;
  List<PlannedReminder> _lastPlanned = const [];
  List<PlannedReminder> get lastPlanned => _lastPlanned;

  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    if (!kIsWeb) {
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {}
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    final darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      notificationCategories: [
        DarwinNotificationCategory(
          'tempo_item_actions',
          actions: [
            DarwinNotificationAction.plain(actionDone, 'Done'),
            DarwinNotificationAction.plain(actionSnooze, 'Snooze 30m'),
          ],
        ),
      ],
    );

    final settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _handleResponse,
        onDidReceiveBackgroundNotificationResponse:
            tempoBackgroundNotificationHandler,
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('NotificationService init skipped/error: $e');
    }

    _initialized = true;
  }

  Future<(String, String)?> getInitialLaunchAction() async {
    if (kIsWeb || !_initialized) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        final resp = details?.notificationResponse;
        final payload = resp?.payload;
        if (payload != null && payload.isNotEmpty) {
          final action = resp?.actionId?.isNotEmpty == true
              ? resp!.actionId!
              : actionOpen;
          return (payload, action);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<(String, String)>> drainPendingBackgroundActions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_pendingNotifActionsKey);
      if (list == null || list.isEmpty) return const [];
      await prefs.remove(_pendingNotifActionsKey);
      final parsed = <(String, String)>[];
      for (final raw in list) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          final id = m['itemId'] as String?;
          final act = m['action'] as String?;
          if (id != null && act != null) parsed.add((id, act));
        } catch (_) {}
      }
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  void _handleResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    final action = response.actionId?.isNotEmpty == true
        ? response.actionId!
        : actionOpen;
    onActionReceived?.call(payload, action);
  }

  static String _formatLeadLabel(int mins) {
    if (mins <= 0) return 'Starting now';
    if (mins >= 1440 && mins % 1440 == 0) {
      final d = mins ~/ 1440;
      return d == 1 ? 'In 1 day' : 'In $d days';
    }
    if (mins >= 60 && mins % 60 == 0) {
      final h = mins ~/ 60;
      return h == 1 ? 'In 1 hour' : 'In $h hours';
    }
    return 'In $mins min';
  }

  /// Pure-Dart reminder planner:
  /// - Pre-schedules next 7 upcoming occurrences for repeating schedules/routines
  /// - Pre-schedules next 7 morning & evening summaries
  /// - Skips any occurrence already completed or skipped (zero early-done nagging!)
  /// - Covers same-day deadlines (`1h`, `15m`, `At due time`) + 7d/3d/1d/3h escalation
  /// - Honors per-item custom `reminderOffsetsMinutes` (including `[]` muted!)
  static List<PlannedReminder> planUpcomingReminders({
    required List<TempoItemModel> items,
    required AppSettings settings,
    required DateTime now,
    List<CompletionRecord> completions = const [],
    List<PlannedReminder> extraReminders = const [],
    int maxSlots = maxPendingSlots,
  }) {
    final candidates = <PlannedReminder>[];
    final defaultLeadMinutes = settings.scheduleReminderLeadMinutes.clamp(0, 120);

    // Lookup set of completed or skipped `(itemId, dateKey)` pairs
    final settledKeys = <String>{};
    for (final c in completions) {
      if (c.state == CompletionState.done ||
          c.state == CompletionState.skipped) {
        settledKeys.add('${c.itemId}_${c.dateKey}');
      }
    }

    for (final item in items) {
      if (item.isDeleted || item.status != ItemStatus.active) continue;

      // Active snooze takes priority even if item has custom offsets
      if (item.snoozedUntil != null && item.snoozedUntil!.isAfter(now)) {
        candidates.add(
          PlannedReminder(
            id: '${item.id}_snooze',
            itemId: item.id,
            notificationId: _stableId('${item.id}_snooze'),
            fireAt: item.snoozedUntil!,
            kind: 'snooze',
            title: 'Snoozed: ${item.title}',
            body: 'Ready to jump back in?',
            urgent: true,
          ),
        );
      }

      // Per-item muted (`reminderOffsetsMinutes == []`) skips regular reminders
      if (item.isMuted) continue;

      if (item.type == ItemType.deadline && item.dueAt != null) {
        final due = item.dueAt!;
        final customOffsets = item.reminderOffsetsMinutes;

        if (customOffsets != null && customOffsets.isNotEmpty) {
          for (final mins in customOffsets) {
            final rawTime = due.subtract(Duration(minutes: mins));
            if (!rawTime.isAfter(now)) continue;
            final urgent = mins <= 180 || item.priority == ItemPriority.urgent;
            final adjusted = _applyQuietHours(
              rawTime,
              settings: settings,
              urgent: urgent,
            );
            if (!adjusted.isAfter(now)) continue;
            candidates.add(
              PlannedReminder(
                id: '${item.id}_custom_${mins}m',
                itemId: item.id,
                notificationId: _stableId('${item.id}_custom_${mins}m'),
                fireAt: adjusted,
                kind: 'deadline_custom',
                title: mins == 0
                    ? 'Due now: ${item.title}'
                    : '${item.title} (${_formatLeadLabel(mins)})',
                body: item.notes.isNotEmpty
                    ? item.notes
                    : 'Priority: ${item.priority.label}',
                urgent: urgent,
              ),
            );
          }
        } else {
          // Full escalation including same-day 1h, 15m, and At due time!
          final stages = <(Duration, String, String, bool)>[
            (const Duration(days: 7), 'escalate_7d', '7 days left', false),
            (const Duration(days: 3), 'escalate_3d', '3 days left', false),
            (const Duration(days: 1), 'escalate_1d', 'Due tomorrow', true),
            (const Duration(hours: 3), 'escalate_3h', '3 hours left', true),
            (const Duration(hours: 1), 'escalate_1h', '1 hour left', true),
            (const Duration(minutes: 15), 'escalate_15m', '15 min left', true),
            (Duration.zero, 'due_now', 'Due now', true),
          ];

          for (final stage in stages) {
            final rawTime = due.subtract(stage.$1);
            if (!rawTime.isAfter(now)) continue;
            final adjusted = _applyQuietHours(
              rawTime,
              settings: settings,
              urgent: stage.$4 || item.priority == ItemPriority.urgent,
            );
            if (!adjusted.isAfter(now)) continue;
            candidates.add(
              PlannedReminder(
                id: '${item.id}_${stage.$2}',
                itemId: item.id,
                notificationId: _stableId('${item.id}_${stage.$2}'),
                fireAt: adjusted,
                kind: stage.$2,
                title: '${item.title} (${stage.$3})',
                body: item.notes.isNotEmpty
                    ? item.notes
                    : 'Priority: ${item.priority.label}',
                urgent: stage.$4,
              ),
            );
          }
        }

        if (item.startByAt != null && item.startByAt!.isAfter(now)) {
          final adjusted = _applyQuietHours(
            item.startByAt!,
            settings: settings,
            urgent: item.priority.value >= ItemPriority.high.value,
          );
          candidates.add(
            PlannedReminder(
              id: '${item.id}_start_by',
              itemId: item.id,
              notificationId: _stableId('${item.id}_start_by'),
              fireAt: adjusted,
              kind: 'start_by',
              title: 'Start by now: ${item.title}',
              body: 'Starting now keeps you comfortably ahead of the deadline.',
              urgent: true,
            ),
          );
        }
      } else if (item.type == ItemType.schedule ||
          item.type == ItemType.routine) {
        // Pre-schedule up to 7 upcoming occurrences so reminders keep firing
        // even if the user doesn't open Dotaro for days!
        final occurrences = RepeatEngine.nextOccurrencesAfter(
          item,
          now,
          maxCount: item.repeatRule.isRepeating ? 7 : 1,
          lookaheadDays: 30,
          holidayMode: settings.holidayMode,
          holidayStart: settings.holidayStart,
          holidayEnd: settings.holidayEnd,
        );

        final offsets = item.reminderOffsetsMinutes ??
            [item.type == ItemType.schedule ? defaultLeadMinutes : 0];

        for (final occStart in occurrences) {
          final dKey = RepeatEngine.dateKey(occStart);
          // Skip reminders for occurrences already done or skipped early!
          if (settledKeys.contains('${item.id}_$dKey')) continue;

          for (final leadMins in offsets) {
            final raw = occStart.subtract(Duration(minutes: leadMins));
            final fire = raw.isAfter(now) ? raw : occStart;
            if (!fire.isAfter(now)) continue;
            final adjusted = _applyQuietHours(
              fire,
              settings: settings,
              urgent: item.priority == ItemPriority.urgent,
            );
            if (!adjusted.isAfter(now)) continue;

            final remId = '${item.id}_${dKey}_${leadMins}m';
            candidates.add(
              PlannedReminder(
                id: remId,
                itemId: item.id,
                notificationId: _stableId(remId),
                fireAt: adjusted,
                kind: item.type == ItemType.schedule ? 'schedule' : 'routine',
                title: item.type == ItemType.schedule
                    ? 'Up next: ${item.title}'
                    : 'Routine: ${item.title}',
                body: item.type == ItemType.schedule
                    ? (leadMins > 0
                        ? 'Starts in $leadMins minutes'
                        : 'Starting now')
                    : 'Keep your calm rhythm flowing.',
                urgent: false,
              ),
            );
          }
        }
      }
    }

    // Pre-schedule 7 days of Morning & Evening Summaries
    final today = RepeatEngine.dateOnly(now);
    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final d = today.add(Duration(days: dayOffset));
      if (settings.morningSummaryEnabled) {
        final morning = d.add(Duration(minutes: settings.morningSummaryMinutes));
        if (morning.isAfter(now)) {
          candidates.add(
            PlannedReminder(
              id: 'summary_morning_${RepeatEngine.dateKey(d)}',
              itemId: 'summary',
              notificationId: 900100 + dayOffset,
              fireAt: morning,
              kind: 'summary',
              title: 'Good morning — Dotaro Today',
              body: 'Check your timeline, deadlines, and routines for today.',
              urgent: false,
            ),
          );
        }
      }

      if (settings.eveningSummaryEnabled) {
        final evening = d.add(Duration(minutes: settings.eveningSummaryMinutes));
        if (evening.isAfter(now)) {
          candidates.add(
            PlannedReminder(
              id: 'summary_evening_${RepeatEngine.dateKey(d)}',
              itemId: 'summary',
              notificationId: 900200 + dayOffset,
              fireAt: evening,
              kind: 'summary',
              title: 'Evening wrap-up — Dotaro',
              body: 'Celebrate today’s wins and tuck leftovers into tomorrow.',
              urgent: false,
            ),
          );
        }
      }
    }

    // Merge Life OS reminders (Bill Deadlines, Subscriptions, Birthdays,
    // Bedtime Auto-Sleep, Hydration, Flashcards & D-Days) with quiet hours!
    for (final extra in extraReminders) {
      if (!extra.fireAt.isAfter(now)) continue;
      final adjusted = _applyQuietHours(
        extra.fireAt,
        settings: settings,
        urgent: extra.urgent,
      );
      if (!adjusted.isAfter(now)) continue;
      candidates.add(
        PlannedReminder(
          id: extra.id,
          itemId: extra.itemId,
          notificationId: extra.notificationId,
          fireAt: adjusted,
          kind: extra.kind,
          title: extra.title,
          body: extra.body,
          urgent: extra.urgent,
        ),
      );
    }

    candidates.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    if (candidates.length > maxSlots) {
      // Never evict critical SideStore refresh alerts when high-volume schedules
      // or hydration nudges fill the first 60 chronological slots!
      final protected = candidates.where((c) => c.kind == 'sidestore').toList();
      final regular = candidates.where((c) => c.kind != 'sidestore').toList();
      final regularBudget = (maxSlots - protected.length).clamp(0, maxSlots);
      final kept = [...regular.take(regularBudget), ...protected]
        ..sort((a, b) => a.fireAt.compareTo(b.fireAt));
      return kept.take(maxSlots).toList();
    }
    return candidates;
  }

  static DateTime _applyQuietHours(
    DateTime target, {
    required AppSettings settings,
    required bool urgent,
  }) {
    if (!settings.quietHoursEnabled || urgent) return target;
    final mins = target.hour * 60 + target.minute;
    final start = settings.quietStartMinutes;
    final end = settings.quietEndMinutes;

    final bool inQuiet = start < end
        ? (mins >= start && mins < end)
        : (mins >= start || mins < end);

    if (!inQuiet) return target;

    final day = RepeatEngine.dateOnly(target);
    if (start > end && mins >= start) {
      return day.add(Duration(days: 1, minutes: end));
    }
    return day.add(Duration(minutes: end));
  }

  static int stableIdFor(String key) => _stableId(key);

  static int _stableId(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x3FFFFFFF;
    }
    return hash == 0 ? 1 : hash;
  }

  Future<void> _scheduleSingle({
    required int id,
    required String title,
    required String body,
    required DateTime fireAt,
    required NotificationDetails details,
    String? payload,
  }) async {
    final tzDate = tz.TZDateTime.from(fireAt, tz.local);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }

  Future<List<ReminderRecord>> syncReminders({
    required List<TempoItemModel> items,
    required AppSettings settings,
    List<CompletionRecord> completions = const [],
    List<PlannedReminder> extraReminders = const [],
  }) async {
    final now = DateTime.now();
    final planned = planUpcomingReminders(
      items: items,
      settings: settings,
      completions: completions,
      extraReminders: extraReminders,
      now: now,
    );
    _lastPlanned = planned;

    if (!kIsWeb && _initialized) {
      try {
        final pending = await _plugin.pendingNotificationRequests();
        for (final req in pending) {
          if (req.id != focusTimerNotificationId) {
            await _plugin.cancel(id: req.id);
          }
        }

        const bundledSounds = {'chime', 'marimba', 'bell'};
        final soundKey = bundledSounds.contains(settings.notificationSound)
            ? settings.notificationSound
            : 'default';
        final androidSound = soundKey == 'default'
            ? null
            : RawResourceAndroidNotificationSound('tempo_$soundKey');
        final channelLabel = soundKey == 'default'
            ? 'Dotaro Reminders'
            : 'Dotaro Reminders (${soundKey[0].toUpperCase()}${soundKey.substring(1)})';
        final iosSound = soundKey == 'default' ? null : 'tempo_$soundKey.wav';

        final details = NotificationDetails(
          android: AndroidNotificationDetails(
            'tempo_reminders_${soundKey}_v3',
            channelLabel,
            channelDescription: 'Schedules, escalating deadlines, and routines',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            sound: androidSound,
            actions: const [
              AndroidNotificationAction(
                actionDone,
                'Done',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(
                actionSnooze,
                'Snooze 30m',
                showsUserInterface: true,
              ),
            ],
          ),
          iOS: DarwinNotificationDetails(
            categoryIdentifier: 'tempo_item_actions',
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            presentBanner: true,
            presentList: true,
            sound: iosSound,
          ),
        );

        for (final p in planned) {
          await _scheduleSingle(
            id: p.notificationId,
            title: p.title,
            body: p.body,
            fireAt: p.fireAt,
            details: details,
            payload: p.itemId,
          );
        }
      } catch (e) {
        debugPrint('Notification scheduling error: $e');
      }
    }

    return planned
        .map(
          (p) => ReminderRecord(
            id: p.id,
            itemId: p.itemId,
            fireAt: p.fireAt,
            notificationId: p.notificationId,
            kind: p.kind,
          ),
        )
        .toList();
  }

  Future<void> scheduleFocusTimerAlert({
    required DateTime endsAt,
    required bool isBreak,
    String? taskTitle,
    String notificationSound = 'default',
  }) async {
    if (kIsWeb || !_initialized || !endsAt.isAfter(DateTime.now())) return;
    try {
      await _plugin.cancel(id: focusTimerNotificationId);
      const bundledSounds = {'chime', 'marimba', 'bell'};
      final soundKey = bundledSounds.contains(notificationSound)
          ? notificationSound
          : 'default';
      final androidSound = soundKey == 'default'
          ? null
          : RawResourceAndroidNotificationSound('tempo_$soundKey');
      final iosSound = soundKey == 'default' ? null : 'tempo_$soundKey.wav';
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'tempo_focus_${soundKey}_v3',
          'Focus Timer',
          channelDescription: 'Pomodoro and routine step completion alerts',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          sound: androidSound,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          presentBanner: true,
          presentList: true,
          sound: iosSound,
        ),
      );
      await _scheduleSingle(
        id: focusTimerNotificationId,
        title: isBreak ? 'Break finished' : 'Focus session complete!',
        body: isBreak
            ? 'Ready for your next calm focus sprint.'
            : (taskTitle != null
                ? 'Finished your sprint on "$taskTitle".'
                : 'Great work — take a short pause.'),
        fireAt: endsAt,
        details: details,
      );
    } catch (e) {
      debugPrint('Focus alert schedule error: $e');
    }
  }

  Future<void> cancelFocusTimerAlert() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: focusTimerNotificationId);
    } catch (_) {}
  }

  Future<void> showImmediateTestNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.show(
        id: 999999,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'tempo_reminders_default_v3',
            'Dotaro Reminders',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
            presentBanner: true,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Test notification failed: $e');
    }
  }
}
