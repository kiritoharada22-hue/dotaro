import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../domain/streak_engine.dart';

class WidgetRowItem {
  const WidgetRowItem({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.done,
  });

  final String id;
  final String type;
  final String title;
  final String subtitle;
  final bool done;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'done': done,
      };
}

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.dateLabel,
    required this.summaryLine,
    required this.doneCount,
    required this.totalCount,
    required this.nextUpItemId,
    required this.nextUpTitle,
    required this.nextUpSubtitle,
    required this.nextUpType,
    required this.topDeadlineTitle,
    required this.topDeadlineCountdown,
    required this.topDeadlinePriority,
    required this.topDeadlineProgress,
    required this.topDeadlineDueEpochMs,
    required this.todayRows,
    required this.checklistRows,
    required this.themePreset,
    required this.updatedAt,
  });

  final String dateLabel;
  final String summaryLine;
  final int doneCount;
  final int totalCount;
  final String? nextUpItemId;
  final String nextUpTitle;
  final String nextUpSubtitle;
  final String nextUpType;
  final String topDeadlineTitle;
  final String topDeadlineCountdown;
  final String topDeadlinePriority;
  final int topDeadlineProgress;
  final int topDeadlineDueEpochMs;
  final List<WidgetRowItem> todayRows;
  final List<WidgetRowItem> checklistRows;
  final String themePreset;
  final DateTime updatedAt;
}

/// Keeps Android native Kotlin home-screen widgets (Today Overview, live
/// Chronometer Countdown, interactive Routine Checklist) and the in-app
/// Widget Studio in sync after every change.
class WidgetSyncService {
  static const String iosAppGroup = 'group.app.dotaro.dotaro';
  static const MethodChannel _iosWidgetChannel =
      MethodChannel('app.dotaro/widget_sync');

