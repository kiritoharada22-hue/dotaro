import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tempo/data/app_database.dart';
import 'package:tempo/domain/life_os_models.dart';
import 'package:tempo/domain/models.dart';
import 'package:tempo/screens/add_edit_sheet.dart';
import 'package:tempo/screens/advanced_sync_screen.dart';
import 'package:tempo/screens/evening_shutdown_sheet.dart';
import 'package:tempo/screens/focus_world_screen.dart';
import 'package:tempo/screens/item_detail_screen.dart';
import 'package:tempo/screens/life_world_screen.dart';
import 'package:tempo/screens/mind_world_screen.dart';
import 'package:tempo/screens/morning_plan_screen.dart';
import 'package:tempo/screens/plan_world_screen.dart';
import 'package:tempo/screens/settings_screen.dart';
import 'package:tempo/screens/timetable_scan_screen.dart';
import 'package:tempo/screens/today_world_screen.dart';
import 'package:tempo/screens/vault_world_screen.dart';
import 'package:tempo/screens/weekly_rhythm_screen.dart';
import 'package:tempo/screens/widget_studio_screen.dart';
import 'package:tempo/state/tempo_controller.dart';
import 'package:tempo/theme/tempo_theme.dart';
import 'package:tempo/widgets/life_os_shared.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<TempoController> buildSeededController() async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final ctrl = TempoController(db: db);
    await ctrl.initialize(seedIfEmpty: false);

    final now = DateTime.now();
    // Populate realistic user data across every world to stress-test full layouts
    await ctrl.saveItem(
      TempoItemModel(
        id: 'smoke-sched',
        type: ItemType.schedule,
        title: 'Product Design Review & Architecture Sync',
        startAt: DateTime(now.year, now.month, now.day, 10, 0),
        endAt: DateTime(now.year, now.month, now.day, 11, 0),
        priority: ItemPriority.high,
        updatedAt: now,
      ),
    );
    await ctrl.saveItem(
      TempoItemModel(
        id: 'smoke-dead',
        type: ItemType.deadline,
        title: 'Submit Final Thesis Manuscript',
        dueAt: now.add(const Duration(hours: 6)),
        priority: ItemPriority.urgent,
        updatedAt: now,
      ),
    );
    await ctrl.saveItem(
      TempoItemModel(
        id: 'smoke-rout',
        type: ItemType.routine,
        title: 'Morning Mobility & Stretch',
        repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
        updatedAt: now,
      ),
    );
    await ctrl.captureInboxThought('Pick up fresh matcha powder');

    final los = ctrl.lifeOs;
    await los.logDrink(name: 'Water', ml: 500);
    await los.logProtein(label: 'Greek Yogurt Bowl', grams: 28, calories: 320);
    await los.addCleanStreak('No Late Doomscrolling');
    await los.logSleep(hours: 7.5, quality: 4);
    await los.addCareItem('Vitamin D3 2000 IU', isMorning: true);
    await los.addCustomIdleTracker(
      name: 'Power Nap',
      promptQuestion: 'Still napping?',
      confirmGraceMinutes: 5,
    );
    await los.logExpense(title: 'Matcha Latte', amount: 6.5, category: 'Coffee');
    await los.addBillDeadline(
      title: 'Fiber Internet',
      amount: 45,
      dueDate: now.add(const Duration(days: 3)),
      category: 'Internet',
    );
    await los.addSavingsJar('Kyoto Trip', 1500);
    await los.addSubscription(name: 'iCloud+', amount: 3, billingDay: 15);
    await los.addShelfItem(
      title: 'Atomic Habits',
      category: ShelfCategory.book,
      total: 320,
    );
    await los.addCirclePerson(
      name: 'Maya',
      month: now.month,
      day: now.day,
      giftIdeas: 'Ceramic Mug',
    );
    await los.addGratitude('Sunny morning walk');
    await los.addGoal(
      title: 'Run Half Marathon',
      pillar: LifePillar.health,
      milestoneTitles: const ['Run 10k', 'Run 15k'],
    );
    await los.addCountdown(
      title: 'Graduation Day',
      targetDate: now.add(const Duration(days: 42)),
    );
    await los.addFlashcard(deck: 'Japanese', front: '水', back: 'Water');
    await los.addNote(title: 'Packing List', body: 'Passport\nCharger');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return ctrl;
  }

  Future<List<String>> pumpWorldAtWidth(
    WidgetTester tester,
    Widget child,
    double width,
    String label,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final prevHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };
    try {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MaterialApp(
          theme: TempoTheme.build(TempoThemePreset.candySky, Brightness.light),
          home: Scaffold(body: child),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));
    } finally {
      FlutterError.onError = prevHandler;
    }

    final realErrors = errors.where((e) {
      final msg = e.exceptionAsString();
      if (msg.contains('google_fonts') || msg.contains('Unable to load asset')) {
        return false;
      }
      return true;
    }).map((e) {
      final full = e.toString();
      final locMatch = RegExp(r'file:///[^\s\)]+').firstMatch(full);
      final loc = locMatch != null ? ' @ ${locMatch.group(0)}' : '';
      return '[$label @ ${width.toInt()}px] ${e.exceptionAsString()}$loc';
    }).toList();
    return realErrors;
  }

  testWidgets('All 6 Worlds + Subtabs + Settings + Widget Studio render cleanly at 320px & 390px with ZERO overflow', (tester) async {
    late TempoController ctrl;
    await tester.runAsync(() async {
      ctrl = await buildSeededController();
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        ctrl.dispose();
        await ctrl.db.close();
      });
    });

    final los = ctrl.lifeOs;
    final allFailures = <String>[];

    Future<void> check(Widget w, double width, String label) async {
      allFailures.addAll(await pumpWorldAtWidth(tester, w, width, label));
    }

    for (final width in [320.0, 390.0]) {
      // 1. Today World (Flow, Inbox)
      for (final sub in ['Flow', 'Inbox']) {
        los.setSubtab(DotaroWorld.today, sub);
        await check(TodayWorldScreen(controller: ctrl), width, 'Today/$sub');
      }

      // 2. Plan World (Calendar, Matrix, Goals, Library)
      for (final sub in ['Calendar', 'Matrix', 'Goals', 'Library']) {
        los.setSubtab(DotaroWorld.plan, sub);
        await check(PlanWorldScreen(controller: ctrl), width, 'Plan/$sub');
      }

      // 3. Focus World (Timer, Audio, Rituals, Study, Desk)
      for (final sub in ['Timer', 'Audio', 'Rituals', 'Study', 'Desk']) {
        los.setSubtab(DotaroWorld.focus, sub);
        await check(FocusWorldScreen(controller: ctrl), width, 'Focus/$sub');
      }

      // 4. Life World (Fitness/Gym, Fuel, Rhythm, Rest)
      los.setFitnessSegment(0);
      for (final sub in ['Fitness', 'Fuel', 'Rhythm', 'Rest']) {
        los.setSubtab(DotaroWorld.life, sub);
        await check(LifeWorldScreen(controller: ctrl), width, 'Life/$sub');
      }

      // 5. Mind World (Journal, Calm, Kiln)
      for (final sub in ['Journal', 'Calm', 'Kiln']) {
        los.setSubtab(DotaroWorld.mind, sub);
        await check(MindWorldScreen(controller: ctrl), width, 'Mind/$sub');
      }

      // 6. Vault World (Notes, Money, Shelf, Circle, Tools)
      for (final sub in ['Notes', 'Money', 'Shelf', 'Circle', 'Tools']) {
        los.setSubtab(DotaroWorld.vault, sub);
        await check(VaultWorldScreen(controller: ctrl), width, 'Vault/$sub');
      }

      // 7. Settings, Widget Studio, Detail, Rituals & Secondary Screens
      await check(SettingsScreen(controller: ctrl), width, 'Settings');
      await check(WidgetStudioScreen(controller: ctrl), width, 'WidgetStudio');
      await check(AllToolsBentoSheet(controller: ctrl), width, 'AllToolsBentoSheet');
      await check(CeramicPinGate(title: 'Journal', onUnlock: (_) => true), width, 'CeramicPinGate');
      await check(AddEditItemSheet(controller: ctrl), width, 'AddEditItemSheet');
      await check(ItemDetailScreen(controller: ctrl, itemId: 'smoke-sched'), width, 'ItemDetailScreen');
      await check(WeeklyRhythmScreen(controller: ctrl), width, 'WeeklyRhythmScreen');
      await check(MorningPlanScreen(controller: ctrl), width, 'MorningPlanScreen');
      await check(EveningShutdownScreen(controller: ctrl), width, 'EveningShutdownScreen');
      await check(SundayWeeklyReviewSheet(controller: ctrl), width, 'SundayWeeklyReviewSheet');
      await check(TimetableScanScreen(controller: ctrl), width, 'TimetableScanScreen');
      await check(AdvancedSyncScreen(controller: ctrl), width, 'AdvancedSyncScreen');
    }

    // Clear widget tree cleanly before tearDown
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();

    expect(
      allFailures,
      isEmpty,
      reason: 'Found ${allFailures.length} layout/render errors:\n${allFailures.join('\n')}',
    );
  });
}
