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
    if (!_isIosDevice) return const {};
    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('drainPendingNativeActions');
      return raw ?? const {};
    } catch (_) {
      return const {};
    }
  }
}
