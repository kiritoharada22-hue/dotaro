import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _audioChannel = MethodChannel('app.dotaro/audio');

bool _handlerRegistered = false;
void Function(String state)? _activeStateCallback;

void _ensureAudioCallbackHandler() {
  if (_handlerRegistered || kIsWeb) return;
  _handlerRegistered = true;
  _audioChannel.setMethodCallHandler((call) async {
    if (call.method == 'onStreamState') {
      final state = call.arguments?.toString() ?? '';
      if (state.isNotEmpty) {
        _activeStateCallback?.call(state);
      }
    }
  });
}

bool get isNativeStreamSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

Future<bool> playStreamUrl(
  String url, {
  required String title,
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
          'volume': volume.clamp(0.0, 1.0),
        }) ??
        false;
    if (!ok) {
      onStateChanged?.call('error');
    }
    // Wait for true native async 'playing' / 'error' callback via onStreamState!
    return ok;
  } catch (_) {
    onStateChanged?.call('error');
    return false;
  }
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
