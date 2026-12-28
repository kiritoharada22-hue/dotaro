import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../domain/life_os_models.dart';
import '../domain/repeat_engine.dart';
import '../services/live_activity_service.dart';
import '../services/notification_service.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';

/// Unified offline-first controller for all Dotaro v3.0 Life OS modules:
/// Plan (Blueprints, Goals, Countdowns, Custom Tags), Focus (Chained Rituals,
/// Flashcards, Multi-Layer Sound Mixer), Life (Gym Studio, Strava GPS Run +
/// Smart Route Recommender, Hydration/Caffeine/Protein, Sleep, Care, Clean
/// Streaks), Mind (Mood Journal, Year in Beads, Gratitude Jar, Kiln Sanctuary),
/// and Vault (Notes, Money/Jars/Subscriptions, Shelf + Reading Timer, Circle).
class LifeOsController extends ChangeNotifier {
  static const String _storageKey = 'dotaro_life_os_v3_state';
  static const _uuid = Uuid();

  bool _initialized = false;
  bool get initialized => _initialized;

  // Navigation state shared across all worlds so Glance Strip deep-links work
  // Dedicated notifiers avoid rebuilding the entire 6-world shell on 1s timer ticks!
  final ValueNotifier<DotaroWorld> activeWorldNotifier =
      ValueNotifier<DotaroWorld>(DotaroWorld.today);
  final ValueNotifier<int> liveTickNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> livingSkyNotifier = ValueNotifier<bool>(true);

  DotaroWorld get activeWorld => activeWorldNotifier.value;

  final Map<DotaroWorld, String> _activeSubtabs = {
    DotaroWorld.today: 'Flow',
    DotaroWorld.plan: 'Calendar',
    DotaroWorld.focus: 'Timer',
    DotaroWorld.life: 'Fitness',
    DotaroWorld.mind: 'Journal',
    DotaroWorld.vault: 'Notes',
  };

  static const Map<DotaroWorld, List<String>> worldSubtabs = {
    DotaroWorld.today: ['Flow', 'Inbox'],
    DotaroWorld.plan: ['Calendar', 'Matrix', 'Goals', 'Library'],
    DotaroWorld.focus: ['Timer', 'Audio', 'Rituals', 'Study', 'Desk'],
    DotaroWorld.life: ['Fitness', 'Fuel', 'Rhythm', 'Rest'],
    DotaroWorld.mind: ['Journal', 'Calm', 'Kiln'],
    DotaroWorld.vault: ['Notes', 'Money', 'Shelf', 'Circle', 'Tools'],
  };

  String activeSubtabFor(DotaroWorld w) {
    final all = worldSubtabs[w] ?? const <String>[];
    final current = _activeSubtabs[w] ?? (all.isNotEmpty ? all.first : '');
    if (all.isEmpty) return current;
    if (all.contains(current) && isSubtabVisible(w, current)) {
      return current;
    }
    final firstVisible = all.where((s) => isSubtabVisible(w, s)).firstOrNull;
    return firstVisible ?? all.first;
  }

  void navigateTo(DotaroWorld world, {String? subtab}) {
    final changedWorld = activeWorldNotifier.value != world;
    activeWorldNotifier.value = world;
    if (subtab != null && subtab.isNotEmpty) {
      _activeSubtabs[world] = subtab;
    }
    if (changedWorld || (subtab != null && subtab.isNotEmpty)) {
      notifyListeners();
    }
  }

  void setSubtab(DotaroWorld world, String subtab) {
    if (_activeSubtabs[world] == subtab) return;
    _activeSubtabs[world] = subtab;
    notifyListeners();
  }

  /// Active segment inside `Life -> Fitness` (`0 = Gym`, `1 = Run GPS`, `2 = HIIT`).
  int _fitnessSegment = 0;
  int get fitnessSegment => _fitnessSegment;

  void setFitnessSegment(int segment) {
    final clamped = segment.clamp(0, 2);
    if (_fitnessSegment == clamped) return;
    _fitnessSegment = clamped;
    notifyListeners();
  }

  // =========================================================================
  // PERSISTED STATE
  // =========================================================================
  LifeOsPreferences _prefs = const LifeOsPreferences();
  LifeOsPreferences get prefs => _prefs;

  // Plan
  List<DayBlueprint> _blueprints = const [];
  List<DayBlueprint> get blueprints => _blueprints;

  List<LifeGoal> _goals = const [];
  List<LifeGoal> get goals => _goals;

  List<CountdownEvent> _countdowns = const [];
  List<CountdownEvent> get countdowns => _countdowns;

  List<CustomTagModel> _customTags = const [];
  List<CustomTagModel> get customTags => _customTags;

  /// Optional per-item Eisenhower quadrant override ('do','schedule','batch','later').
  Map<String, String> _matrixQuadrants = {};
  Map<String, String> get matrixQuadrants => _matrixQuadrants;

  // Focus
  List<ChainedRitual> _rituals = const [];
  List<ChainedRitual> get rituals => _rituals;

  List<StudyFlashcard> _flashcards = const [];
  List<StudyFlashcard> get flashcards => _flashcards;

  double _mixerRain = 0.0;
  double _mixerBrown = 0.0;
  double _mixerDrone = 0.0;
  double get mixerRain => _mixerRain;
  double get mixerBrown => _mixerBrown;
  double get mixerDrone => _mixerDrone;

  // Life — Gym, GPS Run, Body Weight, Fuel, Sleep, Care, Clean Streaks
  List<GymSplitTemplate> _gymSplits = const [];
  List<GymSplitTemplate> get gymSplits => _gymSplits;

  List<GymWorkoutSession> _gymHistory = const [];
  List<GymWorkoutSession> get gymHistory => _gymHistory;

  List<BodyWeightEntry> _bodyWeights = const [];
  List<BodyWeightEntry> get bodyWeights => _bodyWeights;

  List<RunSessionLog> _runHistory = const [];
  List<RunSessionLog> get runHistory => _runHistory;

  List<DrinkEntry> _drinks = const [];
  List<DrinkEntry> get drinks => _drinks;

  List<ProteinEntry> _proteinLogs = const [];
  List<ProteinEntry> get proteinLogs => _proteinLogs;

  List<SleepEntry> _sleepLogs = const [];
  List<SleepEntry> get sleepLogs => _sleepLogs;

  AutoSleepConfig _autoSleepConfig = const AutoSleepConfig();
  AutoSleepConfig get autoSleepConfig => _autoSleepConfig;

  List<CustomIdleTracker> _customTrackers = const [];
  List<CustomIdleTracker> get customTrackers => _customTrackers;

  ActiveIdleSession? _activeIdleSession;
  ActiveIdleSession? get activeIdleSession => _activeIdleSession;

  DateTime? _lastActiveAt;
  DateTime? get lastActiveAt => _lastActiveAt;

  DateTime? _sleepSuppressedUntil;

  SleepEntry? _recentAutoWakeEntry;
  SleepEntry? get recentAutoWakeEntry => _recentAutoWakeEntry;

  Timer? _idleSessionTicker;

  List<CareTrayItem> _careItems = const [];
  List<CareTrayItem> get careItems => _careItems;

  Set<String> _awardedCareKeys = {};
  Set<String> _awardedJarKeys = {};

  List<CleanStreakModel> _cleanStreaks = const [];
  List<CleanStreakModel> get cleanStreaks => _cleanStreaks;

  // Mind — Journal, Gratitude, Kiln Clay Drops & Collectibles
  List<JournalEntry> _journalEntries = const [];
  List<JournalEntry> get journalEntries => _journalEntries;

  List<GratitudeEntry> _gratitudeJar = const [];
  List<GratitudeEntry> get gratitudeJar => _gratitudeJar;

  int _clayDrops = 0;
  int get clayDrops => _clayDrops;

  List<String> _unlockedKilnIds = const ['terracotta_vase'];
  List<String> get unlockedKilnIds => _unlockedKilnIds;

  List<PersonalRewardItem> _personalRewards = const [];
  List<PersonalRewardItem> get personalRewards => _personalRewards;

  // Vault — Notes, Money, Jars, Subscriptions, Shelf, Circle
  List<PorcelainNote> _notes = const [];
  List<PorcelainNote> get notes => _notes;

  List<ExpenseEntry> _expenses = const [];
  List<ExpenseEntry> get expenses => _expenses;

  List<SavingsJar> _savingsJars = const [];
  List<SavingsJar> get savingsJars => _savingsJars;

  List<SubscriptionRadarItem> _subscriptions = const [];
  List<SubscriptionRadarItem> get subscriptions => _subscriptions;

  List<BillDeadlineItem> _bills = const [];
  List<BillDeadlineItem> get bills => _bills;

  List<ShelfItem> _shelfItems = const [];
  List<ShelfItem> get shelfItems => _shelfItems;

  List<CirclePerson> _circlePeople = const [];
  List<CirclePerson> get circlePeople => _circlePeople;

  // Ephemeral session unlock state for Ceramic PIN Lock
  bool _journalUnlocked = false;
  bool _moneyUnlocked = false;
  bool get isJournalLocked =>
      _prefs.lockJournal &&
      (_prefs.pinCode?.length ?? 0) == 4 &&
      !_journalUnlocked;
  bool get isMoneyLocked =>
      _prefs.lockMoney &&
      (_prefs.pinCode?.length ?? 0) == 4 &&
      !_moneyUnlocked;

