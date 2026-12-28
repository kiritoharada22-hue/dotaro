import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _audioChannel = MethodChannel('app.dotaro/audio');

bool _handlerRegistered = false;
void Function(String state)? _activeStateCallback;
void Function(String command)? _remoteCommandCallback;
void Function(double position, double duration)? _positionCallback;

void _ensureAudioCallbackHandler() {
  if (_handlerRegistered || kIsWeb) return;
  _handlerRegistered = true;
  _audioChannel.setMethodCallHandler((call) async {
    if (call.method == 'onStreamState') {
      final state = call.arguments?.toString() ?? '';
      if (state.isNotEmpty) {
        _activeStateCallback?.call(state);
      }
    } else if (call.method == 'onRemoteCommand') {
      final cmd = call.arguments?.toString() ?? '';
      if (cmd.isNotEmpty) {
        _remoteCommandCallback?.call(cmd);
      }
    } else if (call.method == 'onPositionUpdate' && call.arguments is Map) {
      final m = Map<String, dynamic>.from(call.arguments as Map);
      final pos = (m['position'] as num?)?.toDouble() ?? 0.0;
      final dur = (m['duration'] as num?)?.toDouble() ?? 0.0;
      _positionCallback?.call(pos, dur);
    }
  });
}

bool get isNativeStreamSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

void registerRemoteHandlers({
  void Function(String command)? onRemoteCommand,
  void Function(double position, double duration)? onPositionUpdate,
}) {
  _ensureAudioCallbackHandler();
  _remoteCommandCallback = onRemoteCommand;
  _positionCallback = onPositionUpdate;
}

Future<bool> playStreamUrl(
  String url, {
  required String title,
  String artist = 'Dotaro Focus Studio',
  String? artworkUrl,
  double durationSeconds = 0.0,
  bool hasQueue = false,
  String? authHeader,
  required double volume,
  void Function(String state)? onStateChanged,
}) async {
  if (!isNativeStreamSupported) return false;
  _ensureAudioCallbackHandler();
  _activeStateCallback = onStateChanged;
  try {
    onStateChanged?.call('buffering');
    final ok = await _audioChannel.invokeMethod<bool>('playStream', {
          'url': url,
          'title': title,
          'artist': artist,
          'artworkUrl': artworkUrl,
          'durationSeconds': durationSeconds,
          'hasQueue': hasQueue,
          if (authHeader != null && authHeader.isNotEmpty)
            'authHeader': authHeader,
          'volume': volume.clamp(0.0, 1.0),
        }) ??
        false;
    if (!ok) {
      onStateChanged?.call('error');
    }
    return ok;
  } catch (_) {
    onStateChanged?.call('error');
    return false;
  }
}

Future<void> pauseStreamUrl() async {
  if (!isNativeStreamSupported) return;
  try {
    await _audioChannel.invokeMethod<void>('pauseStream');
  } catch (_) {}
}

Future<void> resumeStreamUrl() async {
  if (!isNativeStreamSupported) return;
  try {
    await _audioChannel.invokeMethod<void>('resumeStream');
  } catch (_) {}
}

Future<void> seekStreamUrl(double seconds) async {
  if (!isNativeStreamSupported) return;
  try {
    await _audioChannel.invokeMethod<void>('seekStream', {
      'seconds': seconds.clamp(0.0, 86400.0),
    });
  } catch (_) {}
}

Future<void> stopStreamUrl() async {
  _activeStateCallback = null;
  if (!isNativeStreamSupported) return;
  try {
    await _audioChannel.invokeMethod<void>('stopStream');
  } catch (_) {}
}

Future<void> setStreamVolume(double volume) async {
  if (!isNativeStreamSupported) return;
  try {
    await _audioChannel.invokeMethod<void>('setStreamVolume', {
      'volume': volume.clamp(0.0, 1.0),
    });
  } catch (_) {}
}
