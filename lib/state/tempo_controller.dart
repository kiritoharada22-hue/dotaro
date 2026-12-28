import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/app_database.dart';
import '../domain/life_os_models.dart';
import '../domain/models.dart';
import '../domain/quick_add_parser.dart';
import '../domain/repeat_engine.dart';
import '../domain/streak_engine.dart';
import '../services/ambient_sound_service.dart';
import '../services/backup_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/focus_audio_service.dart';
import '../services/google_calendar_service.dart';
import '../services/ics_service.dart';
import '../services/live_activity_service.dart';
import '../services/notification_service.dart';
import '../services/sound_haptics.dart';
import '../services/v3_device_services.dart';
import '../services/widget_sync_service.dart';
import 'life_os_controller.dart';

class TempoController extends ChangeNotifier {
  TempoController({
    required this.db,
    NotificationService? notificationService,
    WidgetSyncService? widgetSyncService,
    CloudSyncService? cloudSyncService,
    GoogleCalendarService? googleCalendarService,
  })  : notifications = notificationService ?? NotificationService(),
        widgetSync = widgetSyncService ?? WidgetSyncService(),
        cloudSync = cloudSyncService ?? CloudSyncService(),
        googleCalendar = googleCalendarService ?? GoogleCalendarService();

  static const _settingsKey = 'tempo_app_settings_v1';
  static const _seededKey = 'tempo_seeded_v1';
  static const _activeFocusKey = 'tempo_active_focus_v1';
  static const _uuid = Uuid();

  final AppDatabase db;
  final NotificationService notifications;
  final WidgetSyncService widgetSync;
  final CloudSyncService cloudSync;
  final GoogleCalendarService googleCalendar;
  final VoiceCaptureService voiceService = VoiceCaptureService();
  final LocationProximityService locationService = LocationProximityService();
  final TimetablePhotoService timetablePhotoService = TimetablePhotoService();
  final LifeOsController lifeOs = LifeOsController();

  /// Dedicated listenable for Theme/Settings so MaterialApp only rebuilds on
  /// theme/settings changes instead of every checkbox tick.
  final ValueNotifier<AppSettings> settingsListenable =
      ValueNotifier<AppSettings>(const AppSettings());

  AppSettings get settings => settingsListenable.value;

  List<TempoItemModel> _items = const [];
  List<TempoItemModel> get items => _items;

  List<TempoItemModel> get inboxItems =>
      _items.where((i) => i.isInbox).toList();

  DailyEnergyLevel? energyFor(DateTime day) =>
      settings.energyForDateKey(RepeatEngine.dateKey(day));

  FocusSoundscape get focusSoundscape =>
      FocusSoundscape.fromKey(settings.focusSoundscape);

  int get lifetimeRoutineCompletions {
    final routineIds = _items
        .where((i) => i.type == ItemType.routine)
        .map((i) => i.id)
        .toSet();
    return _completions
        .where(
          (c) =>
              c.state == CompletionState.done && routineIds.contains(c.itemId),
        )
        .length;
  }