  bool verifyPin(String attempt, {bool forJournal = false, bool forMoney = false}) {
    if (_prefs.pinCode == attempt) {
      if (forJournal) _journalUnlocked = true;
      if (forMoney) _moneyUnlocked = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  void lockPrivateTabs() {
    _journalUnlocked = false;
    _moneyUnlocked = false;
    notifyListeners();
  }

  // =========================================================================
  // LIVE TIMERS & SESSIONS (RITUAL, GYM WORKOUT/REST, GPS RUN, READING)
  // =========================================================================

  // 1. Live Chained Ritual Player
  ChainedRitual? _activeRitual;
  int _ritualStepIndex = 0;
  int _ritualStepRemainingSec = 0;
  bool _ritualRunning = false;
  Timer? _ritualTimer;

  ChainedRitual? get activeRitual => _activeRitual;
  int get ritualStepIndex => _ritualStepIndex;
  int get ritualStepRemainingSec => _ritualStepRemainingSec;
  bool get ritualRunning => _ritualRunning;
  RitualStepModel? get currentRitualStep =>
      (_activeRitual != null && _ritualStepIndex < _activeRitual!.steps.length)
          ? _activeRitual!.steps[_ritualStepIndex]
          : null;

  // 2. Live Gym Workout + Auto-Rest Timer
  String? _activeGymSplitName;
  DateTime? _activeGymStartedAt;
  List<GymExerciseLog> _activeGymExercises = const [];
  Timer? _gymElapsedTimer;
  int _gymElapsedSec = 0;

  String? _gymRestExerciseName;
  int _gymRestRemainingSec = 0;
  int _gymRestTotalSec = 90;
  Timer? _gymRestTimer;

  bool get hasActiveGymWorkout => _activeGymSplitName != null;
  String? get activeGymSplitName => _activeGymSplitName;
  List<GymExerciseLog> get activeGymExercises => _activeGymExercises;
  int get gymElapsedSec => _gymElapsedSec;
  bool get hasActiveGymRest => _gymRestRemainingSec > 0;
  String? get gymRestExerciseName => _gymRestExerciseName;
  int get gymRestRemainingSec => _gymRestRemainingSec;
  int get gymRestTotalSec => _gymRestTotalSec;

  // 2B. Live HIIT Interval Timer (persists across tab & world switches!)
  int _hiitWorkSec = 30;
  int _hiitRestSec = 15;
  int _hiitRounds = 8;
  int _hiitCurrentRound = 1;
  bool _hiitInWork = true;
  int _hiitRemainingSec = 30;
  bool _hiitRunning = false;
  bool _hiitStarted = false;
  Timer? _hiitTimer;

  int get hiitWorkSec => _hiitWorkSec;
  int get hiitRestSec => _hiitRestSec;
  int get hiitRounds => _hiitRounds;
  int get hiitCurrentRound => _hiitCurrentRound;
  bool get hiitInWork => _hiitInWork;
  int get hiitRemainingSec => _hiitRemainingSec;
  bool get hiitRunning => _hiitRunning;
  bool get hiitActive => _hiitRunning || _hiitStarted;

  void setHiitPreset({
    required int workSec,
    required int restSec,
    required int rounds,
  }) {
    if (_hiitRunning) return;
    _hiitWorkSec = workSec.clamp(5, 300);
    _hiitRestSec = restSec.clamp(5, 180);
    _hiitRounds = rounds.clamp(1, 30);
    _hiitCurrentRound = 1;
    _hiitInWork = true;
    _hiitRemainingSec = _hiitWorkSec;
    _hiitStarted = false;
    notifyListeners();
  }

  void toggleHiit() {
    if (_hiitRunning) {
      _hiitTimer?.cancel();
      _hiitRunning = false;
      _syncHiitDynamicIsland();
      notifyListeners();
      return;
    }
    _hiitRunning = true;
    _hiitStarted = true;
    _syncHiitDynamicIsland();
    _hiitTimer?.cancel();
    _hiitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_hiitRunning) return;
      if (_hiitRemainingSec > 1) {
        _hiitRemainingSec--;
        liveTickNotifier.value++;
      } else if (_hiitInWork) {
        SoundHaptics.tap();
        _hiitInWork = false;
        _hiitRemainingSec = _hiitRestSec;
        _syncHiitDynamicIsland();
        notifyListeners();
      } else if (_hiitCurrentRound < _hiitRounds) {
        SoundHaptics.checkDone();
        _hiitCurrentRound++;
        _hiitInWork = true;
        _hiitRemainingSec = _hiitWorkSec;
        _syncHiitDynamicIsland();
        notifyListeners();
      } else {
        _hiitTimer?.cancel();
        _hiitRunning = false;
        _hiitStarted = false;
        _hiitCurrentRound = 1;
        _hiitInWork = true;
        _hiitRemainingSec = _hiitWorkSec;
        SoundHaptics.celebrate();
        awardClay(15);
        LiveActivityService.endKinds(const ['hiit']);
        notifyListeners();
        _persist();
      }
    });
    notifyListeners();
  }

  void resetHiit() {
    _hiitTimer?.cancel();
    _hiitRunning = false;
    _hiitStarted = false;
    _hiitCurrentRound = 1;
    _hiitInWork = true;
    _hiitRemainingSec = _hiitWorkSec;
    LiveActivityService.endKinds(const ['hiit']);
    notifyListeners();
  }

  void _syncHiitDynamicIsland() {
    if (!_hiitStarted) return;
    final now = DateTime.now();
    LiveActivityService.startOrUpdateHiit(
      inWork: _hiitInWork,
      currentRound: _hiitCurrentRound,
      totalRounds: _hiitRounds,
      startedAt: now,
      endsAt: now.add(Duration(seconds: _hiitRemainingSec)),
      isPaused: !_hiitRunning,
      remainingSeconds: _hiitRemainingSec,
    );
  }

  // 3. Live GPS Morning Run + Continuous Wall-Clock Pace + Smart Route Recommender
  bool _runActive = false;
  bool _runPaused = false;
  String? _gpsStatusError;
  DateTime? _runStartedAt;
  DateTime? _runPauseStartedAt;
  int _runPausedAccumulatedMs = 0;
  int _runElapsedSec = 0;
  double _runDistanceMeters = 0;
  double _runElevationGain = 0;
  List<GpsTrackPoint> _runPoints = [];
  List<RunSplitRecord> _runSplits = [];
  int _lastSplitBoundaryKm = 0;
  int _lastSplitElapsedSec = 0;
  Timer? _runTickTimer;
  StreamSubscription<Position>? _gpsSub;

  // Current map center & smart route suggestions
  double _mapLat = 35.6762; // graceful Kyoto/Tokyo default until GPS fixes
  double _mapLng = 139.6503;
  bool _hasRealGpsFix = false;
  bool _loadingRoutes = false;
  double _selectedTargetKm = 5.0;
  List<RunRouteRecommendation> _recommendedRoutes = const [];
  RunRouteRecommendation? _selectedGuideRoute;

  bool get runActive => _runActive;
  bool get runPaused => _runPaused;
  String? get gpsStatusError => _gpsStatusError;
  int get runElapsedSec => _computeRunElapsedSec();

  int _computeRunElapsedSec() {
    if (!_runActive || _runStartedAt == null) return _runElapsedSec;
    final ref = _runPaused && _runPauseStartedAt != null
        ? _runPauseStartedAt!
        : DateTime.now();
    final activeMs =
        ref.difference(_runStartedAt!).inMilliseconds - _runPausedAccumulatedMs;
    return math.max(0, activeMs ~/ 1000);
  }
  double get runDistanceMeters => _runDistanceMeters;
  double get runDistanceKm => _runDistanceMeters / 1000.0;
  double get runElevationGain => _runElevationGain;
  List<GpsTrackPoint> get runPoints => _runPoints;
  List<RunSplitRecord> get runSplits => _runSplits;
  double get mapLat => _mapLat;
  double get mapLng => _mapLng;
  bool get hasRealGpsFix => _hasRealGpsFix;
  bool get loadingRoutes => _loadingRoutes;
  double get selectedTargetKm => _selectedTargetKm;
  List<RunRouteRecommendation> get recommendedRoutes => _recommendedRoutes;
  RunRouteRecommendation? get selectedGuideRoute => _selectedGuideRoute;

  double get runCurrentPaceMinPerKm {
    final sec = runElapsedSec;
    if (runDistanceKm < 0.03 || sec < 5) return 0;
    return (sec / 60.0) / runDistanceKm;
  }

  // 4. Live Book Reading Session Timer
  String? _readingShelfItemId;
  int _readingSessionSec = 0;
  Timer? _readingTimer;
  String? get readingShelfItemId => _readingShelfItemId;
  int get readingSessionSec => _readingSessionSec;

  /// Callback hook fired whenever state changes so Home Widgets stay fresh.
  VoidCallback? onDataMutated;

  // =========================================================================
  // INITIALIZATION & PERSISTENCE
  // =========================================================================
  Future<void> initialize() async {
    if (_initialized) return;
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _loadFromJsonMap(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('LifeOsController load error, seeding defaults: $e');
        _seedDefaults();
      }
    } else {
      _seedDefaults();
      await _persist();
    }
    _initialized = true;
    notifyListeners();
  }

  /// Initializes ONLY reusable templates (Day Blueprints, Workout Splits,
  /// Starter Ritual Templates, Reward Templates) with ZERO fake personal logs!
  void _seedDefaults() {
    _blueprints = const [
      DayBlueprint(
        id: 'bp_deep_work',
        name: 'Deep Work Day',
        subtitle: '2 creative blocks + gym + calm shutdown',
        accentHex: 0xFF6661E8,
        blocks: [
          BlueprintBlock(title: 'Morning Deep Focus Block', startHour: 9, startMinute: 0, durationMinutes: 90, tagKey: 'work'),
          BlueprintBlock(title: 'Admin & Inbox Sweep', startHour: 11, startMinute: 0, durationMinutes: 30, tagKey: 'work'),
          BlueprintBlock(title: 'Afternoon Build Sprint', startHour: 14, startMinute: 0, durationMinutes: 90, tagKey: 'work'),
          BlueprintBlock(title: 'Strength & Mobility Session', startHour: 17, startMinute: 30, durationMinutes: 60, tagKey: 'health'),
        ],
      ),
      DayBlueprint(
        id: 'bp_exam',
        name: 'Exam Crunch',
        subtitle: 'Spaced review + timed study sprints',
        accentHex: 0xFFEC6454,
        blocks: [
          BlueprintBlock(title: 'Flashcards Warm-Up', startHour: 8, startMinute: 30, durationMinutes: 30, tagKey: 'study'),
          BlueprintBlock(title: 'Core Concept Study Sprint', startHour: 9, startMinute: 30, durationMinutes: 120, tagKey: 'study'),
          BlueprintBlock(title: 'Practice Questions & Review', startHour: 14, startMinute: 0, durationMinutes: 90, tagKey: 'study'),
        ],
      ),
      DayBlueprint(
        id: 'bp_sunday',
        name: 'Reset Sunday',
        subtitle: 'Morning run + weekly review + recharge',
        accentHex: 0xFF2DA87F,
        blocks: [
          BlueprintBlock(title: 'Easy 5km Morning Run', startHour: 8, startMinute: 0, durationMinutes: 40, tagKey: 'health'),
          BlueprintBlock(title: 'Weekly Review & Meal Prep', startHour: 11, startMinute: 0, durationMinutes: 60, tagKey: 'personal'),
          BlueprintBlock(title: 'Unplugged Reading & Tea', startHour: 16, startMinute: 0, durationMinutes: 60, tagKey: 'personal'),
        ],
      ),
      DayBlueprint(
        id: 'bp_travel',
        name: 'Travel Day',
        subtitle: 'Pack check + buffer + transit flow',
        accentHex: 0xFFD99B2E,
        blocks: [
          BlueprintBlock(title: 'Final Pack & Documents Check', startHour: 8, startMinute: 0, durationMinutes: 45, tagKey: 'personal'),
          BlueprintBlock(title: 'Transit & Airport Buffer', startHour: 10, startMinute: 0, durationMinutes: 120, tagKey: 'personal'),
        ],
      ),
    ];

    _rituals = const [
      ChainedRitual(
        id: 'rit_morning',
        name: 'Morning Launch',
        accentHex: 0xFF2DA87F,
        completions: 0,
        steps: [
          RitualStepModel(id: 'rs1', title: 'Hydrate with 300ml Water', durationSeconds: 120),
          RitualStepModel(id: 'rs2', title: 'Neck & Spine Mobility Stretch', durationSeconds: 300),
          RitualStepModel(id: 'rs3', title: 'Shower & Morning Skincare', durationSeconds: 600),
          RitualStepModel(id: 'rs4', title: 'Pick Top 3 Today Dots', durationSeconds: 180),
        ],
      ),
      ChainedRitual(
        id: 'rit_winddown',
        name: 'Night Wind-Down',
        accentHex: 0xFF6661E8,
        completions: 0,
        steps: [
          RitualStepModel(id: 'rs5', title: 'Plug Phone Away & Dim Lights', durationSeconds: 120),
          RitualStepModel(id: 'rs6', title: 'Evening Shutdown & Mood Bead', durationSeconds: 180),
          RitualStepModel(id: 'rs7', title: 'Read 10 Calm Pages', durationSeconds: 600),
        ],
      ),
    ];

    _gymSplits = const [
      GymSplitTemplate(
        id: 'split_push',
        name: 'Push Day',
        focusArea: 'Chest · Shoulders · Triceps',
        exercises: [
          GymExerciseLog(
            name: 'Incline Dumbbell Press',
            muscleGroup: 'Chest',
            restSeconds: 90,
            sets: [
              GymSetLog(weightKg: 20, reps: 10),
              GymSetLog(weightKg: 20, reps: 10),
              GymSetLog(weightKg: 20, reps: 8),
            ],
          ),
          GymExerciseLog(
            name: 'Overhead Shoulder Press',
            muscleGroup: 'Shoulders',
            restSeconds: 90,
            sets: [
              GymSetLog(weightKg: 30, reps: 10),
              GymSetLog(weightKg: 30, reps: 8),
              GymSetLog(weightKg: 30, reps: 8),
            ],
          ),
          GymExerciseLog(
            name: 'Cable Lateral Raises',
            muscleGroup: 'Shoulders',
            restSeconds: 60,
            sets: [
              GymSetLog(weightKg: 10, reps: 15),
              GymSetLog(weightKg: 10, reps: 15),
            ],
          ),
        ],
      ),
      GymSplitTemplate(
        id: 'split_pull',
        name: 'Pull Day',
        focusArea: 'Back · Biceps · Rear Delts',
        exercises: [
          GymExerciseLog(
            name: 'Pull-Ups / Lat Pulldown',
            muscleGroup: 'Back',
            restSeconds: 120,
            sets: [
              GymSetLog(weightKg: 45, reps: 10),
              GymSetLog(weightKg: 45, reps: 8),
              GymSetLog(weightKg: 45, reps: 8),
            ],
          ),
          GymExerciseLog(
            name: 'Seated Cable Row',
            muscleGroup: 'Back',
            restSeconds: 90,
            sets: [
              GymSetLog(weightKg: 45, reps: 10),
              GymSetLog(weightKg: 45, reps: 10),
              GymSetLog(weightKg: 45, reps: 10),
            ],
          ),
          GymExerciseLog(
            name: 'Incline Dumbbell Curls',
            muscleGroup: 'Arms',
            restSeconds: 60,
            sets: [
              GymSetLog(weightKg: 10, reps: 12),
              GymSetLog(weightKg: 10, reps: 12),
            ],
          ),
        ],
      ),
      GymSplitTemplate(
        id: 'split_legs',
        name: 'Legs & Core',
        focusArea: 'Quads · Glutes · Core',
        exercises: [
          GymExerciseLog(
            name: 'Barbell Back Squat',
            muscleGroup: 'Legs',
            restSeconds: 120,
            sets: [
              GymSetLog(weightKg: 60, reps: 8),
              GymSetLog(weightKg: 60, reps: 8),
              GymSetLog(weightKg: 60, reps: 8),
            ],
          ),
          GymExerciseLog(
            name: 'Romanian Deadlift',
            muscleGroup: 'Legs',
            restSeconds: 120,
            sets: [
              GymSetLog(weightKg: 50, reps: 10),
              GymSetLog(weightKg: 50, reps: 10),
            ],
          ),
          GymExerciseLog(
            name: 'Hanging Leg Raises',
            muscleGroup: 'Core',
            restSeconds: 60,
            sets: [
              GymSetLog(weightKg: 0, reps: 12),
              GymSetLog(weightKg: 0, reps: 12),
            ],
          ),
        ],
      ),
    ];

    // Zero fake user logs — completely clean personal slate!
    _goals = const [];
    _countdowns = const [];
    _customTags = const [];
    _matrixQuadrants = {};
    _flashcards = const [];
    _gymHistory = const [];
    _bodyWeights = const [];
    _runHistory = const [];
    _drinks = const [];
    _proteinLogs = const [];
    _sleepLogs = const [];
    _autoSleepConfig = const AutoSleepConfig();
    _customTrackers = const [];
    _activeIdleSession = null;
    _lastActiveAt = null;
    _sleepSuppressedUntil = null;
    _recentAutoWakeEntry = null;
    _idleSessionTicker?.cancel();
    _careItems = const [];
    _awardedCareKeys = {};
    _awardedJarKeys = {};
    _cleanStreaks = const [];
    _journalEntries = const [];
    _gratitudeJar = const [];
    _clayDrops = 0;
    _unlockedKilnIds = const ['terracotta_vase'];
    _personalRewards = const [];
    _notes = const [];
    _expenses = const [];
    _savingsJars = const [];
    _subscriptions = const [];
    _bills = const [];
    _shelfItems = const [];
    _circlePeople = const [];
  }

  Future<void> _stopAllActiveSessions() async {
    _ritualTimer?.cancel();
    _ritualTimer = null;
    _activeRitual = null;
    _ritualRunning = false;

    _gymElapsedTimer?.cancel();
    _gymElapsedTimer = null;
    _gymRestTimer?.cancel();
    _gymRestTimer = null;
    _activeGymSplitName = null;
    _activeGymStartedAt = null;
    _activeGymExercises = const [];
    _gymRestRemainingSec = 0;
    _gymRestTotalSec = 0;
    _gymRestExerciseName = null;

    _hiitTimer?.cancel();
    _hiitTimer = null;
    _hiitRunning = false;
    _hiitStarted = false;
    _hiitCurrentRound = 1;
    _hiitInWork = true;
    _hiitRemainingSec = _hiitWorkSec;

    _runTickTimer?.cancel();
    _runTickTimer = null;
    await _gpsSub?.cancel();
    _gpsSub = null;
    _runActive = false;
    _runPaused = false;
    _gpsStatusError = null;
    _runStartedAt = null;
    _runPauseStartedAt = null;
    _runPausedAccumulatedMs = 0;
    _runElapsedSec = 0;
    _runDistanceMeters = 0;
    _runElevationGain = 0;
    _runPoints = [];
    _runSplits = [];

    _readingTimer?.cancel();
    _readingTimer = null;
    _readingShelfItemId = null;
    _readingSessionSec = 0;

    _idleSessionTicker?.cancel();
    _idleSessionTicker = null;
    _activeIdleSession = null;
    _journalUnlocked = false;
    _moneyUnlocked = false;

    await LiveActivityService.endAll();
  }

  Future<void> clearAllUserData() async {
    await _stopAllActiveSessions();
    _seedDefaults();
    notifyListeners();
    await _persist(immediate: true);
  }

  /// Exports Life OS state as JSON.
  /// By default (`includePrivatePin: false`), strips `pinCode` so Backup JSON
  /// files & Cloud Share Codes NEVER leak the user's 4-digit private PIN!
  Map<String, dynamic> exportToJsonMap({bool includePrivatePin = false}) => {
        'prefs': (includePrivatePin
                ? _prefs
                : _prefs.copyWith(clearPinCode: true))
            .toJson(),
        'blueprints': _blueprints.map((e) => e.toJson()).toList(),
        'goals': _goals.map((e) => e.toJson()).toList(),
        'countdowns': _countdowns.map((e) => e.toJson()).toList(),
        'customTags': _customTags.map((e) => e.toJson()).toList(),
        'matrixQuadrants': _matrixQuadrants,
        'rituals': _rituals.map((e) => e.toJson()).toList(),
        'flashcards': _flashcards.map((e) => e.toJson()).toList(),
        'gymSplits': _gymSplits.map((e) => e.toJson()).toList(),
        'gymHistory': _gymHistory.map((e) => e.toJson()).toList(),
        'bodyWeights': _bodyWeights.map((e) => e.toJson()).toList(),
        'runHistory': _runHistory.map((e) => e.toJson()).toList(),
        'drinks': _drinks.map((e) => e.toJson()).toList(),
        'proteinLogs': _proteinLogs.map((e) => e.toJson()).toList(),
        'sleepLogs': _sleepLogs.map((e) => e.toJson()).toList(),
        'autoSleepConfig': _autoSleepConfig.toJson(),
        'customTrackers': _customTrackers.map((e) => e.toJson()).toList(),
        'activeIdleSession': _activeIdleSession?.toJson(),
        'lastActiveAt': _lastActiveAt?.toIso8601String(),
        'sleepSuppressedUntil': _sleepSuppressedUntil?.toIso8601String(),
        'careItems': _careItems.map((e) => e.toJson()).toList(),
        'awardedCareKeys': _awardedCareKeys.toList(),
        'awardedJarKeys': _awardedJarKeys.toList(),
        'cleanStreaks': _cleanStreaks.map((e) => e.toJson()).toList(),
        'journalEntries': _journalEntries.map((e) => e.toJson()).toList(),
        'gratitudeJar': _gratitudeJar.map((e) => e.toJson()).toList(),
        'clayDrops': _clayDrops,
        'unlockedKilnIds': _unlockedKilnIds,
        'personalRewards': _personalRewards.map((e) => e.toJson()).toList(),
        'notes': _notes.map((e) => e.toJson()).toList(),
        'expenses': _expenses.map((e) => e.toJson()).toList(),
        'savingsJars': _savingsJars.map((e) => e.toJson()).toList(),
        'subscriptions': _subscriptions.map((e) => e.toJson()).toList(),
        'bills': _bills.map((e) => e.toJson()).toList(),
        'shelfItems': _shelfItems.map((e) => e.toJson()).toList(),
        'circlePeople': _circlePeople.map((e) => e.toJson()).toList(),
      };

  Future<void> importFromJsonMap(Map<String, dynamic> map) async {
    final existingPin = _prefs.pinCode;
    _loadFromJsonMap(map);
    // Preserve local device PIN when restoring a secret-stripped backup!
    if ((_prefs.pinCode == null || _prefs.pinCode!.isEmpty) &&
        existingPin != null &&
        existingPin.length == 4) {
      _prefs = _prefs.copyWith(pinCode: existingPin);
    }
    await _persist(immediate: true);
    notifyListeners();
  }

  void _loadFromJsonMap(Map<String, dynamic> m) {
    if (m['prefs'] is Map) {
      _prefs = LifeOsPreferences.fromJson(Map<String, dynamic>.from(m['prefs'] as Map));
      livingSkyNotifier.value = _prefs.livingSkyEnabled;
    }
    _blueprints = _readList(m['blueprints'], DayBlueprint.fromJson);
    _goals = _readList(m['goals'], LifeGoal.fromJson);
    _countdowns = _readList(m['countdowns'], CountdownEvent.fromJson);
    _customTags = _readList(m['customTags'], CustomTagModel.fromJson);
    if (m['matrixQuadrants'] is Map) {
      _matrixQuadrants = Map<String, String>.from(
        (m['matrixQuadrants'] as Map).map((k, v) => MapEntry(k.toString(), v.toString())),
      );
    }
    _rituals = _readList(m['rituals'], ChainedRitual.fromJson);
    _flashcards = _readList(m['flashcards'], StudyFlashcard.fromJson);
    _gymSplits = _readList(m['gymSplits'], GymSplitTemplate.fromJson);
    _gymHistory = _readList(m['gymHistory'], GymWorkoutSession.fromJson);
    _bodyWeights = _readList(m['bodyWeights'], BodyWeightEntry.fromJson);
    _runHistory = _readList(m['runHistory'], RunSessionLog.fromJson);
    _drinks = _readList(m['drinks'], DrinkEntry.fromJson);
    _proteinLogs = _readList(m['proteinLogs'], ProteinEntry.fromJson);
    _sleepLogs = _readList(m['sleepLogs'], SleepEntry.fromJson);
    if (m['autoSleepConfig'] is Map) {
      _autoSleepConfig = AutoSleepConfig.fromJson(
        Map<String, dynamic>.from(m['autoSleepConfig'] as Map),
      );
    }
    _customTrackers =
        _readList(m['customTrackers'], CustomIdleTracker.fromJson);
    if (m['activeIdleSession'] is Map) {
      _activeIdleSession = ActiveIdleSession.fromJson(
        Map<String, dynamic>.from(m['activeIdleSession'] as Map),
      );
      _ensureIdleTicker();
    } else {
      _activeIdleSession = null;
    }
    _lastActiveAt = m['lastActiveAt'] != null
        ? DateTime.tryParse(m['lastActiveAt'] as String)
        : null;
    _sleepSuppressedUntil = m['sleepSuppressedUntil'] != null
        ? DateTime.tryParse(m['sleepSuppressedUntil'] as String)
        : null;
    _careItems = _readList(m['careItems'], CareTrayItem.fromJson);
    _awardedCareKeys = (m['awardedCareKeys'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toSet();
    _awardedJarKeys = (m['awardedJarKeys'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toSet();
    _cleanStreaks = _readList(m['cleanStreaks'], CleanStreakModel.fromJson);
    _journalEntries = _readList(m['journalEntries'], JournalEntry.fromJson);
    _gratitudeJar = _readList(m['gratitudeJar'], GratitudeEntry.fromJson);
    _clayDrops = (m['clayDrops'] as num?)?.toInt() ?? 0;
    _unlockedKilnIds = (m['unlockedKilnIds'] as List<dynamic>? ?? ['terracotta_vase'])
        .map((e) => e.toString())
        .toList();
    _personalRewards = _readList(m['personalRewards'], PersonalRewardItem.fromJson);
    _notes = _readList(m['notes'], PorcelainNote.fromJson);
    _expenses = _readList(m['expenses'], ExpenseEntry.fromJson);
    _savingsJars = _readList(m['savingsJars'], SavingsJar.fromJson);
    _subscriptions = _readList(m['subscriptions'], SubscriptionRadarItem.fromJson);
    _bills = _readList(m['bills'], BillDeadlineItem.fromJson);
    _shelfItems = _readList(m['shelfItems'], ShelfItem.fromJson);
    _circlePeople = _readList(m['circlePeople'], CirclePerson.fromJson);
  }

  List<T> _readList<T>(dynamic raw, T Function(Map<String, dynamic>) fromJson) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Timer? _persistDebounce;
  bool _persistDirty = false;

  Future<void> _persist({bool immediate = false}) async {
    _persistDirty = true;
    onDataMutated?.call();
    if (immediate) {
      _persistDebounce?.cancel();
      _persistDebounce = null;
      await _writePersistNow();
      return;
    }
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 220), () {
      _writePersistNow();
    });
  }

  Future<void> flushPersist() async {
    _persistDebounce?.cancel();
    _persistDebounce = null;
    if (_persistDirty) {
      await _writePersistNow();
    }
  }

  Future<void> _writePersistNow() async {
    _persistDirty = false;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        _storageKey,
        jsonEncode(exportToJsonMap(includePrivatePin: true)),
      );
    } catch (e) {
      debugPrint('LifeOsController persist error: $e');
    }
  }

  Future<void> updatePrefs(LifeOsPreferences next) async {
    _prefs = next;
    livingSkyNotifier.value = next.livingSkyEnabled;
    notifyListeners();
    await _persist();
  }

  bool isSubtabVisible(DotaroWorld world, String subtab) =>
      !_prefs.hiddenSubtabs.contains('${world.key}:$subtab');

  Future<void> toggleSubtabHidden(DotaroWorld world, String subtab) async {
    final key = '${world.key}:$subtab';
    final next = List<String>.from(_prefs.hiddenSubtabs);
    if (next.contains(key)) {
      next.remove(key);
    } else {
      next.add(key);
    }
    _prefs = _prefs.copyWith(hiddenSubtabs: next);
    // If the currently open subtab was just hidden, snap immediately to a visible tab!
    if (_activeSubtabs[world] == subtab && next.contains(key)) {
      final all = worldSubtabs[world] ?? const <String>[];
      final fallback = all
          .where((s) => !next.contains('${world.key}:$s'))
          .firstOrNull;
      if (fallback != null) {
        _activeSubtabs[world] = fallback;
      }
    }
    livingSkyNotifier.value = _prefs.livingSkyEnabled;
    notifyListeners();
    await _persist();
  }

  // =========================================================================
  // COMPUTED INSIGHTS: HYDRATION, CAFFEINE HALF-LIFE, PROTEIN, LIFE WHEEL
  // =========================================================================

  String get todayKey => RepeatEngine.dateKey(DateTime.now());

  int get todayHydrationMl {
    final tk = todayKey;
    return _drinks
        .where((d) => RepeatEngine.dateKey(d.timestamp) == tk)
        .fold<int>(0, (sum, d) => sum + d.effectiveHydrationMl);
  }

  double get todayHydrationProgress =>
      _prefs.dailyWaterGoalMl <= 0
          ? 0
          : (todayHydrationMl / _prefs.dailyWaterGoalMl).clamp(0.0, 1.0);

  /// Active caffeine in mg right now using standard 5-hour biological half-life.
  double activeCaffeineMg([DateTime? now]) {
    final clock = now ?? DateTime.now();
    var total = 0.0;
    for (final d in _drinks) {
      if (d.caffeineMg <= 0) continue;
      final hrs = clock.difference(d.timestamp).inMinutes / 60.0;
      if (hrs < 0 || hrs > 28) continue;
      total += d.caffeineMg * math.pow(0.5, hrs / 5.0);
    }
    return total;
  }

  /// Estimated clock time when active caffeine drops below 25mg (sleep-friendly).
  DateTime? caffeineClearTime([DateTime? now]) {
    final clock = now ?? DateTime.now();
    final current = activeCaffeineMg(clock);
    if (current <= 25.0) return null;
    final hoursNeeded = 5.0 * (math.log(current / 25.0) / math.ln2);
    return clock.add(Duration(minutes: (hoursNeeded * 60).round()));
  }

  int get todayProteinGrams {
    final tk = todayKey;
    return _proteinLogs
        .where((p) => RepeatEngine.dateKey(p.timestamp) == tk)
        .fold<int>(0, (sum, p) => sum + p.grams);
  }

  int get todayCalories {
    final tk = todayKey;
    return _proteinLogs
        .where((p) => RepeatEngine.dateKey(p.timestamp) == tk)
        .fold<int>(0, (sum, p) => sum + p.calories);
  }

  double get todaySpend {
    final tk = todayKey;
    return _expenses
        .where((e) => RepeatEngine.dateKey(e.timestamp) == tk)
        .fold<double>(0, (sum, e) => sum + e.amount);
  }

  double get monthSpend {
    final now = DateTime.now();
    return _expenses
        .where((e) => e.timestamp.year == now.year && e.timestamp.month == now.month)
        .fold<double>(0, (sum, e) => sum + e.amount);
  }

  Map<String, double> get monthSpendByCategory {
    final now = DateTime.now();
    final totals = <String, double>{};
    for (final e in _expenses) {
      if (e.timestamp.year != now.year || e.timestamp.month != now.month) {
        continue;
      }
      totals[e.category] = (totals[e.category] ?? 0) + e.amount;
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map<String, double>.fromEntries(sorted);
  }

  List<BillDeadlineItem> get unpaidBillsSorted {
    final list = _bills.where((b) => !b.paid).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return list;
  }

  double get upcomingUnpaidBillsTotal =>
      unpaidBillsSorted.fold<double>(0, (s, b) => s + b.amount);

  int get dueSoonBillsCount =>
      unpaidBillsSorted.where((b) => b.daysUntilDue() <= 5).length;

  double get weeklyRunKm {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return _runHistory
        .where((r) => r.startedAt.isAfter(cutoff))
        .fold<double>(0, (sum, r) => sum + r.distanceKm);
  }

  int get weeklyWorkoutCount {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return _gymHistory.where((g) => g.startedAt.isAfter(cutoff)).length +
        _runHistory.where((r) => r.startedAt.isAfter(cutoff)).length;
  }

  JournalEntry? journalForDateKey(String key) =>
      _journalEntries.where((e) => e.dateKey == key).firstOrNull;

  JournalEntry? get todayJournal => journalForDateKey(todayKey);

  CountdownEvent? get pinnedCountdown {
    final sorted = List<CountdownEvent>.from(_countdowns)
      ..sort((a, b) => a.daysRemaining().compareTo(b.daysRemaining()));
    return sorted.where((c) => c.pinned).firstOrNull ?? sorted.firstOrNull;
  }

  /// 6-Pillar Life Balance Wheel scores (0.0 .. 1.0).
  Map<LifePillar, double> computeLifeBalanceScores({
    required int focusMinutesLast7d,
    required double routineRate,
  }) {
    final workScore = (0.35 + (focusMinutesLast7d / 240.0) * 0.45 + routineRate * 0.20)
        .clamp(0.18, 1.0);
    final healthScore = (0.25 +
            todayHydrationProgress * 0.30 +
            (weeklyWorkoutCount / 4.0).clamp(0.0, 1.0) * 0.30 +
            (todayProteinGrams / math.max(1, _prefs.dailyProteinGoalG)).clamp(0.0, 1.0) * 0.15)
        .clamp(0.18, 1.0);
    final recentMoods = _journalEntries.take(7).toList();
    final avgMood = recentMoods.isEmpty
        ? 0.65
        : recentMoods.fold<double>(0, (s, e) => s + e.mood.score / 5.0) /
            recentMoods.length;
    final mindScore = (0.20 + avgMood * 0.55 + (_gratitudeJar.length / 10.0).clamp(0.0, 0.25))
        .clamp(0.18, 1.0);
    final creativeGoals = _goals.where((g) => g.pillar == LifePillar.creative).toList();
    final creativeScore = (0.35 +
            (creativeGoals.isEmpty
                ? 0.25
                : creativeGoals.fold<double>(0, (s, g) => s + g.progress) /
                    creativeGoals.length *
                    0.45) +
            (_notes.length / 12.0).clamp(0.0, 0.20))
        .clamp(0.18, 1.0);
    final jarProgress = _savingsJars.isEmpty
        ? 0.5
        : _savingsJars.fold<double>(0, (s, j) => s + j.progress) / _savingsJars.length;
    final underBudget = todaySpend <= _prefs.dailyBudget ? 0.35 : 0.15;
    final financeScore = (0.25 + jarProgress * 0.40 + underBudget).clamp(0.18, 1.0);
    final caughtUpRecently = _circlePeople.where((p) {
      if (p.lastCaughtUp == null) return false;
      return DateTime.now().difference(p.lastCaughtUp!).inDays <= 14;
    }).length;
    final socialScore = _circlePeople.isEmpty
        ? 0.50
        : (0.30 + (caughtUpRecently / _circlePeople.length) * 0.70).clamp(0.18, 1.0);

    return {
      LifePillar.work: workScore,
      LifePillar.health: healthScore,
      LifePillar.mind: mindScore,
      LifePillar.creative: creativeScore,
      LifePillar.finance: financeScore,
      LifePillar.social: socialScore,
    };
  }

  /// Local Habit / Gym × Mood correlation summary for Mind → Journal.
  String get moodCorrelationInsight {
    final activeFitDays = <String>{
      ..._gymHistory.map((g) => RepeatEngine.dateKey(g.startedAt)),
      ..._runHistory.map((r) => RepeatEngine.dateKey(r.startedAt)),
    };
    var fitPositive = 0;
    var fitTotal = 0;
    for (final entry in _journalEntries) {
      if (activeFitDays.contains(entry.dateKey)) {
        fitTotal++;
        if (entry.mood == MoodLevel.radiant || entry.mood == MoodLevel.calm) {
          fitPositive++;
        }
      }
    }
    if (fitTotal > 0) {
      final pct = ((fitPositive / fitTotal) * 100).round();
      return 'On days you train or run, you log Radiant or Calm $pct% of the time.';
    }
    if (_journalEntries.isNotEmpty) {
      return 'Logging a daily mood bead builds your 365-day Year in Beads ceramic mosaic.';
    }
    return 'Tap a 3D mood bead each evening to discover what lifts your calm rhythm.';
  }

  /// Muscle group recovery map (hours since last worked -> 'Fresh' / 'Recovering').
  Map<String, ({int? hoursAgo, bool fresh})> get muscleRecoveryStatus {
    const groups = ['Chest', 'Back', 'Shoulders', 'Legs', 'Arms', 'Core'];
    final now = DateTime.now();
    final result = <String, ({int? hoursAgo, bool fresh})>{};
    for (final g in groups) {
      DateTime? latest;
      for (final session in _gymHistory) {
        final hit = session.exercises.any(
          (e) =>
              e.muscleGroup.toLowerCase() == g.toLowerCase() &&
              e.sets.any((s) => s.done),
        );
        if (hit && (latest == null || session.startedAt.isAfter(latest))) {
          latest = session.startedAt;
        }
      }
      if (latest == null) {
        result[g] = (hoursAgo: null, fresh: true);
      } else {
        final hrs = now.difference(latest).inHours;
        result[g] = (hoursAgo: hrs, fresh: hrs >= 44);
      }
    }
    return result;
  }

  // =========================================================================
  // MUTATIONS — PLAN, FOCUS, LIFE, MIND, VAULT
  // =========================================================================

  void awardClay(int drops) {
    if (drops <= 0) return;
    _clayDrops += drops;
  }

  /// Awards Clay Drops, immediately updates UI, and persists to storage
  /// (use from standalone interactive modules like HIIT & Worry Dissolver).
  Future<void> awardClayAndPersist(int drops) async {
    if (drops <= 0) return;
    _clayDrops += drops;
    notifyListeners();
    await _persist();
  }

  // Matrix override
  Future<void> setMatrixQuadrant(String itemId, String quadrant) async {
    _matrixQuadrants = {..._matrixQuadrants, itemId: quadrant};
    notifyListeners();
    await _persist();
  }

  // Goals & Countdowns & Tags
  Future<void> addGoal({
    required String title,
    required LifePillar pillar,
    DateTime? targetDate,
    List<String> milestoneTitles = const [],
  }) async {
    final g = LifeGoal(
      id: _uuid.v4(),
      title: title.trim(),
      pillar: pillar,
      targetDate: targetDate,
      milestones: milestoneTitles
          .where((m) => m.trim().isNotEmpty)
          .map((m) => GoalMilestone(id: _uuid.v4(), title: m.trim()))
          .toList(),
    );
    _goals = [g, ..._goals];
    notifyListeners();
    await _persist();
  }

  Future<void> toggleGoalMilestone(String goalId, String milestoneId) async {
    _goals = _goals.map((g) {
      if (g.id != goalId) return g;
      return g.copyWith(
        milestones: g.milestones.map((m) {
          if (m.id != milestoneId) return m;
          final next = !m.done;
          if (next && !m.rewarded) {
            awardClay(10);
            return m.copyWith(done: next, rewarded: true);
          }
          return m.copyWith(done: next);
        }).toList(),
      );
    }).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteGoal(String goalId) async {
    _goals = _goals.where((g) => g.id != goalId).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> addCountdown({
    required String title,
    required DateTime targetDate,
    int accentHex = 0xFFEC6454,
    bool pinned = false,
  }) async {
    final c = CountdownEvent(
      id: _uuid.v4(),
      title: title.trim(),
      targetDate: targetDate,
      accentHex: accentHex,
      pinned: pinned,
    );
    _countdowns = [c, ..._countdowns];
    notifyListeners();
    await _persist();
  }

  Future<void> pinCountdown(String id) async {
    _countdowns = _countdowns
        .map((c) => c.copyWith(pinned: c.id == id))
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCountdown(String id) async {
    _countdowns = _countdowns.where((c) => c.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> addCustomTag(String name, int colorHex) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _customTags = [
      ..._customTags,
      CustomTagModel(id: _uuid.v4(), name: clean, colorHex: colorHex),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCustomTag(String id) async {
    _customTags = _customTags.where((t) => t.id != id).toList();
    notifyListeners();
    await _persist();
  }

  // Multi-Layer Ambient Sound Mixer
  void setMixerLevels({double? rain, double? brown, double? drone}) {
    if (rain != null) _mixerRain = rain.clamp(0.0, 1.0);
    if (brown != null) _mixerBrown = brown.clamp(0.0, 1.0);
    if (drone != null) _mixerDrone = drone.clamp(0.0, 1.0);
    notifyListeners();
  }

  // Chained Rituals
  Future<void> addRitual(String name, List<RitualStepModel> steps) async {
    if (name.trim().isEmpty || steps.isEmpty) return;
    _rituals = [
      ..._rituals,
      ChainedRitual(
        id: _uuid.v4(),
        name: name.trim(),
        accentHex: 0xFF2DA87F,
        steps: steps,
      ),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteRitual(String id) async {
    if (_activeRitual?.id == id) stopRitual();
    _rituals = _rituals.where((r) => r.id != id).toList();
    notifyListeners();
    await _persist();
  }

  void startRitual(ChainedRitual ritual) {
    if (ritual.steps.isEmpty) return;
    _ritualTimer?.cancel();
    _activeRitual = ritual;
    _ritualStepIndex = 0;
    _ritualStepRemainingSec = ritual.steps.first.durationSeconds;
    _ritualRunning = true;
    _syncRitualDynamicIsland();
    _ritualTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ritualRunning || _activeRitual == null) return;
      if (_ritualStepRemainingSec > 1) {
        _ritualStepRemainingSec--;
        liveTickNotifier.value++;
      } else {
        advanceRitualStep();
      }
    });
    notifyListeners();
  }

  void toggleRitualPause() {
    if (_activeRitual == null) return;
    _ritualRunning = !_ritualRunning;
    _syncRitualDynamicIsland();
    notifyListeners();
  }

  void addTwoMinutesToRitualStep() {
    if (_activeRitual == null) return;
    _ritualStepRemainingSec += 120;
    _syncRitualDynamicIsland();
    notifyListeners();
  }

  void advanceRitualStep() {
    final r = _activeRitual;
    if (r == null) return;
    SoundHaptics.celebrate();
    if (_ritualStepIndex + 1 < r.steps.length) {
      _ritualStepIndex++;
      _ritualStepRemainingSec = r.steps[_ritualStepIndex].durationSeconds;
      _syncRitualDynamicIsland();
      notifyListeners();
    } else {
      // Completed full ritual!
      _ritualTimer?.cancel();
      _rituals = _rituals
          .map((item) => item.id == r.id
              ? item.copyWith(completions: item.completions + 1)
              : item)
          .toList();
      awardClay(20);
      _activeRitual = null;
      _ritualRunning = false;
      LiveActivityService.endKinds(const ['routine']);
      notifyListeners();
      _persist();
    }
  }

  void stopRitual() {
    _ritualTimer?.cancel();
    _activeRitual = null;
    _ritualRunning = false;
    LiveActivityService.endKinds(const ['routine']);
    notifyListeners();
  }

  void _syncRitualDynamicIsland() {
    final r = _activeRitual;
    final step = currentRitualStep;
    if (r == null || step == null) return;
    final now = DateTime.now();
    LiveActivityService.startOrUpdateRoutineStep(
      routineTitle: r.name,
      stepTitle: step.title,
      stepIndex: _ritualStepIndex,
      totalSteps: r.steps.length,
      startedAt: now,
      endsAt: now.add(Duration(seconds: _ritualStepRemainingSec)),
      isPaused: !_ritualRunning,
      pausedRemainingSeconds: _ritualStepRemainingSec,
    );
  }

  // Spaced-Repetition Study Flashcards (Leitner boxes: 10m, 1d, 3d, 7d, 14d)
  Future<void> addFlashcard({
    required String deck,
    required String front,
    required String back,
  }) async {
    if (front.trim().isEmpty || back.trim().isEmpty) return;
    _flashcards = [
      StudyFlashcard(
        id: _uuid.v4(),
        deck: deck.trim().isEmpty ? 'General' : deck.trim(),
        front: front.trim(),
        back: back.trim(),
        box: 1,
        nextReviewAt: DateTime.now(),
      ),
      ..._flashcards,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> reviewFlashcard(String id, {required bool remembered}) async {
    const intervalsHours = [1, 24, 72, 168, 336];
    final now = DateTime.now();
    _flashcards = _flashcards.map((c) {
      if (c.id != id) return c;
      final nextBox = remembered ? (c.box + 1).clamp(1, 5) : 1;
      final delayHrs = remembered ? intervalsHours[nextBox - 1] : 0;
      return c.copyWith(
        box: nextBox,
        nextReviewAt: remembered
            ? now.add(Duration(hours: delayHrs))
            : now.add(const Duration(minutes: 10)),
      );
    }).toList();
    if (remembered) awardClay(5);
    notifyListeners();
    await _persist();
  }

  Future<void> deleteFlashcard(String id) async {
    _flashcards = _flashcards.where((c) => c.id != id).toList();
    notifyListeners();
    await _persist();
  }

  // =========================================================================
  // GYM STUDIO — LIVE WORKOUT, PROGRESSIVE OVERLOAD, AUTO-REST & PR DETECTION
  // =========================================================================

  /// Finds the best previous logged set for progressive overload hints.
  GymSetLog? previousBestSetFor(String exerciseName) {
    GymSetLog? best;
    for (final session in _gymHistory) {
      for (final ex in session.exercises) {
        if (ex.name.toLowerCase() != exerciseName.toLowerCase()) continue;
        for (final s in ex.sets) {
          if (!s.done) continue;
          if (best == null || s.estimated1Rm > best.estimated1Rm) {
            best = s;
          }
        }
      }
    }
    return best;
  }

  void startGymWorkout(GymSplitTemplate split) {
    _gymElapsedTimer?.cancel();
    _activeGymSplitName = split.name;
    _activeGymStartedAt = DateTime.now();
    _gymElapsedSec = 0;
    _activeGymExercises = split.exercises
        .map(
          (e) => e.copyWith(
            sets: e.sets.map((s) => s.copyWith(done: false)).toList(),
          ),
        )
        .toList();
    _gymElapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _gymElapsedSec++;
      liveTickNotifier.value++;
    });
    notifyListeners();
  }

  void updateActiveGymSet(
    int exIdx,
    int setIdx, {
    double? weightKg,
    int? reps,
    bool? done,
  }) {
    if (exIdx < 0 || exIdx >= _activeGymExercises.length) return;
    final ex = _activeGymExercises[exIdx];
    if (setIdx < 0 || setIdx >= ex.sets.length) return;
    final oldSet = ex.sets[setIdx];
    final nextSet = oldSet.copyWith(
      weightKg: weightKg ?? oldSet.weightKg,
      reps: reps ?? oldSet.reps,
      done: done ?? oldSet.done,
    );
    final nextSets = List<GymSetLog>.from(ex.sets)..[setIdx] = nextSet;
    _activeGymExercises = List<GymExerciseLog>.from(_activeGymExercises)
      ..[exIdx] = ex.copyWith(sets: nextSets);

    // Auto-start ceramic rest timer + Dynamic Island when checking off a set!
    if (!oldSet.done && nextSet.done) {
      SoundHaptics.checkDone();
      startGymRestTimer(ex.name, ex.restSeconds);
    }
    notifyListeners();
  }

  void addSetToActiveExercise(int exIdx) {
    if (exIdx < 0 || exIdx >= _activeGymExercises.length) return;
    final ex = _activeGymExercises[exIdx];
    final seed = ex.sets.isNotEmpty
        ? ex.sets.last.copyWith(done: false)
        : const GymSetLog(weightKg: 20, reps: 10);
    _activeGymExercises = List<GymExerciseLog>.from(_activeGymExercises)
      ..[exIdx] = ex.copyWith(sets: [...ex.sets, seed]);
    notifyListeners();
  }

  void addExerciseToActiveWorkout(String name, String muscleGroup) {
    if (name.trim().isEmpty) return;
    _activeGymExercises = [
      ..._activeGymExercises,
      GymExerciseLog(
        name: name.trim(),
        muscleGroup: muscleGroup,
        sets: const [
          GymSetLog(weightKg: 20, reps: 10),
          GymSetLog(weightKg: 20, reps: 10),
          GymSetLog(weightKg: 20, reps: 10),
        ],
      ),
    ];
    notifyListeners();
  }

  void removeExerciseFromActiveWorkout(int exIdx) {
    if (exIdx < 0 || exIdx >= _activeGymExercises.length) return;
    _activeGymExercises = List<GymExerciseLog>.from(_activeGymExercises)
      ..removeAt(exIdx);
    notifyListeners();
  }

  void removeSetFromActiveExercise(int exIdx, int setIdx) {
    if (exIdx < 0 || exIdx >= _activeGymExercises.length) return;
    final ex = _activeGymExercises[exIdx];
    if (ex.sets.length <= 1 || setIdx < 0 || setIdx >= ex.sets.length) return;
    final nextSets = List<GymSetLog>.from(ex.sets)..removeAt(setIdx);
    _activeGymExercises = List<GymExerciseLog>.from(_activeGymExercises)
      ..[exIdx] = ex.copyWith(sets: nextSets);
    notifyListeners();
  }

  void startGymRestTimer(String exerciseName, int seconds) {
    _gymRestTimer?.cancel();
    _gymRestExerciseName = exerciseName;
    _gymRestTotalSec = seconds.clamp(15, 300);
    _gymRestRemainingSec = _gymRestTotalSec;
    final now = DateTime.now();
    LiveActivityService.startOrUpdateGymRest(
      exerciseName: exerciseName,
      startedAt: now,
      endsAt: now.add(Duration(seconds: _gymRestRemainingSec)),
      remainingSeconds: _gymRestRemainingSec,
    );
    _gymRestTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_gymRestRemainingSec > 1) {
        _gymRestRemainingSec--;
        liveTickNotifier.value++;
      } else {
        stopGymRestTimer();
        SoundHaptics.celebrate();
      }
    });
    notifyListeners();
  }

  void stopGymRestTimer() {
    _gymRestTimer?.cancel();
    _gymRestRemainingSec = 0;
    _gymRestExerciseName = null;
    LiveActivityService.endKinds(const ['gym_rest']);
    notifyListeners();
  }

  Future<GymWorkoutSession?> finishGymWorkout() async {
    if (!hasActiveGymWorkout) return null;
    _gymElapsedTimer?.cancel();
    stopGymRestTimer();

    // Detect Personal Records (est. 1RM beat previous best!)
    var prs = 0;
    for (final ex in _activeGymExercises) {
      final prev = previousBestSetFor(ex.name);
      if (ex.best1Rm > 0 && (prev == null || ex.best1Rm > prev.estimated1Rm + 0.25)) {
        prs++;
      }
    }

    final session = GymWorkoutSession(
      id: _uuid.v4(),
      splitName: _activeGymSplitName!,
      startedAt: _activeGymStartedAt ?? DateTime.now(),
      durationSeconds: math.max(60, _gymElapsedSec),
      exercises: _activeGymExercises,
      prCount: prs,
    );
    _gymHistory = [session, ..._gymHistory];
    awardClay(25 + prs * 10);

    _activeGymSplitName = null;
    _activeGymStartedAt = null;
    _activeGymExercises = const [];
    _gymElapsedSec = 0;
    SoundHaptics.celebrate();
    notifyListeners();
    await _persist();
    return session;
  }

  void cancelGymWorkout() {
    _gymElapsedTimer?.cancel();
    stopGymRestTimer();
    _activeGymSplitName = null;
    _activeGymStartedAt = null;
    _activeGymExercises = const [];
    _gymElapsedSec = 0;
    notifyListeners();
  }

  Future<void> addCustomGymSplit(GymSplitTemplate split) async {
    _gymSplits = [..._gymSplits, split];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteGymSplit(String id) async {
    _gymSplits = _gymSplits.where((s) => s.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteGymSession(String id) async {
    _gymHistory = _gymHistory.where((s) => s.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> logBodyWeight(double kg) async {
    final tk = todayKey;
    _bodyWeights = [
      ..._bodyWeights.where((e) => e.dateKey != tk),
      BodyWeightEntry(dateKey: tk, weightKg: kg),
    ];
    notifyListeners();
    await _persist();
  }

  // =========================================================================
  // STRAVA-STYLE GPS MORNING RUN + SMART ROUTE RECOMMENDER
  // =========================================================================

  Future<void> locateAndRecommendRoutes({double? targetKm}) async {
    if (targetKm != null) _selectedTargetKm = targetKm.clamp(1.0, 42.2);
    _loadingRoutes = true;
    notifyListeners();

    // Try acquiring real GPS start point cleanly (falls back gracefully on Web/denied)
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (enabled) {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.always ||
            perm == LocationPermission.whileInUse) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 5),
            ),
          );
          _mapLat = pos.latitude;
          _mapLng = pos.longitude;
          _hasRealGpsFix = true;
        }
      }
    } catch (_) {}

    // Personal average pace from history (defaults to 5:45 /km)
    final avgPace = _runHistory.isEmpty
        ? 5.75
        : _runHistory
                .where((r) => r.paceMinPerKm > 2.5 && r.paceMinPerKm < 12.0)
                .fold<double>(0, (s, r) => s + r.paceMinPerKm) /
            math.max(
              1,
              _runHistory
                  .where((r) => r.paceMinPerKm > 2.5 && r.paceMinPerKm < 12.0)
                  .length,
            );

    _recommendedRoutes = await RunRouteService.recommendRoutes(
      startLat: _mapLat,
      startLng: _mapLng,
      targetKm: _selectedTargetKm,
      paceMinPerKm: avgPace > 2.0 ? avgPace : 5.75,
    );
    if (_recommendedRoutes.isNotEmpty) {
      _selectedGuideRoute = _recommendedRoutes.first;
    }
    _loadingRoutes = false;
    notifyListeners();
  }

  void selectGuideRoute(RunRouteRecommendation? route) {
    _selectedGuideRoute = route;
    notifyListeners();
  }

  void clearGpsStatusError() {
    if (_gpsStatusError == null) return;
    _gpsStatusError = null;
    notifyListeners();
  }

  /// Starts a REAL outdoor GPS run (zero fake demo loop or silent fallback!).
  /// Returns `true` when GPS tracking starts cleanly, or `false` with
  /// [gpsStatusError] explaining how to enable Location Services.
  Future<bool> startMorningRun() async {
    _runTickTimer?.cancel();
    await _gpsSub?.cancel();
    _gpsSub = null;
    _gpsStatusError = null;

    if (kIsWeb) {
      _gpsStatusError =
          'Outdoor GPS run tracking requires iPhone or Android Location Services.';
      notifyListeners();
      return false;
    }

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _gpsStatusError =
            'Turn on Location Services in Settings to track your outdoor run.';
        notifyListeners();
        return false;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) {
        _gpsStatusError =
            'Allow Location permission in Settings so Dotaro can map your run.';
        notifyListeners();
        return false;
      }
    } catch (_) {
      _gpsStatusError =
          'Location Services unavailable on this device. Open Settings to enable GPS.';
      notifyListeners();
      return false;
    }

    _runActive = true;
    _runPaused = false;
    _runStartedAt = DateTime.now();
    _runPauseStartedAt = null;
    _runPausedAccumulatedMs = 0;
    _runElapsedSec = 0;
    _runDistanceMeters = 0;
    _runElevationGain = 0;
    _runPoints = [];
    _runSplits = [];
    _lastSplitBoundaryKm = 0;
    _lastSplitElapsedSec = 0;

    await _attachRealGpsStream();
    _syncRunDynamicIsland();

    // Wall-clock tick: stays 100% accurate even when screen is locked in pocket!
    _runTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_runActive || _runPaused) return;
      _runElapsedSec = _computeRunElapsedSec();
      if (_runElapsedSec % 5 == 0) {
        _syncRunDynamicIsland();
      }
      liveTickNotifier.value++;
    });
    notifyListeners();
    return true;
  }

  Future<void> _attachRealGpsStream() async {
    try {
      final LocationSettings locSettings =
          defaultTargetPlatform == TargetPlatform.iOS
              ? AppleSettings(
                  accuracy: LocationAccuracy.bestForNavigation,
                  activityType: ActivityType.fitness,
                  distanceFilter: 5,
                  allowBackgroundLocationUpdates: true,
                  showBackgroundLocationIndicator: true,
                )
              : AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: 5,
                  intervalDuration: const Duration(seconds: 2),
                  foregroundNotificationConfig:
                      const ForegroundNotificationConfig(
                    notificationTitle: 'Dotaro Morning Run',
                    notificationText:
                        'Recording live GPS pace & distance in background',
                    enableWakeLock: true,
                  ),
                );

      _gpsSub = Geolocator.getPositionStream(locationSettings: locSettings)
          .listen(
        (pos) {
          if (!_runActive || _runPaused) return;
          // Discard noisy low-accuracy cell/indoor spikes (> 35m error) after lock
          if (_runPoints.isNotEmpty && pos.accuracy > 35.0) return;
          _hasRealGpsFix = true;
          _runElapsedSec = _computeRunElapsedSec();
          final pt = GpsTrackPoint(
            lat: pos.latitude,
            lng: pos.longitude,
            altitude: pos.altitude,
            timestampMs: DateTime.now().millisecondsSinceEpoch,
          );
          _appendRunPoint(pt);
          liveTickNotifier.value++;
        },
        onError: (_) {
          // Keep continuous Strava clock running safely through brief tunnel/GPS drops
        },
      );
    } catch (_) {
      _gpsStatusError = 'Could not start GPS stream — check Location Settings.';
      notifyListeners();
    }
  }

  void _appendRunPoint(GpsTrackPoint pt) {
    if (_runPoints.isNotEmpty) {
      final prev = _runPoints.last;
      final seg = RunRouteService.haversineMeters(
        prev.lat,
        prev.lng,
        pt.lat,
        pt.lng,
      );
      if (seg >= 2.0 && seg < 600) {
        _runDistanceMeters += seg;
        final dAlt = pt.altitude - prev.altitude;
        if (dAlt > 0.3 && dAlt < 30) _runElevationGain += dAlt;
      }
    }
    _runPoints.add(pt);
    _mapLat = pt.lat;
    _mapLng = pt.lng;

    final elapsedNow = _computeRunElapsedSec();
    final completedKm = (_runDistanceMeters / 1000.0).floor();
    if (completedKm > _lastSplitBoundaryKm) {
      final splitSec = math.max(1, elapsedNow - _lastSplitElapsedSec);
      _runSplits.add(
        RunSplitRecord(kmNumber: completedKm, splitSeconds: splitSec),
      );
      _lastSplitBoundaryKm = completedKm;
      _lastSplitElapsedSec = elapsedNow;
      // Crisp 1 km audio/haptic split chime over AirPods music!
      SoundHaptics.celebrate();
    }
  }

  /// Downsamples long GPS tracks to <= 300 points before persisting to keep
  /// SharedPreferences JSON small, fast, and memory-friendly on 1h+ runs.
  List<GpsTrackPoint> _decimateTrackPoints(
    List<GpsTrackPoint> pts, {
    int maxPoints = 300,
  }) {
    if (pts.length <= maxPoints) return List<GpsTrackPoint>.from(pts);
    final out = <GpsTrackPoint>[];
    final step = (pts.length - 1) / (maxPoints - 1);
    for (var i = 0; i < maxPoints - 1; i++) {
      out.add(pts[(i * step).round()]);
    }
    out.add(pts.last);
    return out;
  }

  void toggleRunPause() {
    if (!_runActive) return;
    final now = DateTime.now();
    if (!_runPaused) {
      _runPaused = true;
      _runPauseStartedAt = now;
      _runElapsedSec = _computeRunElapsedSec();
    } else {
      if (_runPauseStartedAt != null) {
        _runPausedAccumulatedMs +=
            now.difference(_runPauseStartedAt!).inMilliseconds;
      }
      _runPauseStartedAt = null;
      _runPaused = false;
      _runElapsedSec = _computeRunElapsedSec();
    }
    _syncRunDynamicIsland();
    notifyListeners();
  }

  Future<RunSessionLog?> finishMorningRun() async {
    if (!_runActive) return null;
    final finalElapsed = _computeRunElapsedSec();
    _runTickTimer?.cancel();
    await _gpsSub?.cancel();
    _gpsSub = null;

    final log = RunSessionLog(
      id: _uuid.v4(),
      title: _selectedGuideRoute?.title ?? 'Morning Run',
      startedAt: _runStartedAt ?? DateTime.now(),
      distanceMeters: _runDistanceMeters,
      durationSeconds: math.max(10, finalElapsed),
      elevationGainMeters: _runElevationGain,
      calories: (_runDistanceMeters / 1000.0 * 64).round(),
      points: _decimateTrackPoints(_runPoints),
      splits: List<RunSplitRecord>.from(_runSplits),
    );

    if (_runDistanceMeters >= 50) {
      _runHistory = [log, ..._runHistory];
      awardClay(20 + (_runDistanceMeters / 500).round().clamp(0, 40));
      SoundHaptics.celebrate();
    }

    _runActive = false;
    _runPaused = false;
    _runStartedAt = null;
    _runPauseStartedAt = null;
    _runPausedAccumulatedMs = 0;
    _runElapsedSec = 0;
    _runDistanceMeters = 0;
    _runElevationGain = 0;
    LiveActivityService.endKinds(const ['run']);
    notifyListeners();
    await _persist(immediate: true);
    return log;
  }

  Future<void> deleteRunSession(String id) async {
    _runHistory = _runHistory.where((r) => r.id != id).toList();
    notifyListeners();
    await _persist(immediate: true);
  }

  void _syncRunDynamicIsland() {
    if (!_runActive) return;
    final elapsed = _computeRunElapsedSec();
    // Adjust effective start timestamp so iOS timerInterval reflects exact active time!
    final effectiveStart = DateTime.now().subtract(Duration(seconds: elapsed));
    LiveActivityService.startOrUpdateMorningRun(
      title: _selectedGuideRoute?.title ?? 'Morning Run',
      distanceKm: runDistanceKm,
      paceLabel: RunRouteService.formatPace(runCurrentPaceMinPerKm),
      startedAt: effectiveStart,
      isPaused: _runPaused,
      elapsedSeconds: elapsed,
    );
  }

  // =========================================================================
  // FUEL (HYDRATION + CAFFEINE + PROTEIN), SLEEP, CARE, CLEAN STREAKS
  // =========================================================================

  Future<void> logDrink({
    required String name,
    required int ml,
    double hydrationFactor = 1.0,
    int caffeineMg = 0,
  }) async {
    _drinks = [
      DrinkEntry(
        id: _uuid.v4(),
        name: name,
        ml: ml,
        hydrationFactor: hydrationFactor,
        caffeineMg: caffeineMg,
        timestamp: DateTime.now(),
      ),
      ..._drinks,
    ];
    awardClay(4);
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteDrinkEntry(String id) async {
    _drinks = _drinks.where((d) => d.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> logProtein({
    required String label,
    required int grams,
    int calories = 0,
  }) async {
    _proteinLogs = [
      ProteinEntry(
        id: _uuid.v4(),
        label: label,
        grams: grams,
        calories: calories > 0 ? calories : grams * 6,
        timestamp: DateTime.now(),
      ),
      ..._proteinLogs,
    ];
    awardClay(4);
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteProteinEntry(String id) async {
    _proteinLogs = _proteinLogs.where((p) => p.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> logSleep({
    required double hours,
    required int quality,
    String bedtimeLabel = '23:00',
    DateTime? fellAsleepAt,
    DateTime? wokeUpAt,
    bool autoDetected = false,
  }) async {
    final tk = todayKey;
    final isFirstToday = !_sleepLogs.any((s) => s.dateKey == tk);
    _sleepLogs = [
      ..._sleepLogs.where((s) => s.dateKey != tk),
      SleepEntry(
        dateKey: tk,
        hours: hours.clamp(0.5, 16.0),
        quality: quality.clamp(1, 5),
        bedtimeLabel: bedtimeLabel,
        fellAsleepAt: fellAsleepAt,
        wokeUpAt: wokeUpAt,
        autoDetected: autoDetected,
      ),
    ];
    if (isFirstToday) awardClay(8);
    notifyListeners();
    await _persist();
  }

  Future<void> deleteSleepEntry(String dateKey) async {
    _sleepLogs = _sleepLogs.where((s) => s.dateKey != dateKey).toList();
    if (_recentAutoWakeEntry?.dateKey == dateKey) {
      _recentAutoWakeEntry = null;
    }
    notifyListeners();
    await _persist();
  }

  // =========================================================================
  // AUTO-SLEEP DYNAMIC ISLAND CHECK-IN & CUSTOM IDLE TRACKERS
  // =========================================================================

  Future<void> updateAutoSleepConfig(AutoSleepConfig next) async {
    _autoSleepConfig = next;
    notifyListeners();
    await _persist();
  }

  Future<void> addCustomIdleTracker({
    required String name,
    required String promptQuestion,
    int idleMinutesBeforeAsk = 15,
    int confirmGraceMinutes = 5,
    int accentHex = 0xFF6661E8,
  }) async {
    if (name.trim().isEmpty) return;
    _customTrackers = [
      ..._customTrackers,
      CustomIdleTracker(
        id: _uuid.v4(),
        name: name.trim(),
        promptQuestion: promptQuestion.trim().isEmpty
            ? 'Are you still doing ${name.trim()}?'
            : promptQuestion.trim(),
        idleMinutesBeforeAsk: idleMinutesBeforeAsk.clamp(1, 180),
        confirmGraceMinutes: confirmGraceMinutes.clamp(1, 60),
        accentHex: accentHex,
      ),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCustomIdleTracker(String id) async {
    _customTrackers = _customTrackers.where((t) => t.id != id).toList();
    if (_activeIdleSession?.trackerId == id) {
      await cancelActiveIdleSession();
    }
    notifyListeners();
    await _persist();
  }

  void dismissAutoWakeBanner() {
    _recentAutoWakeEntry = null;
    notifyListeners();
  }

  Future<void> adjustRecentAutoWakeMinutes(int deltaMinutes) async {
    final entry = _recentAutoWakeEntry;
    if (entry == null) return;
    final nextHours = double.parse(
      (entry.hours + (deltaMinutes / 60.0)).clamp(0.25, 16.0).toStringAsFixed(2),
    );
    final updated = entry.copyWith(
      hours: nextHours,
      wokeUpAt: entry.wokeUpAt?.add(Duration(minutes: deltaMinutes)),
    );
    _recentAutoWakeEntry = updated;
    _sleepLogs = _sleepLogs
        .map((s) => s.dateKey == entry.dateKey ? updated : s)
        .toList();
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  Future<void> rateRecentAutoWake(int quality) async {
    final entry = _recentAutoWakeEntry;
    if (entry == null) return;
    final updated = entry.copyWith(quality: quality.clamp(1, 5));
    _sleepLogs = _sleepLogs
        .map((s) => s.dateKey == entry.dateKey ? updated : s)
        .toList();
    _recentAutoWakeEntry = null;
    notifyListeners();
    await _persist();
  }

  /// Starts an interactive "Are you sleeping?" Dynamic Island check-in.
  /// If the user does NOT tap "I'm Awake" before [graceSeconds], silence
  /// automatically confirms sleep and counts from [startedAt]!
  Future<void> startSleepCheckIn({
    int? graceSeconds,
    bool startImmediatelyConfirmed = false,
    bool autoArmed = false,
    DateTime? startedAt,
  }) async {
    final now = startedAt ?? DateTime.now();
    if (!autoArmed) _sleepSuppressedUntil = null;
    final grace = graceSeconds ?? (_autoSleepConfig.confirmGraceMinutes * 60);
    final expires = startImmediatelyConfirmed
        ? null
        : now.add(Duration(seconds: grace.clamp(10, 3600)));

    _activeIdleSession = ActiveIdleSession(
      trackerId: 'sleep',
      trackerName: 'Sleep',
      promptQuestion: 'Are you sleeping?',
      startedAt: now,
      checkExpiresAt: expires,
      confirmed: startImmediatelyConfirmed,
      autoArmed: autoArmed,
      accentHex: 0xFF6661E8,
    );

    if (startImmediatelyConfirmed) {
      await LiveActivityService.startOrUpdateSleepActive(
        trackerName: 'Sleep',
        startedAt: now,
      );
    } else {
      await LiveActivityService.startOrUpdateSleepCheck(
        trackerName: 'Sleep',
        promptQuestion: 'Are you sleeping?',
        startedAt: now,
        autoConfirmAt: expires!,
      );
    }
    _ensureIdleTicker();
    notifyListeners();
    await _persist();
  }

  /// Starts the exact same Dynamic Island auto-confirm flow for ANY custom tracker!
  Future<void> startCustomTrackerCheckIn(
    CustomIdleTracker tracker, {
    int? graceSeconds,
    bool startImmediatelyConfirmed = false,
  }) async {
    final now = DateTime.now();
    final grace = graceSeconds ?? (tracker.confirmGraceMinutes * 60);
    final expires = startImmediatelyConfirmed
        ? null
        : now.add(Duration(seconds: grace.clamp(10, 3600)));

    _activeIdleSession = ActiveIdleSession(
      trackerId: tracker.id,
      trackerName: tracker.name,
      promptQuestion: tracker.promptQuestion,
      startedAt: now,
      checkExpiresAt: expires,
      confirmed: startImmediatelyConfirmed,
      accentHex: tracker.accentHex,
    );

    if (startImmediatelyConfirmed) {
      await LiveActivityService.startOrUpdateSleepActive(
        trackerName: tracker.name,
        startedAt: now,
      );
    } else {
      await LiveActivityService.startOrUpdateSleepCheck(
        trackerName: tracker.name,
        promptQuestion: tracker.promptQuestion,
        startedAt: now,
        autoConfirmAt: expires!,
      );
    }
    _ensureIdleTicker();
    notifyListeners();
    await _persist();
  }

  Future<void> confirmActiveIdleSession() async {
    final s = _activeIdleSession;
    if (s == null || s.confirmed) return;
    _activeIdleSession = s.copyWith(confirmed: true, clearCheckExpires: true);
    await LiveActivityService.startOrUpdateSleepActive(
      trackerName: s.trackerName,
      startedAt: s.startedAt,
    );
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  /// User tapped "I'm Awake / Cancel" — immediately discards check-in with 0 logged
  /// AND suppresses overnight gap resurrection for that night when user explicitly cancelled!
  Future<void> cancelActiveIdleSession({
    DateTime? at,
    bool suppressOvernightFallback = true,
  }) async {
    final clock = at ?? DateTime.now();
    _idleSessionTicker?.cancel();
    _activeIdleSession = null;
    _lastActiveAt = clock;
    if (suppressOvernightFallback) {
      _sleepSuppressedUntil = clock.add(const Duration(hours: 8));
    }
    await LiveActivityService.endKinds(const ['sleep_check', 'sleep_active']);
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  /// Finishes an active Sleep or Custom Tracker session and records exact duration!
  /// Stamps `_lastActiveAt` so immediate post-resume reconciliation NEVER double-logs!
  Future<void> finishActiveIdleSession({
    int quality = 4,
    bool autoDetected = false,
    DateTime? endedAt,
  }) async {
    final s = _activeIdleSession;
    if (s == null) return;
    final wake = endedAt ?? DateTime.now();
    final totalMins = math.max(1, wake.difference(s.startedAt).inMinutes);

    _idleSessionTicker?.cancel();
    _activeIdleSession = null;
    _lastActiveAt = wake;
    await LiveActivityService.endKinds(const ['sleep_check', 'sleep_active']);

    if (s.isSleep) {
      final hrs = double.parse((totalMins / 60.0).clamp(0.2, 16.0).toStringAsFixed(2));
      final bedLabel =
          '${s.startedAt.hour.toString().padLeft(2, '0')}:${s.startedAt.minute.toString().padLeft(2, '0')}';
      final tk = RepeatEngine.dateKey(wake);
      final entry = SleepEntry(
        dateKey: tk,
        hours: hrs,
        quality: quality.clamp(1, 5),
        bedtimeLabel: bedLabel,
        fellAsleepAt: s.startedAt,
        wokeUpAt: wake,
        autoDetected: autoDetected,
      );
      _sleepLogs = [..._sleepLogs.where((e) => e.dateKey != tk), entry];
      _recentAutoWakeEntry = entry;
      awardClay(12);
    } else {
      final rec = CustomTrackerSession(
        id: _uuid.v4(),
        startedAt: s.startedAt,
        endedAt: wake,
        autoConfirmed: autoDetected,
      );
      _customTrackers = _customTrackers
          .map((t) => t.id == s.trackerId
              ? t.copyWith(sessions: [rec, ...t.sessions])
              : t)
          .toList();
      awardClay(10);
    }

    SoundHaptics.checkDone();
    notifyListeners();
    await _persist();
  }

  /// Returns true ONLY if sleep has already been logged for the *current* bedtime
  /// cycle — preventing morning wake logs (e.g. Mon 07:00) from blocking pre-midnight
  /// Auto-Sleep arming that same evening (Mon 23:00), while still blocking immediate
  /// re-arming right after waking up (Mon 07:15)!
  bool _hasSleepLoggedForCurrentNight(DateTime now) {
    final startH = _autoSleepConfig.windowStartHour;
    final endH = _autoSleepConfig.windowEndHour;
    if (startH > endH) {
      if (now.hour >= startH) {
        // Pre-midnight half (e.g. 22:00–23:59): belongs to tomorrow morning's wake date
        final nextMorningKey =
            RepeatEngine.dateKey(now.add(const Duration(days: 1)));
        if (_sleepLogs.any((s) => s.dateKey == nextMorningKey)) return true;
        final nightStart = DateTime(now.year, now.month, now.day, startH);
        return _sleepLogs.any(
          (s) =>
              (s.fellAsleepAt != null && !s.fellAsleepAt!.isBefore(nightStart)) ||
              (s.wokeUpAt != null && now.difference(s.wokeUpAt!).inHours < 4),
        );
      }
      // Post-midnight half (e.g. 00:00–07:59): belongs to today's wake date
      return _sleepLogs.any((s) => s.dateKey == RepeatEngine.dateKey(now));
    }
    // Same-day sleep window (e.g. shift worker 09:00–17:00)
    return _sleepLogs.any((s) => s.dateKey == RepeatEngine.dateKey(now));
  }

  /// Called when phone locks / app moves to background.
  Future<void> onAppPaused([DateTime? nowOverride]) async {
    // Auto-lock PIN-protected Journal & Money tabs whenever user leaves Dotaro!
    if (_journalUnlocked || _moneyUnlocked) {
      lockPrivateTabs();
    }
    final now = nowOverride ?? DateTime.now();
    _lastActiveAt = now;
    final suppressed =
        _sleepSuppressedUntil != null && now.isBefore(_sleepSuppressedUntil!);
    final alreadyLoggedForNight = _hasSleepLoggedForCurrentNight(now);
    if (_activeIdleSession == null &&
        !suppressed &&
        !alreadyLoggedForNight &&
        _autoSleepConfig.enabled &&
        _autoSleepConfig.isInsideSleepWindow(now)) {
      // Automatically arm Dynamic Island "Are you sleeping?" check-in!
      // Marked autoArmed=true so returning within the grace window auto-cancels!
      await startSleepCheckIn(startedAt: now, autoArmed: true);
      await flushPersist();
      return;
    }
    await _persist(immediate: true);
  }

  /// Called when user picks up phone & returns to Dotaro.
  /// - If an auto-armed check-in hasn't expired yet -> user is clearly awake,
  ///   so auto-cancel cleanly with ZERO annoying false sleep prompt!
  /// - If "Are you sleeping?" countdown expired with no Cancel -> auto-confirms!
  /// - If confirmed sleep ran >= minAutoLogMinutes -> auto-logs full night & welcomes wake!
  /// - Even if iOS killed the app overnight -> unattended gap >= minAutoLogMinutes inside
  ///   sleep window still auto-logs exact bedtime -> wake duration!
  Future<void> reconcileIdleSessionOnResume([DateTime? nowOverride]) async {
    final now = nowOverride ?? DateTime.now();
    final active = _activeIdleSession;

    if (active != null) {
      // Quick app-switch / short lock before grace expiry -> user is awake!
      // Don't suppress later bedtime tonight since they might sleep 20m later.
      if (active.autoArmed &&
          !active.confirmed &&
          active.checkExpiresAt != null &&
          now.isBefore(active.checkExpiresAt!)) {
        await cancelActiveIdleSession(
          at: now,
          suppressOvernightFallback: false,
        );
        return;
      }

      var confirmed = active.confirmed;
      if (!confirmed &&
          active.checkExpiresAt != null &&
          !now.isBefore(active.checkExpiresAt!)) {
        confirmed = true;
        _activeIdleSession = active.copyWith(
          confirmed: true,
          clearCheckExpires: true,
        );
      }

      if (confirmed) {
        final elapsedMins = now.difference(active.startedAt).inMinutes;
        final minRequired =
            active.isSleep ? _autoSleepConfig.minAutoLogMinutes : 5;
        if (elapsedMins >= minRequired) {
          await finishActiveIdleSession(autoDetected: true, endedAt: now);
          _lastActiveAt = now;
          return;
        }
      }
      _ensureIdleTicker();
      notifyListeners();
      return;
    }

    // Fallback overnight unattended-phone gap check when app had no active session:
    // NEVER overwrite a sleep entry already logged today, and NEVER resurrect
    // sleep after the user explicitly tapped "I'm Still Awake" tonight!
    final tk = RepeatEngine.dateKey(now);
    final alreadyLoggedToday = _sleepLogs.any((s) => s.dateKey == tk);
    final suppressed =
        _sleepSuppressedUntil != null && now.isBefore(_sleepSuppressedUntil!);
    final last = _lastActiveAt;
    if (!alreadyLoggedToday &&
        !suppressed &&
        last != null &&
        _autoSleepConfig.enabled &&
        _autoSleepConfig.isInsideSleepWindow(last)) {
      final gapMins = now.difference(last).inMinutes;
      if (gapMins >= _autoSleepConfig.minAutoLogMinutes && gapMins <= 16 * 60) {
        final hrs = double.parse((gapMins / 60.0).toStringAsFixed(2));
        final bedLabel =
            '${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';
        final tk = RepeatEngine.dateKey(now);
        final entry = SleepEntry(
          dateKey: tk,
          hours: hrs,
          quality: 4,
          bedtimeLabel: bedLabel,
          fellAsleepAt: last,
          wokeUpAt: now,
          autoDetected: true,
        );
        _sleepLogs = [..._sleepLogs.where((e) => e.dateKey != tk), entry];
        _recentAutoWakeEntry = entry;
        awardClay(12);
        _lastActiveAt = now;
        notifyListeners();
        await _persist();
        return;
      }
    }
    _lastActiveAt = now;
  }

  void _ensureIdleTicker() {
    _idleSessionTicker?.cancel();
    if (_activeIdleSession == null) return;
    _idleSessionTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = _activeIdleSession;
      if (s == null) {
        _idleSessionTicker?.cancel();
        return;
      }
      final now = DateTime.now();
      if (!s.confirmed &&
          s.checkExpiresAt != null &&
          !now.isBefore(s.checkExpiresAt!)) {
        // Silence -> Auto-Confirm Sleeping / Tracking!
        confirmActiveIdleSession();
        return;
      }
      liveTickNotifier.value++;
    });
  }

  Future<void> toggleCareItem(String id) async {
    final tk = todayKey;
    final rewardKey = '${id}_$tk';
    _careItems = _careItems.map((item) {
      if (item.id != id) return item;
      final nextKeys = List<String>.from(item.doneDateKeys);
      if (nextKeys.contains(tk)) {
        nextKeys.remove(tk);
      } else {
        nextKeys.add(tk);
        if (_awardedCareKeys.add(rewardKey)) {
          awardClay(4);
        }
      }
      return item.copyWith(doneDateKeys: nextKeys);
    }).toList();
    // Keep awarded care keys tidy (max 200 recent entries)
    if (_awardedCareKeys.length > 200) {
      _awardedCareKeys = _awardedCareKeys.skip(_awardedCareKeys.length - 120).toSet();
    }
    SoundHaptics.tap();
    notifyListeners();
    await _persist();
  }

  Future<void> addCareItem(String title, {required bool isMorning}) async {
    if (title.trim().isEmpty) return;
    _careItems = [
      ..._careItems,
      CareTrayItem(id: _uuid.v4(), title: title.trim(), isMorning: isMorning),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCareItem(String id) async {
    _careItems = _careItems.where((c) => c.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> addCleanStreak(String title, {double savedPerDay = 0}) async {
    if (title.trim().isEmpty) return;
    _cleanStreaks = [
      CleanStreakModel(
        id: _uuid.v4(),
        title: title.trim(),
        startedAt: DateTime.now(),
        savedPerDay: savedPerDay,
      ),
      ..._cleanStreaks,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> resetCleanStreak(String id) async {
    _cleanStreaks = _cleanStreaks
        .map((c) => c.id == id ? c.copyWith(startedAt: DateTime.now()) : c)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCleanStreak(String id) async {
    _cleanStreaks = _cleanStreaks.where((c) => c.id != id).toList();
    notifyListeners();
    await _persist();
  }

  // =========================================================================
  // MIND — JOURNAL, GRATITUDE JAR, KILN SANCTUARY & REWARDS
  // =========================================================================

  Future<void> logJournal({
    required MoodLevel mood,
    List<String> emotionTags = const [],
    String prompt = '',
    String reflection = '',
    String? dateKey,
  }) async {
    final dk = dateKey ?? todayKey;
    final isFirstForDate = !_journalEntries.any((e) => e.dateKey == dk);
    final entry = JournalEntry(
      dateKey: dk,
      mood: mood,
      emotionTags: emotionTags,
      prompt: prompt,
      reflection: reflection.trim(),
      updatedAt: DateTime.now(),
    );
    _journalEntries = [
      entry,
      ..._journalEntries.where((e) => e.dateKey != dk),
    ];
    if (isFirstForDate) awardClay(10);
    SoundHaptics.checkDone();
    notifyListeners();
    await _persist();
  }

  Future<void> addGratitude(String text) async {
    if (text.trim().isEmpty) return;
    _gratitudeJar = [
      GratitudeEntry(id: _uuid.v4(), text: text.trim(), createdAt: DateTime.now()),
      ..._gratitudeJar,
    ];
    awardClay(6);
    notifyListeners();
    await _persist();
  }

  Future<void> deleteGratitude(String id) async {
    _gratitudeJar = _gratitudeJar.where((g) => g.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<bool> fireKilnVessel(KilnVesselSpec vessel) async {
    if (_unlockedKilnIds.contains(vessel.id)) return true;
    if (_clayDrops < vessel.cost) return false;
    _clayDrops -= vessel.cost;
    _unlockedKilnIds = [..._unlockedKilnIds, vessel.id];
    SoundHaptics.celebrate();
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> addPersonalReward(String title, int cost) async {
    if (title.trim().isEmpty) return;
    _personalRewards = [
      ..._personalRewards,
      PersonalRewardItem(id: _uuid.v4(), title: title.trim(), cost: cost.clamp(5, 500)),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> updatePersonalReward(PersonalRewardItem updated) async {
    _personalRewards = _personalRewards
        .map((r) => r.id == updated.id ? updated : r)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deletePersonalReward(String id) async {
    _personalRewards = _personalRewards.where((r) => r.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<bool> redeemPersonalReward(String id) async {
    final match = _personalRewards.where((r) => r.id == id).firstOrNull;
    if (match == null || _clayDrops < match.cost) return false;
    _clayDrops -= match.cost;
    _personalRewards = _personalRewards
        .map((r) => r.id == id
            ? r.copyWith(redeemedCount: r.redeemedCount + 1)
            : r)
        .toList();
    SoundHaptics.celebrate();
    notifyListeners();
    await _persist();
    return true;
  }

  // =========================================================================
  // VAULT — NOTES, MONEY, JARS, SUBSCRIPTIONS, SHELF & CIRCLE
  // =========================================================================

  Future<void> addNote({
    required String title,
    String body = '',
    List<String> checklistLines = const [],
    bool pinned = false,
  }) async {
    if (title.trim().isEmpty && body.trim().isEmpty) return;
    _notes = [
      PorcelainNote(
        id: _uuid.v4(),
        title: title.trim().isEmpty ? 'Quick Note' : title.trim(),
        body: body.trim(),
        checklist: checklistLines
            .where((l) => l.trim().isNotEmpty)
            .map((l) => NoteCheckLine(text: l.trim()))
            .toList(),
        pinned: pinned,
        updatedAt: DateTime.now(),
      ),
      ..._notes,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> toggleNoteChecklistLine(String noteId, int lineIdx) async {
    _notes = _notes.map((n) {
      if (n.id != noteId || lineIdx < 0 || lineIdx >= n.checklist.length) {
        return n;
      }
      final next = List<NoteCheckLine>.from(n.checklist);
      next[lineIdx] = next[lineIdx].copyWith(done: !next[lineIdx].done);
      return n.copyWith(checklist: next, updatedAt: DateTime.now());
    }).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> toggleNotePin(String noteId) async {
    _notes = _notes
        .map((n) => n.id == noteId ? n.copyWith(pinned: !n.pinned) : n)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> updateNote(PorcelainNote updated) async {
    _notes = _notes
        .map((n) => n.id == updated.id
            ? updated.copyWith(updatedAt: DateTime.now())
            : n)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteNote(String noteId) async {
    _notes = _notes.where((n) => n.id != noteId).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> logExpense({
    required String title,
    required double amount,
    required String category,
  }) async {
    if (amount <= 0) return;
    _expenses = [
      ExpenseEntry(
        id: _uuid.v4(),
        title: title.trim().isEmpty ? category : title.trim(),
        amount: amount,
        category: category,
        timestamp: DateTime.now(),
      ),
      ..._expenses,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> addSavingsJar(String title, double target) async {
    if (title.trim().isEmpty || target <= 0) return;
    _savingsJars = [
      ..._savingsJars,
      SavingsJar(id: _uuid.v4(), title: title.trim(), saved: 0, target: target),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> topUpSavingsJar(String id, double delta) async {
    _savingsJars = _savingsJars
        .map((j) => j.id == id
            ? j.copyWith(saved: (j.saved + delta).clamp(0.0, 999999.0))
            : j)
        .toList();
    if (delta > 0 && _awardedJarKeys.add('${id}_$todayKey')) {
      awardClay(6);
      if (_awardedJarKeys.length > 200) {
        _awardedJarKeys =
            _awardedJarKeys.skip(_awardedJarKeys.length - 120).toSet();
      }
    }
    notifyListeners();
    await _persist();
  }

  Future<void> deleteSavingsJar(String id) async {
    _savingsJars = _savingsJars.where((j) => j.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> addSubscription({
    required String name,
    required double amount,
    required int billingDay,
  }) async {
    if (name.trim().isEmpty || amount <= 0) return;
    _subscriptions = [
      ..._subscriptions,
      SubscriptionRadarItem(
        id: _uuid.v4(),
        name: name.trim(),
        amount: amount,
        billingDay: billingDay.clamp(1, 31),
      ),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> deleteSubscription(String id) async {
    _subscriptions = _subscriptions.where((s) => s.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteExpense(String id) async {
    _expenses = _expenses.where((e) => e.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<BillDeadlineItem?> addBillDeadline({
    required String title,
    required double amount,
    required DateTime dueDate,
    String category = 'Bills',
    bool recurringMonthly = true,
    String? linkedDeadlineId,
    String notes = '',
  }) async {
    if (title.trim().isEmpty || amount <= 0) return null;
    final bill = BillDeadlineItem(
      id: _uuid.v4(),
      title: title.trim(),
      amount: amount,
      dueDate: dueDate,
      category: category,
      recurringMonthly: recurringMonthly,
      linkedDeadlineId: linkedDeadlineId,
      notes: notes.trim(),
    );
    _bills = [..._bills, bill];
    notifyListeners();
    await _persist();
    return bill;
  }

  Future<BillDeadlineItem?> markBillPaid(
    String id, {
    bool alsoLogExpense = true,
  }) async {
    final match = _bills.where((b) => b.id == id).firstOrNull;
    if (match == null) return null;

    if (alsoLogExpense) {
      _expenses = [
        ExpenseEntry(
          id: _uuid.v4(),
          title: 'Bill · ${match.title}',
          amount: match.amount,
          category: match.category,
          timestamp: DateTime.now(),
        ),
        ..._expenses,
      ];
    }

    _bills = _bills.map((b) {
      if (b.id != id) return b;
      if (b.recurringMonthly) {
        return b.copyWith(dueDate: b.nextMonthlyDueDate, paid: false);
      }
      return b.copyWith(paid: true);
    }).toList();

    awardClay(10);
    SoundHaptics.checkDone();
    notifyListeners();
    await _persist();
    return match;
  }

  Future<void> restoreBillSnapshot(
    BillDeadlineItem snapshot, {
    String? removeExpenseId,
  }) async {
    _bills = _bills.map((b) => b.id == snapshot.id ? snapshot : b).toList();
    if (removeExpenseId != null) {
      _expenses = _expenses.where((e) => e.id != removeExpenseId).toList();
    }
    notifyListeners();
    await _persist();
  }

  Future<void> deleteBillDeadline(String id) async {
    _bills = _bills.where((b) => b.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> addShelfItem({
    required String title,
    required ShelfCategory category,
    int total = 100,
    String notes = '',
  }) async {
    if (title.trim().isEmpty) return;
    _shelfItems = [
      ShelfItem(
        id: _uuid.v4(),
        title: title.trim(),
        category: category,
        total: math.max(1, total),
        notes: notes.trim(),
      ),
      ..._shelfItems,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> updateShelfItem(ShelfItem updated) async {
    _shelfItems = _shelfItems
        .map((s) => s.id == updated.id ? updated : s)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteShelfItem(String id) async {
    if (_readingShelfItemId == id) {
      _readingTimer?.cancel();
      _readingShelfItemId = null;
      _readingSessionSec = 0;
    }
    _shelfItems = _shelfItems.where((s) => s.id != id).toList();
    notifyListeners();
    await _persist();
  }

  void startReadingSession(String shelfItemId) {
    _readingTimer?.cancel();
    _readingShelfItemId = shelfItemId;
    _readingSessionSec = 0;
    _readingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _readingSessionSec++;
      liveTickNotifier.value++;
    });
    notifyListeners();
  }

  Future<void> stopReadingSession({int pagesReadDelta = 0}) async {
    _readingTimer?.cancel();
    final id = _readingShelfItemId;
    final secs = _readingSessionSec;
    _readingShelfItemId = null;
    _readingSessionSec = 0;
    if (id != null) {
      _shelfItems = _shelfItems.map((s) {
        if (s.id != id) return s;
        return s.copyWith(
          progress: (s.progress + pagesReadDelta).clamp(0, s.total),
          readingSeconds: s.readingSeconds + secs,
        );
      }).toList();
      if (secs >= 30 || pagesReadDelta > 0) awardClay(10);
      await _persist();
    }
    notifyListeners();
  }

  Future<void> addCirclePerson({
    required String name,
    required int month,
    required int day,
    String giftIdeas = '',
  }) async {
    if (name.trim().isEmpty) return;
    _circlePeople = [
      ..._circlePeople,
      CirclePerson(
        id: _uuid.v4(),
        name: name.trim(),
        birthdayMonth: month.clamp(1, 12),
        birthdayDay: day.clamp(1, 31),
        giftIdeas: giftIdeas.trim(),
      ),
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> updateCirclePerson(CirclePerson updated) async {
    _circlePeople = _circlePeople
        .map((p) => p.id == updated.id
            ? updated.copyWith(
                birthdayMonth: updated.birthdayMonth.clamp(1, 12),
                birthdayDay: updated.birthdayDay.clamp(1, 31),
              )
            : p)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteCirclePerson(String id) async {
    _circlePeople = _circlePeople.where((p) => p.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> markCaughtUp(String id) async {
    final tk = todayKey;
    final match = _circlePeople.where((p) => p.id == id).firstOrNull;
    final alreadyToday = match?.lastCaughtUp != null &&
        RepeatEngine.dateKey(match!.lastCaughtUp!) == tk;
    _circlePeople = _circlePeople
        .map((p) => p.id == id ? p.copyWith(lastCaughtUp: DateTime.now()) : p)
        .toList();
    if (!alreadyToday) awardClay(8);
    notifyListeners();
    await _persist();
  }

  Future<void> markSideStoreRefreshedNow() async {
    await updatePrefs(
      _prefs.copyWith(
        sideStoreReminderEnabled: true,
        sideStoreRefreshedAt: DateTime.now(),
      ),
    );
  }

  Future<void> markWeeklyReviewDone() async {
    if (_prefs.lastWeeklyReviewDateKey != todayKey) {
      awardClay(30);
    }
    await updatePrefs(_prefs.copyWith(lastWeeklyReviewDateKey: todayKey));
  }

  /// Build extra JSON fields synced into iOS/Android Home Screen Widgets!
  Map<String, dynamic> buildWidgetExtras() {
    final pinned = pinnedCountdown;
    final clear = caffeineClearTime();
    final clearLabel = clear == null
        ? 'Clear now'
        : 'Clear ${clear.hour.toString().padLeft(2, '0')}:${clear.minute.toString().padLeft(2, '0')}';
    final nextBday = (List<CirclePerson>.from(_circlePeople)
          ..sort((a, b) => a.daysUntilBirthday().compareTo(b.daysUntilBirthday())))
        .firstOrNull;
    final nextBill = unpaidBillsSorted.firstOrNull;
    final nextBillSummary = nextBill != null
        ? () {
            final d = nextBill.daysUntilDue();
            final when = d < 0
                ? 'overdue ${-d}d'
                : (d == 0 ? 'due today' : 'in ${d}d');
            return '${nextBill.title} ${_prefs.currencySymbol}${nextBill.amount.toStringAsFixed(0)} · $when';
          }()
        : 'All bills clear';
    final latestSleep = _sleepLogs.isNotEmpty ? _sleepLogs.last : null;
    final lastSleepLabel = _activeIdleSession != null
        ? '${_activeIdleSession!.trackerName} live'
        : (latestSleep != null
            ? '${latestSleep.hours.toStringAsFixed(1)}h sleep (${latestSleep.bedtimeLabel})'
            : (_autoSleepConfig.enabled ? 'Auto-Sleep armed' : 'Sleep ready'));
    final recentMoods = List.generate(7, (idx) {
      final d = DateTime.now().subtract(Duration(days: 6 - idx));
      final entry = journalForDateKey(RepeatEngine.dateKey(d));
      return entry?.mood.key ?? 'none';
    });
    return {
      'waterMl': todayHydrationMl,
      'waterGoalMl': _prefs.dailyWaterGoalMl,
      'proteinG': todayProteinGrams,
      'proteinGoalG': _prefs.dailyProteinGoalG,
      'caffeineLabel': clearLabel,
      'weeklyWorkouts': weeklyWorkoutCount,
      'weeklyRunKm': double.parse(weeklyRunKm.toStringAsFixed(1)),
      'nextSplitName': _gymSplits.isNotEmpty ? _gymSplits.first.name : 'Push Day',
      'latestPrSummary': _gymHistory.isNotEmpty
          ? '${_gymHistory.first.splitName} · ${_gymHistory.first.prCount} PR'
          : 'Ready to train',
      'todayMood': todayJournal?.mood.label ?? 'Tap to log',
      'todayMoodKey': todayJournal?.mood.key ?? 'none',
      'moodWeek': recentMoods,
      'clayDrops': _clayDrops,
      'kilnCount': _unlockedKilnIds.length,
      'pinnedCountdownTitle': pinned?.title ?? 'No countdown',
      'pinnedCountdownDays': pinned?.daysRemaining() ?? 0,
      'todaySpend': double.parse(todaySpend.toStringAsFixed(2)),
      'dailyBudget': _prefs.dailyBudget,
      'currency': _prefs.currencySymbol,
      'nextBirthdaySummary': nextBday != null
          ? '${nextBday.name} in ${nextBday.daysUntilBirthday()}d'
          : 'Circle up to date',
      'nextBillSummary': nextBillSummary,
      'unpaidBillsCount': unpaidBillsSorted.length,
      'lastSleepLabel': lastSleepLabel,
      'dynamicIslandForAllAlerts': _prefs.dynamicIslandForAllAlerts,
    };
  }

  /// Generates all Life OS reminder notifications (Bill Deadlines, Subscription
  /// Renewals, Circle Birthdays, Auto-Sleep Wind-Down, Hydration Nudges, Study
  /// Flashcards & D-Day Countdowns) merged cleanly into Dotaro's 60-slot planner!
  List<PlannedReminder> buildLifeOsReminders({required DateTime now}) {
    final out = <PlannedReminder>[];
    final cur = _prefs.currencySymbol;
    final today = RepeatEngine.dateOnly(now);

    // 1. Unpaid Bill Deadlines: 3d before, 1d before & Due Day at 09:00 (urgent!)
    for (final bill in unpaidBillsSorted) {
      final dueDay = DateTime(bill.dueDate.year, bill.dueDate.month, bill.dueDate.day, 9, 0);
      final stages = <(Duration, String, String)>[
        (const Duration(days: 3), '3d', 'Bill due in 3 days'),
        (const Duration(days: 1), '1d', 'Bill due tomorrow'),
        (Duration.zero, 'due', 'Bill due today'),
      ];
      for (final st in stages) {
        final fire = dueDay.subtract(st.$1);
        if (!fire.isAfter(now)) continue;
        final id = 'life_bill_${bill.id}_${st.$2}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'vault:money',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: fire,
            kind: 'bill',
            title: '${st.$3}: ${bill.title} ($cur${bill.amount.toStringAsFixed(0)})',
            body: 'Open Vault → Money to mark paid & log your expense.',
            urgent: true,
          ),
        );
      }
    }

    // 2. Subscription Renewals: 2 days advance heads-up at 10:00
    for (final sub in _subscriptions) {
      final days = sub.daysUntilRenewal(now);
      final renewalDay = today.add(Duration(days: days));
      final fire = renewalDay.subtract(const Duration(days: 2)).add(const Duration(hours: 10));
      if (fire.isAfter(now)) {
        final id = 'life_sub_${sub.id}_${RepeatEngine.dateKey(renewalDay)}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'vault:money',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: fire,
            kind: 'bill',
            title: 'Subscription renews in 2d: ${sub.name}',
            body: '$cur${sub.amount.toStringAsFixed(2)} billed on day ${sub.billingDay}.',
            urgent: false,
          ),
        );
      }
    }

    // 3. Circle Birthdays: 1 day before (10:00) & Birthday morning (09:00)
    for (final person in _circlePeople) {
      final days = person.daysUntilBirthday(now);
      if (days > 30) continue;
      final bday = today.add(Duration(days: days));
      final eve = bday.subtract(const Duration(days: 1)).add(const Duration(hours: 10));
      final morning = bday.add(const Duration(hours: 9));
      final giftHint = person.giftIdeas.isNotEmpty
          ? 'Gift idea: ${person.giftIdeas}'
          : 'Send a warm message in Circle!';
      if (eve.isAfter(now)) {
        final id = 'life_bday_eve_${person.id}_${bday.year}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'vault:circle',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: eve,
            kind: 'birthday',
            title: 'Birthday tomorrow: ${person.name}',
            body: giftHint,
            urgent: false,
          ),
        );
      }
      if (morning.isAfter(now)) {
        final id = 'life_bday_day_${person.id}_${bday.year}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'vault:circle',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: morning,
            kind: 'birthday',
            title: 'Happy Birthday to ${person.name}!',
            body: giftHint,
            urgent: true,
          ),
        );
      }
    }

    // 4. Auto-Sleep Bedtime Wind-Down (next 3 nights at windowStartHour:00)
    if (_autoSleepConfig.enabled) {
      for (var d = 0; d < 3; d++) {
        final bed = today
            .add(Duration(days: d, hours: _autoSleepConfig.windowStartHour));
        if (!bed.isAfter(now)) continue;
        final id = 'life_sleep_winddown_${RepeatEngine.dateKey(bed)}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'life:rest',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: bed,
            kind: 'sleep',
            title: 'Bedtime Window · Auto-Sleep Ready',
            body: 'Lock your phone when ready — Dynamic Island will ask if you\'re sleeping.',
            urgent: false,
          ),
        );
      }
    }

    // 5. Hydration Gentle Nudges (11:00, 15:00, 19:00 — auto-suppressed once goal met!)
    if (_prefs.hydrationRemindersEnabled) {
      final goalMetToday = todayHydrationMl >= _prefs.dailyWaterGoalMl;
      for (var d = 0; d < 2; d++) {
        if (d == 0 && goalMetToday) continue;
        for (final hr in const [11, 15, 19]) {
          final fire = today.add(Duration(days: d, hours: hr));
          if (!fire.isAfter(now)) continue;
          final id = 'life_water_${RepeatEngine.dateKey(fire)}_$hr';
          out.add(
            PlannedReminder(
              id: id,
              itemId: 'life:fuel',
              notificationId: NotificationService.stableIdFor(id),
              fireAt: fire,
              kind: 'hydration',
              title: 'Hydration Sip Check',
              body: d == 0
                  ? 'At $todayHydrationMl/${_prefs.dailyWaterGoalMl}ml today — tap +250ml on your Fuel widget.'
                  : 'Stay hydrated toward your ${_prefs.dailyWaterGoalMl}ml goal.',
              urgent: false,
            ),
          );
        }
      }
    }

    // 6. Due Study Flashcards Daily Nudge (18:30)
    final dueCards = _flashcards.where((c) => c.isDue(now)).length;
    if (dueCards > 0) {
      var fire = today.add(const Duration(hours: 18, minutes: 30));
      if (!fire.isAfter(now)) fire = fire.add(const Duration(days: 1));
      final id = 'life_study_${RepeatEngine.dateKey(fire)}';
      out.add(
        PlannedReminder(
          id: id,
          itemId: 'focus:study',
          notificationId: NotificationService.stableIdFor(id),
          fireAt: fire,
          kind: 'study',
          title: '$dueCards Flashcard${dueCards == 1 ? '' : 's'} Ready',
          body: '2-minute spaced repetition keeps memory sharp.',
          urgent: false,
        ),
      );
    }

    // 7. D-Day Countdowns (1 day before & morning of D-Day)
    for (final cd in _countdowns) {
      final days = cd.daysRemaining(now);
      if (days < 0 || days > 14) continue;
      final target = DateTime(cd.targetDate.year, cd.targetDate.month, cd.targetDate.day, 9, 0);
      final eve = target.subtract(const Duration(days: 1));
      if (eve.isAfter(now)) {
        final id = 'life_cd_eve_${cd.id}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'plan:goals',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: eve,
            kind: 'countdown',
            title: 'Tomorrow: ${cd.title}',
            body: '1 day left on your Dotaro D-Day countdown.',
            urgent: true,
          ),
        );
      }
      if (target.isAfter(now)) {
        final id = 'life_cd_day_${cd.id}';
        out.add(
          PlannedReminder(
            id: id,
            itemId: 'plan:goals',
            notificationId: NotificationService.stableIdFor(id),
            fireAt: target,
            kind: 'countdown',
            title: 'Today is D-Day: ${cd.title}',
            body: 'You\'re ready — have a wonderful day!',
            urgent: true,
          ),
        );
      }
    }

    // 8. Optional SideStore 6-Day Auto-Refresh Reminder (iOS Sideloading)
    if (_prefs.sideStoreReminderEnabled) {
      final anchor = _prefs.sideStoreRefreshedAt ?? now;
      final day6 = DateTime(anchor.year, anchor.month, anchor.day, 10, 0)
          .add(const Duration(days: 6));
      final fire = day6.isAfter(now)
          ? day6
          : DateTime(now.year, now.month, now.day, 10, 0)
              .add(const Duration(days: 1));
      final id = 'life_sidestore_${RepeatEngine.dateKey(fire)}';
      out.add(
        PlannedReminder(
          id: id,
          itemId: 'today:flow',
          notificationId: NotificationService.stableIdFor(id),
          fireAt: fire,
          kind: 'sidestore',
          title: 'Refresh Dotaro in SideStore Today',
          body:
              'Day 6 of 7 — tap Refresh in SideStore to keep widgets & Dynamic Island active.',
          urgent: true,
        ),
      );
    }

    return out;
  }

  /// Applies native iOS 17+ interactive widget & Siri actions drained on resume!
  Future<void> applyNativeWidgetActions(Map<String, dynamic> actions) async {
    var changed = false;
    final waterCount = (actions['waterTaps'] as num?)?.toInt() ?? 0;
    for (var i = 0; i < waterCount; i++) {
      await logDrink(name: 'Widget Water', ml: 250);
      changed = true;
    }
    final proteinCount = (actions['proteinTaps'] as num?)?.toInt() ?? 0;
    for (var i = 0; i < proteinCount; i++) {
      await logProtein(label: 'Widget Protein', grams: 25);
      changed = true;
    }
    final moodKey = actions['loggedMoodKey'] as String?;
    if (moodKey != null && moodKey.isNotEmpty) {
      await logJournal(mood: MoodLevel.fromKey(moodKey));
      changed = true;
    }
    if (actions['startMorningRun'] == true) {
      _fitnessSegment = 1;
      navigateTo(DotaroWorld.life, subtab: 'Fitness');
      await startMorningRun();
      changed = true;
    }
    final sleepAction = actions['sleepCheckAction'] as String?;
    final sleepActionMs = (actions['sleepCheckActionEpochMs'] as num?)?.toDouble();
    final actionTime = (sleepActionMs != null && sleepActionMs > 1_000_000_000_000)
        ? DateTime.fromMillisecondsSinceEpoch(sleepActionMs.round())
        : null;
    if (sleepAction == 'cancelled') {
      await cancelActiveIdleSession(at: actionTime);
      changed = true;
    } else if (sleepAction == 'wake_up') {
      await finishActiveIdleSession(autoDetected: false, endedAt: actionTime);
      changed = true;
    } else if (sleepAction == 'confirmed') {
      await confirmActiveIdleSession();
      changed = true;
    }
    final deepLink = (actions['deepLink'] as String?)?.toLowerCase().trim();
    if (deepLink != null && deepLink.isNotEmpty) {
      routeDeepLink(deepLink);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Routes iOS Home Widget & Dynamic Island `dotaro://` taps directly to
  /// their exact World & Subtab!
  void routeDeepLink(String host) {
    switch (host) {
      case 'today' || 'pinned' || 'alert' || 'sidestore':
        navigateTo(DotaroWorld.today, subtab: 'Flow');
      case 'plan':
        navigateTo(DotaroWorld.plan, subtab: 'Calendar');
      case 'countdown' || 'goals':
        navigateTo(DotaroWorld.plan, subtab: 'Goals');
      case 'focus':
        navigateTo(DotaroWorld.focus, subtab: 'Timer');
      case 'audio' || 'music':
        navigateTo(DotaroWorld.focus, subtab: 'Audio');
      case 'routine':
        navigateTo(DotaroWorld.focus, subtab: 'Rituals');
      case 'study':
        navigateTo(DotaroWorld.focus, subtab: 'Study');
      case 'life' || 'fuel' || 'hydration':
        navigateTo(DotaroWorld.life, subtab: 'Fuel');
      case 'run':
        _fitnessSegment = 1;
        navigateTo(DotaroWorld.life, subtab: 'Fitness');
      case 'hiit':
        _fitnessSegment = 2;
        navigateTo(DotaroWorld.life, subtab: 'Fitness');
      case 'fitness' || 'gym_rest':
        _fitnessSegment = 0;
        navigateTo(DotaroWorld.life, subtab: 'Fitness');
      case 'rest' || 'sleep_check' || 'sleep_active' || 'sleep_watch':
        navigateTo(DotaroWorld.life, subtab: 'Rest');
      case 'mind':
        navigateTo(DotaroWorld.mind, subtab: 'Journal');
      case 'circle' || 'birthday':
        navigateTo(DotaroWorld.vault, subtab: 'Circle');
      case 'vault' || 'bill' || 'money':
        navigateTo(DotaroWorld.vault, subtab: 'Money');
      default:
        break;
    }
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _ritualTimer?.cancel();
    _gymElapsedTimer?.cancel();
    _gymRestTimer?.cancel();
    _hiitTimer?.cancel();
    _runTickTimer?.cancel();
    _readingTimer?.cancel();
    _idleSessionTicker?.cancel();
    _gpsSub?.cancel();
    activeWorldNotifier.dispose();
    liveTickNotifier.dispose();
    livingSkyNotifier.dispose();
    super.dispose();
  }
}
