import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tempo/data/app_database.dart';
import 'package:tempo/domain/life_os_models.dart';
import 'package:tempo/domain/models.dart';
import 'package:tempo/domain/quick_add_parser.dart';
import 'package:tempo/domain/repeat_engine.dart';
import 'package:tempo/domain/streak_engine.dart';
import 'package:tempo/services/ambient_sound_service.dart';
import 'package:tempo/services/backup_service.dart';
import 'package:tempo/services/ics_service.dart';
import 'package:tempo/services/media_link_parser.dart';
import 'package:tempo/services/notification_service.dart';
import 'package:tempo/services/run_route_service.dart';
import 'package:tempo/services/song_resolver_service.dart';
import 'package:tempo/services/v3_device_services.dart';
import 'package:tempo/services/widget_sync_service.dart';
import 'package:tempo/state/life_os_controller.dart';
import 'package:tempo/state/tempo_controller.dart';
import 'package:tempo/theme/tempo_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('RepeatEngine — repeating, alternating weeks, holidays & clashes', () {
    test('alternating-week (biweekly) schedule fires on week 0 and 2, skips week 1', () {
      final anchor = DateTime(2026, 1, 5, 9, 0); // Monday
      final item = TempoItemModel(
        id: 'alt-1',
        type: ItemType.schedule,
        title: 'Biweekly Lab',
        startAt: anchor,
        endAt: DateTime(2026, 1, 5, 10, 30),
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.biweekly,
          interval: 2,
          weekdays: [DateTime.monday, DateTime.wednesday],
        ),
        updatedAt: anchor,
      );

      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 5)), isTrue);
      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 7)), isTrue);
      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 12)), isFalse);
      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 14)), isFalse);
      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 19)), isTrue);
      expect(RepeatEngine.occursOn(item, DateTime(2026, 1, 21)), isTrue);
    });

    test('Holiday Mode pauses repeating schedules cleanly', () {
      final anchor = DateTime(2026, 2, 2, 9, 0);
      final item = TempoItemModel(
        id: 'daily-1',
        type: ItemType.schedule,
        title: 'Standup',
        startAt: anchor,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.weekdays),
        updatedAt: anchor,
      );

      expect(
        RepeatEngine.occursOn(item, DateTime(2026, 2, 3), holidayMode: false),
        isTrue,
      );
      expect(
        RepeatEngine.occursOn(item, DateTime(2026, 2, 3), holidayMode: true),
        isFalse,
      );
    });

    test('detectClashes flags overlapping schedules and ignores adjacent ones', () {
      final day = DateTime(2026, 3, 10);
      final a = TempoItemModel(
        id: 'a',
        type: ItemType.schedule,
        title: 'Design Review',
        startAt: DateTime(2026, 3, 10, 10, 0),
        endAt: DateTime(2026, 3, 10, 11, 0),
        updatedAt: day,
      );
      final b = TempoItemModel(
        id: 'b',
        type: ItemType.schedule,
        title: 'Client Call',
        startAt: DateTime(2026, 3, 10, 10, 30),
        endAt: DateTime(2026, 3, 10, 11, 30),
        updatedAt: day,
      );
      final c = TempoItemModel(
        id: 'c',
        type: ItemType.schedule,
        title: 'Lunch',
        startAt: DateTime(2026, 3, 10, 11, 30),
        endAt: DateTime(2026, 3, 10, 12, 30),
        updatedAt: day,
      );

      final occs = RepeatEngine.schedulesForDay([a, b, c], day);
      final clashing = RepeatEngine.clashingItemIds(occs);
      expect(clashing, containsAll(['a', 'b']));
      expect(clashing, isNot(contains('c')));
    });
  });

  group('StreakEngine — skip-day preservation & heatmap', () {
    test('skipped day preserves streak without incrementing or resetting', () {
      final today = DateTime(2026, 4, 10);
      final routine = TempoItemModel(
        id: 'r1',
        type: ItemType.routine,
        title: 'Read 20m',
        startAt: DateTime(2026, 4, 1, 20, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: today,
      );

      final completions = [
        CompletionRecord(
          id: 'c1',
          itemId: 'r1',
          dateKey: '2026-04-10',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
        CompletionRecord(
          id: 'c2',
          itemId: 'r1',
          dateKey: '2026-04-09',
          state: CompletionState.skipped,
          completedAt: today,
          updatedAt: today,
        ),
        CompletionRecord(
          id: 'c3',
          itemId: 'r1',
          dateKey: '2026-04-08',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
        CompletionRecord(
          id: 'c4',
          itemId: 'r1',
          dateKey: '2026-04-07',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
      ];

      final stats = StreakEngine.computeRoutineStreak(
        routine: routine,
        completions: completions,
        today: today,
      );
      expect(stats.currentStreak, 3);
      expect(stats.totalDone, 3);
      expect(stats.totalSkipped, 1);

      final heatmap = StreakEngine.buildHeatmap(
        routines: [routine],
        completions: completions,
        today: today,
      );
      expect(heatmap.length, 84);
      expect(heatmap.last.level, 4);
    });
  });

  group('NotificationService — escalation, quiet hours & 60-slot iOS cap', () {
    test('plans escalating deadline reminders + start-by and enforces 60-slot cap', () {
      final now = DateTime(2026, 5, 1, 10, 0);
      final items = List.generate(
        25,
        (i) => TempoItemModel(
          id: 'dl-$i',
          type: ItemType.deadline,
          title: 'Deadline $i',
          dueAt: now.add(Duration(days: 10 + i)),
          startByAt: now.add(Duration(days: 5 + i)),
          priority: ItemPriority.high,
          updatedAt: now,
        ),
      );

      final planned = NotificationService.planUpcomingReminders(
        items: items,
        settings: const AppSettings(quietHoursEnabled: true),
        now: now,
      );

      expect(planned.length, 60);
      for (var i = 1; i < planned.length; i++) {
        expect(
          planned[i].fireAt.isBefore(planned[i - 1].fireAt),
          isFalse,
          reason: 'Nearest reminders must be scheduled first',
        );
      }
    });
  });

  group('QuickAddParser & TimetableParser', () {
    test('parses natural deadline with priority and time', () {
      final res = QuickAddParser.parse(
        'Submit final report tomorrow 5pm !high',
        now: DateTime(2026, 6, 1, 9, 0),
      );
      expect(res.type, ItemType.deadline);
      expect(res.priority, ItemPriority.high);
      expect(res.dueAt?.day, 2);
      expect(res.dueAt?.hour, 17);
    });

    test('parses multi-line timetable including biweekly lab', () {
      final parsed = TimetableParser.parseLines(
        'Mon Wed 09:00-10:30 Calculus\nFri 14:00-16:00 Chem Lab biweekly',
        anchor: DateTime(2026, 6, 1, 8, 0),
      );
      expect(parsed.length, 2);
      expect(parsed[0].repeatRule.weekdays, containsAll([1, 3]));
      expect(parsed[1].repeatRule.frequency, RepeatFrequency.biweekly);
    });
  });

  group('Drift SQLite Database & Backup JSON round-trip', () {
    test('persists items & completions and round-trips JSON backup', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final now = DateTime(2026, 7, 1, 12, 0);
      final item = TempoItemModel(
        id: 'db-item-1',
        type: ItemType.deadline,
        title: 'Release Tempo',
        dueAt: now.add(const Duration(days: 2)),
        subtasks: const [Subtask(id: 's1', title: 'QA tests', done: true)],
        updatedAt: now,
      );

      await db.upsertItem(item);
      final fetched = await db.getAllItems();
      expect(fetched.length, 1);
      expect(fetched.first.subtasks.first.done, isTrue);

      final jsonStr = BackupService.encodeBackup(
        items: fetched,
        completions: const [],
        templates: const [],
        focusSessions: const [],
        settings: const AppSettings(themePreset: 'lavenderDream'),
      );

      final decoded = BackupPayload.fromJsonString(jsonStr);
      expect(decoded.schemaVersion, 3);
      expect(decoded.items.first.title, 'Release Tempo');
      expect(decoded.settings?.themePreset, 'lavenderDream');
    });
  });

  group('LocationProximityService', () {
    test('detects nearby arrival trigger via Haversine distance', () {
      final now = DateTime.now();
      final item = TempoItemModel(
        id: 'loc-1',
        type: ItemType.schedule,
        title: 'Pick up lab badge',
        locationReminder: const LocationReminder(
          label: 'Campus Gate',
          lat: -6.2000,
          lng: 106.8167,
          radiusMeters: 300,
          triggerOnEnter: true,
        ),
        updatedAt: now,
      );

      final nearHits = LocationProximityService.findTriggeredItems(
        items: [item],
        currentLat: -6.2005,
        currentLng: 106.8169,
      );
      final farHits = LocationProximityService.findTriggeredItems(
        items: [item],
        currentLat: -6.3000,
        currentLng: 106.9000,
      );

      expect(nearHits.length, 1);
      expect(farHits, isEmpty);
    });
  });

  group('Claymorphism Theme Contrast (Light & Dark)', () {
    test('every preset has dark card surfaces in Dark Mode and light in Light Mode', () {
      for (final preset in TempoThemePreset.values) {
        final light = TempoPalette.forPreset(preset, Brightness.light);
        final dark = TempoPalette.forPreset(preset, Brightness.dark);

        expect(light.isDark, isFalse);
        expect(dark.isDark, isTrue);

        // Dark mode cards must be genuinely dark so light text has >=4.5:1 contrast
        expect(dark.claySurface.computeLuminance(), lessThan(0.12));
        expect(dark.accentSoft.computeLuminance(), lessThan(0.12));
        expect(dark.scheduleCard.computeLuminance(), lessThan(0.12));
        expect(dark.deadlineCard.computeLuminance(), lessThan(0.12));
        expect(dark.routineCard.computeLuminance(), lessThan(0.12));
        expect(dark.textPrimary.computeLuminance(), greaterThan(0.85));

        // Light mode cards must be light & pastel with dark ink
        expect(light.claySurface.computeLuminance(), greaterThan(0.85));
        expect(light.textPrimary.computeLuminance(), lessThan(0.12));
      }
    });

    testWidgets('TempoPalette.of(context) resolves Dark Mode extension cleanly',
        (tester) async {
      TempoPalette? captured;
      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          theme: TempoTheme.build(TempoThemePreset.candySky, Brightness.light),
          darkTheme:
              TempoTheme.build(TempoThemePreset.candySky, Brightness.dark),
          home: Builder(
            builder: (ctx) {
              captured = TempoPalette.of(ctx);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(captured, isNotNull);
      expect(captured!.isDark, isTrue);
      expect(captured!.accentSoft.computeLuminance(), lessThan(0.12));
    });
  });

  group('QA Sprint 1 & 2 Hardening Regressions', () {
    test('backup JSON strips API keys and OAuth tokens (security)', () {
      final jsonStr = BackupService.encodeBackup(
        items: const [],
        completions: const [],
        templates: const [],
        focusSessions: const [],
        settings: const AppSettings(
          themePreset: 'matchaMint',
          supabaseAnonKey: 'super-secret-anon',
          supabaseAccessToken: 'jwt-secret-token',
          googleCalendarToken: 'ya29.super-secret',
          ocrApiKey: 'ocr-secret-key',
        ),
      );
      expect(jsonStr, isNot(contains('super-secret-anon')));
      expect(jsonStr, isNot(contains('jwt-secret-token')));
      expect(jsonStr, isNot(contains('ya29.super-secret')));
      expect(jsonStr, isNot(contains('ocr-secret-key')));
      final decoded = BackupPayload.fromJsonString(jsonStr);
      expect(decoded.settings?.themePreset, 'matchaMint');
      expect(decoded.settings?.supabaseAccessToken, isEmpty);
      expect(decoded.settings?.googleCalendarToken, isEmpty);
    });

    test('completing deadline increments doneCount (1/2, never 0/1) and Next Up skips completed schedules', () {
      final now = DateTime(2026, 8, 10, 10, 0);
      final sched1 = TempoItemModel(
        id: 's1',
        type: ItemType.schedule,
        title: 'Morning Sync',
        startAt: DateTime(2026, 8, 10, 10, 30),
        endAt: DateTime(2026, 8, 10, 11, 30),
        status: ItemStatus.done,
        updatedAt: now,
      );
      final dlDone = TempoItemModel(
        id: 'd1',
        type: ItemType.deadline,
        title: 'Finished Report',
        dueAt: DateTime(2026, 8, 10, 17, 0),
        status: ItemStatus.done,
        updatedAt: now,
      );
      final dlActive = TempoItemModel(
        id: 'd2',
        type: ItemType.deadline,
        title: 'Next Active Deadline',
        dueAt: DateTime(2026, 8, 11, 17, 0),
        status: ItemStatus.active,
        updatedAt: now,
      );

      final snap = WidgetSyncService().buildSnapshot(
        items: [sched1, dlDone, dlActive],
        completions: const [],
        settings: const AppSettings(),
        now: now,
      );

      expect(snap.totalCount, 3);
      expect(snap.doneCount, 2);
      // Next Up must skip completed sched1 and advance directly to dlActive!
      expect(snap.nextUpItemId, 'd2');
      expect(snap.nextUpTitle, 'Next Active Deadline');
    });

    test('Holiday Mode preserves longestStreak and 30-day completion rate; removed tombstones ignored', () {
      final today = DateTime(2026, 9, 10);
      final routine = TempoItemModel(
        id: 'r-hol',
        type: ItemType.routine,
        title: 'Stretch',
        startAt: DateTime(2026, 9, 6, 8, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: today,
      );
      final completions = [
        CompletionRecord(
          id: 'c1',
          itemId: 'r-hol',
          dateKey: '2026-09-06',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
        CompletionRecord(
          id: 'c2',
          itemId: 'r-hol',
          dateKey: '2026-09-07',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
        // Sep 8 & 9 are holiday days; Sep 10 done!
        CompletionRecord(
          id: 'c3',
          itemId: 'r-hol',
          dateKey: '2026-09-10',
          state: CompletionState.done,
          completedAt: today,
          updatedAt: today,
        ),
        CompletionRecord(
          id: 'c4',
          itemId: 'r-hol',
          dateKey: '2026-09-08',
          state: CompletionState.removed,
          completedAt: today,
          updatedAt: today,
        ),
      ];

      final stats = StreakEngine.computeRoutineStreak(
        routine: routine,
        completions: completions,
        today: today,
        holidayMode: true,
        holidayStart: DateTime(2026, 9, 8),
        holidayEnd: DateTime(2026, 9, 9),
      );
      expect(stats.currentStreak, 3);
      expect(stats.longestStreak, 3);
      expect(stats.completionRate30d, closeTo(1.0, 0.001));
    });

    test('QuickAddParser avoids false Routine and cleans due/weekday tokens', () {
      final now = DateTime(2026, 6, 1, 9, 0); // Monday
      final sched = QuickAddParser.parse(
        'Read design brief tomorrow 2pm',
        now: now,
      );
      expect(sched.type, ItemType.schedule);
      expect(sched.title, 'Read design brief');

      final dl = QuickAddParser.parse('Report due Fri 5pm', now: now);
      expect(dl.type, ItemType.deadline);
      expect(dl.title, 'Report');
    });

    test('NotificationService respects custom scheduleReminderLeadMinutes', () {
      final now = DateTime(2026, 10, 1, 8, 0);
      final item = TempoItemModel(
        id: 'lead-1',
        type: ItemType.schedule,
        title: 'Standup',
        startAt: DateTime(2026, 10, 1, 10, 0),
        endAt: DateTime(2026, 10, 1, 10, 30),
        updatedAt: now,
      );
      final planned = NotificationService.planUpcomingReminders(
        items: [item],
        settings: const AppSettings(
          scheduleReminderLeadMinutes: 30,
          morningSummaryEnabled: false,
          eveningSummaryEnabled: false,
        ),
        now: now,
      );
      expect(planned.length, 1);
      expect(planned.first.fireAt, DateTime(2026, 10, 1, 9, 30));
    });

    test('editing notes on a last-week completed deadline does not resurrect it on Today', () {
      final today = DateTime(2026, 10, 15, 11, 0);
      final oldCompletedDeadline = TempoItemModel(
        id: 'dl-old',
        type: ItemType.deadline,
        title: 'Old Essay',
        notes: 'Added reflection note today',
        dueAt: DateTime(2026, 10, 8, 17, 0),
        status: ItemStatus.done,
        updatedAt: today, // edited today!
      );
      final completions = [
        CompletionRecord(
          id: 'dl-old_done',
          itemId: 'dl-old',
          dateKey: '2026-10-08', // actually completed last week
          state: CompletionState.done,
          completedAt: DateTime(2026, 10, 8, 16, 0),
          updatedAt: DateTime(2026, 10, 8, 16, 0),
        ),
      ];

      final snap = WidgetSyncService().buildSnapshot(
        items: [oldCompletedDeadline],
        completions: completions,
        settings: const AppSettings(),
        now: today,
      );
      expect(snap.totalCount, 0);
      expect(snap.doneCount, 0);
    });

    test('setItemDoneExplicit is idempotent (double Done never unchecks)', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);

      final today = DateTime(2026, 10, 20, 9, 0);
      final routine = TempoItemModel(
        id: 'r-idemp',
        type: ItemType.routine,
        title: 'Morning Walk',
        startAt: today,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: today,
      );
      await db.upsertItem(routine);
      await ctrl.setItemDoneExplicit(routine, done: true, day: today);
      await ctrl.setItemDoneExplicit(routine, done: true, day: today);

      final comps = await db.getAllCompletions();
      expect(comps.length, 1);
      expect(comps.first.state, CompletionState.done);

      await ctrl.setItemDoneExplicit(routine, done: false, day: today);
      final afterUncheck = await db.getAllCompletions();
      expect(afterUncheck.first.state, CompletionState.removed);
    });

    test('bundled Android ceramic notification WAV chimes exist and have RIFF headers', () {
      for (final name in ['tempo_chime.wav', 'tempo_marimba.wav', 'tempo_bell.wav']) {
        final f = File('android/app/src/main/res/raw/$name');
        expect(f.existsSync(), isTrue, reason: 'Missing $name');
        final bytes = f.readAsBytesSync();
        expect(bytes.length, greaterThan(10000));
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      }
      final keepXml = File('android/app/src/main/res/raw/keep.xml');
      expect(keepXml.existsSync(), isTrue, reason: 'Missing R8 raw keep.xml');
      final content = keepXml.readAsStringSync();
      expect(content, contains('@raw/tempo_chime'));
      expect(content, contains('@raw/tempo_marimba'));
      expect(content, contains('@raw/tempo_bell'));
    });
  });

  group('Flagship Research Upgrades & Round-3 QA Fixes', () {
    test('WidgetSyncService Next Up stays scoped within 7 days (never contradicts green All Done)', () {
      final now = DateTime(2026, 11, 1, 10, 0);
      final doneToday = TempoItemModel(
        id: 'done-1',
        type: ItemType.schedule,
        title: 'Morning Standup',
        startAt: DateTime(2026, 11, 1, 9, 0),
        endAt: DateTime(2026, 11, 1, 9, 30),
        status: ItemStatus.done,
        updatedAt: now,
      );
      final farDeadline = TempoItemModel(
        id: 'far-dl',
        type: ItemType.deadline,
        title: 'Tax Filing Next Year',
        dueAt: DateTime(2027, 2, 15, 17, 0),
        status: ItemStatus.active,
        updatedAt: now,
      );

      final snap = WidgetSyncService().buildSnapshot(
        items: [doneToday, farDeadline],
        completions: const [],
        settings: const AppSettings(),
        now: now,
      );

      expect(snap.totalCount, 1);
      expect(snap.doneCount, 1);
      expect(snap.nextUpItemId, isNull);
      expect(snap.nextUpTitle, 'All clear today');
    });

    test('DailyEnergyLevel scopes strictly to the day it was recorded', () {
      const settings = AppSettings(
        dailyEnergyKey: 'gentle',
        dailyEnergyDateKey: '2026-11-05',
      );
      expect(settings.energyForDateKey('2026-11-05'), DailyEnergyLevel.gentle);
      expect(settings.isGentleDayFor('2026-11-05'), isTrue);
      expect(settings.energyForDateKey('2026-11-06'), isNull);
      expect(settings.isGentleDayFor('2026-11-06'), isFalse);
    });

    test('shiftRemainingSchedulesToday shifts unstarted one-off events & Undo restores exact times', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);

      final clock = DateTime(2026, 11, 10, 10, 0);
      final upcoming = TempoItemModel(
        id: 'up-1',
        type: ItemType.schedule,
        title: 'Design Sync',
        startAt: DateTime(2026, 11, 10, 11, 0),
        endAt: DateTime(2026, 11, 10, 12, 0),
        updatedAt: clock,
      );
      final earlier = TempoItemModel(
        id: 'past-1',
        type: ItemType.schedule,
        title: 'Early Breakfast',
        startAt: DateTime(2026, 11, 10, 8, 0),
        endAt: DateTime(2026, 11, 10, 8, 30),
        updatedAt: clock,
      );
      final repeating = TempoItemModel(
        id: 'rep-1',
        type: ItemType.schedule,
        title: 'Daily Standup',
        startAt: DateTime(2026, 11, 10, 14, 0),
        endAt: DateTime(2026, 11, 10, 14, 30),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: clock,
      );

      await db.upsertItemsBatch([upcoming, earlier, repeating]);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final originals = await ctrl.shiftRemainingSchedulesToday(
        const Duration(minutes: 15),
        now: clock,
      );
      expect(originals.length, 1);
      expect(originals.first.id, 'up-1');

      final afterShift =
          (await db.getAllItems()).firstWhere((i) => i.id == 'up-1');
      expect(afterShift.startAt, DateTime(2026, 11, 10, 11, 15));
      expect(afterShift.endAt, DateTime(2026, 11, 10, 12, 15));

      await ctrl.restoreItemsBatch(originals);
      final afterUndo =
          (await db.getAllItems()).firstWhere((i) => i.id == 'up-1');
      expect(afterUndo.startAt, DateTime(2026, 11, 10, 11, 0));
      expect(afterUndo.endAt, DateTime(2026, 11, 10, 12, 0));
    });

    test('Brain Dump Inbox capture & triage moves undated item into scheduled Today cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final thought = await ctrl.captureInboxThought('Buy watercolor paper');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(thought.isInbox, isTrue);
      expect(ctrl.inboxItems.any((i) => i.id == thought.id), isTrue);

      final scheduledAt = DateTime(2026, 11, 12, 15, 0);
      await ctrl.triageInboxItem(thought, scheduleStart: scheduledAt);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.inboxItems.any((i) => i.id == thought.id), isFalse);
      final updated =
          (await db.getAllItems()).firstWhere((i) => i.id == thought.id);
      expect(updated.isInbox, isFalse);
      expect(updated.type, ItemType.schedule);
      expect(updated.startAt, scheduledAt);
    });

    test('Evening Shutdown rolls unfinished today items to tomorrow & marks shutdown complete', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final now = DateTime(2026, 11, 15, 20, 30);
      final unfinished = TempoItemModel(
        id: 'ev-1',
        type: ItemType.deadline,
        title: 'Draft studio brief',
        dueAt: DateTime(2026, 11, 15, 18, 0),
        updatedAt: now,
      );
      await ctrl.saveItem(unfinished);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final moved = await ctrl.completeEveningShutdown(
        moveUnfinishedToTomorrow: true,
        switchToEspresso: true,
        now: now,
      );
      expect(moved, 1);
      expect(ctrl.settings.hasShutdownFor('2026-11-15'), isTrue);
      expect(ctrl.settings.themeMode, ThemeMode.dark);

      final rolled =
          (await db.getAllItems()).firstWhere((i) => i.id == 'ev-1');
      expect(rolled.dueAt, DateTime(2026, 11, 16, 18, 0));
    });

    test('FocusSoundscape round-trips cleanly and routine completions exclude one-off deadlines', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.focusSoundscape, FocusSoundscape.off);
      await ctrl.setFocusSoundscape(FocusSoundscape.rain);
      expect(ctrl.focusSoundscape, FocusSoundscape.rain);

      final today = DateTime(2026, 11, 16, 9, 0);
      final dl = TempoItemModel(
        id: 'dl-only',
        type: ItemType.deadline,
        title: 'Ship invoice',
        dueAt: today.add(const Duration(hours: 4)),
        updatedAt: today,
      );
      final routine = TempoItemModel(
        id: 'rt-only',
        type: ItemType.routine,
        title: 'Hydrate',
        startAt: today,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: today,
      );
      await ctrl.saveItem(dl);
      await ctrl.saveItem(routine);
      await ctrl.setItemDoneExplicit(dl, done: true, day: today);
      await ctrl.setItemDoneExplicit(routine, done: true, day: today);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // Must count ONLY the routine completion, never the one-off deadline!
      expect(ctrl.lifetimeRoutineCompletions, 1);
    });

    test('Dotaro iOS pre-flight & Dynamic Island bundle assets are complete', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<string>Dotaro</string>'));
      expect(plist, contains('NSCameraUsageDescription'));
      expect(plist, contains('NSPhotoLibraryUsageDescription'));
      expect(plist, contains('NSMicrophoneUsageDescription'));
      expect(plist, contains('NSSpeechRecognitionUsageDescription'));
      expect(plist, contains('NSLocationWhenInUseUsageDescription'));
      expect(plist, contains('NSSupportsLiveActivities'));
      expect(plist, contains('<string>dotaro</string>'));

      final iosIcon1024 = File(
        'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
      );
      expect(iosIcon1024.existsSync(), isTrue);
      expect(iosIcon1024.lengthSync(), greaterThan(50000));

      for (final wav in ['tempo_chime.wav', 'tempo_marimba.wav', 'tempo_bell.wav']) {
        final f = File('ios/Runner/$wav');
        expect(f.existsSync(), isTrue, reason: 'Missing iOS $wav');
      }

      for (final swiftFile in [
        'ios/DotaroLiveActivity/DotaroActivityAttributes.swift',
        'ios/DotaroLiveActivity/DotaroSharedStore.swift',
        'ios/DotaroLiveActivity/DotaroLiveActivityWidget.swift',
        'ios/DotaroLiveActivity/DotaroHomeAndLockWidgets.swift',
        'ios/DotaroLiveActivity/Info.plist',
        'ios/DotaroLiveActivity/DotaroLiveActivityExtension.entitlements',
        'ios/Runner/Runner.entitlements',
        'ios/scripts/configure_ios_project.rb',
      ]) {
        expect(File(swiftFile).existsSync(), isTrue, reason: 'Missing $swiftFile');
      }

      expect(
        File('ios/Runner/Runner.entitlements').readAsStringSync(),
        contains('group.app.dotaro.dotaro'),
      );
      expect(
        File('ios/DotaroLiveActivity/DotaroLiveActivityExtension.entitlements')
            .readAsStringSync(),
        contains('group.app.dotaro.dotaro'),
      );

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, isNot(contains('clay_surface.frag')));
    });
  });

  group('Dotaro v2.0 Master Upgrade — Engines, Flow, Audio & Native Bundles', () {
    test('RepeatEngine v2 supports yearly, nthWeekday, count cap, single-day skip & overnight', () {
      final anchor = DateTime(2026, 1, 5, 23, 0); // 1st Monday of Jan 2026
      final nthItem = TempoItemModel(
        id: 'nth-1',
        type: ItemType.schedule,
        title: 'Monthly Planning',
        startAt: anchor,
        endAt: DateTime(2026, 1, 6, 1, 0), // 2h overnight!
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.nthWeekday,
          nthWeek: 1,
          weekdays: [DateTime.monday],
          exceptionDates: ['2026-02-02'],
        ),
        updatedAt: anchor,
      );

      // Jan 5 (1st Mon) occurs, Feb 2 (1st Mon) skipped via exceptionDates, Mar 2 occurs!
      expect(RepeatEngine.occursOn(nthItem, DateTime(2026, 1, 5)), isTrue);
      expect(RepeatEngine.occursOn(nthItem, DateTime(2026, 2, 2)), isFalse);
      expect(RepeatEngine.occursOn(nthItem, DateTime(2026, 3, 2)), isTrue);

      // Overnight 2h duration preserved on projected occurrence
      final occ = RepeatEngine.occurrenceForDay(nthItem, DateTime(2026, 3, 2));
      expect(occ.end.difference(occ.start).inMinutes, 120);

      // Count cap stops after exactly 3 daily occurrences
      final capped = TempoItemModel(
        id: 'cap-1',
        type: ItemType.schedule,
        title: '3-Day Sprint',
        startAt: DateTime(2026, 5, 1, 9, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily, count: 3),
        updatedAt: anchor,
      );
      expect(RepeatEngine.occursOn(capped, DateTime(2026, 5, 3)), isTrue);
      expect(RepeatEngine.occursOn(capped, DateTime(2026, 5, 4)), isFalse);

      // Recurring monthly deadline advances cleanly
      final rent = TempoItemModel(
        id: 'rent-1',
        type: ItemType.deadline,
        title: 'Pay Studio Rent',
        dueAt: DateTime(2026, 1, 31, 18, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.monthly),
        updatedAt: anchor,
      );
      final nextDue = RepeatEngine.nextDueAfterCompletion(rent, rent.dueAt!);
      expect(nextDue, DateTime(2026, 2, 28, 18, 0));
    });

    test('NotificationService v2 pre-schedules 7 days, suppresses done today, supports same-day & muted', () {
      final now = DateTime(2026, 6, 1, 8, 0);
      final dailyRoutine = TempoItemModel(
        id: 'rt-daily',
        type: ItemType.routine,
        title: 'Stretch',
        startAt: DateTime(2026, 6, 1, 10, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: now,
      );
      final mutedSchedule = TempoItemModel(
        id: 'muted-1',
        type: ItemType.schedule,
        title: 'Silent Block',
        startAt: DateTime(2026, 6, 1, 11, 0),
        reminderOffsetsMinutes: const [],
        updatedAt: now,
      );
      final sameDayDeadline = TempoItemModel(
        id: 'dl-soon',
        type: ItemType.deadline,
        title: 'Submit Slides',
        dueAt: DateTime(2026, 6, 1, 10, 30), // 2.5h from now!
        updatedAt: now,
      );

      // Mark today's routine ALREADY done early at 07:45 -> today's 10:00 reminder suppressed!
      final comps = [
        CompletionRecord(
          id: 'rt-daily_2026-06-01',
          itemId: 'rt-daily',
          dateKey: '2026-06-01',
          state: CompletionState.done,
          completedAt: DateTime(2026, 6, 1, 7, 45),
          updatedAt: now,
        ),
      ];

      final planned = NotificationService.planUpcomingReminders(
        items: [dailyRoutine, mutedSchedule, sameDayDeadline],
        completions: comps,
        settings: const AppSettings(
          morningSummaryEnabled: false,
          eveningSummaryEnabled: false,
          quietHoursEnabled: false,
        ),
        now: now,
      );

      // Muted item must produce 0 notifications
      expect(planned.where((p) => p.itemId == 'muted-1'), isEmpty);
      // Today's routine (2026-06-01) suppressed, next 6 days pre-scheduled!
      final rtNotifs = planned.where((p) => p.itemId == 'rt-daily').toList();
      expect(rtNotifs.length, 6);
      expect(rtNotifs.first.fireAt.day, 2);
      // Same-day deadline gets 1h, 15m, and At due time alerts!
      final dlNotifs = planned.where((p) => p.itemId == 'dl-soon').toList();
      expect(dlNotifs.length, 3);
    });

    test('StreakEngine v2 fixes weekday heatmap denominator, weekly quota & Peak Rhythm', () {
      final sat = DateTime(2026, 6, 6); // Saturday
      final weekdayRoutine = TempoItemModel(
        id: 'wd-r',
        type: ItemType.routine,
        title: 'Weekday Reading',
        startAt: DateTime(2026, 6, 1, 8, 30),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.weekdays),
        updatedAt: sat,
      );
      final flexRoutine = TempoItemModel(
        id: 'flex-r',
        type: ItemType.routine,
        title: 'Gym 3x/wk',
        startAt: DateTime(2026, 6, 1, 9, 0),
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.timesPerWeek,
          timesPerWeek: 3,
        ),
        updatedAt: sat,
      );
      final comps = [
        CompletionRecord(
          id: 'c1',
          itemId: 'flex-r',
          dateKey: '2026-06-01',
          state: CompletionState.done,
          completedAt: DateTime(2026, 6, 1, 9, 15),
          updatedAt: sat,
        ),
        CompletionRecord(
          id: 'c2',
          itemId: 'flex-r',
          dateKey: '2026-06-03',
          state: CompletionState.done,
          completedAt: DateTime(2026, 6, 3, 9, 10),
          updatedAt: sat,
        ),
        CompletionRecord(
          id: 'c3',
          itemId: 'flex-r',
          dateKey: '2026-06-06',
          state: CompletionState.done,
          completedAt: DateTime(2026, 6, 6, 9, 20),
          updatedAt: sat,
        ),
      ];

      final heatmap = StreakEngine.buildHeatmap(
        routines: [weekdayRoutine, flexRoutine],
        completions: comps,
        today: sat,
      );
      // On Saturday, ONLY flexRoutine is scheduled -> 1/1 = full level 4!
      expect(heatmap.last.totalCount, 1);
      expect(heatmap.last.level, 4);

      final flexStats = StreakEngine.computeRoutineStreak(
        routine: flexRoutine,
        completions: comps,
        today: sat,
      );
      expect(flexStats.weeklyDoneCount, 3);
      expect(flexStats.currentStreak, 1);
      expect(flexStats.mastery60Reps, 3);

      final peak = StreakEngine.computePeakRhythm(
        routines: [weekdayRoutine, flexRoutine],
        completions: comps,
      );
      expect(peak, isNotNull);
      expect(peak!.bestWindowLabel, contains('mornings'));
    });

    test('QuickAddParser v2, IcsService & MediaLinkParser parse accurately', () {
      final now = DateTime(2026, 6, 1, 10, 0);
      final qa = QuickAddParser.parse(
        'Studio sprint in 45m for 90m #study remind 30m before',
        now: now,
      );
      expect(qa.tag, 'study');
      expect(qa.reminderOffsetsMinutes, [30]);
      expect(qa.startAt, DateTime(2026, 6, 1, 10, 45));
      expect(qa.endAt, DateTime(2026, 6, 1, 12, 15));

      final icsItem = TempoItemModel(
        id: 'ics-1',
        type: ItemType.schedule,
        title: 'Clay Workshop',
        startAt: DateTime(2026, 6, 2, 14, 0),
        endAt: DateTime(2026, 6, 2, 15, 30),
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.weekly,
          weekdays: [DateTime.tuesday],
        ),
        tag: 'study',
        updatedAt: now,
      );
      final icsText = IcsService.exportToIcs([icsItem]);
      expect(icsText, contains('BEGIN:VCALENDAR'));
      expect(icsText, contains('RRULE:FREQ=WEEKLY;BYDAY=TU'));
      final imported = IcsService.importFromIcs(icsText);
      expect(imported.length, 1);
      expect(imported.first.title, 'Clay Workshop');
      expect(imported.first.repeatRule.frequency, RepeatFrequency.weekly);

      final yt = MediaLinkParser.parse('https://youtu.be/jfKfPfyJRdk');
      expect(yt.platform, FocusMediaPlatform.youtube);
      expect(yt.embedUrl, contains('youtube-nocookie.com/embed/jfKfPfyJRdk'));

      final sp = MediaLinkParser.parse(
        'https://open.spotify.com/playlist/37i9dQZF1DX8NTLI2TtZa6',
      );
      expect(sp.platform, FocusMediaPlatform.spotify);
      expect(sp.embedUrl, contains('open.spotify.com/embed/playlist/'));

      final mp3 = MediaLinkParser.parse('https://ice1.somafm.com/groovesalad-128-mp3');
      expect(mp3.isDirectAudio, isTrue);
    });

    test('Zero-migration Drift round-trip & Quantity Routine auto-complete work cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final today = DateTime(2026, 12, 1, 9, 0);
      final water = TempoItemModel(
        id: 'qty-water',
        type: ItemType.routine,
        title: 'Hydrate',
        startAt: today,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        tag: 'health',
        targetCount: 3,
        bufferMinutes: 0,
        reminderOffsetsMinutes: const [15, 0],
        updatedAt: today,
      );
      await ctrl.saveItem(water);
      final fetched =
          (await db.getAllItems()).firstWhere((i) => i.id == 'qty-water');
      expect(fetched.tag, 'health');
      expect(fetched.targetCount, 3);
      expect(fetched.reminderOffsetsMinutes, [15, 0]);

      // Stepping 3/3 auto-completes the routine!
      await ctrl.stepRoutineProgress(fetched, 1, day: today);
      await ctrl.stepRoutineProgress(fetched, 1, day: today);
      expect(ctrl.routineProgressFor('qty-water', today), 2);
      expect(ctrl.completionStateFor('qty-water', today), isNull);

      await ctrl.stepRoutineProgress(fetched, 1, day: today);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(ctrl.routineProgressFor('qty-water', today), 3);
      expect(ctrl.completionStateFor('qty-water', today), CompletionState.done);

      // Custom dial & Flowtime sanity
      ctrl.setCustomFocusMinutes(40);
      expect(ctrl.focusTotalSeconds, 40 * 60);
      ctrl.selectFocusPreset(2); // Flow
      expect(ctrl.focusIsFlowtime, isTrue);
    });

    test('Dotaro v2.0 native iOS & Android audio, interactive widget & Siri files exist', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('UIBackgroundModes'));
      expect(plist, contains('<string>audio</string>'));

      expect(File('ios/Runner/DotaroAudioEngine.swift').existsSync(), isTrue);
      expect(File('ios/Runner/DotaroAppIntents.swift').existsSync(), isTrue);
      expect(
        File('android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt')
            .existsSync(),
        isTrue,
      );
      expect(
        File('ios/DotaroLiveActivity/DotaroHomeAndLockWidgets.swift')
            .readAsStringSync(),
        contains('ToggleRoutineIntent'),
      );
    });
  });

  group('Dotaro v3.0 Calm Life OS — Zero Demo Data, Routes, Gym, Fuel & Native v3', () {
    test('clean install has ZERO fake user demo logs (only blank templates)', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.items, isEmpty);
      expect(ctrl.lifeOs.goals, isEmpty);
      expect(ctrl.lifeOs.expenses, isEmpty);
      expect(ctrl.lifeOs.gymHistory, isEmpty);
      expect(ctrl.lifeOs.runHistory, isEmpty);
      expect(ctrl.lifeOs.journalEntries, isEmpty);
      expect(ctrl.lifeOs.notes, isEmpty);
      expect(ctrl.lifeOs.clayDrops, 0);
      // Reusable blank templates remain available
      expect(ctrl.lifeOs.blueprints.length, greaterThanOrEqualTo(4));
      expect(ctrl.lifeOs.gymSplits.length, greaterThanOrEqualTo(3));
      expect(ctrl.lifeOs.rituals.length, greaterThanOrEqualTo(2));
    });

    test('RunRouteService computes accurate Haversine distance & offline 5km loop routes', () async {
      final dist = RunRouteService.haversineMeters(
        35.6762,
        139.6503,
        35.6852,
        139.6503,
      );
      expect(dist, closeTo(1000, 25));
      expect(RunRouteService.formatPace(5.5), '5:30');
      expect(RunRouteService.formatDuration(185), '03:05');

      final demoPts = RunRouteService.buildDemoTrack(
        startLat: 35.6762,
        startLng: 139.6503,
        targetKm: 5.0,
      );
      expect(demoPts.length, greaterThan(20));
      final totalKm = RunRouteService.totalPathMeters(demoPts) / 1000.0;
      expect(totalKm, inInclusiveRange(3.5, 6.5));
    });

    test('LifeOsController tracks Gym PRs, Caffeine 5h half-life, Flashcards & v3 Backup', () async {
      SharedPreferences.setMockInitialValues({});
      final los = LifeOsController();
      addTearDown(los.dispose);
      await los.initialize();

      // 1. Gym PR & Clay Drops
      los.startGymWorkout(los.gymSplits.first);
      los.updateActiveGymSet(0, 0, weightKg: 40, reps: 10, done: true);
      final session = await los.finishGymWorkout();
      expect(session, isNotNull);
      expect(session!.prCount, greaterThanOrEqualTo(1));
      expect(los.clayDrops, greaterThan(0));

      // 2. Hydration + Caffeine 5-hour half-life math
      await los.logDrink(name: 'Espresso', ml: 60, hydrationFactor: 0.7, caffeineMg: 100);
      final now = DateTime.now();
      expect(los.activeCaffeineMg(now), closeTo(100, 2));
      expect(los.activeCaffeineMg(now.add(const Duration(hours: 5))), closeTo(50, 2));

      // 3. Leitner Spaced-Repetition Flashcard
      await los.addFlashcard(deck: 'Japanese', front: '水', back: 'Water');
      final card = los.flashcards.first;
      expect(card.box, 1);
      await los.reviewFlashcard(card.id, remembered: true);
      expect(los.flashcards.first.box, 2);

      // 4. Expense tracker & Bill Deadlines (mark paid logs expense & rolls recurring month!)
      await los.logExpense(title: 'Matcha', amount: 6.5, category: 'Coffee');
      final bill = await los.addBillDeadline(
        title: 'Fiber Wi-Fi',
        amount: 45.0,
        dueDate: DateTime(2026, 12, 30),
        category: 'Internet',
        recurringMonthly: true,
      );
      expect(bill, isNotNull);
      expect(los.unpaidBillsSorted.length, 1);
      expect(los.upcomingUnpaidBillsTotal, closeTo(45.0, 0.01));

      await los.markBillPaid(bill!.id);
      expect(los.expenses.length, 2); // Matcha + auto-logged Bill · Fiber Wi-Fi!
      expect(los.monthSpendByCategory['Internet'], closeTo(45.0, 0.01));
      // Recurring monthly bill rolled to Jan 30, 2027 cleanly!
      expect(los.bills.first.dueDate.month, 1);
      expect(los.bills.first.dueDate.year, 2027);
      expect(los.bills.first.paid, isFalse);

      // 5. Auto-Sleep Dynamic Island check-in: quick unlock auto-cancels; silence auto-confirms!
      final bedtime = DateTime(2026, 12, 27, 23, 0);
      await los.onAppPaused(bedtime);
      expect(los.activeIdleSession, isNotNull);
      expect(los.activeIdleSession!.confirmed, isFalse);
      expect(los.activeIdleSession!.autoArmed, isTrue);

      // Returning 2 minutes later (before 15m grace expires) auto-cancels false alarm!
      await los.reconcileIdleSessionOnResume(bedtime.add(const Duration(minutes: 2)));
      expect(los.activeIdleSession, isNull);
      expect(los.sleepLogs, isEmpty);

      // Next bedtime: phone locks at 23:00, NO response, user wakes up at 06:45 (7.75h)!
      await los.onAppPaused(bedtime);
      await los.reconcileIdleSessionOnResume(DateTime(2026, 12, 28, 6, 45));
      expect(los.activeIdleSession, isNull);
      expect(los.sleepLogs.length, 1);
      expect(los.sleepLogs.first.autoDetected, isTrue);
      expect(los.sleepLogs.first.hours, closeTo(7.75, 0.05));

      // Verify persisted awardClayAndPersist + Deep Link routing for Widgets & Dynamic Island
      final beforeClay = los.clayDrops;
      await los.awardClayAndPersist(15);
      expect(los.clayDrops, beforeClay + 15);

      los.routeDeepLink('audio');
      expect(los.activeWorld.key, 'focus');
      expect(los.activeSubtabFor(los.activeWorld), 'Audio');
      los.routeDeepLink('bill');
      expect(los.activeWorld.key, 'vault');
      expect(los.activeSubtabFor(los.activeWorld), 'Money');
      los.routeDeepLink('sleep_check');
      expect(los.activeWorld.key, 'life');
      expect(los.activeSubtabFor(los.activeWorld), 'Rest');
      los.routeDeepLink('run');
      expect(los.activeWorld.key, 'life');
      expect(los.activeSubtabFor(los.activeWorld), 'Fitness');
      expect(los.fitnessSegment, 1);
      los.routeDeepLink('gym_rest');
      expect(los.fitnessSegment, 0);

      // 6. Custom Auto-Confirm Tracker ("Power Nap")
      await los.addCustomIdleTracker(
        name: 'Power Nap',
        promptQuestion: 'Are you still napping?',
        confirmGraceMinutes: 5,
      );
      expect(los.customTrackers.length, 1);
      await los.startCustomTrackerCheckIn(los.customTrackers.first);
      await los.confirmActiveIdleSession();
      await los.finishActiveIdleSession(
        endedAt: los.activeIdleSession!.startedAt.add(const Duration(minutes: 25)),
      );
      expect(los.customTrackers.first.sessions.length, 1);
      expect(los.customTrackers.first.totalMinutesLogged, 25);

      // 6b. Life OS Notification Planner generates Bill, Birthday, Sleep & Hydration reminders
      await los.addCirclePerson(name: 'Maya', month: 1, day: 2, giftIdeas: 'Ceramic mug');
      final plannerNow = DateTime(2026, 12, 27, 8, 0);
      final lifeReminders = los.buildLifeOsReminders(now: plannerNow);
      expect(lifeReminders.any((r) => r.kind == 'bill'), isTrue);
      expect(lifeReminders.any((r) => r.kind == 'birthday'), isTrue);
      expect(lifeReminders.any((r) => r.kind == 'sleep'), isTrue);
      expect(lifeReminders.any((r) => r.kind == 'hydration'), isTrue);

      final merged = NotificationService.planUpcomingReminders(
        items: const [],
        settings: const AppSettings(
          morningSummaryEnabled: false,
          eveningSummaryEnabled: false,
        ),
        extraReminders: lifeReminders,
        now: plannerNow,
      );
      expect(merged.length, lessThanOrEqualTo(NotificationService.maxPendingSlots));
      expect(merged.any((r) => r.kind == 'bill'), isTrue);

      // 7. Backup JSON v3 round-trip preserves lifeOs state including bills, expenses & trackers
      final jsonStr = BackupService.encodeBackup(
        items: const [],
        completions: const [],
        templates: const [],
        focusSessions: const [],
        settings: const AppSettings(),
        lifeOs: los.exportToJsonMap(),
      );
      final decoded = BackupPayload.fromJsonString(jsonStr);
      expect(decoded.schemaVersion, 3);
      expect(decoded.lifeOs, isNotNull);
      expect((decoded.lifeOs!['gymHistory'] as List).length, 1);
      expect((decoded.lifeOs!['bills'] as List).length, 1);
      expect((decoded.lifeOs!['expenses'] as List).length, 2);
    });

    test('All 19 Kyoto-Porcelain 3D sculptures & native v3.0 iOS/Android assets are bundled cleanly', () {
      const expectedSculptures = [
        'app_icon.png',
        'holiday_island.png',
        'keepsake_vessel.png',
        'empty_today.png',
        'plan_goals.png',
        'focus_study.png',
        'life_gym.png',
        'life_run.png',
        'life_fuel.png',
        'mind_journal.png',
        'vault_jar.png',
        'kiln_matcha.png',
        'kiln_incense.png',
        'kiln_chime.png',
        'kiln_teapot.png',
        'kiln_lantern.png',
        'life_sleep.png',
        'mind_calm.png',
        'vault_shelf.png',
        'review_trophy.png',
      ];
      for (final name in expectedSculptures) {
        final f = File('assets/clay/$name');
        expect(f.existsSync(), isTrue, reason: 'Missing sculpture $name');
        expect(f.lengthSync(), greaterThan(5000), reason: 'Empty sculpture $name');
      }

      // iOS v3.0 checks: background location + 8 widgets + 5-mode Dynamic Island + new Siri intents
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<string>location</string>'));
      expect(plist, contains('NSLocationAlwaysAndWhenInUseUsageDescription'));

      final widgetsSwift = File('ios/DotaroLiveActivity/DotaroHomeAndLockWidgets.swift').readAsStringSync();
      expect(widgetsSwift, contains('DotaroFuelWidget'));
      expect(widgetsSwift, contains('DotaroFitnessWidget'));
      expect(widgetsSwift, contains('DotaroMindWidget'));
      expect(widgetsSwift, contains('DotaroVaultWidget'));
      expect(widgetsSwift, contains('LogWaterWidgetIntent'));
      expect(widgetsSwift, contains('LogMoodWidgetIntent'));
      expect(widgetsSwift, contains('CancelSleepCheckIntent'));
      expect(widgetsSwift, contains('WakeUpSleepIntent'));
      expect(widgetsSwift, isNot(contains('ConfirmSleepCheckIntent')));
      expect(widgetsSwift, contains('DismissIslandAlertIntent'));
      expect(widgetsSwift, contains('.systemLarge'));
      expect(widgetsSwift, contains('dotaroNumericTransition'));

      final appDelegateSwift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(appDelegateSwift, contains('willPresent notification'));
      expect(appDelegateSwift, contains('presentNotificationOnDynamicIsland'));
      expect(appDelegateSwift, contains('safeDynamicIslandAlerts'));
      expect(appDelegateSwift, contains('DotaroDeepLinkReceived'));
      expect(appDelegateSwift, contains('onDeepLink'));

      final sceneDelegateSwift = File('ios/Runner/SceneDelegate.swift').readAsStringSync();
      expect(sceneDelegateSwift, contains('setPendingDeepLink'));
      expect(sceneDelegateSwift, contains('DotaroDeepLinkReceived'));

      final bundleSwift = File('ios/DotaroLiveActivity/DotaroLiveActivityWidget.swift').readAsStringSync();
      expect(bundleSwift, contains('gym_rest'));
      expect(bundleSwift, contains('figure.run'));
      expect(bundleSwift, contains('sleep_check'));
      expect(bundleSwift, contains('moon.zzz.fill'));
      expect(bundleSwift, contains('bell.badge.fill'));
      expect(bundleSwift, contains('DotaroFuelWidget()'));
      expect(bundleSwift, contains('DotaroVaultWidget()'));

      final siriSwift = File('ios/Runner/DotaroAppIntents.swift').readAsStringSync();
      expect(siriSwift, contains('LogWaterSiriIntent'));
      expect(siriSwift, contains('StartMorningRunSiriIntent'));
    });

    test('Atomic setFocusSoundscape persists volume & mode without muting when Pomodoro is paused', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.focusRunning, isFalse);
      await ctrl.setFocusSoundscape(
        FocusSoundscape.rain,
        previewNow: true,
        volume: 0.72,
      );
      expect(ctrl.focusSoundscape, FocusSoundscape.rain);
      expect(ctrl.settings.ambientVolume, closeTo(0.72, 0.001));

      await ctrl.setFocusSoundscape(
        FocusSoundscape.off,
        previewNow: true,
        volume: 0.0,
      );
      expect(ctrl.focusSoundscape, FocusSoundscape.off);
      expect(ctrl.settings.ambientVolume, closeTo(0.0, 0.001));
    });

    test('Security, lifecycle, GPS decimation, Siri routing & native engine hardening', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final los = ctrl.lifeOs;
      // 1. PIN strips from external backup JSON, preserves on restore, and auto-locks on app pause
      await los.updatePrefs(
        los.prefs.copyWith(pinCode: '2468', lockJournal: true, lockMoney: true),
      );
      expect(los.isJournalLocked, isTrue);
      expect(los.isMoneyLocked, isTrue);
      expect(los.verifyPin('2468', forJournal: true, forMoney: true), isTrue);
      expect(los.isJournalLocked, isFalse);
      expect(los.isMoneyLocked, isFalse);

      final exported = await ctrl.exportBackupJson();
      expect(exported, isNot(contains('2468')));

      // Pausing app immediately re-locks private Journal & Money tabs!
      await ctrl.onAppPaused();
      expect(los.isJournalLocked, isTrue);
      expect(los.isMoneyLocked, isTrue);

      // 2. Siri Start Morning Run navigates to Run GPS segment (1) and requires real GPS
      // (zero silent fake-GPS fallback when device Location Services are unavailable!)
      await los.applyNativeWidgetActions({'startMorningRun': true});
      expect(los.activeWorld, DotaroWorld.life);
      expect(los.activeSubtabFor(DotaroWorld.life), 'Fitness');
      expect(los.fitnessSegment, 1);
      expect(los.runActive, isFalse);
      expect(los.gpsStatusError, isNotNull);

      los.routeDeepLink('birthday');
      expect(los.activeWorld, DotaroWorld.vault);
      expect(los.activeSubtabFor(DotaroWorld.vault), 'Circle');
      los.routeDeepLink('hydration');
      expect(los.activeWorld, DotaroWorld.life);
      expect(los.activeSubtabFor(DotaroWorld.life), 'Fuel');
      los.routeDeepLink('sleep_watch');
      expect(los.activeSubtabFor(DotaroWorld.life), 'Rest');
      los.routeDeepLink('study');
      expect(los.activeWorld, DotaroWorld.focus);
      expect(los.activeSubtabFor(DotaroWorld.focus), 'Study');
      los.routeDeepLink('countdown');
      expect(los.activeWorld, DotaroWorld.plan);
      expect(los.activeSubtabFor(DotaroWorld.plan), 'Goals');

      // 3. Clear All stops active Focus & Run timers cleanly
      ctrl.toggleFocusStartPause();
      expect(ctrl.focusRunning, isTrue);
      await ctrl.clearAll();
      await los.clearAllUserData();
      expect(ctrl.focusRunning, isFalse);
      expect(los.runActive, isFalse);

      // 4. Native Swift & Kotlin audio/manifest hardening verification
      final ktAudio = File(
        'android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt',
      ).readAsStringSync();
      expect(ktAudio, contains('ambientGeneration'));
      expect(ktAudio, contains('onStreamStateChanged'));

      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('FOREGROUND_SERVICE_LOCATION'));

      final swiftAudio = File('ios/Runner/DotaroAudioEngine.swift').readAsStringSync();
      expect(swiftAudio, contains('MPRemoteCommandCenter'));
      expect(swiftAudio, contains('interruptionNotification'));
      expect(swiftAudio, contains('routeChangeNotification'));
      expect(swiftAudio, contains('AVAudioFormat'));

      final widgetsSwift = File(
        'ios/DotaroLiveActivity/DotaroHomeAndLockWidgets.swift',
      ).readAsStringSync();
      expect(widgetsSwift, contains('dotaro://fitness'));

      final liveWidgetSwift = File(
        'ios/DotaroLiveActivity/DotaroLiveActivityWidget.swift',
      ).readAsStringSync();
      expect(liveWidgetSwift, contains('isStaticAlertKind'));
      expect(liveWidgetSwift, contains('alertPillLabel'));
    });

    test('Dotaro v3.1 — zero demo UI, 1-button sleep wake, SideStore 6-day reminder, Song Resolver & native MP4/Lock Screen audio', () async {
      SharedPreferences.setMockInitialValues({});
      final los = LifeOsController();
      addTearDown(los.dispose);
      await los.initialize();

      // 1. Auto-Sleep + Morning Wake Review Card (-15m / +15m + 1-5 stars) + WakeUpSleepIntent action
      final start = DateTime.now().subtract(const Duration(hours: 7));
      await los.startSleepCheckIn(
        startedAt: start,
        startImmediatelyConfirmed: true,
      );
      expect(los.activeIdleSession, isNotNull);
      await los.applyNativeWidgetActions({'sleepCheckAction': 'wake_up'});
      expect(los.activeIdleSession, isNull);
      expect(los.recentAutoWakeEntry, isNotNull);
      final beforeHours = los.recentAutoWakeEntry!.hours;
      await los.adjustRecentAutoWakeMinutes(-15);
      expect(los.recentAutoWakeEntry!.hours, closeTo(beforeHours - 0.25, 0.02));
      await los.adjustRecentAutoWakeMinutes(30);
      expect(los.recentAutoWakeEntry!.hours, closeTo(beforeHours + 0.25, 0.02));
      await los.rateRecentAutoWake(5);
      expect(los.recentAutoWakeEntry, isNull);
      expect(los.sleepLogs.last.quality, 5);

      // 2. SideStore 6-Day Auto-Refresh Reminder
      await los.markSideStoreRefreshedNow();
      expect(los.prefs.sideStoreReminderEnabled, isTrue);
      final reminders = los.buildLifeOsReminders(now: DateTime.now());
      expect(reminders.any((r) => r.kind == 'sidestore'), isTrue);

      // 3. Direct stream song resolver passes through zero-latency MP3 streams
      final directLink = MediaLinkParser.buildModel(
        'https://ice1.somafm.com/groovesalad-128-mp3',
        customTitle: 'Groove Salad',
      );
      final resolved = await SongResolverService.resolveLink(directLink);
      expect(resolved.useInlineWebView, isFalse);
      expect(resolved.tracks.length, 1);
      expect(resolved.tracks.first.streamUrl, contains('somafm.com'));

      // 4. Native iOS & Android v3.1 engine checks (Lock Screen Media Card + AVAssetWriter MP4)
      final swiftAudio = File('ios/Runner/DotaroAudioEngine.swift').readAsStringSync();
      expect(swiftAudio, contains('MPMediaItemArtwork'));
      expect(swiftAudio, contains('changePlaybackPositionCommand'));
      expect(swiftAudio, contains('nextTrackCommand'));
      expect(swiftAudio, contains('notifyOthersOnDeactivation'));

      final swiftAppDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(swiftAppDelegate, contains('app.dotaro/media_export'));
      expect(swiftAppDelegate, contains('encodeFramesToMp4'));
      expect(swiftAppDelegate, contains('AVAssetWriter'));
      expect(swiftAppDelegate, contains('SIDESTORE'));

      final ktAudio = File(
        'android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt',
      ).readAsStringSync();
      expect(ktAudio, contains('MediaSession'));
      expect(ktAudio, contains('MediaStyle'));
      expect(ktAudio, contains('isPrepared'));
      expect(ktAudio, contains('AudioFocusRequest'));

      // 5. ZERO Demo/Test buttons AND ZERO GPS Auto-Pause left anywhere!
      for (final path in [
        'lib/screens/life_world_screen.dart',
        'lib/screens/settings_screen.dart',
        'lib/screens/today_screen.dart',
        'ios/DotaroLiveActivity/DotaroLiveActivityWidget.swift',
      ]) {
        final src = File(path).readAsStringSync();
        expect(src, isNot(contains('Demo Loop')), reason: '$path still has Demo Loop');
        expect(src, isNot(contains('DEMO LIVE')), reason: '$path still has DEMO LIVE');
        expect(src, isNot(contains('Test Check-In')), reason: '$path still has Test Check-In');
        expect(src, isNot(contains('Yes, Sleeping')), reason: '$path still has Yes, Sleeping');
        expect(src, isNot(contains('Clear sample data')), reason: '$path still has Clear sample data');
        expect(src, isNot(contains('Preview Dynamic Island')), reason: '$path still has Preview Dynamic Island');
        expect(src, isNot(contains('Auto-Pause')), reason: '$path still has Auto-Pause');
        expect(src, isNot(contains('AUTO-PAUSED')), reason: '$path still has AUTO-PAUSED');
      }

      // 6. Verify even H.264 dimensions (540x676) + YouTube live HLS support
      final shareSheet = File('lib/widgets/run_share_studio_sheet.dart').readAsStringSync();
      expect(shareSheet, contains('useNativeMp4 ? 676 : 526'));
      expect(shareSheet, contains('sharePositionOrigin'));
      expect(shareSheet, contains('_encodeGifIsolate'));
      final songResolver = File('lib/services/song_resolver_service.dart').readAsStringSync();
      expect(songResolver, contains('hls_url'));
    });

    test('QA Audit Full Hardening — Auto-Sleep no double-log/resurrection, 2-way Bill Sync, anti-farming Clay, Days 29-31, SideStore 60-slot protection, HIIT & full CRUD', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final los = ctrl.lifeOs;

      // 1A. Auto-Sleep Wake Up from Dynamic Island uses exact wake timestamp & NEVER double-logs!
      final bedtime = DateTime(2026, 12, 27, 23, 0);
      final wakeTapAt = DateTime(2026, 12, 28, 6, 30); // 7.5h sleep
      final appOpenedAt = DateTime(2026, 12, 28, 8, 0); // 1.5h later
      await los.onAppPaused(bedtime);
      final clayBeforeWake = los.clayDrops;
      await los.applyNativeWidgetActions({
        'sleepCheckAction': 'wake_up',
        'sleepCheckActionEpochMs': wakeTapAt.millisecondsSinceEpoch.toDouble(),
      });
      await los.reconcileIdleSessionOnResume(appOpenedAt);
      expect(los.sleepLogs.length, 1);
      expect(los.sleepLogs.first.autoDetected, isFalse);
      expect(los.sleepLogs.first.hours, closeTo(7.5, 0.05));
      expect(los.clayDrops, clayBeforeWake + 12); // Exactly ONE +12 Clay award!

      // 1B. Cancelled Sleep Check-In NEVER resurrects as fake sleep hours later
      // AND never re-spams the check-in when locking again later that night!
      await los.deleteSleepEntry(los.sleepLogs.first.dateKey);
      expect(los.sleepLogs, isEmpty);
      await los.onAppPaused(bedtime);
      await los.applyNativeWidgetActions({
        'sleepCheckAction': 'cancelled',
        'sleepCheckActionEpochMs':
            bedtime.add(const Duration(minutes: 5)).millisecondsSinceEpoch.toDouble(),
      });
      await los.onAppPaused(bedtime.add(const Duration(minutes: 20)));
      expect(los.activeIdleSession, isNull); // Respected "I'm Still Awake"!
      await los.reconcileIdleSessionOnResume(DateTime(2026, 12, 28, 4, 0));
      expect(los.sleepLogs, isEmpty);

      // 2. Two-Way Synced Bill Deadline: completing from Today marks Vault bill paid & logs expense!
      final linkedDeadline = TempoItemModel(
        id: 'bill-deadline-1',
        type: ItemType.deadline,
        title: 'Pay Rent (\$1200)',
        dueAt: DateTime(2026, 12, 30, 18, 0),
        priority: ItemPriority.high,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.monthly),
        updatedAt: DateTime(2026, 12, 27),
      );
      await ctrl.saveItem(linkedDeadline);
      await los.addBillDeadline(
        title: 'Rent',
        amount: 1200,
        dueDate: DateTime(2026, 12, 30, 18, 0),
        recurringMonthly: true,
        linkedDeadlineId: linkedDeadline.id,
      );
      await ctrl.setItemDoneExplicit(linkedDeadline, done: true);
      expect(los.expenses.length, 1);
      expect(los.expenses.first.amount, 1200);
      expect(los.bills.first.dueDate.month, 1); // Rolled to Jan!
      expect(los.bills.first.dueDate.year, 2027);

      // 3. Anti-Farming Clay Drops across Journal, Sleep, Milestones, Care, Jars, Circle & Weekly Review!
      final clay0 = los.clayDrops;
      await los.logJournal(mood: MoodLevel.calm, reflection: 'First');
      await los.logJournal(mood: MoodLevel.radiant, reflection: 'Edit 1');
      await los.logJournal(mood: MoodLevel.steady, reflection: 'Edit 2');
      expect(los.clayDrops, clay0 + 10); // Awarded ONCE!

      final clay1 = los.clayDrops;
      await los.logSleep(hours: 7.0, quality: 4);
      await los.logSleep(hours: 7.5, quality: 5);
      expect(los.clayDrops, clay1 + 8); // Awarded ONCE!

      await los.addGoal(
        title: 'Ship v3',
        pillar: LifePillar.work,
        milestoneTitles: const ['QA Clean'],
      );
      final g = los.goals.first;
      final m = g.milestones.first;
      final clay2 = los.clayDrops;
      await los.toggleGoalMilestone(g.id, m.id); // done (+10)
      await los.toggleGoalMilestone(g.id, m.id); // undone
      await los.toggleGoalMilestone(g.id, m.id); // done again (+0!)
      expect(los.clayDrops, clay2 + 10);

      await los.addCareItem('Creatine', isMorning: true);
      final careId = los.careItems.first.id;
      final clay3 = los.clayDrops;
      await los.toggleCareItem(careId);
      await los.toggleCareItem(careId);
      await los.toggleCareItem(careId);
      expect(los.clayDrops, clay3 + 4);

      await los.addSavingsJar('Camera', 1000);
      final jarId = los.savingsJars.first.id;
      final clay4 = los.clayDrops;
      await los.topUpSavingsJar(jarId, 50);
      await los.topUpSavingsJar(jarId, -50);
      await los.topUpSavingsJar(jarId, 50);
      expect(los.clayDrops, clay4 + 6);

      await los.addCirclePerson(name: 'Sora', month: 2, day: 29, giftIdeas: 'Tea');
      await los.addCirclePerson(name: 'Ren', month: 1, day: 31);
      expect(los.circlePeople[0].birthdayDay, 29);
      expect(los.circlePeople[1].birthdayDay, 31);
      expect(los.circlePeople[0].daysUntilBirthday(DateTime(2026, 2, 1)), 27);
      final clay5 = los.clayDrops;
      await los.markCaughtUp(los.circlePeople[0].id);
      await los.markCaughtUp(los.circlePeople[0].id);
      expect(los.clayDrops, clay5 + 8);

      final clay6 = los.clayDrops;
      await los.markWeeklyReviewDone();
      await los.markWeeklyReviewDone();
      expect(los.clayDrops, clay6 + 30);

      // 4. Subscriptions support billing day 31 safely across shorter months
      await los.addSubscription(name: 'Cloud', amount: 9.99, billingDay: 31);
      expect(los.subscriptions.first.billingDay, 31);
      expect(
        los.subscriptions.first.daysUntilRenewal(DateTime(2026, 2, 1)),
        27, // Feb 28 in 2026
      );

      // 5. SideStore 6-Day reminder NEVER evicted by 60-slot cap!
      final now = DateTime(2026, 12, 27, 8, 0);
      final flood = List.generate(
        80,
        (i) => PlannedReminder(
          id: 'flood_$i',
          itemId: 'item_$i',
          notificationId: 1000 + i,
          fireAt: now.add(Duration(hours: i + 1)),
          kind: 'schedule',
          title: 'Flood $i',
          body: 'Test',
          urgent: false,
        ),
      );
      final sideStoreAlert = PlannedReminder(
        id: 'life_sidestore_test',
        itemId: 'today:flow',
        notificationId: 99991,
        fireAt: now.add(const Duration(days: 6)),
        kind: 'sidestore',
        title: 'Refresh Dotaro in SideStore Today',
        body: 'Day 6 of 7',
        urgent: true,
      );
      final capped = NotificationService.planUpcomingReminders(
        items: const [],
        settings: const AppSettings(
          morningSummaryEnabled: false,
          eveningSummaryEnabled: false,
        ),
        extraReminders: [...flood, sideStoreAlert],
        now: now,
      );
      expect(capped.length, NotificationService.maxPendingSlots);
      expect(capped.any((r) => r.kind == 'sidestore'), isTrue);

      // 6. Customize Your OS snaps off a hidden active subtab cleanly
      los.navigateTo(DotaroWorld.vault, subtab: 'Tools');
      expect(los.activeSubtabFor(DotaroWorld.vault), 'Tools');
      await los.toggleSubtabHidden(DotaroWorld.vault, 'Tools');
      expect(los.activeSubtabFor(DotaroWorld.vault), 'Notes');

      // 7. Controller-owned HIIT timer + full CRUD mutations
      los.setHiitPreset(workSec: 20, restSec: 10, rounds: 4);
      los.toggleHiit();
      expect(los.hiitRunning, isTrue);
      expect(los.hiitActive, isTrue);
      los.resetHiit();
      expect(los.hiitActive, isFalse);

      await los.addNote(title: 'Pack', body: 'Initial');
      await los.updateNote(los.notes.first.copyWith(title: 'Pack Updated'));
      expect(los.notes.first.title, 'Pack Updated');
      await los.deleteSavingsJar(jarId);
      expect(los.savingsJars, isEmpty);
      await los.addShelfItem(title: 'Dune', category: ShelfCategory.book, total: 500);
      await los.deleteShelfItem(los.shelfItems.first.id);
      expect(los.shelfItems, isEmpty);
      await los.deleteCirclePerson(los.circlePeople.first.id);
      expect(los.circlePeople.length, 1);
      await los.addPersonalReward('Matcha', 40);
      await los.deletePersonalReward(los.personalRewards.first.id);
      expect(los.personalRewards, isEmpty);
      await los.addGratitude('Sunlight');
      await los.deleteGratitude(los.gratitudeJar.first.id);
      expect(los.gratitudeJar, isEmpty);
      await los.deleteCareItem(careId);
      expect(los.careItems, isEmpty);

      // 8. Native iOS & Android v3.1 QA audit checks
      final storeSwift =
          File('ios/DotaroLiveActivity/DotaroSharedStore.swift').readAsStringSync();
      expect(storeSwift, contains('drainSleepCheckActionTimestampMs'));
      final liveSwift = File(
        'ios/DotaroLiveActivity/DotaroLiveActivityWidget.swift',
      ).readAsStringSync();
      expect(liveSwift, contains('"sidestore"'));
      expect(liveSwift, contains('"hiit"'));
      final mainKt = File(
        'android/app/src/main/kotlin/app/tempo/tempo/MainActivity.kt',
      ).readAsStringSync();
      expect(mainKt, contains('onNewIntent'));
      expect(mainKt, contains('onDeepLink'));
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:scheme="dotaro"'));
      expect(manifest, contains('FOREGROUND_SERVICE_MEDIA_PLAYBACK'));
      expect(manifest, contains('.DotaroMediaService'));
    });

    test('Dotaro v3.1 full-codebase audit regressions: Spotify short links, recurring/bill Undo, Auto-Fit, native guards', () async {
      // 1. Spotify mobile short links parse as Spotify (not direct audio) so redirect resolver executes
      final shortSp = MediaLinkParser.parse('https://spotify.link/abc123XYZ');
      expect(shortSp.platform, FocusMediaPlatform.spotify);
      expect(shortSp.isDirectAudio, isFalse);
      final spotiFi = MediaLinkParser.parse('https://spoti.fi/3XyZ12');
      expect(spotiFi.platform, FocusMediaPlatform.spotify);
      expect(spotiFi.isDirectAudio, isFalse);

      // 2. Unified toggleItemDoneWithUndo restores BOTH recurring deadline dueAt AND 2-way linked Vault bill + auto-expense!
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);

      final due = DateTime(2026, 12, 28, 18, 0);
      final dl = TempoItemModel(
        id: 'bill-dl-1',
        type: ItemType.deadline,
        title: 'Pay Fiber Wi-Fi',
        dueAt: due,
        repeatRule: const RepeatRule(frequency: RepeatFrequency.monthly),
        updatedAt: due,
      );
      await ctrl.saveItem(dl);
      await ctrl.lifeOs.addBillDeadline(
        title: 'Fiber Wi-Fi',
        amount: 55,
        dueDate: due,
        recurringMonthly: true,
        linkedDeadlineId: dl.id,
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.lifeOs.expenses, isEmpty);
      final undo = await ctrl.toggleItemDoneWithUndo(dl, day: due);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Deadline rolled to Jan 28 AND bill rolled + expense logged
      final rolledDl = (await db.getAllItems()).firstWhere((i) => i.id == dl.id);
      expect(rolledDl.dueAt!.month, 1);
      expect(ctrl.lifeOs.expenses.length, 1);
      expect(ctrl.lifeOs.bills.first.dueDate.month, 1);

      // Undo must restore original Dec 28 deadline, original Dec 28 bill, AND remove auto-logged expense!
      await undo();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final restoredDl = (await db.getAllItems()).firstWhere((i) => i.id == dl.id);
      expect(restoredDl.dueAt, due);
      expect(ctrl.lifeOs.expenses, isEmpty);
      expect(ctrl.lifeOs.bills.first.dueDate, due);

      // 3. Auto-Fit Today avoids colliding with a repeating schedule anchored on an earlier day!
      final clock = DateTime(2026, 12, 28, 10, 0);
      final recurringMeeting = TempoItemModel(
        id: 'rep-meet',
        type: ItemType.schedule,
        title: 'Daily Standup',
        startAt: DateTime(2026, 12, 20, 10, 0), // Anchored 8 days ago!
        endAt: DateTime(2026, 12, 20, 11, 0),
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: clock,
      );
      final missedTask = TempoItemModel(
        id: 'late-oneoff',
        type: ItemType.schedule,
        title: 'Design Critique',
        startAt: DateTime(2026, 12, 28, 8, 0),
        endAt: DateTime(2026, 12, 28, 9, 0),
        updatedAt: clock,
      );
      await db.upsertItemsBatch([recurringMeeting, missedTask]);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final movedOrig = await ctrl.autoFitTodaySchedules(now: clock);
      expect(movedOrig.length, 1);
      final reflowed =
          (await db.getAllItems()).firstWhere((i) => i.id == 'late-oneoff');
      // Must be scheduled AFTER 11:00 standup (11:10), NOT colliding at 10:00!
      expect(reflowed.startAt!.isAfter(DateTime(2026, 12, 28, 10, 59)), isTrue);

      // 4. Native iOS & Android audio/LiveActivity/CI safeguards verified in source
      final iosAudio =
          File('ios/Runner/DotaroAudioEngine.swift').readAsStringSync();
      expect(iosAudio, contains('forcePrimaryMusic: true'));
      final appDel = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(appDel, contains('case "endKinds":'));
      final androidAudio = File(
        'android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt',
      ).readAsStringSync();
      expect(androidAudio, contains('resumeOnAudioFocusGain'));
      expect(androidAudio, contains('DotaroMediaService.syncForeground'));
      expect(
        File('android/app/src/main/kotlin/app/tempo/tempo/DotaroMediaService.kt')
            .existsSync(),
        isTrue,
      );
      final scanDart =
          File('lib/screens/timetable_scan_screen.dart').readAsStringSync();
      expect(scanDart, isNot(contains('Linear Algebra')));
      final ciYml = File('.github/workflows/ci.yml').readAsStringSync();
      expect(ciYml, contains('runs-on: macos-15'));
      expect(ciYml, isNot(contains('branches: [ main')));
    });

    test('QA Audit Round 2 — Android Back, PIN unlock guard, past-21:00 parser, timesPerWeek longestStreak, Blueprint undo & delete guards', () async {
      // 1. QuickAddParser after 21:00 must NEVER schedule backwards in the past!
      final lateNight = DateTime(2026, 12, 28, 22, 15);
      final parsedLate = QuickAddParser.parse('Call Mom today', now: lateNight);
      expect(parsedLate.startAt, isNotNull);
      expect(parsedLate.startAt!.isAfter(lateNight), isTrue);
      expect(parsedLate.startAt!.hour, 22);
      expect(parsedLate.startAt!.minute, 45);

      final almostMidnight = DateTime(2026, 12, 28, 23, 45);
      final parsedCap = QuickAddParser.parse('Stretch today', now: almostMidnight);
      expect(parsedCap.startAt, isNotNull);
      expect(parsedCap.startAt!.day, 28);
      expect(parsedCap.startAt!.hour, 23);
      expect(parsedCap.startAt!.minute, 55);

      // 2. StreakEngine tracks true historical longestStreak for timesPerWeek routines!
      final now = DateTime(2026, 12, 28, 12, 0); // Monday
      final routine = TempoItemModel(
        id: 'weekly-gym',
        type: ItemType.routine,
        title: 'Gym 2x/week',
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.timesPerWeek,
          timesPerWeek: 2,
        ),
        updatedAt: now,
      );
      // Completed 2x/week in week -3 (Dec 7 & Dec 9) and week -2 (Dec 14 & Dec 16), missed week -1!
      final completions = [
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 14),
        DateTime(2026, 12, 16),
      ]
          .map(
            (d) => CompletionRecord(
              id: 'weekly-gym_${RepeatEngine.dateKey(d)}',
              itemId: 'weekly-gym',
              dateKey: RepeatEngine.dateKey(d),
              state: CompletionState.done,
              completedAt: d,
              updatedAt: d,
            ),
          )
          .toList();
      final streak = StreakEngine.computeRoutineStreak(
        routine: routine,
        completions: completions,
        today: now,
      );
      expect(streak.currentStreak, 0);
      expect(streak.longestStreak, 2);

      // 3. applyDayBlueprintWithIds returns created IDs so 1-tap Undo removes them cleanly
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ctrl = TempoController(db: db);
      addTearDown(ctrl.dispose);
      await ctrl.initialize(seedIfEmpty: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final bp = ctrl.lifeOs.blueprints.first;
      final createdIds = await ctrl.applyDayBlueprintWithIds(bp, day: now);
      expect(createdIds.length, bp.blocks.length);
      expect((await db.getAllItems()).where((i) => !i.isDeleted).length, bp.blocks.length);
      for (final id in createdIds) {
        await ctrl.deleteItem(id);
      }
      expect((await db.getAllItems()).where((i) => !i.isDeleted), isEmpty);

      // 4. Source-level hardening assertions for Android Back, PIN lock, UI overflows & guards
      final mainDart = File('lib/main.dart').readAsStringSync();
      expect(mainDart, contains('if (!kIsWeb) return widget.child;'));

      final settingsDart = File('lib/screens/settings_screen.dart').readAsStringSync();
      expect(settingsDart, contains('_verifyCurrentPinToUnlockSetting'));
      expect(settingsDart, contains('Change morning time'));
      expect(settingsDart, contains('Change evening time'));
      expect(settingsDart, contains('if (ctx.mounted)'));

      final focusDart = File('lib/screens/focus_screen.dart').readAsStringSync();
      expect(focusDart, contains('_buildStreamVolumeSlider'));
      expect(focusDart, contains('_audio.activeStation != null'));

      final planDart = File('lib/screens/plan_world_screen.dart').readAsStringSync();
      expect(planDart, contains('applyDayBlueprintWithIds'));
      expect(planDart, isNot(contains('items.take(5)')));
      expect(planDart, contains('confirmDotaroDelete'));

      final lifeDart = File('lib/screens/life_world_screen.dart').readAsStringSync();
      expect(lifeDart, contains('confirmDotaroDelete'));
      expect(lifeDart, contains('Discard active session?'));

      final vaultDart = File('lib/screens/vault_world_screen.dart').readAsStringSync();
      expect(vaultDart, contains('confirmDotaroDelete'));

      final sharedDart = File('lib/widgets/life_os_shared.dart').readAsStringSync();
      expect(sharedDart, contains('Future<bool> confirmDotaroDelete'));
      expect(sharedDart, contains('ItemDetailScreen('));

      final mediaStub = File('lib/widgets/media_embed_stub.dart').readAsStringSync();
      expect(mediaStub, contains('onWebResourceError'));
    });

    test('QA Audit Round 3 — Auto-Sleep Night 2+ pre-midnight, ICS nthWeekday, pace rounding & native Swift/Kotlin/Dart hardening', () async {
      // 1. Auto-Sleep Night 2+ pre-midnight bug fix:
      // Mon 07:00 wake logs Mon sleep -> Mon 07:15 lock must NOT re-arm -> Mon 23:00 lock MUST arm!
      SharedPreferences.setMockInitialValues({});
      final los = LifeOsController();
      addTearDown(los.dispose);
      await los.initialize();

      final night1Start = DateTime(2026, 12, 27, 23, 0);
      await los.onAppPaused(night1Start);
      expect(los.activeIdleSession, isNotNull);

      final monMorningWake = DateTime(2026, 12, 28, 7, 0);
      await los.reconcileIdleSessionOnResume(monMorningWake);
      expect(los.activeIdleSession, isNull);
      expect(los.sleepLogs.length, 1);
      expect(los.sleepLogs.first.dateKey, '2026-12-28');

      // Locking 15 min after waking (07:15, post-midnight half) must NOT falsely re-arm!
      await los.onAppPaused(DateTime(2026, 12, 28, 7, 15));
      expect(los.activeIdleSession, isNull);

      // Locking that same evening at 23:00 (pre-midnight half of Night 2) MUST arm!
      await los.onAppPaused(DateTime(2026, 12, 28, 23, 0));
      expect(los.activeIdleSession, isNotNull);
      expect(los.activeIdleSession!.autoArmed, isTrue);

      // Next morning Tue 07:00 logs Night 2 under 2026-12-29 cleanly!
      await los.reconcileIdleSessionOnResume(DateTime(2026, 12, 29, 7, 0));
      expect(los.sleepLogs.length, 2);
      expect(los.sleepLogs.last.dateKey, '2026-12-29');

      // 2. ICS nthWeekday round-trip preserves nthWeek & RepeatFrequency.nthWeekday
      final nthItem = TempoItemModel(
        id: 'nth-1',
        type: ItemType.schedule,
        title: 'Monthly Ceramic Club',
        startAt: DateTime(2026, 12, 8, 18, 0),
        endAt: DateTime(2026, 12, 8, 19, 30),
        repeatRule: const RepeatRule(
          frequency: RepeatFrequency.nthWeekday,
          weekdays: [DateTime.tuesday],
          nthWeek: 2,
        ),
        updatedAt: DateTime(2026, 12, 1),
      );
      final ics = IcsService.exportToIcs([nthItem]);
      expect(ics, contains('BYDAY=2TU'));
      final imported = IcsService.importFromIcs(ics);
      expect(imported.length, 1);
      expect(imported.first.repeatRule.frequency, RepeatFrequency.nthWeekday);
      expect(imported.first.repeatRule.nthWeek, 2);
      expect(imported.first.repeatRule.weekdays, [DateTime.tuesday]);

      // 3. Pace rounding exact to nearest second (no 5:59 bias on 5.995)
      expect(RunRouteService.formatPace(5.995), '6:00');

      // 4. Native Swift, Kotlin & Dart deep-audit hardening assertions
      final appDel = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(appDel, contains('autoreleasepool'));
      expect(appDel, contains('enqueueActivityWork'));
      expect(appDel, contains('FlutterMethodNotImplemented'));

      final iosAudio = File('ios/Runner/DotaroAudioEngine.swift').readAsStringSync();
      expect(iosAudio, contains('onStreamStateChanged?("stopped")'));
      expect(iosAudio, contains('loadBundledDotaroLogo'));

      final iosWidgets = File('ios/DotaroLiveActivity/DotaroHomeAndLockWidgets.swift').readAsStringSync();
      expect(iosWidgets, contains('activity.content.state.kind == "sleep_check"'));
      expect(iosWidgets, contains('alertKinds.contains(activity.content.state.kind)'));

      final ktAudio = File('android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt').readAsStringSync();
      expect(ktAudio, contains('onStreamStateChanged?.invoke("stopped")'));
      expect(ktAudio, contains('requirePlaying: Boolean = false'));
      expect(ktAudio, contains('if (!isPrepared || mediaPlayer == null) return null'));

      final ktMediaSvc = File('android/app/src/main/kotlin/app/tempo/tempo/DotaroMediaService.kt').readAsStringSync();
      expect(ktMediaSvc, contains('requirePlaying = true'));

      final ktMain = File('android/app/src/main/kotlin/app/tempo/tempo/MainActivity.kt').readAsStringSync();
      expect(ktMain, contains('coldStart: Boolean'));
      expect(ktMain, contains('MethodChannel.Result'));

      final audioSvc = File('lib/services/focus_audio_service.dart').readAsStringSync();
      expect(audioSvc, contains("state == 'stopped'"));

      final songRes = File('lib/services/song_resolver_service.dart').readAsStringSync();
      expect(songRes, contains('Uri.encodeComponent(uri.toString())'));
      expect(songRes, contains('_searchYoutubeInnertube'));

      final mainDart = File('lib/main.dart').readAsStringSync();
      expect(mainDart, contains('await notif.syncReminders('));
    });

    test('Dotaro v3.1 Tier 1 + Tier 3 audio server config, backup safety, YouTube IDs & WebView hardening', () {
      // 1. AudioServerConfig normalizes URLs & Bearer auth headers cleanly
      const emptyCfg = AudioServerConfig();
      expect(emptyCfg.isConfigured, isFalse);
      expect(emptyCfg.authHeader, isNull);

      const bareHost = AudioServerConfig(
        url: '  dotaro-audio.example.com///  ',
        token: ' secret-tok ',
      );
      expect(bareHost.isConfigured, isTrue);
      expect(bareHost.normalizedBaseUrl, 'https://dotaro-audio.example.com');
      expect(bareHost.authHeader, 'Bearer secret-tok');

      const tailscaleHttp = AudioServerConfig(
        url: 'http://100.64.0.12:8787/',
        token: '',
      );
      expect(tailscaleHttp.normalizedBaseUrl, 'http://100.64.0.12:8787');
      expect(tailscaleHttp.authHeader, isNull);

      // 2. AppSettings persists audioServerUrl/Token locally, but STRIPS them from safe backups!
      const s = AppSettings(
        audioServerUrl: 'https://my-private-server.example.com',
        audioServerToken: 'super-secret-token',
      );
      expect(s.hasAudioServerConfig, isTrue);
      final safe = s.toSafeBackupJson();
      expect(safe.containsKey('audioServerUrl'), isFalse);
      expect(safe.containsKey('audioServerToken'), isFalse);

      final roundTrip = AppSettings.fromJson(s.toJson());
      expect(roundTrip.audioServerUrl, 'https://my-private-server.example.com');
      expect(roundTrip.audioServerToken, 'super-secret-token');

      // 3. YouTube video ID extraction across every real link format
      expect(
        SongResolverService.extractYoutubeVideoId('https://www.youtube.com/watch?v=kJQP7kiw5Fk&list=PL123'),
        'kJQP7kiw5Fk',
      );
      expect(
        SongResolverService.extractYoutubeVideoId('https://youtu.be/fHI8X4OXluQ?si=abc'),
        'fHI8X4OXluQ',
      );
      expect(
        SongResolverService.extractYoutubeVideoId('https://music.youtube.com/watch?v=4NRXx6U8ABQ'),
        '4NRXx6U8ABQ',
      );
      expect(
        SongResolverService.extractYoutubeVideoId('https://www.youtube.com/shorts/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
      expect(
        SongResolverService.extractYoutubeVideoId('https://www.youtube.com/playlist?list=PL123456'),
        isNull,
      );

      // 4. WebView Referer/origin Error 153 fix + JS channel + app-scheme guard + native authHeader
      final embedStub = File('lib/widgets/media_embed_stub.dart').readAsStringSync();
      expect(embedStub, contains("baseUrl: 'https://www.youtube.com'"));
      expect(embedStub, contains('strict-origin-when-cross-origin'));
      expect(embedStub, contains("'DotaroPlayer'"));
      expect(embedStub, contains('https://m.youtube.com/watch?v='));
      expect(embedStub, contains('NavigationDecision.prevent'));

      final iosAudio = File('ios/Runner/DotaroAudioEngine.swift').readAsStringSync();
      expect(iosAudio, contains('headers["Authorization"] = auth'));

      final ktAudio = File('android/app/src/main/kotlin/app/tempo/tempo/DotaroAudioEngine.kt').readAsStringSync();
      expect(ktAudio, contains('headers["Authorization"] = authHeader'));

      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('NSAllowsArbitraryLoads'));
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:usesCleartextTraffic="true"'));
    });
  });
}
