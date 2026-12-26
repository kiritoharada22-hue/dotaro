import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _audioChannel = MethodChannel('app.dotaro/audio');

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
  try {
    onStateChanged?.call('buffering');
    final ok = await _audioChannel.invokeMethod<bool>('playStream', {
          'url': url,
          'title': title,
          'volume': volume.clamp(0.0, 1.0),
        }) ??
        false;
    onStateChanged?.call(ok ? 'playing' : 'error');
    return ok;
  } catch (_) {
    onStateChanged?.call('error');
    return false;
  }
}

Future<void> stopStreamUrl() async {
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
