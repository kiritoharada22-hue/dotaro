import 'dart:js_interop';
import 'package:web/web.dart' as web;

const bool isNativeStreamSupported = true;

web.HTMLAudioElement? _player;

Future<bool> playStreamUrl(
  String url, {
  required String title,
  required double volume,
  void Function(String state)? onStateChanged,
}) async {
  try {
    await stopStreamUrl();
    final audio = web.HTMLAudioElement();
    audio.src = url;
    audio.crossOrigin = 'anonymous';
    audio.volume = volume.clamp(0.0, 1.0);
    audio.preload = 'none';
    _player = audio;

    onStateChanged?.call('buffering');
    audio.onplaying = ((web.Event _) {
      if (_player == audio) onStateChanged?.call('playing');
    }).toJS;
    audio.onpause = ((web.Event _) {
      if (_player == audio) onStateChanged?.call('paused');
    }).toJS;
    audio.onerror = ((web.Event _) {
      if (_player == audio) onStateChanged?.call('error');
    }).toJS;

    await audio.play().toDart;
    if (_player == audio) onStateChanged?.call('playing');
    return true;
  } catch (_) {
    onStateChanged?.call('error');
    return false;
  }
}

Future<void> stopStreamUrl() async {
  try {
    if (_player != null) {
      _player!.pause();
      _player!.src = '';
      _player = null;
    }
  } catch (_) {}
}

Future<void> setStreamVolume(double volume) async {
  try {
    if (_player != null) {
      _player!.volume = volume.clamp(0.0, 1.0);
    }
  } catch (_) {}
}