  int get lifetimeFocusMinutes =>
      _focusSessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);

  int get focusMinutesLast7Days {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return _focusSessions
        .where((s) => s.startedAt.isAfter(cutoff))
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  }

  double get routineCompletionRateLast7Days {
    final routines = _items
        .where((i) => !i.isDeleted && i.type == ItemType.routine)
        .toList();
    if (routines.isEmpty) return 0.0;
    final cells = StreakEngine.buildHeatmap(
      routines: routines,
      completions: _completions,
      today: DateTime.now(),
      days: 7,
    );
    var done = 0;
    var total = 0;
    for (final c in cells) {
      done += c.doneCount;
      total += c.totalCount;
    }
    if (total == 0) return 0.0;
    return (done / total).clamp(0.0, 1.0);
  }

  int get firedVesselsCount =>
      _focusSessions.where((s) => s.completed).length;

  PeakRhythmInsight? get peakRhythm {
    final routines = _items
        .where((i) => !i.isDeleted && i.type == ItemType.routine)
        .toList();
    return StreakEngine.computePeakRhythm(
      routines: routines,
      completions: _completions,
    );
  }

  /// Total scheduled minutes on [day] (excluding all-day banners) for the
  /// Daily Calm Capacity Bar.
  int scheduledMinutesForDay(DateTime day) {
    final occs = RepeatEngine.schedulesForDay(
      _items,
      day,
      holidayMode: settings.holidayMode,
      holidayStart: settings.holidayStart,
      holidayEnd: settings.holidayEnd,
    );
    var total = 0;
    for (final occ in occs) {
      if (occ.item.isAllDay) continue;
      total += occ.end.difference(occ.start).inMinutes.clamp(15, 720);
      total += occ.item.bufferMinutes;
    }
    return total;
  }

  int routineProgressFor(String itemId, DateTime day) {
    final key = '${itemId}_${RepeatEngine.dateKey(day)}';
    return settings.routineProgressCounts[key] ?? 0;
  }

  List<CompletionRecord> _completions = const [];
  List<CompletionRecord> get completions => _completions;

  List<TemplateModel> _templates = const [];
  List<TemplateModel> get templates => _templates;

  List<FocusSessionModel> _focusSessions = const [];
  List<FocusSessionModel> get focusSessions => _focusSessions;

  WidgetSnapshot? _widgetSnapshot;
  WidgetSnapshot get widgetSnapshot =>
      _widgetSnapshot ??
      widgetSync.buildSnapshot(
        items: _items,
        completions: _completions,
        settings: settings,
      );

  bool _ready = false;
  bool get ready => _ready;

  bool _syncing = false;
  bool get syncing => _syncing;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  /// Emits item IDs when user taps a notification to open ItemDetailScreen.
  final StreamController<String> _openItemController =
      StreamController<String>.broadcast();
  Stream<String> get openItemStream => _openItemController.stream;
  String? _pendingLaunchItemId;
  String? consumePendingLaunchItemId() {
    final id = _pendingLaunchItemId;
    _pendingLaunchItemId = null;
    return id;
  }

  // ---- Persistent Wall-Clock Pomodoro & Flowtime Engine (survives tab switches & backgrounding!) ----
  Timer? _focusTicker;
  int _focusPresetIndex = 0;
  int _focusTotalSeconds = 25 * 60;
  int _focusPausedRemaining = 25 * 60;
  DateTime? _focusEndsAt;
  bool _focusIsBreak = false;
  bool _focusIsFlowtime = false;
  DateTime? _focusFlowStartedAt;
  int _focusFlowPausedElapsed = 0;
  bool _firedHalfPulse = false;
  bool _firedFiveMinPulse = false;
  String? _focusItemId;
  String? _pinnedIslandItemId;
  String? _lastFocusNotice;

  static const focusPresets = [
    (label: '25m', mins: 25, isBreak: false, isFlowtime: false),
    (label: '50m', mins: 50, isBreak: false, isFlowtime: false),
    (label: 'Flow', mins: 0, isBreak: false, isFlowtime: true),
    (label: 'Break', mins: 5, isBreak: true, isFlowtime: false),
  ];

  int get focusPresetIndex => _focusPresetIndex;
  int get focusTotalSeconds => _focusTotalSeconds;
  bool get focusRunning =>
      _focusIsFlowtime ? _focusFlowStartedAt != null : _focusEndsAt != null;
  bool get focusIsBreak => _focusIsBreak;
  bool get focusIsFlowtime => _focusIsFlowtime;
  String? get focusItemId => _focusItemId;
  String? get pinnedIslandItemId => _pinnedIslandItemId;
  TempoItemModel? get focusLinkedItem => _focusItemId == null
      ? null
      : _items.where((i) => i.id == _focusItemId && !i.isDeleted).firstOrNull;
  bool get focusHasActiveSession => _focusIsFlowtime
      ? (_focusFlowStartedAt != null || _focusFlowPausedElapsed > 0)
      : (_focusEndsAt != null ||
          (_focusPausedRemaining > 0 &&
              _focusPausedRemaining < _focusTotalSeconds));

  String? consumeFocusNotice() {
    final msg = _lastFocusNotice;
    _lastFocusNotice = null;
    return msg;
  }

  int get focusRemainingSeconds {
    if (_focusIsFlowtime) return focusElapsedSeconds;
    if (_focusEndsAt == null) return _focusPausedRemaining;
    final rem = _focusEndsAt!.difference(DateTime.now()).inSeconds;
    return rem.clamp(0, _focusTotalSeconds);
  }

  int get focusElapsedSeconds {
    if (_focusIsFlowtime) {
      if (_focusFlowStartedAt == null) return _focusFlowPausedElapsed;
      return (_focusFlowPausedElapsed +
              DateTime.now().difference(_focusFlowStartedAt!).inSeconds)
          .clamp(0, 86400);
    }
    return (_focusTotalSeconds - focusRemainingSeconds)
        .clamp(0, _focusTotalSeconds);
  }

  /// Flowtime Science: earn 1 minute of calm recharge for every 5 minutes of flow.
  int get flowEarnedBreakMinutes =>
      (focusElapsedSeconds / 300).round().clamp(1, 30);

  void selectFocusPreset(int idx) {
    _focusTicker?.cancel();
    _focusEndsAt = null;
    _focusFlowStartedAt = null;
    _focusFlowPausedElapsed = 0;
    _firedHalfPulse = false;
    _firedFiveMinPulse = false;
    AmbientSoundService.stop();
    LiveActivityService.endKinds(const ['focus']);
    notifications.cancelFocusTimerAlert();
    final p = focusPresets[idx.clamp(0, focusPresets.length - 1)];
    _focusPresetIndex = idx.clamp(0, focusPresets.length - 1);
    _focusIsBreak = p.isBreak;
    _focusIsFlowtime = p.isFlowtime;
    _focusTotalSeconds = (p.mins > 0 ? p.mins : 25) * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _persistFocusState();
    notifyListeners();
  }

  /// Sets a custom sculpted clay dial duration (`5..90` minutes) when paused.
  void setCustomFocusMinutes(int minutes) {
    if (focusRunning) return;
    final clamped = minutes.clamp(5, 90);
    _focusIsFlowtime = false;
    _focusIsBreak = false;
    _focusPresetIndex = clamped >= 45 ? 1 : 0;
    _focusTotalSeconds = clamped * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _firedHalfPulse = false;
    _firedFiveMinPulse = false;
    _persistFocusState();
    notifyListeners();
  }

  /// Ends a Flowtime sprint, logs the elapsed minutes, and immediately launches
  /// the earned break!
  Future<void> startEarnedFlowBreak() async {
    final earned = flowEarnedBreakMinutes;
    final elapsedMins = (focusElapsedSeconds / 60).round();
    _focusTicker?.cancel();
    _focusFlowStartedAt = null;
    _focusFlowPausedElapsed = 0;
    AmbientSoundService.stop();
    if (elapsedMins >= 1) {
      await logFocusSession(
        itemId: focusLinkedItem?.id,
        durationMinutes: elapsedMins.clamp(1, 360),
        completed: true,
      );
    }
    _focusPresetIndex = 3;
    _focusIsBreak = true;
    _focusIsFlowtime = false;
    _focusTotalSeconds = earned * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _lastFocusNotice =
        'Logged ${elapsedMins}m Flowtime · starting earned ${earned}m recharge.';
    toggleFocusStartPause();
  }

  Future<bool> pinItemToDynamicIsland(TempoItemModel item) async {
    if (_pinnedIslandItemId == item.id) {
      await unpinDynamicIsland();
      return false;
    }
    final ok = await LiveActivityService.pinItemToIsland(item);
    _pinnedIslandItemId = ok ? item.id : null;
    notifyListeners();
    return ok;
  }

  Future<void> unpinDynamicIsland() async {
    _pinnedIslandItemId = null;
    notifyListeners();
    await LiveActivityService.endKinds(const ['pinned']);
  }

  Future<void> setFocusSoundscape(
    FocusSoundscape mode, {
    bool previewNow = false,
    double? volume,
  }) async {
    final vol = (volume ?? settings.ambientVolume).clamp(0.0, 1.0);
    await updateSettings(
      settings.copyWith(
        focusSoundscape: mode.key,
        ambientVolume: vol,
      ),
    );
    AmbientSoundService.setSoundscape(
      mode,
      playing: focusRunning || previewNow,
      volume: vol,
    );
  }

  Future<void> setAmbientVolume(double volume) async {
    final v = volume.clamp(0.0, 1.0);
    AmbientSoundService.setVolume(v);
    await updateSettings(settings.copyWith(ambientVolume: v));
  }

  Future<void> selectRadioStation(String stationId) async {
    await updateSettings(settings.copyWith(selectedRadioStationId: stationId));
  }

  Future<void> addFocusMediaLink(FocusMediaLink link) async {
    final next = [link, ...settings.savedFocusLinks];
    await updateSettings(settings.copyWith(savedFocusLinks: next));
  }

  Future<void> removeFocusMediaLink(String linkId) async {
    final next =
        settings.savedFocusLinks.where((l) => l.id != linkId).toList();
    await updateSettings(settings.copyWith(savedFocusLinks: next));
  }

  void dismissFocusTimer() {
    selectFocusPreset(_focusPresetIndex);
  }

  void setFocusLinkedItem(String? itemId) {
    _focusItemId = itemId;
    _persistFocusState();
    notifyListeners();
  }

  void startFocusFor(TempoItemModel? item) {
    // Never silently overwrite an active or mid-pause sprint's linked task!
    if (item != null && _focusItemId != item.id && !focusHasActiveSession) {
      _focusItemId = item.id;
      _persistFocusState();
      notifyListeners();
    }
  }

  /// Dedicated 1-second focus tick notifier so active Pomodoro timers never
  /// trigger full-shell rebuilds across unrelated worlds!
  final ValueNotifier<int> focusTickNotifier = ValueNotifier<int>(0);

  void _ensureFocusTickerRunning() {
    _focusTicker?.cancel();
    _focusTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_focusIsFlowtime) {
        if (_focusFlowStartedAt == null) return;
        final elapsed = focusElapsedSeconds;
        // Subtle 25m flow rhythm pulse if haptic pulses are enabled
        if (settings.hapticPulseEnabled && elapsed > 0 && elapsed % 1500 == 0) {
          SoundHaptics.tap();
        }
        focusTickNotifier.value++;
        return;
      }
      if (_focusEndsAt == null) return;
      final rem = focusRemainingSeconds;
      if (settings.hapticPulseEnabled && !_focusIsBreak) {
        final half = _focusTotalSeconds ~/ 2;
        if (!_firedHalfPulse && half >= 120 && rem <= half && rem > half - 2) {
          _firedHalfPulse = true;
          SoundHaptics.tap();
        }
        if (!_firedFiveMinPulse &&
            _focusTotalSeconds >= 600 &&
            rem <= 300 &&
            rem > 298) {
          _firedFiveMinPulse = true;
          SoundHaptics.tap();
        }
      }
      if (!DateTime.now().isBefore(_focusEndsAt!)) {
        completeFocusNow();
      } else {
        focusTickNotifier.value++;
      }
    });
  }

  Future<void> _persistFocusState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!focusHasActiveSession) {
        await prefs.remove(_activeFocusKey);
        return;
      }
      await prefs.setString(
        _activeFocusKey,
        jsonEncode({
          'presetIndex': _focusPresetIndex,
          'totalSeconds': _focusTotalSeconds,
          'pausedRemaining': _focusPausedRemaining,
          'endsAt': _focusEndsAt?.toIso8601String(),
          'isBreak': _focusIsBreak,
          'isFlowtime': _focusIsFlowtime,
          'flowStartedAt': _focusFlowStartedAt?.toIso8601String(),
          'flowPausedElapsed': _focusFlowPausedElapsed,
          'itemId': _focusItemId,
        }),
      );
    } catch (_) {}
  }

  Future<void> _restoreFocusState(SharedPreferences prefs) async {
    final raw = prefs.getString(_activeFocusKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _focusPresetIndex = ((map['presetIndex'] as num?)?.toInt() ?? 0)
          .clamp(0, focusPresets.length - 1);
      _focusTotalSeconds =
          ((map['totalSeconds'] as num?)?.toInt() ?? 25 * 60).clamp(60, 7200);
      _focusPausedRemaining =
          ((map['pausedRemaining'] as num?)?.toInt() ?? _focusTotalSeconds)
              .clamp(0, _focusTotalSeconds);
      _focusIsBreak = map['isBreak'] as bool? ?? false;
      _focusIsFlowtime = map['isFlowtime'] as bool? ?? false;
      _focusFlowPausedElapsed =
          ((map['flowPausedElapsed'] as num?)?.toInt() ?? 0).clamp(0, 86400);
      _focusItemId = map['itemId'] as String?;
      if (_focusIsFlowtime) {
        final flowStartStr = map['flowStartedAt'] as String?;
        final parsedStart =
            flowStartStr != null ? DateTime.tryParse(flowStartStr) : null;
        if (parsedStart != null) {
          _focusFlowStartedAt = parsedStart;
          _ensureFocusTickerRunning();
        }
        return;
      }
      final endsAtStr = map['endsAt'] as String?;
      final parsedEnd = endsAtStr != null ? DateTime.tryParse(endsAtStr) : null;
      if (parsedEnd != null) {
        _focusEndsAt = parsedEnd;
        if (!DateTime.now().isBefore(parsedEnd)) {
          await completeFocusNow();
        } else {
          _ensureFocusTickerRunning();
        }
      }
    } catch (_) {}
  }

  void toggleFocusStartPause() {
    if (_focusIsFlowtime) {
      if (_focusFlowStartedAt != null) {
        _focusFlowPausedElapsed = focusElapsedSeconds;
        _focusFlowStartedAt = null;
        _focusTicker?.cancel();
        AmbientSoundService.stop();
        LiveActivityService.endKinds(const ['focus']);
        _persistFocusState();
        notifyListeners();
        return;
      }
      _focusFlowStartedAt = DateTime.now();
      _pinnedIslandItemId = null;
      AmbientSoundService.setSoundscape(
        focusSoundscape,
        playing: true,
        volume: settings.ambientVolume,
      );
      _ensureFocusTickerRunning();
      _persistFocusState();
      notifyListeners();
      return;
    }

    if (_focusEndsAt != null) {
      // Pause: freeze exact remaining wall-clock seconds
      _focusPausedRemaining = focusRemainingSeconds;
      _focusEndsAt = null;
      _focusTicker?.cancel();
      AmbientSoundService.stop();
      notifications.cancelFocusTimerAlert();
      final now = DateTime.now();
      LiveActivityService.startOrUpdateFocus(
        title: focusLinkedItem?.title ??
            (_focusIsBreak ? 'Calm Recharge' : 'Deep Focus'),
        isBreak: _focusIsBreak,
        startedAt: now,
        endsAt: now.add(Duration(seconds: _focusPausedRemaining)),
        isPaused: true,
        pausedRemainingSeconds: _focusPausedRemaining,
      );
      _persistFocusState();
      notifyListeners();
      return;
    }

    if (_focusPausedRemaining <= 0) {
      _focusPausedRemaining = _focusTotalSeconds;
      _firedHalfPulse = false;
      _firedFiveMinPulse = false;
    }
    final now = DateTime.now();
    _focusEndsAt = now.add(Duration(seconds: _focusPausedRemaining));
    _pinnedIslandItemId = null;
    AmbientSoundService.setSoundscape(
      focusSoundscape,
      playing: true,
      volume: settings.ambientVolume,
    );
    LiveActivityService.startOrUpdateFocus(
      title: focusLinkedItem?.title ??
          (_focusIsBreak ? 'Calm Recharge' : 'Deep Focus'),
      isBreak: _focusIsBreak,
      startedAt: now.subtract(
        Duration(seconds: _focusTotalSeconds - _focusPausedRemaining),
      ),
      endsAt: _focusEndsAt!,
      isPaused: false,
      pausedRemainingSeconds: _focusPausedRemaining,
    );
    notifications.scheduleFocusTimerAlert(
      endsAt: _focusEndsAt!,
      isBreak: _focusIsBreak,
      taskTitle: focusLinkedItem?.title,
      notificationSound: settings.notificationSound,
    );
    _ensureFocusTickerRunning();
    _persistFocusState();
    notifyListeners();
  }

  Future<void> completeFocusNow() async {
    final loggedMins = _focusIsFlowtime
        ? (focusElapsedSeconds / 60).round().clamp(1, 360)
        : (_focusTotalSeconds / 60).round().clamp(1, 240);
    _focusTicker?.cancel();
    _focusEndsAt = null;
    _focusPausedRemaining = 0;
    _focusFlowStartedAt = null;
    _focusFlowPausedElapsed = 0;
    _firedHalfPulse = false;
    _firedFiveMinPulse = false;
    AmbientSoundService.stop();
    await LiveActivityService.endKinds(const ['focus']);
    await notifications.cancelFocusTimerAlert();
    await _persistFocusState();

    final linked = focusLinkedItem;
    if (!_focusIsBreak) {
      await logFocusSession(
        itemId: linked?.id,
        durationMinutes: loggedMins,
        completed: true,
      );
    }
    SoundHaptics.celebrate();
    _lastFocusNotice = _focusIsBreak
        ? 'Break finished — ready for your next focus block.'
        : (linked != null
            ? 'Fired a new vessel · logged ${loggedMins}m on "${linked.title}".'
            : 'Fired a new ceramic vessel · logged ${loggedMins}m focus.');
    notifyListeners();
  }

  /// Reconciles actions queued while the app was closed by iOS 17+ Interactive
  /// Home Screen Widgets (`ToggleRoutineIntent`) and Siri / Action Button.
  Future<void> _reconcileNativeIosActions() async {
    final actions = await LiveActivityService.drainPendingNativeActions();
    if (actions.isEmpty) return;

    final toggledIds = (actions['toggledRoutineIds'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
    for (final id in toggledIds) {
      final item = _items.where((i) => i.id == id && !i.isDeleted).firstOrNull;
      if (item != null) {
        await markItemDone(item);
      }
    }

    final siriInboxTitles = (actions['siriInboxTitles'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    for (final title in siriInboxTitles) {
      await captureInboxThought(title);
    }

    final startFocusMins = (actions['startFocusMinutes'] as num?)?.toInt();
    if (startFocusMins != null && startFocusMins > 0 && !focusRunning) {
      setCustomFocusMinutes(startFocusMins);
      toggleFocusStartPause();
    }
    await lifeOs.applyNativeWidgetActions(actions);
  }

  /// Called on app resume so any backgrounded wall-clock focus timer catches up,
  /// cross-isolate Home Widget toggles reload cleanly, and queued notification
  /// actions execute immediately.
  Future<void> onAppResumed() async {
    _items = await db.getAllItems();
    _completions = await db.getAllCompletions();
    _templates = await db.getAllTemplates();
    _focusSessions = await db.getAllFocusSessions();
    _widgetSnapshot = widgetSync.buildSnapshot(
      items: _items,
      completions: _completions,
      settings: settings,
    );
    if (!_focusIsFlowtime &&
        _focusEndsAt != null &&
        !DateTime.now().isBefore(_focusEndsAt!)) {
      await completeFocusNow();
    }
    await _drainBackgroundNotificationActions();
    await _reconcileNativeIosActions();
    await lifeOs.reconcileIdleSessionOnResume();
    notifyListeners();
  }

  /// Called when phone locks or app backgrounds so Auto-Sleep Watch can arm
  /// the Dynamic Island "Are you sleeping?" check-in, OR mirror the very next
  /// upcoming reminder (Schedule, Deadline, Bill, Birthday, Hydration) live
  /// onto the iPhone Dynamic Island!
  Future<void> onAppPaused() async {
    await lifeOs.onAppPaused();
    await _mirrorNextReminderToDynamicIslandIfIdle();
  }

  Future<void> _mirrorNextReminderToDynamicIslandIfIdle() async {
    if (!lifeOs.prefs.dynamicIslandForAllAlerts) return;
    // Never overwrite a higher-priority active Live Activity, manually pinned
    // item, or active Lock Screen music playback!
    if (focusRunning ||
        _pinnedIslandItemId != null ||
        FocusAudioService.instance.hasActiveSession ||
        lifeOs.runActive ||
        lifeOs.hasActiveGymRest ||
        lifeOs.hiitActive ||
        lifeOs.activeRitual != null ||
        lifeOs.activeIdleSession != null) {
      return;
    }
    final now = DateTime.now();
    final horizon = now.add(const Duration(hours: 24));
    final nextAlert = notifications.lastPlanned
        .where((r) => r.fireAt.isAfter(now) && r.fireAt.isBefore(horizon))
        .firstOrNull;
    if (nextAlert == null) return;

    final (badge, accent, kind) = switch (nextAlert.kind) {
      'bill' => ('BILL DUE', 'terracotta', 'bill'),
      'birthday' => ('BIRTHDAY', 'amber', 'birthday'),
      'hydration' => ('HYDRATION', 'teal', 'hydration'),
      'sleep' => ('BEDTIME', 'indigo', 'sleep_watch'),
      'study' => ('STUDY REVIEW', 'indigo', 'study'),
      'countdown' => ('D-DAY', 'terracotta', 'countdown'),
      'sidestore' => ('SIDESTORE', 'terracotta', 'sidestore'),
      _ => (
          nextAlert.urgent ? 'UP NEXT · URGENT' : 'NEXT REMINDER',
          nextAlert.urgent ? 'terracotta' : 'indigo',
          'alert',
        ),
    };
    await LiveActivityService.startOrUpdateAlert(
      badge: badge,
      title: nextAlert.title,
      fireAt: nextAlert.fireAt,
      accent: accent,
      kind: kind,
    );
  }

  // ---- Debounced & Serialized Output Sync (eliminates 23x sync storms!) ----
  Timer? _syncDebounce;
  bool _syncInFlight = false;
  bool _syncQueued = false;

  StreamSubscription<List<TempoItemModel>>? _itemsSub;
  StreamSubscription<List<CompletionRecord>>? _compSub;
  StreamSubscription<List<TemplateModel>>? _tplSub;
  StreamSubscription<List<FocusSessionModel>>? _focusSub;

  Future<void> initialize({bool seedIfEmpty = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null) {
      try {
        settingsListenable.value = AppSettings.fromJson(
          jsonDecode(rawSettings) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    SoundHaptics.enabled = settings.soundEffectsEnabled;
    FocusAudioService.instance.configureAudioServer(
      url: settings.audioServerUrl,
      token: settings.audioServerToken,
    );
    _focusTotalSeconds = settings.pomodoroWorkMinutes * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _focusPresetIndex = settings.pomodoroWorkMinutes >= 45 ? 1 : 0;

    lifeOs.onDataMutated = _scheduleSyncOutputs;
    LiveActivityService.setDeepLinkHandler(lifeOs.routeDeepLink);
    await lifeOs.initialize();

    // Register action handler BEFORE initializing notifications so cold-start callbacks never drop!
    notifications.onActionReceived = _handleNotificationAction;
    await notifications.initialize();

    _itemsSub = db.watchActiveItems().listen((list) {
      _items = list;
      _scheduleSyncOutputs();
      notifyListeners();
    });
    _compSub = db.watchAllCompletions().listen((list) {
      _completions = list;
      _scheduleSyncOutputs();
      notifyListeners();
    });
    _tplSub = db.watchTemplates().listen((list) {
      _templates = list;
      notifyListeners();
    });
    _focusSub = db.watchFocusSessions().listen((list) {
      _focusSessions = list;
      notifyListeners();
    });

    final existing = await db.getAllItems(includeDeleted: true);
    final alreadySeeded = prefs.getBool(_seededKey) ?? false;
    if (seedIfEmpty && existing.isEmpty && !alreadySeeded) {
      await loadStarterShowcaseData(markAsSample: true);
      await prefs.setBool(_seededKey, true);
    } else {
      _items = await db.getAllItems();
      _completions = await db.getAllCompletions();
      _templates = await db.getAllTemplates();
      _focusSessions = await db.getAllFocusSessions();
    }

    await _restoreFocusState(prefs);
    await _drainBackgroundNotificationActions();
    await _reconcileNativeIosActions();
    await lifeOs.reconcileIdleSessionOnResume();
    final launchAction = await notifications.getInitialLaunchAction();
    if (launchAction != null) {
      await _handleNotificationAction(launchAction.$1, launchAction.$2);
    }

    await _runSyncOutputsNow();
    _ready = true;
    notifyListeners();
  }

  @override
  void dispose() {
    AmbientSoundService.stop();
    lifeOs.dispose();
    cloudSync.dispose();
    googleCalendar.dispose();
    _syncDebounce?.cancel();
    _focusTicker?.cancel();
    _itemsSub?.cancel();
    _compSub?.cancel();
    _tplSub?.cancel();
    _focusSub?.cancel();
    focusTickNotifier.dispose();
    _openItemController.close();
    settingsListenable.dispose();
    super.dispose();
  }

  void _scheduleSyncOutputs() {
    // Update snapshot synchronously for immediate UI counter accuracy
    _widgetSnapshot = widgetSync.buildSnapshot(
      items: _items,
      completions: _completions,
      settings: settings,
    );
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 240), () {
      _runSyncOutputsNow();
    });
  }

  Future<void> _runSyncOutputsNow() async {
    if (_syncInFlight) {
      _syncQueued = true;
      return;
    }
    _syncInFlight = true;
    try {
      do {
        _syncQueued = false;
        _widgetSnapshot = await widgetSync.syncToHomeWidgets(
          items: _items,
          completions: _completions,
          settings: settings,
          lifeOsExtras: lifeOs.buildWidgetExtras(),
        );
        final reminders = await notifications.syncReminders(
          items: _items,
          settings: settings,
          completions: _completions,
          extraReminders: lifeOs.buildLifeOsReminders(now: DateTime.now()),
        );
        await db.replaceReminders(reminders);
      } while (_syncQueued);
    } finally {
      _syncInFlight = false;
    }
  }

  Future<void> _drainBackgroundNotificationActions() async {
    final actions = await notifications.drainPendingBackgroundActions();
    for (final (itemId, action) in actions) {
      await _handleNotificationAction(itemId, action);
    }
  }

  final Map<String, DateTime> _recentNotifActions = {};

  Future<void> _handleNotificationAction(String itemId, String action) async {
    if (itemId == 'summary') return;
    // Deep-link Life OS notifications straight to their exact World & Subtab!
    if (itemId.contains(':')) {
      final parts = itemId.split(':');
      final world = DotaroWorld.fromKey(parts.first);
      final rawSub = parts.length > 1 ? parts[1] : '';
      final sub = switch (rawSub) {
        'flow' => 'Flow',
        'money' => 'Money',
        'circle' => 'Circle',
        'rest' => 'Rest',
        'fuel' => 'Fuel',
        'study' => 'Study',
        'goals' => 'Goals',
        _ => null,
      };
      if (rawSub == 'fuel' && action == NotificationService.actionDone) {
        await lifeOs.logDrink(name: 'Quick Water', ml: 250);
      }
      lifeOs.navigateTo(world, subtab: sub);
      return;
    }
    // Deduplicate cold-start launch + response double callbacks within 3 seconds
    final dedupKey = '$itemId::$action';
    final now = DateTime.now();
    final last = _recentNotifActions[dedupKey];
    if (last != null && now.difference(last).inMilliseconds < 3000) {
      return;
    }
    _recentNotifActions[dedupKey] = now;

    final item = _items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return;
    if (action == NotificationService.actionDone) {
      // Idempotent mark-done so double notification callbacks can NEVER uncheck!
      await setItemDoneExplicit(item, done: true);
    } else if (action == NotificationService.actionSnooze) {
      await snoozeItem(item, const Duration(minutes: 30));
    } else {
      _pendingLaunchItemId = itemId;
      _openItemController.add(itemId);
    }
  }

  // ---- Settings ----

  Future<void> updateSettings(AppSettings next) async {
    settingsListenable.value = next;
    SoundHaptics.enabled = next.soundEffectsEnabled;
    FocusAudioService.instance.configureAudioServer(
      url: next.audioServerUrl,
      token: next.audioServerToken,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(next.toJson()));
    _scheduleSyncOutputs();
    notifyListeners();
  }

  Future<void> dismissSampleBanner() =>
      updateSettings(settings.copyWith(showSampleBanner: false));

  Future<void> clearSampleDataAndStartFresh() async {
    await db.clearAllData();
    await lifeOs.clearAllUserData();
    await updateSettings(settings.copyWith(showSampleBanner: false));
  }

  // ---- Daily Energy Check-In, Brain Dump Inbox, Running Late Shift & Evening Shutdown ----

  Future<void> setDailyEnergy(DailyEnergyLevel level, {DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final key = RepeatEngine.dateKey(clock);
    final nextHist = Map<String, String>.from(settings.dailyEnergyHistory);
    nextHist[key] = level.key;
    // Trim history cleanly to last 35 days
    final cutoff = RepeatEngine.dateOnly(clock).subtract(const Duration(days: 35));
    nextHist.removeWhere((k, _) => RepeatEngine.parseDateKey(k).isBefore(cutoff));
    await updateSettings(
      settings.copyWith(
        dailyEnergyKey: level.key,
        dailyEnergyDateKey: key,
        dailyEnergyHistory: nextHist,
      ),
    );
  }

  /// Guided Morning Planning Ritual: sets daily energy, optional calm capacity,
  /// pulls selected Inbox or overdue dots cleanly into Today, and closes the
  /// morning ritual chip for today.
  Future<int> completeMorningPlan({
    DailyEnergyLevel? energy,
    List<String> pullToTodayIds = const [],
    int? capacityMinutes,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final today = RepeatEngine.dateOnly(clock);
    final todayKey = RepeatEngine.dateKey(clock);

    final toUpdate = <TempoItemModel>[];
    for (final id in pullToTodayIds) {
      final item = _items.where((i) => i.id == id && !i.isDeleted).firstOrNull;
      if (item == null) continue;
      if (item.isInbox) {
        toUpdate.add(
          item.copyWith(
            type: ItemType.deadline,
            dueAt: DateTime(today.year, today.month, today.day, 18, 0),
            clearStartAt: true,
            clearEndAt: true,
            updatedAt: clock,
          ),
        );
      } else if (item.type == ItemType.deadline && item.dueAt != null) {
        toUpdate.add(
          item.copyWith(
            dueAt: DateTime(
              today.year,
              today.month,
              today.day,
              item.dueAt!.hour,
              item.dueAt!.minute,
            ),
            clearSnoozedUntil: true,
            updatedAt: clock,
          ),
        );
      }
    }
    if (toUpdate.isNotEmpty) {
      await db.upsertItemsBatch(toUpdate);
    }

    final nextHist = Map<String, String>.from(settings.dailyEnergyHistory);
    if (energy != null) nextHist[todayKey] = energy.key;
    await updateSettings(
      settings.copyWith(
        dailyEnergyKey: energy?.key ?? settings.dailyEnergyKey,
        dailyEnergyDateKey:
            energy != null ? todayKey : settings.dailyEnergyDateKey,
        dailyEnergyHistory: nextHist,
        dailyCapacityMinutes: capacityMinutes ?? settings.dailyCapacityMinutes,
        morningPlanDateKey: todayKey,
      ),
    );
    return toUpdate.length;
  }

  /// Steps a Quantity Routine's daily bead count (e.g. `4/8 glasses`) and
  /// automatically marks the routine Done when reaching `targetCount`.
  Future<int> stepRoutineProgress(
    TempoItemModel routine,
    int delta, {
    DateTime? day,
  }) async {
    final targetDay = day ?? DateTime.now();
    final dateKey = RepeatEngine.dateKey(targetDay);
    final mapKey = '${routine.id}_$dateKey';
    final current = settings.routineProgressCounts[mapKey] ?? 0;
    final next = (current + delta).clamp(0, routine.targetCount);
    final counts = Map<String, int>.from(settings.routineProgressCounts);
    counts[mapKey] = next;
    // Prune counts older than 14 days
    final cutoff =
        RepeatEngine.dateOnly(targetDay).subtract(const Duration(days: 14));
    counts.removeWhere((k, _) {
      final idx = k.lastIndexOf('_');
      if (idx <= 0) return false;
      final dStr = k.substring(idx + 1);
      return RepeatEngine.parseDateKey(dStr).isBefore(cutoff);
    });
    await updateSettings(settings.copyWith(routineProgressCounts: counts));

    final isDone = completionStateFor(routine.id, targetDay) == CompletionState.done;
    if (next >= routine.targetCount && !isDone) {
      SoundHaptics.celebrate();
      await setItemDoneExplicit(routine, done: true, day: targetDay);
    } else if (next < routine.targetCount && isDone) {
      await setItemDoneExplicit(routine, done: false, day: targetDay);
    }
    return next;
  }

  /// Skips just a single occurrence date of a repeating schedule without
  /// deleting the entire recurring series!
  Future<void> skipSingleOccurrence(TempoItemModel item, DateTime day) async {
    final key = RepeatEngine.dateKey(day);
    final existing = List<String>.from(item.repeatRule.exceptionDates);
    if (!existing.contains(key)) {
      existing.add(key);
      await saveItem(
        item.copyWith(
          repeatRule: item.repeatRule.copyWith(exceptionDates: existing),
        ),
      );
    }
  }

  /// Offline RFC 5545 `.ics` export & import (Apple/Google/Outlook compatible).
  String exportIcsContent() => IcsService.exportToIcs(_items);

  Future<int> importIcsContent(String rawIcs) async {
    final parsed = IcsService.importFromIcs(rawIcs);
    if (parsed.isEmpty) return 0;
    final existingExt = _items
        .map((i) => i.externalCalendarId)
        .whereType<String>()
        .toSet();
    final fresh = parsed
        .where(
          (i) =>
              i.externalCalendarId == null ||
              !existingExt.contains(i.externalCalendarId),
        )
        .toList();
    if (fresh.isNotEmpty) {
      await db.upsertItemsBatch(fresh);
    }
    return fresh.length;
  }

  /// Smart Auto-Fit Replanner: detects unfinished past/missed one-off schedules
  /// today and slides them sequentially into open future gaps starting from now
  /// (avoiding overlaps with fixed blocks!). Returns original items for 1-tap Undo.
  Future<List<TempoItemModel>> autoFitTodaySchedules({DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final today = RepeatEngine.dateOnly(clock);
    final roundedNow = DateTime(
      clock.year,
      clock.month,
      clock.day,
      clock.hour,
      ((clock.minute + 14) ~/ 15) * 15,
    );

    final toReflow = <TempoItemModel>[];
    final fixedSlots = <(DateTime, DateTime)>[];

    // Include ALL repeating schedules occurring today (even those whose anchor startAt was earlier!)
    for (final occ in RepeatEngine.schedulesForDay(_items, today)) {
      if (occ.item.isAllDay || !occ.item.repeatRule.isRepeating) continue;
      if (occ.end.isAfter(roundedNow)) {
        fixedSlots.add((occ.start, occ.end));
      }
    }

    for (final item in _items) {
      if (item.isDeleted ||
          item.type != ItemType.schedule ||
          item.status != ItemStatus.active ||
          item.startAt == null ||
          item.isAllDay ||
          item.repeatRule.isRepeating) {
        continue;
      }
      if (RepeatEngine.dateOnly(item.startAt!) != today) continue;
      final end = item.endAt ?? item.startAt!.add(const Duration(minutes: 45));
      if (end.isBefore(clock)) {
        toReflow.add(item);
      } else if (end.isAfter(roundedNow)) {
        fixedSlots.add((item.startAt!, end));
      }
    }
    if (toReflow.isEmpty) return const [];

    fixedSlots.sort((a, b) => a.$1.compareTo(b.$1));
    final originals = List<TempoItemModel>.from(toReflow);
    final updated = <TempoItemModel>[];
    var cursor = roundedNow;

    for (final item in toReflow) {
      final durMins = item.endAt != null
          ? item.endAt!.difference(item.startAt!).inMinutes.clamp(15, 240)
          : 45;
      // Find earliest free slot without colliding with fixedSlots
      var placed = false;
      for (var tries = 0; tries < 40 && !placed; tries++) {
        final candEnd = cursor.add(Duration(minutes: durMins));
        final clash = fixedSlots
            .where((s) => cursor.isBefore(s.$2) && candEnd.isAfter(s.$1))
            .firstOrNull;
        if (clash == null) {
          final nextItem = item.copyWith(
            startAt: cursor,
            endAt: candEnd,
            updatedAt: clock,
          );
          updated.add(nextItem);
          fixedSlots.add((cursor, candEnd));
          fixedSlots.sort((a, b) => a.$1.compareTo(b.$1));
          cursor = candEnd.add(const Duration(minutes: 10));
          placed = true;
        } else {
          cursor = clash.$2.add(const Duration(minutes: 10));
        }
      }
    }

    if (updated.isNotEmpty) {
      await db.upsertItemsBatch(updated);
      notifyListeners();
    }
    return originals;
  }

  /// Applies a 1-tap Day Blueprint cleanly onto [day] and returns created IDs for Undo.
  Future<List<String>> applyDayBlueprintWithIds(
    DayBlueprint blueprint, {
    DateTime? day,
  }) async {
    final d = RepeatEngine.dateOnly(day ?? DateTime.now());
    final now = DateTime.now();
    final batch = <TempoItemModel>[];
    for (final b in blueprint.blocks) {
      final start = DateTime(d.year, d.month, d.day, b.startHour, b.startMinute);
      final end = start.add(Duration(minutes: b.durationMinutes));
      batch.add(
        TempoItemModel(
          id: _uuid.v4(),
          type: ItemType.schedule,
          title: b.title,
          notes: 'From ${blueprint.name} blueprint',
          startAt: start,
          endAt: end,
          tag: b.tagKey,
          priority: ItemPriority.medium,
          updatedAt: now,
        ),
      );
    }
    if (batch.isNotEmpty) {
      await db.upsertItemsBatch(batch);
      notifyListeners();
    }
    return batch.map((e) => e.id).toList();
  }

  /// Applies a 1-tap Day Blueprint cleanly onto [targetDay].
  Future<int> applyDayBlueprint(DayBlueprint blueprint, {DateTime? day}) async =>
      (await applyDayBlueprintWithIds(blueprint, day: day)).length;

  /// 1-tap Running Late spillover: shifts remaining unstarted one-off schedules
  /// today forward by [delta] and returns the pre-shift items for 1-tap Undo!
  Future<List<TempoItemModel>> shiftRemainingSchedulesToday(
    Duration delta, {
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final today = RepeatEngine.dateOnly(clock);
    final originals = <TempoItemModel>[];
    final shifted = <TempoItemModel>[];

    for (final item in _items) {
      if (item.isDeleted ||
          item.type != ItemType.schedule ||
          item.status != ItemStatus.active ||
          item.repeatRule.isRepeating ||
          item.startAt == null) {
        continue;
      }
      if (RepeatEngine.dateOnly(item.startAt!) != today) continue;
      if (!item.startAt!.isAfter(clock.subtract(const Duration(minutes: 10)))) {
        continue;
      }
      originals.add(item);
      shifted.add(
        item.copyWith(
          startAt: item.startAt!.add(delta),
          endAt: item.endAt?.add(delta),
          updatedAt: clock,
        ),
      );
    }

    if (shifted.isNotEmpty) {
      await db.upsertItemsBatch(shifted);
    }
    return originals;
  }

  Future<void> restoreItemsBatch(List<TempoItemModel> originals) async {
    if (originals.isEmpty) return;
    final now = DateTime.now();
    await db.upsertItemsBatch(
      originals.map((e) => e.copyWith(updatedAt: now)).toList(),
    );
  }

  /// Captures an undated Brain Dump Inbox item in < 3 seconds.
  Future<TempoItemModel> captureInboxThought(
    String title, {
    ItemType type = ItemType.deadline,
    ItemPriority priority = ItemPriority.medium,
  }) {
    final now = DateTime.now();
    return saveItem(
      TempoItemModel(
        id: _uuid.v4(),
        type: type,
        title: title.trim(),
        priority: priority,
        updatedAt: now,
      ),
    );
  }

  /// Triages one Inbox item into Today, Tomorrow, a specific time, or Archive.
  Future<void> triageInboxItem(
    TempoItemModel item, {
    DateTime? scheduleStart,
    DateTime? scheduleEnd,
    DateTime? dueAt,
    bool archive = false,
  }) async {
    final now = DateTime.now();
    if (archive) {
      await archiveItem(item);
      return;
    }
    if (scheduleStart != null) {
      await saveItem(
        item.copyWith(
          type: ItemType.schedule,
          startAt: scheduleStart,
          endAt: scheduleEnd ?? scheduleStart.add(const Duration(minutes: 45)),
          clearDueAt: true,
          updatedAt: now,
        ),
      );
      return;
    }
    if (dueAt != null) {
      await saveItem(
        item.copyWith(
          type: ItemType.deadline,
          dueAt: dueAt,
          clearStartAt: true,
          clearEndAt: true,
          updatedAt: now,
        ),
      );
    }
  }

  /// Guided Evening Shutdown Ritual: optionally rolls unfinished today items
  /// to tomorrow, records shutdown completion, and eases into Espresso Dark.
  Future<int> completeEveningShutdown({
    bool moveUnfinishedToTomorrow = false,
    bool switchToEspresso = false,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final today = RepeatEngine.dateOnly(clock);
    final todayKey = RepeatEngine.dateKey(clock);
    var moved = 0;

    if (moveUnfinishedToTomorrow) {
      final toMove = <TempoItemModel>[];
      for (final item in _items) {
        if (item.isDeleted || item.status != ItemStatus.active) continue;
        if (item.type == ItemType.deadline &&
            item.dueAt != null &&
            !RepeatEngine.dateOnly(item.dueAt!).isAfter(today)) {
          toMove.add(
            item.copyWith(
              dueAt: DateTime(
                today.year,
                today.month,
                today.day + 1,
                item.dueAt!.hour,
                item.dueAt!.minute,
              ),
              clearSnoozedUntil: true,
              updatedAt: clock,
            ),
          );
        } else if (item.type == ItemType.schedule &&
            !item.repeatRule.isRepeating &&
            item.startAt != null &&
            RepeatEngine.dateOnly(item.startAt!) == today) {
          toMove.add(
            item.copyWith(
              startAt: item.startAt!.add(const Duration(days: 1)),
              endAt: item.endAt?.add(const Duration(days: 1)),
              clearSnoozedUntil: true,
              updatedAt: clock,
            ),
          );
        }
      }
      if (toMove.isNotEmpty) {
        await db.upsertItemsBatch(toMove);
        moved = toMove.length;
      }
    }

    await updateSettings(
      settings.copyWith(
        eveningShutdownDateKey: todayKey,
        themeMode: switchToEspresso ? ThemeMode.dark : settings.themeMode,
      ),
    );
    return moved;
  }

  // ---- Item CRUD & Actions ----

  Future<TempoItemModel> saveItem(TempoItemModel item) async {
    final stamped = item.copyWith(updatedAt: DateTime.now());
    await db.upsertItem(stamped);
    return stamped;
  }

  Future<TempoItemModel> quickAdd(String input) async {
    final parsed = QuickAddParser.parse(input);
    final now = DateTime.now();
    final item = TempoItemModel(
      id: _uuid.v4(),
      type: parsed.type,
      title: parsed.title,
      startAt: parsed.startAt,
      endAt: parsed.endAt,
      dueAt: parsed.dueAt,
      startByAt: parsed.dueAt?.subtract(const Duration(days: 1)),
      repeatRule: parsed.repeatRule,
      priority: parsed.priority,
      tag: parsed.tag,
      reminderOffsetsMinutes: parsed.reminderOffsetsMinutes,
      updatedAt: now,
    );
    return saveItem(item);
  }

  Future<void> deleteItem(String id) async {
    await db.softDeleteItem(id);
  }

  Future<void> restoreSoftDeleted(TempoItemModel item) async {
    await db.upsertItem(
      item.copyWith(clearDeletedAt: true, updatedAt: DateTime.now()),
    );
  }

  Future<void> archiveItem(TempoItemModel item) async {
    await saveItem(
      item.copyWith(status: ItemStatus.archived, clearSnoozedUntil: true),
    );
  }

  Future<void> unarchiveItem(TempoItemModel item) async {
    await saveItem(item.copyWith(status: ItemStatus.active));
  }

  CompletionState? completionStateFor(String itemId, DateTime day) {
    final key = RepeatEngine.dateKey(day);
    final st = _completions
        .where((c) => c.itemId == itemId && c.dateKey == key)
        .firstOrNull
        ?.state;
    return st == CompletionState.removed ? null : st;
  }

  /// Idempotent explicit Done setter (safe for notifications & Undo flows).
  Future<void> setItemDoneExplicit(
    TempoItemModel item, {
    required bool done,
    DateTime? day,
    bool skipLinkedBillSync = false,
  }) async {
    final targetDay = day ?? DateTime.now();
    final key = RepeatEngine.dateKey(targetDay);
    final now = DateTime.now();

    Future<void> syncLinkedBillIfNeeded() async {
      if (!done || skipLinkedBillSync || item.type != ItemType.deadline) return;
      final linkedBill = lifeOs.unpaidBillsSorted
          .where((b) => b.linkedDeadlineId == item.id)
          .firstOrNull;
      if (linkedBill != null) {
        await lifeOs.markBillPaid(linkedBill.id);
      }
    }

    // Recurring Deadline: record completion & advance dueAt to next occurrence!
    if (done &&
        item.type == ItemType.deadline &&
        item.repeatRule.isRepeating &&
        item.dueAt != null) {
      final nextDue = RepeatEngine.nextDueAfterCompletion(item, item.dueAt!);
      await db.upsertCompletion(
        CompletionRecord(
          id: '${item.id}_$key',
          itemId: item.id,
          dateKey: key,
          state: CompletionState.done,
          completedAt: now,
          updatedAt: now,
        ),
      );
      if (nextDue != null) {
        final resetSubtasks =
            item.subtasks.map((s) => s.copyWith(done: false)).toList();
        await saveItem(
          item.copyWith(
            dueAt: nextDue,
            startByAt: item.startByAt != null
                ? nextDue.subtract(item.dueAt!.difference(item.startByAt!))
                : null,
            subtasks: resetSubtasks,
            status: ItemStatus.active,
            clearSnoozedUntil: true,
          ),
        );
        await syncLinkedBillIfNeeded();
        return;
      }
    }

    if (item.type == ItemType.routine ||
        (item.type == ItemType.schedule && item.repeatRule.isRepeating)) {
      await db.upsertCompletion(
        CompletionRecord(
          id: '${item.id}_$key',
          itemId: item.id,
          dateKey: key,
          state: done ? CompletionState.done : CompletionState.removed,
          completedAt: now,
          updatedAt: now,
        ),
      );
      if (done && item.snoozedUntil != null) {
        await saveItem(item.copyWith(clearSnoozedUntil: true));
      }
    } else {
      await saveItem(
        item.copyWith(
          status: done ? ItemStatus.done : ItemStatus.active,
          clearSnoozedUntil: true,
        ),
      );
      // Record immutable completion date so later note edits never pull old
      // completed deadlines back onto Today's progress counter!
      await db.upsertCompletion(
        CompletionRecord(
          id: '${item.id}_done',
          itemId: item.id,
          dateKey: key,
          state: done ? CompletionState.done : CompletionState.removed,
          completedAt: now,
          updatedAt: now,
        ),
      );
      await syncLinkedBillIfNeeded();
    }
  }

  /// Unified Done toggle that returns an exact Undo callback covering
  /// one-off items, routines, repeating schedules, recurring deadlines, AND
  /// 2-way synced Vault bill deadlines + auto-logged expenses!
  Future<Future<void> Function()> toggleItemDoneWithUndo(
    TempoItemModel item, {
    DateTime? day,
  }) async {
    final targetDay = day ?? DateTime.now();
    final key = RepeatEngine.dateKey(targetDay);
    final prevState = completionStateFor(item.id, targetDay);
    final prevStatus = item.status;
    final isRecurringDeadline =
        item.type == ItemType.deadline && item.repeatRule.isRepeating;

    final linkedBillBefore = item.type == ItemType.deadline && !item.isDone
        ? lifeOs.unpaidBillsSorted
            .where((b) => b.linkedDeadlineId == item.id)
            .firstOrNull
        : null;
    final firstExpenseIdBefore = lifeOs.expenses.firstOrNull?.id;

    await markItemDone(item, day: targetDay);

    final createdExpenseId = (linkedBillBefore != null &&
            lifeOs.expenses.isNotEmpty &&
            lifeOs.expenses.first.id != firstExpenseIdBefore)
        ? lifeOs.expenses.first.id
        : null;

    return () async {
      if (isRecurringDeadline) {
        await saveItem(item);
        await db.upsertCompletion(
          CompletionRecord(
            id: '${item.id}_$key',
            itemId: item.id,
            dateKey: key,
            state: prevState ?? CompletionState.removed,
            completedAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
      } else if (item.type == ItemType.routine ||
          (item.type == ItemType.schedule && item.repeatRule.isRepeating)) {
        if (prevState == null) {
          await setItemDoneExplicit(
            item,
            done: false,
            day: targetDay,
            skipLinkedBillSync: true,
          );
        } else if (prevState == CompletionState.done) {
          await setItemDoneExplicit(
            item,
            done: true,
            day: targetDay,
            skipLinkedBillSync: true,
          );
        } else if (prevState == CompletionState.skipped) {
          await markRoutineSkipped(item, day: targetDay);
        }
      } else {
        await setItemDoneExplicit(
          item,
          done: prevStatus == ItemStatus.done,
          day: targetDay,
          skipLinkedBillSync: true,
        );
      }
      if (linkedBillBefore != null) {
        await lifeOs.restoreBillSnapshot(
          linkedBillBefore,
          removeExpenseId: createdExpenseId,
        );
      }
    };
  }

  Future<void> markItemDone(TempoItemModel item, {DateTime? day}) async {
    final targetDay = day ?? DateTime.now();
    final isCurrentlyDone = (item.type == ItemType.routine ||
            (item.type == ItemType.schedule && item.repeatRule.isRepeating))
        ? completionStateFor(item.id, targetDay) == CompletionState.done
        : item.isDone;
    await setItemDoneExplicit(item, done: !isCurrentlyDone, day: targetDay);
  }

  Future<void> markRoutineSkipped(TempoItemModel routine, {DateTime? day}) async {
    final targetDay = day ?? DateTime.now();
    final key = RepeatEngine.dateKey(targetDay);
    final now = DateTime.now();
    final current = completionStateFor(routine.id, targetDay);
    await db.upsertCompletion(
      CompletionRecord(
        id: '${routine.id}_$key',
        itemId: routine.id,
        dateKey: key,
        state: current == CompletionState.skipped
            ? CompletionState.removed
            : CompletionState.skipped,
        completedAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> snoozeItem(TempoItemModel item, Duration duration) async {
    await snoozeItemUntil(item, DateTime.now().add(duration));
  }

  Future<void> snoozeItemUntil(TempoItemModel item, DateTime until) async {
    await saveItem(item.copyWith(snoozedUntil: until));
  }

  Future<void> unsnoozeItem(TempoItemModel item) async {
    await saveItem(item.copyWith(clearSnoozedUntil: true));
  }

  Future<bool> toggleSubtask(TempoItemModel item, String subtaskId) async {
    final updated = item.subtasks
        .map((s) => s.id == subtaskId ? s.copyWith(done: !s.done) : s)
        .toList();
    await saveItem(item.copyWith(subtasks: updated));
    return updated.isNotEmpty && updated.every((s) => s.done) && !item.isDone;
  }

  /// 1-tap overdue triage: moves all overdue active deadlines cleanly to [targetDue].
  Future<int> rescheduleOverdueDeadlines(DateTime targetDue) async {
    final now = DateTime.now();
    final overdue = _items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.deadline &&
              i.status == ItemStatus.active &&
              i.dueAt != null &&
              i.dueAt!.isBefore(now),
        )
        .toList();
    if (overdue.isEmpty) return 0;
    final updated = overdue
        .map(
          (d) => d.copyWith(
            dueAt: DateTime(
              targetDue.year,
              targetDue.month,
              targetDue.day,
              d.dueAt!.hour,
              d.dueAt!.minute,
            ),
            clearSnoozedUntil: true,
            updatedAt: now,
          ),
        )
        .toList();
    await db.upsertItemsBatch(updated);
    return updated.length;
  }

  /// Copies all active single-occurrence schedules from [anyDayInWeek]'s week
  /// into the next week and returns the created item IDs (for 1-tap Undo).
  Future<List<String>> copyWeekToNextWithIds(DateTime anyDayInWeek) async {
    final monday = RepeatEngine.dateOnly(anyDayInWeek)
        .subtract(Duration(days: anyDayInWeek.weekday - DateTime.monday));
    final sunday = monday.add(const Duration(days: 6));
    final clones = <TempoItemModel>[];

    for (final item in _items) {
      if (item.isDeleted ||
          item.status == ItemStatus.archived ||
          item.type != ItemType.schedule ||
          item.repeatRule.isRepeating ||
          item.startAt == null) {
        continue;
      }
      final day = RepeatEngine.dateOnly(item.startAt!);
      if (!day.isBefore(monday) && !day.isAfter(sunday)) {
        clones.add(
          TempoItemModel(
            id: _uuid.v4(),
            type: item.type,
            title: item.title,
            notes: item.notes,
            startAt: item.startAt!.add(const Duration(days: 7)),
            endAt: item.endAt?.add(const Duration(days: 7)),
            priority: item.priority,
            isAllDay: item.isAllDay,
            bufferMinutes: item.bufferMinutes,
            tag: item.tag,
            reminderOffsetsMinutes: item.reminderOffsetsMinutes,
            links: item.links,
            attachments: item.attachments,
            locationReminder: item.locationReminder,
            updatedAt: DateTime.now(),
          ),
        );
      }
    }
    if (clones.isNotEmpty) {
      await db.upsertItemsBatch(clones);
    }
    return clones.map((c) => c.id).toList();
  }

  /// Copies all single-occurrence schedules from [anyDayInWeek]'s week into the next week.
  Future<int> copyWeekToNext(DateTime anyDayInWeek) async =>
      (await copyWeekToNextWithIds(anyDayInWeek)).length;

  // ---- Templates & Focus Sessions ----

  Future<void> saveAsTemplate(TempoItemModel item, {String? name}) async {
    final tpl = TemplateModel(
      id: _uuid.v4(),
      name: (name?.trim().isNotEmpty == true) ? name!.trim() : item.title,
      itemType: item.type,
      payload: item.toJson(),
      createdAt: DateTime.now(),
    );
    await db.upsertTemplate(tpl);
  }

  Future<TempoItemModel> createFromTemplate(TemplateModel tpl) async {
    final base = TempoItemModel.fromJson({
      ...tpl.payload,
      'id': _uuid.v4(),
    });
    final now = DateTime.now();
    DateTime? shiftToday(DateTime? dt) {
      if (dt == null) return null;
      return DateTime(now.year, now.month, now.day, dt.hour, dt.minute);
    }

    final fresh = base.copyWith(
      startAt: shiftToday(base.startAt),
      endAt: shiftToday(base.endAt),
      dueAt: base.type == ItemType.deadline
          ? now.add(const Duration(days: 2))
          : null,
      status: ItemStatus.active,
      clearSnoozedUntil: true,
      clearDeletedAt: true,
      updatedAt: now,
    );
    return saveItem(fresh);
  }

  Future<void> deleteTemplate(String id) => db.deleteTemplate(id);

  Future<void> logFocusSession({
    String? itemId,
    required int durationMinutes,
    bool completed = true,
  }) async {
    await db.insertFocusSession(
      FocusSessionModel(
        id: _uuid.v4(),
        itemId: itemId,
        startedAt: DateTime.now(),
        durationMinutes: durationMinutes,
        completed: completed,
      ),
    );
  }

  // ---- Streaks & Queries ----

  StreakStats streakFor(TempoItemModel routine, {DateTime? today}) {
    return StreakEngine.computeRoutineStreak(
      routine: routine,
      completions: _completions,
      today: today ?? DateTime.now(),
      holidayMode: settings.holidayMode,
      holidayStart: settings.holidayStart,
      holidayEnd: settings.holidayEnd,
    );
  }

  List<HeatmapCell> routineHeatmap({DateTime? today}) {
    final routines = _items
        .where((i) => !i.isDeleted && i.type == ItemType.routine)
        .toList();
    return StreakEngine.buildHeatmap(
      routines: routines,
      completions: _completions,
      today: today ?? DateTime.now(),
    );
  }

  // ---- Backup & Restore (Secret-Safe!) ----

  Future<String> exportBackupJson() async {
    final allItems = await db.getAllItems(includeDeleted: false);
    final allCompletions = await db.getAllCompletions();
    final allTemplates = await db.getAllTemplates();
    final allSessions = await db.getAllFocusSessions();
    return BackupService.encodeBackup(
      items: allItems,
      completions: allCompletions,
      templates: allTemplates,
      focusSessions: allSessions,
      settings: settings,
      lifeOs: lifeOs.exportToJsonMap(),
    );
  }

  Future<int> restoreBackupJson(
    String rawJson, {
    bool replaceExisting = false,
  }) async {
    final payload = BackupPayload.fromJsonString(rawJson);
    if (replaceExisting) {
      await db.clearAllData();
    }
    await db.upsertItemsBatch(payload.items);
    await db.upsertCompletionsBatch(payload.completions);
    await db.upsertTemplatesBatch(payload.templates);
    await db.insertFocusSessionsBatch(payload.focusSessions);
    if (payload.lifeOs != null) {
      await lifeOs.importFromJsonMap(payload.lifeOs!);
    } else if (replaceExisting) {
      await lifeOs.clearAllUserData();
    }
    if (payload.settings != null) {
      // Preserve local API credentials while applying restored visual/reminder preferences
      final restored = payload.settings!;
      await updateSettings(
        settings.copyWith(
          themeMode: restored.themeMode,
          themePreset: restored.themePreset,
          holidayMode: restored.holidayMode,
          holidayStart: restored.holidayStart,
          clearHolidayStart: restored.holidayStart == null,
          holidayEnd: restored.holidayEnd,
          clearHolidayEnd: restored.holidayEnd == null,
          quietHoursEnabled: restored.quietHoursEnabled,
          quietStartMinutes: restored.quietStartMinutes,
          quietEndMinutes: restored.quietEndMinutes,
          morningSummaryEnabled: restored.morningSummaryEnabled,
          morningSummaryMinutes: restored.morningSummaryMinutes,
          eveningSummaryEnabled: restored.eveningSummaryEnabled,
          eveningSummaryMinutes: restored.eveningSummaryMinutes,
          notificationSound: restored.notificationSound,
          scheduleReminderLeadMinutes: restored.scheduleReminderLeadMinutes,
          pomodoroWorkMinutes: restored.pomodoroWorkMinutes,
          pomodoroBreakMinutes: restored.pomodoroBreakMinutes,
          soundEffectsEnabled: restored.soundEffectsEnabled,
        ),
      );
    }
    return payload.items.length;
  }

  // ---- Cloud Sync, Sharing, Google Calendar, Timetable Batch Import ----

  Future<CloudSyncReport> runCloudSync() async {
    _syncing = true;
    notifyListeners();
    try {
      final allLocalItems = await db.getAllItems(includeDeleted: true);
      final allLocalComps = await db.getAllCompletions();
      final report = await cloudSync.sync(
        settings: settings,
        localItems: allLocalItems,
        localCompletions: allLocalComps,
        onUpsertLocalItem: (item) => db.upsertItem(item),
        onUpsertLocalCompletion: (c) => db.upsertCompletion(c),
      );
      _statusMessage = report.message;
      if (report.success) {
        await updateSettings(settings.copyWith(lastSyncedAt: DateTime.now()));
      }
      return report;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<(bool, String)> publishCloudShare() async {
    final json = await exportBackupJson();
    return cloudSync.createShareCode(
      settings: settings,
      title: 'Dotaro Schedule Snapshot',
      backupJson: json,
    );
  }

  Future<(bool, String)> importFromCloudShareCode(String code) async {
    final (ok, payloadOrErr) = await cloudSync.fetchSharePayload(
      settings: settings,
      shareCode: code,
    );
    if (!ok) return (false, payloadOrErr);
    final count = await restoreBackupJson(payloadOrErr, replaceExisting: false);
    return (true, 'Imported $count shared items into Dotaro.');
  }

  Future<GoogleCalendarSyncResult> syncGoogleCalendarImport() async {
    _syncing = true;
    notifyListeners();
    try {
      final res = await googleCalendar.importUpcomingEvents(settings);
      if (res.success) {
        final existingExtIds = _items
            .map((i) => i.externalCalendarId)
            .whereType<String>()
            .toSet();
        final fresh = res.imported
            .where(
              (item) =>
                  item.externalCalendarId == null ||
                  !existingExtIds.contains(item.externalCalendarId),
            )
            .toList();
        await db.upsertItemsBatch(fresh);
        return GoogleCalendarSyncResult(
          success: true,
          message: fresh.isEmpty
              ? 'Google Calendar is already up to date (0 new events).'
              : 'Imported ${fresh.length} new event${fresh.length == 1 ? '' : 's'} from Google Calendar.',
          imported: fresh,
        );
      }
      return res;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<GoogleCalendarSyncResult> syncGoogleCalendarPush() async {
    _syncing = true;
    notifyListeners();
    try {
      final schedules = _items
          .where((i) => !i.isDeleted && i.type == ItemType.schedule)
          .toList();
      final res = await googleCalendar.pushSchedules(
        settings: settings,
        schedules: schedules,
      );
      // Persist returned Google Event IDs back to Drift so re-pushing never duplicates!
      if (res.pushedEventIds.isNotEmpty) {
        final now = DateTime.now();
        final linked = schedules
            .where((s) => res.pushedEventIds.containsKey(s.id))
            .map(
              (s) => s.copyWith(
                externalCalendarId: res.pushedEventIds[s.id],
                updatedAt: now,
              ),
            )
            .toList();
        await db.upsertItemsBatch(linked);
      }
      return res;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<int> importTimetableItems(List<TempoItemModel> parsed) async {
    await db.upsertItemsBatch(parsed);
    return parsed.length;
  }

  Future<void> clearAll() async {
    _focusTicker?.cancel();
    _focusTicker = null;
    _focusEndsAt = null;
    _focusFlowStartedAt = null;
    _focusFlowPausedElapsed = 0;
    _focusIsBreak = false;
    _focusPausedRemaining = _focusTotalSeconds;
    _focusItemId = null;
    AmbientSoundService.stop();
    await FocusAudioService.instance.stop();
    await notifications.cancelFocusTimerAlert();
    await LiveActivityService.endAll();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activeFocusKey);
    } catch (_) {}
    await db.clearAllData();
    await updateSettings(
      settings.copyWith(
        showSampleBanner: false,
        focusSoundscape: 'off',
      ),
    );
  }

  /// Realistic starter workspace showcasing every feature, with a 1-tap
  /// dismissible "Sample workspace · Start fresh" pill on Today.
  Future<void> loadStarterShowcaseData({bool markAsSample = true}) async {
    final now = DateTime.now();
    final today = RepeatEngine.dateOnly(now);

    final s1 = TempoItemModel(
      id: 'seed_sched_standup',
      type: ItemType.schedule,
      title: 'Team Design Standup',
      notes: 'Share ceramic clay progress & sprint priorities.',
      startAt: DateTime(today.year, today.month, today.day, 9, 0),
      endAt: DateTime(today.year, today.month, today.day, 9, 45),
      repeatRule: const RepeatRule(frequency: RepeatFrequency.weekdays),
      priority: ItemPriority.medium,
      tag: 'work',
      bufferMinutes: 10,
      links: const [
        ItemLink(label: 'Meeting Room', url: 'https://meet.google.com'),
      ],
      updatedAt: now,
    );

    final s2 = TempoItemModel(
      id: 'seed_sched_alt_lab',
      type: ItemType.schedule,
      title: 'Mobile Studio Lab (Alt Weeks)',
      notes: 'Alternating-week lab session — runs every 2 weeks.',
      startAt: DateTime(today.year, today.month, today.day, 14, 0),
      endAt: DateTime(today.year, today.month, today.day, 15, 30),
      repeatRule: RepeatRule(
        frequency: RepeatFrequency.biweekly,
        interval: 2,
        weekdays: [today.weekday],
      ),
      priority: ItemPriority.high,
      locationReminder: const LocationReminder(
        label: 'Innovation Studio',
        lat: -6.200000,
        lng: 106.816666,
        radiusMeters: 250,
      ),
      updatedAt: now,
    );

    final s3 = TempoItemModel(
      id: 'seed_sched_sync',
      type: ItemType.schedule,
      title: 'Quick Coffee Catch-up',
      notes: 'Overlaps slightly with Studio Lab to demonstrate clash warnings.',
      startAt: DateTime(today.year, today.month, today.day, 15, 0),
      endAt: DateTime(today.year, today.month, today.day, 15, 45),
      priority: ItemPriority.low,
      updatedAt: now,
    );

    final d1 = TempoItemModel(
      id: 'seed_dead_report',
      type: ItemType.deadline,
      title: 'Submit Dotaro Architecture Report',
      notes: 'Finalize PRD metrics, screenshots & PDF export.',
      dueAt: now.add(const Duration(hours: 5, minutes: 20)),
      startByAt: now.add(const Duration(hours: 1)),
      priority: ItemPriority.urgent,
      tag: 'study',
      subtasks: const [
        Subtask(id: 'st1', title: 'Review data schema diagram', done: true),
        Subtask(id: 'st2', title: 'Polish ceramic clay hero cards', done: true),
        Subtask(id: 'st3', title: 'Export final summary PDF', done: false),
      ],
      links: const [
        ItemLink(label: 'Project Docs', url: 'https://flutter.dev'),
      ],
      updatedAt: now,
    );

    final d2 = TempoItemModel(
      id: 'seed_dead_release',
      type: ItemType.deadline,
      title: 'Ship Dotaro Release Build',
      notes: 'Run automated tests, build release APK & verify widgets.',
      dueAt: today.add(const Duration(days: 3, hours: 18)),
      startByAt: today.add(const Duration(days: 1, hours: 10)),
      priority: ItemPriority.high,
      subtasks: const [
        Subtask(id: 'st4', title: 'Verify 3 home-screen widgets', done: true),
        Subtask(id: 'st5', title: 'Test backup/restore round-trip', done: false),
      ],
      updatedAt: now,
    );

    final r1 = TempoItemModel(
      id: 'seed_routine_read',
      type: ItemType.routine,
      title: 'Read 20 Minutes',
      notes: 'Unwind with a design or engineering book.',
      startAt: today.subtract(const Duration(days: 20)).add(
            const Duration(hours: 20, minutes: 30),
          ),
      repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
      priority: ItemPriority.medium,
      tag: 'health',
      routineSteps: const [
        RoutineStep(
            id: 'rs1', title: 'Make tea & silence phone', durationSeconds: 120),
        RoutineStep(
            id: 'rs2', title: 'Deep reading block', durationSeconds: 1080),
        RoutineStep(
            id: 'rs3', title: 'Jot 1 key takeaway', durationSeconds: 120),
      ],
      updatedAt: now,
    );

    final r2 = TempoItemModel(
      id: 'seed_routine_stretch',
      type: ItemType.routine,
      title: 'Morning Mobility & Stretch',
      notes: 'Loosen neck, shoulders & wrists before coding.',
      startAt: today.subtract(const Duration(days: 14)).add(
            const Duration(hours: 7, minutes: 30),
          ),
      repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
      priority: ItemPriority.medium,
      tag: 'health',
      routineSteps: const [
        RoutineStep(
            id: 'rs4', title: 'Neck & shoulder rolls', durationSeconds: 90),
        RoutineStep(
            id: 'rs5', title: 'Spine & hip opener', durationSeconds: 180),
        RoutineStep(
            id: 'rs6', title: 'Wrist & posture reset', durationSeconds: 90),
      ],
      updatedAt: now,
    );

    final r3 = TempoItemModel(
      id: 'seed_routine_hydrate',
      type: ItemType.routine,
      title: 'Hydrate · 4 Glasses',
      notes: 'Tap +1 bead each time you refill your ceramic cup.',
      startAt: today.subtract(const Duration(days: 7)).add(
            const Duration(hours: 10, minutes: 0),
          ),
      repeatRule: const RepeatRule(frequency: RepeatFrequency.daily),
      priority: ItemPriority.medium,
      tag: 'health',
      targetCount: 4,
      updatedAt: now,
    );

    final inbox1 = TempoItemModel(
      id: 'seed_inbox_1',
      type: ItemType.deadline,
      title: 'Pick up ceramic studio notebook',
      notes: 'Undated Brain Dump thought — triage whenever you have a minute.',
      priority: ItemPriority.medium,
      tag: 'personal',
      updatedAt: now,
    );

    // Atomic single transaction batch — zero sync storm!
    await db.upsertItemsBatch([s1, s2, s3, d1, d2, r1, r2, r3, inbox1]);

    final seededCompletions = <CompletionRecord>[];
    for (var offset = 1; offset <= 10; offset++) {
      final d = today.subtract(Duration(days: offset));
      final key = RepeatEngine.dateKey(d);
      seededCompletions.add(
        CompletionRecord(
          id: '${r1.id}_$key',
          itemId: r1.id,
          dateKey: key,
          state: offset == 4 ? CompletionState.skipped : CompletionState.done,
          completedAt: d.add(const Duration(hours: 21)),
          updatedAt: now,
        ),
      );
      if (offset <= 6) {
        seededCompletions.add(
          CompletionRecord(
            id: '${r2.id}_$key',
            itemId: r2.id,
            dateKey: key,
            state: CompletionState.done,
            completedAt: d.add(const Duration(hours: 8)),
            updatedAt: now,
          ),
        );
      }
    }
    await db.upsertCompletionsBatch(seededCompletions);

    await db.upsertTemplate(
      TemplateModel(
        id: 'tpl_deep_work',
        name: 'Deep Work Sprint (90m)',
        itemType: ItemType.schedule,
        payload: TempoItemModel(
          id: 'tpl_payload_1',
          type: ItemType.schedule,
          title: 'Deep Work Sprint',
          notes: 'Phone on DND, single objective.',
          startAt: DateTime(today.year, today.month, today.day, 10, 0),
          endAt: DateTime(today.year, today.month, today.day, 11, 30),
          priority: ItemPriority.high,
          updatedAt: now,
        ).toJson(),
        createdAt: now,
      ),
    );
    await db.upsertTemplate(
      TemplateModel(
        id: 'tpl_assignment',
        name: 'Course Assignment Deadline',
        itemType: ItemType.deadline,
        payload: TempoItemModel(
          id: 'tpl_payload_2',
          type: ItemType.deadline,
          title: 'Assignment Submission',
          dueAt: today.add(const Duration(days: 5, hours: 23, minutes: 59)),
          priority: ItemPriority.high,
          subtasks: const [
            Subtask(id: 'ts1', title: 'Outline & research', done: false),
            Subtask(id: 'ts2', title: 'Draft solution', done: false),
            Subtask(id: 'ts3', title: 'Proofread & submit', done: false),
          ],
          updatedAt: now,
        ).toJson(),
        createdAt: now,
      ),
    );

    await db.insertFocusSession(
      FocusSessionModel(
        id: 'seed_focus_1',
        itemId: d1.id,
        startedAt: now.subtract(const Duration(hours: 2)),
        durationMinutes: 25,
        completed: true,
      ),
    );

    if (markAsSample && !settings.showSampleBanner) {
      await updateSettings(settings.copyWith(showSampleBanner: true));
    }
  }
}
