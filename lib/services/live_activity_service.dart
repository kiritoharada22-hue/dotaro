import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';

/// Bridges Dotaro's Focus Pomodoro, Routine Step Timer, and 1-tap Pinned items
/// into the iPhone Dynamic Island & Lock Screen via native SwiftUI ActivityKit
/// (zero push server needed; ticks locally at 60 FPS on iOS 16.1+).
class LiveActivityService {
  LiveActivityService._();

  static const MethodChannel _channel =
      MethodChannel('app.dotaro/live_activity');

  static bool get _isIosDevice =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Registers a live warm-resume handler for `dotaro://` URLs pushed directly
  /// by iOS `SceneDelegate` / `AppDelegate` and Android `MainActivity`.
  static void setDeepLinkHandler(void Function(String host)? handler) {
    if (kIsWeb) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final host = call.arguments as String?;
        if (host != null && host.isNotEmpty) {
          handler?.call(host);
        }
      }
    });
  }

  static Future<bool> isSupported() async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOrUpdateFocus({
    required String title,
    required bool isBreak,
    required DateTime startedAt,
    required DateTime endsAt,
    required bool isPaused,
    required int pausedRemainingSeconds,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': title,
            'badge': isBreak ? 'RECHARGE' : 'DEEP FOCUS',
            'accent': isBreak ? 'sage' : 'terracotta',
            'kind': 'focus',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': endsAt.millisecondsSinceEpoch.toDouble(),
            'isPaused': isPaused,
            'pausedRemainingSeconds': pausedRemainingSeconds,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOrUpdateRoutineStep({
    required String routineTitle,
    required String stepTitle,
    required int stepIndex,
    required int totalSteps,
    required DateTime startedAt,
    required DateTime endsAt,
    required bool isPaused,
    required int pausedRemainingSeconds,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': '$routineTitle · $stepTitle',
            'badge': 'STEP ${stepIndex + 1}/$totalSteps',
            'accent': 'sage',
            'kind': 'routine',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': endsAt.millisecondsSinceEpoch.toDouble(),
            'isPaused': isPaused,
            'pausedRemainingSeconds': pausedRemainingSeconds,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> pinItemToIsland(TempoItemModel item) async {
    if (!_isIosDevice) return false;
    final now = DateTime.now();
    DateTime start = now;
    DateTime end = now.add(const Duration(minutes: 45));
    var badge = 'NEXT UP';
    var accent = 'indigo';

    if (item.type == ItemType.deadline && item.dueAt != null) {
      end = item.dueAt!.isAfter(now)
          ? item.dueAt!
          : now.add(const Duration(minutes: 1));
      start = end.subtract(const Duration(hours: 24));
      if (start.isAfter(now)) start = now;
      badge = 'DEADLINE';
      accent = 'terracotta';
    } else if (item.type == ItemType.schedule && item.startAt != null) {
      start = item.startAt!;
      end = item.endAt != null && item.endAt!.isAfter(now)
          ? item.endAt!
          : (item.startAt!.isAfter(now)
              ? item.startAt!
              : now.add(const Duration(minutes: 45)));
      badge = item.startAt!.isAfter(now) ? 'STARTS IN' : 'IN PROGRESS';
      accent = 'indigo';
    } else if (item.type == ItemType.routine) {
      final totalSecs =
          item.totalRoutineSeconds > 0 ? item.totalRoutineSeconds : 15 * 60;
      end = now.add(Duration(seconds: totalSecs));
      badge = 'ROUTINE';
      accent = 'sage';
    }

    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': item.title,
            'badge': badge,
            'accent': accent,
            'kind': 'pinned',
            'startEpochMs': start.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': end.millisecondsSinceEpoch.toDouble(),
            'isPaused': false,
            'pausedRemainingSeconds': end.difference(now).inSeconds.clamp(0, 86400),
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOrUpdateGymRest({
    required String exerciseName,
    required DateTime startedAt,
    required DateTime endsAt,
    required int remainingSeconds,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': exerciseName,
            'badge': 'GYM REST',
            'accent': 'sage',
            'kind': 'gym_rest',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': endsAt.millisecondsSinceEpoch.toDouble(),
            'isPaused': false,
            'pausedRemainingSeconds': remainingSeconds,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOrUpdateHiit({
    required bool inWork,
    required int currentRound,
    required int totalRounds,
    required DateTime startedAt,
    required DateTime endsAt,
    required bool isPaused,
    required int remainingSeconds,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': '${inWork ? 'WORK' : 'REST'} · Round $currentRound/$totalRounds',
            'badge': inWork ? 'HIIT WORK' : 'HIIT REST',
            'accent': inWork ? 'terracotta' : 'sage',
            'kind': 'hiit',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': endsAt.millisecondsSinceEpoch.toDouble(),
            'isPaused': isPaused,
            'pausedRemainingSeconds': remainingSeconds,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOrUpdateMorningRun({
    required String title,
    required double distanceKm,
    required String paceLabel,
    required DateTime startedAt,
    required bool isPaused,
    required int elapsedSeconds,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': '$title · ${distanceKm.toStringAsFixed(2)} km · $paceLabel/km',
            'badge': isPaused ? 'RUN PAUSED' : 'GPS RUN',
            'accent': 'terracotta',
            'kind': 'run',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': startedAt
                .add(const Duration(hours: 4))
                .millisecondsSinceEpoch
                .toDouble(),
            'isPaused': isPaused,
            'pausedRemainingSeconds': elapsedSeconds,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Dynamic Island interactive check-in ("Are you sleeping?" / custom prompt):
  /// shows a countdown to auto-confirm + native iOS 17+ "I'm Awake" (cancel)
  /// & "Yes" (confirm) buttons right inside Dynamic Island & Lock Screen!
  static Future<bool> startOrUpdateSleepCheck({
    required String trackerName,
    required String promptQuestion,
    required DateTime startedAt,
    required DateTime autoConfirmAt,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': promptQuestion,
            'badge': trackerName == 'Sleep'
                ? 'SLEEP CHECK'
                : '${trackerName.toUpperCase()} CHECK',
            'accent': 'indigo',
            'kind': 'sleep_check',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': autoConfirmAt.millisecondsSinceEpoch.toDouble(),
            'isPaused': false,
            'pausedRemainingSeconds': autoConfirmAt
                .difference(DateTime.now())
                .inSeconds
                .clamp(0, 3600),
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Active Sleep or Custom Idle Session on Dynamic Island (counts UP cleanly).
  static Future<bool> startOrUpdateSleepActive({
    required String trackerName,
    required DateTime startedAt,
  }) async {
    if (!_isIosDevice) return false;
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': trackerName == 'Sleep'
                ? 'Counting sleep · wake anytime'
                : 'Tracking $trackerName',
            'badge': trackerName == 'Sleep'
                ? 'SLEEPING'
                : trackerName.toUpperCase(),
            'accent': 'indigo',
            'kind': 'sleep_active',
            'startEpochMs': startedAt.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': startedAt
                .add(const Duration(hours: 14))
                .millisecondsSinceEpoch
                .toDouble(),
            'isPaused': false,
            'pausedRemainingSeconds': 0,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Elevates ANY Dotaro reminder notification (Bill Deadline, Birthday,
  /// Hydration, Schedule, Study, Subscription) straight onto Dynamic Island!
  static Future<bool> startOrUpdateAlert({
    required String badge,
    required String title,
    required DateTime fireAt,
    String accent = 'terracotta',
    String kind = 'alert',
  }) async {
    if (!_isIosDevice) return false;
    final now = DateTime.now();
    final end = fireAt.isAfter(now) ? fireAt : now.add(const Duration(minutes: 15));
    try {
      return await _channel.invokeMethod<bool>('startOrUpdate', {
            'title': title,
            'badge': badge,
            'accent': accent,
            'kind': kind,
            'startEpochMs': now.millisecondsSinceEpoch.toDouble(),
            'endEpochMs': end.millisecondsSinceEpoch.toDouble(),
            'isPaused': false,
            'pausedRemainingSeconds': end.difference(now).inSeconds.clamp(0, 86400),
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Ends only Live Activities matching [kinds] (e.g. `['routine']`, `['focus']`)
  /// so finishing one feature never kills another active session or Pinned item.
  static Future<void> endKinds(List<String> kinds) async {
    if (!_isIosDevice || kinds.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('endKinds', {'kinds': kinds});
    } catch (_) {}
  }

  static Future<void> endAll() async {
    if (!_isIosDevice) return;
    try {
      await _channel.invokeMethod<bool>('endAll');
    } catch (_) {}
  }

  /// Drains pending actions written by iOS 17+ Interactive Home Screen Widgets
  /// (ToggleRoutineIntent) and Siri Shortcuts / Action Button (AddDotToInboxIntent,
  /// StartDotaroFocusIntent) into the shared App Group container.
  static Future<Map<String, dynamic>> drainPendingNativeActions() async {
    if (kIsWeb) return const {};
    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('drainPendingNativeActions');
      return raw ?? const {};
    } catch (_) {
      return const {};
    }
  }
}