  WidgetSnapshot buildSnapshot({
    required List<TempoItemModel> items,
    required List<CompletionRecord> completions,
    required AppSettings settings,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final todayOnly = RepeatEngine.dateOnly(clock);
    final todayKey = RepeatEngine.dateKey(clock);
    final timeFmt = DateFormat('HH:mm');
    final sevenDaysOut = todayOnly.add(const Duration(days: 7));

    final completionMap = <String, CompletionState>{};
    final doneDateByItem = <String, String>{};
    for (final c in completions) {
      if (c.state == CompletionState.removed) continue;
      if (c.dateKey == todayKey) {
        completionMap[c.itemId] = c.state;
      }
      if (c.state == CompletionState.done) {
        final prev = doneDateByItem[c.itemId];
        if (prev == null || c.dateKey.compareTo(prev) > 0) {
          doneDateByItem[c.itemId] = c.dateKey;
        }
      }
    }

    final schedules = RepeatEngine.schedulesForDay(
      items,
      clock,
      holidayMode: settings.holidayMode,
      holidayStart: settings.holidayStart,
      holidayEnd: settings.holidayEnd,
    );

    // Deadlines relevant today: active within 7 days / overdue / start-by triggered,
    // PLUS deadlines completed today so checking one off moves 0/6 -> 1/6 (never 0/5!).
    final allDeadlines = items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.deadline &&
              i.status != ItemStatus.archived &&
              i.dueAt != null,
        )
        .toList()
      ..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));

    final relevantDeadlines = allDeadlines.where((d) {
      if (d.isDone) {
        final recordedDoneDate = doneDateByItem[d.id];
        if (recordedDoneDate != null) {
          return recordedDoneDate == todayKey;
        }
        return RepeatEngine.dateOnly(d.updatedAt) == todayOnly;
      }
      final dueSoon = !RepeatEngine.dateOnly(d.dueAt!).isAfter(sevenDaysOut);
      final startByActive =
          d.startByAt != null && !d.startByAt!.isAfter(clock);
      return dueSoon || startByActive;
    }).toList();

    final routinesToday = items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.routine &&
              i.status == ItemStatus.active &&
              RepeatEngine.occursOn(
                i,
                clock,
                holidayMode: settings.holidayMode,
                holidayStart: settings.holidayStart,
                holidayEnd: settings.holidayEnd,
              ),
        )
        .toList();

    bool isScheduleDone(TempoItemModel item) {
      if (item.repeatRule.isRepeating) {
        return completionMap[item.id] == CompletionState.done;
      }
      return item.isDone || completionMap[item.id] == CompletionState.done;
    }

    final todayRows = <WidgetRowItem>[];
    for (final occ in schedules) {
      final done = isScheduleDone(occ.item);
      todayRows.add(
        WidgetRowItem(
          id: occ.item.id,
          type: 'schedule',
          title: occ.item.title,
          subtitle: '${timeFmt.format(occ.start)}–${timeFmt.format(occ.end)}',
          done: done,
        ),
      );
    }

    for (final d in relevantDeadlines.take(4)) {
      todayRows.add(
        WidgetRowItem(
          id: d.id,
          type: 'deadline',
          title: d.title,
          subtitle: d.isDone ? 'Done' : formatCountdown(d.dueAt!, clock),
          done: d.isDone,
        ),
      );
    }

    final checklistRows = <WidgetRowItem>[];
    for (final r in routinesToday) {
      final done = completionMap[r.id] == CompletionState.done;
      final streak = StreakEngine.computeRoutineStreak(
        routine: r,
        completions: completions,
        today: clock,
        holidayMode: settings.holidayMode,
        holidayStart: settings.holidayStart,
        holidayEnd: settings.holidayEnd,
      );
      final row = WidgetRowItem(
        id: r.id,
        type: 'routine',
        title: r.title,
        subtitle: '${streak.currentStreak}d streak',
        done: done,
      );
      checklistRows.add(row);
      todayRows.add(row);
    }

    final totalCount = todayRows.length;
    final doneCount = todayRows.where((r) => r.done).length;

    // Next up hero — strictly skips items already marked Done today!
    String? nextId;
    String nextTitle = 'All clear today';
    String nextSub = 'Tap + whenever you’re ready to add more';
    String nextType = 'schedule';

    final upcomingSched = schedules
        .where((s) => !isScheduleDone(s.item) && s.end.isAfter(clock))
        .toList();
    // Scope Next Up deadlines to Today's 7-day / start-by horizon so "All done"
    // header pill never contradicts a far-future deadline months away!
    final activeRelevantDeadlines =
        relevantDeadlines.where((d) => !d.isDone).toList();
    final activeDeadlines = allDeadlines.where((d) => !d.isDone).toList();

    if (upcomingSched.isNotEmpty) {
      final first = upcomingSched.first;
      nextId = first.item.id;
      nextTitle = first.item.title;
      nextSub = '${timeFmt.format(first.start)}–${timeFmt.format(first.end)}';
      nextType = 'schedule';
    } else if (activeRelevantDeadlines.isNotEmpty) {
      final d = activeRelevantDeadlines.first;
      nextId = d.id;
      nextTitle = d.title;
      nextSub = formatCountdown(d.dueAt!, clock);
      nextType = 'deadline';
    } else if (checklistRows.any((r) => !r.done)) {
      final r = checklistRows.firstWhere((r) => !r.done);
      nextId = r.id;
      nextTitle = r.title;
      nextSub = r.subtitle;
      nextType = 'routine';
    }

    final topDeadline = activeDeadlines.firstOrNull;
    final topDueMs = (topDeadline?.dueAt != null &&
            topDeadline!.dueAt!.isAfter(clock))
        ? topDeadline.dueAt!.millisecondsSinceEpoch
        : 0;

    return WidgetSnapshot(
      dateLabel: DateFormat('EEE, d MMM').format(clock),
      summaryLine: '$doneCount of $totalCount done',
      doneCount: doneCount,
      totalCount: totalCount,
      nextUpItemId: nextId,
      nextUpTitle: nextTitle,
      nextUpSubtitle: nextSub,
      nextUpType: nextType,
      topDeadlineTitle: topDeadline?.title ?? 'No active deadlines',
      topDeadlineCountdown: topDeadline?.dueAt != null
          ? formatCountdown(topDeadline!.dueAt!, clock)
          : 'You are caught up',
      topDeadlinePriority: topDeadline?.priority.label ?? 'Calm',
      topDeadlineProgress:
          ((topDeadline?.subtaskProgress ?? 0.0) * 100).round(),
      topDeadlineDueEpochMs: topDueMs,
      todayRows: todayRows.take(5).toList(),
      checklistRows: checklistRows.take(5).toList(),
      themePreset: settings.themePreset,
      updatedAt: clock,
    );
  }

  Future<WidgetSnapshot> syncToHomeWidgets({
    required List<TempoItemModel> items,
    required List<CompletionRecord> completions,
    required AppSettings settings,
    Map<String, dynamic> lifeOsExtras = const {},
  }) async {
    final snapshot = buildSnapshot(
      items: items,
      completions: completions,
      settings: settings,
    );

    if (kIsWeb) return snapshot;

    // On iOS, push the full snapshot JSON through Dotaro's native SideStore-safe
    // App Group resolver & trigger WidgetCenter.shared.reloadAllTimelines().
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final payload = jsonEncode({
          'dateLabel': snapshot.dateLabel,
          'summaryLine': snapshot.summaryLine,
          'doneCount': snapshot.doneCount,
          'totalCount': snapshot.totalCount,
          'nextUpTitle': snapshot.nextUpTitle,
          'nextUpSubtitle': snapshot.nextUpSubtitle,
          'nextUpType': snapshot.nextUpType,
          'topDeadlineTitle': snapshot.topDeadlineTitle,
          'topDeadlineCountdown': snapshot.topDeadlineCountdown,
          'topDeadlinePriority': snapshot.topDeadlinePriority,
          'topDeadlineProgress': snapshot.topDeadlineProgress,
          'topDeadlineDueEpochMs': snapshot.topDeadlineDueEpochMs.toDouble(),
          'todayRows': snapshot.todayRows.map((e) => e.toJson()).toList(),
          'checklistRows':
              snapshot.checklistRows.map((e) => e.toJson()).toList(),
          ...lifeOsExtras,
        });
        await _iosWidgetChannel.invokeMethod<bool>('saveSnapshot', {
          'json': payload,
        });
      } catch (e) {
        debugPrint('iOS native widget sync skipped/error: $e');
      }
    }

    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(iosAppGroup);
      }
      await HomeWidget.saveWidgetData('tempo_date', snapshot.dateLabel);
      await HomeWidget.saveWidgetData('tempo_summary', snapshot.summaryLine);
      await HomeWidget.saveWidgetData('tempo_next_title', snapshot.nextUpTitle);
      await HomeWidget.saveWidgetData('tempo_next_sub', snapshot.nextUpSubtitle);
      await HomeWidget.saveWidgetData('tempo_next_type', snapshot.nextUpType);
      await HomeWidget.saveWidgetData(
        'tempo_today_items',
        jsonEncode(snapshot.todayRows.map((e) => e.toJson()).toList()),
      );
      await HomeWidget.saveWidgetData(
        'tempo_deadline_title',
        snapshot.topDeadlineTitle,
      );
      await HomeWidget.saveWidgetData(
        'tempo_deadline_countdown',
        snapshot.topDeadlineCountdown,
      );
      await HomeWidget.saveWidgetData(
        'tempo_deadline_priority',
        snapshot.topDeadlinePriority,
      );
      await HomeWidget.saveWidgetData(
        'tempo_deadline_progress',
        snapshot.topDeadlineProgress,
      );
      await HomeWidget.saveWidgetData(
        'tempo_deadline_due_epoch_ms',
        snapshot.topDeadlineDueEpochMs,
      );
      await HomeWidget.saveWidgetData(
        'tempo_checklist_items',
        jsonEncode(snapshot.checklistRows.map((e) => e.toJson()).toList()),
      );
      await HomeWidget.saveWidgetData('tempo_theme', snapshot.themePreset);
      if (lifeOsExtras.isNotEmpty) {
        await HomeWidget.saveWidgetData(
          'tempo_life_os_json',
          jsonEncode(lifeOsExtras),
        );
        await HomeWidget.saveWidgetData(
          'tempo_water_ml',
          lifeOsExtras['waterMl'] ?? 0,
        );
        await HomeWidget.saveWidgetData(
          'tempo_water_goal',
          lifeOsExtras['waterGoalMl'] ?? 2200,
        );
        await HomeWidget.saveWidgetData(
          'tempo_protein_g',
          lifeOsExtras['proteinG'] ?? 0,
        );
        await HomeWidget.saveWidgetData(
          'tempo_protein_goal',
          lifeOsExtras['proteinGoalG'] ?? 130,
        );
        await HomeWidget.saveWidgetData(
          'tempo_clay_drops',
          lifeOsExtras['clayDrops'] ?? 0,
        );
        await HomeWidget.saveWidgetData(
          'tempo_today_mood',
          lifeOsExtras['todayMood'] ?? 'Calm',
        );
      }

      await HomeWidget.updateWidget(
        androidName: 'TempoTodayWidgetProvider',
        iOSName: 'DotaroTodayWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'TempoCountdownWidgetProvider',
        iOSName: 'DotaroCountdownWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'TempoChecklistWidgetProvider',
        iOSName: 'DotaroChecklistWidget',
      );

      // Schedule automatic widget refresh right at the top deadline's due instant
      // so Android's live Chronometer flips cleanly to "Overdue" instead of ticking negative,
      // plus a midnight refresh for Today & Checklist widgets!
      if (defaultTargetPlatform == TargetPlatform.android) {
        final now = DateTime.now();
        final nextMidnight =
            RepeatEngine.dateOnly(now).add(const Duration(days: 1, minutes: 1));
        final countdownUpdates = <DateTime>[nextMidnight];
        if (snapshot.topDeadlineDueEpochMs > 0) {
          final dueAt = DateTime.fromMillisecondsSinceEpoch(
            snapshot.topDeadlineDueEpochMs,
          );
          // Auto-transition from static "1d 2h left" into live Chronometer at 24h mark!
          final chronoStart = dueAt.subtract(const Duration(hours: 24));
          if (chronoStart.isAfter(now)) {
            countdownUpdates.add(chronoStart.add(const Duration(seconds: 2)));
          }
          // Auto-transition from live Chronometer to "Overdue" right at 00:00!
          if (dueAt.isAfter(now)) {
            countdownUpdates.add(dueAt.add(const Duration(seconds: 2)));
          }
        }
        await HomeWidget.scheduleWidgetUpdates(
          countdownUpdates,
          androidName: 'TempoCountdownWidgetProvider',
        );
        await HomeWidget.scheduleWidgetUpdates(
          [nextMidnight],
          androidName: 'TempoTodayWidgetProvider',
        );
        await HomeWidget.scheduleWidgetUpdates(
          [nextMidnight],
          androidName: 'TempoChecklistWidgetProvider',
        );
      }
    } catch (e) {
      debugPrint('HomeWidget sync skipped/error: $e');
    }

    return snapshot;
  }

  static String formatCountdown(DateTime due, DateTime now) {
    final diff = due.difference(now);
    if (diff.isNegative) {
      final ago = diff.abs();
      if (ago.inDays > 0) return 'Overdue ${ago.inDays}d';
      if (ago.inHours > 0) return 'Overdue ${ago.inHours}h';
      return 'Overdue ${ago.inMinutes}m';
    }
    if (diff.inDays >= 1) {
      final remHours = diff.inHours % 24;
      return remHours > 0
          ? '${diff.inDays}d ${remHours}h left'
          : '${diff.inDays}d left';
    }
    if (diff.inHours >= 1) {
      final remMins = diff.inMinutes % 60;
      return '${diff.inHours}h ${remMins}m left';
    }
    return '${diff.inMinutes.clamp(1, 59)}m left';
  }
}
