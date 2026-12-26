import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/app_database.dart';
import '../domain/models.dart';
import '../domain/quick_add_parser.dart';
import '../domain/repeat_engine.dart';
import '../domain/streak_engine.dart';
import '../services/ambient_sound_service.dart';
import '../services/backup_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/google_calendar_service.dart';
import '../services/live_activity_service.dart';
import '../services/notification_service.dart';
import '../services/sound_haptics.dart';
import '../services/v3_device_services.dart';
import '../services/widget_sync_service.dart';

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

  // ---- Persistent Wall-Clock Pomodoro Engine (survives tab switches & backgrounding!) ----
  Timer? _focusTicker;
  int _focusPresetIndex = 0;
  int _focusTotalSeconds = 25 * 60;
  int _focusPausedRemaining = 25 * 60;
  DateTime? _focusEndsAt;
  bool _focusIsBreak = false;
  String? _focusItemId;
  String? _pinnedIslandItemId;
  String? _lastFocusNotice;

  static const focusPresets = [
    (label: '25m', mins: 25, isBreak: false),
    (label: '50m', mins: 50, isBreak: false),
    (label: '5m', mins: 5, isBreak: true),
    (label: '15m', mins: 15, isBreak: true),
  ];

  int get focusPresetIndex => _focusPresetIndex;
  int get focusTotalSeconds => _focusTotalSeconds;
  bool get focusRunning => _focusEndsAt != null;
  bool get focusIsBreak => _focusIsBreak;
  String? get focusItemId => _focusItemId;
  String? get pinnedIslandItemId => _pinnedIslandItemId;
  TempoItemModel? get focusLinkedItem => _focusItemId == null
      ? null
      : _items.where((i) => i.id == _focusItemId && !i.isDeleted).firstOrNull;
  bool get focusHasActiveSession =>
      _focusEndsAt != null ||
      (_focusPausedRemaining > 0 && _focusPausedRemaining < _focusTotalSeconds);

  String? consumeFocusNotice() {
    final msg = _lastFocusNotice;
    _lastFocusNotice = null;
    return msg;
  }

  int get focusRemainingSeconds {
    if (_focusEndsAt == null) return _focusPausedRemaining;
    final rem = _focusEndsAt!.difference(DateTime.now()).inSeconds;
    return rem.clamp(0, _focusTotalSeconds);
  }

  void selectFocusPreset(int idx) {
    _focusTicker?.cancel();
    _focusEndsAt = null;
    AmbientSoundService.stop();
    LiveActivityService.endAll();
    notifications.cancelFocusTimerAlert();
    final p = focusPresets[idx.clamp(0, focusPresets.length - 1)];
    _focusPresetIndex = idx.clamp(0, focusPresets.length - 1);
    _focusIsBreak = p.isBreak;
    _focusTotalSeconds = p.mins * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _persistFocusState();
    notifyListeners();
  }

  Future<bool> pinItemToDynamicIsland(TempoItemModel item) async {
    if (_pinnedIslandItemId == item.id) {
      await unpinDynamicIsland();
      return false;
    }
    _pinnedIslandItemId = item.id;
    notifyListeners();
    return LiveActivityService.pinItemToIsland(item);
  }

  Future<void> unpinDynamicIsland() async {
    _pinnedIslandItemId = null;
    notifyListeners();
    await LiveActivityService.endAll();
  }

  Future<void> setFocusSoundscape(FocusSoundscape mode) async {
    await updateSettings(settings.copyWith(focusSoundscape: mode.key));
    AmbientSoundService.setSoundscape(mode, playing: focusRunning);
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

  void _ensureFocusTickerRunning() {
    _focusTicker?.cancel();
    _focusTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_focusEndsAt == null) return;
      if (!DateTime.now().isBefore(_focusEndsAt!)) {
        completeFocusNow();
      } else {
        notifyListeners();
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
      _focusPresetIndex =
          ((map['presetIndex'] as num?)?.toInt() ?? 0).clamp(0, focusPresets.length - 1);
      _focusTotalSeconds =
          ((map['totalSeconds'] as num?)?.toInt() ?? 25 * 60).clamp(60, 7200);
      _focusPausedRemaining =
          ((map['pausedRemaining'] as num?)?.toInt() ?? _focusTotalSeconds)
              .clamp(0, _focusTotalSeconds);
      _focusIsBreak = map['isBreak'] as bool? ?? false;
      _focusItemId = map['itemId'] as String?;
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
    }
    final now = DateTime.now();
    _focusEndsAt = now.add(Duration(seconds: _focusPausedRemaining));
    _pinnedIslandItemId = null;
    AmbientSoundService.setSoundscape(focusSoundscape, playing: true);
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
    _focusTicker?.cancel();
    _focusEndsAt = null;
    _focusPausedRemaining = 0;
    AmbientSoundService.stop();
    await LiveActivityService.endAll();
    await notifications.cancelFocusTimerAlert();
    await _persistFocusState();

    final linked = focusLinkedItem;
    if (!_focusIsBreak) {
      await logFocusSession(
        itemId: linked?.id,
        durationMinutes: (_focusTotalSeconds / 60).round().clamp(1, 240),
        completed: true,
      );
    }
    SoundHaptics.celebrate();
    _lastFocusNotice = _focusIsBreak
        ? 'Break finished — ready for your next focus block.'
        : (linked != null
            ? 'Logged ${(_focusTotalSeconds / 60).round()}m on "${linked.title}".'
            : 'Focus sprint logged nicely.');
    notifyListeners();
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
    if (_focusEndsAt != null && !DateTime.now().isBefore(_focusEndsAt!)) {
      await completeFocusNow();
    }
    await _drainBackgroundNotificationActions();
    notifyListeners();
  }

  // ---- Debounced & Serialized Output Sync (eliminates 23x sync storms!) ----
  Timer? _syncDebounce;
  bool _syncInFlight = false;
  bool _syncQueued = false;

  StreamSubscription<List<TempoItemModel>>? _itemsSub;
  StreamSubscription<List<CompletionRecord>>? _compSub;
  StreamSubscription<List<TemplateModel>>? _tplSub;
  StreamSubscription<List<FocusSessionModel>>? _focusSub;

  Future<void> initialize({bool seedIfEmpty = true}) async {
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
    _focusTotalSeconds = settings.pomodoroWorkMinutes * 60;
    _focusPausedRemaining = _focusTotalSeconds;
    _focusPresetIndex = settings.pomodoroWorkMinutes >= 45 ? 1 : 0;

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
    _syncDebounce?.cancel();
    _focusTicker?.cancel();
    _itemsSub?.cancel();
    _compSub?.cancel();
    _tplSub?.cancel();
    _focusSub?.cancel();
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
        );
        final reminders = await notifications.syncReminders(
          items: _items,
          settings: settings,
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(next.toJson()));
    _scheduleSyncOutputs();
    notifyListeners();
  }

  Future<void> dismissSampleBanner() =>
      updateSettings(settings.copyWith(showSampleBanner: false));

  Future<void> clearSampleDataAndStartFresh() async {
    await db.clearAllData();
    await updateSettings(settings.copyWith(showSampleBanner: false));
  }

  // ---- Daily Energy Check-In, Brain Dump Inbox, Running Late Shift & Evening Shutdown ----

  Future<void> setDailyEnergy(DailyEnergyLevel level, {DateTime? now}) async {
    final key = RepeatEngine.dateKey(now ?? DateTime.now());
    await updateSettings(
      settings.copyWith(
        dailyEnergyKey: level.key,
        dailyEnergyDateKey: key,
      ),
    );
  }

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
  }) async {
    final targetDay = day ?? DateTime.now();
    final key = RepeatEngine.dateKey(targetDay);
    final now = DateTime.now();

    if (item.type == ItemType.routine || item.repeatRule.isRepeating) {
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
    }
  }

  Future<void> markItemDone(TempoItemModel item, {DateTime? day}) async {
    final targetDay = day ?? DateTime.now();
    final isCurrentlyDone =
        (item.type == ItemType.routine || item.repeatRule.isRepeating)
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

  /// Copies all single-occurrence schedules from [anyDayInWeek]'s week into the next week.
  Future<int> copyWeekToNext(DateTime anyDayInWeek) async {
    final monday = RepeatEngine.dateOnly(anyDayInWeek)
        .subtract(Duration(days: anyDayInWeek.weekday - DateTime.monday));
    final sunday = monday.add(const Duration(days: 6));
    final clones = <TempoItemModel>[];

    for (final item in _items) {
      if (item.type != ItemType.schedule ||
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
            links: item.links,
            attachments: item.attachments,
            locationReminder: item.locationReminder,
            updatedAt: DateTime.now(),
          ),
        );
      }
    }
    await db.upsertItemsBatch(clones);
    return clones.length;
  }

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
    await db.clearAllData();
    await updateSettings(settings.copyWith(showSampleBanner: false));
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

    final inbox1 = TempoItemModel(
      id: 'seed_inbox_1',
      type: ItemType.deadline,
      title: 'Pick up ceramic studio notebook',
      notes: 'Undated Brain Dump thought — triage whenever you have a minute.',
      priority: ItemPriority.medium,
      updatedAt: now,
    );

    // Atomic single transaction batch — zero sync storm!
    await db.upsertItemsBatch([s1, s2, s3, d1, d2, r1, r2, inbox1]);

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
