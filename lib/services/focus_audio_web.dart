import 'dart:js_interop';
import 'package:web/web.dart' as web;

const bool isNativeStreamSupported = true;

web.HTMLAudioElement? _player;
void Function(double position, double duration)? _posCb;

void registerRemoteHandlers({
  void Function(String command)? onRemoteCommand,
  void Function(double position, double duration)? onPositionUpdate,
}) {
  _posCb = onPositionUpdate;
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
  try {
    await stopStreamUrl();
    var effectiveUrl = url;
    if (authHeader != null && authHeader.startsWith('Bearer ')) {
      final token = authHeader.substring(7).trim();
      final parsed = Uri.tryParse(url);
      if (parsed != null && token.isNotEmpty && !parsed.queryParameters.containsKey('token')) {
        effectiveUrl = parsed.replace(
          queryParameters: {...parsed.queryParameters, 'token': token},
        ).toString();
      }
    }
    final audio = web.HTMLAudioElement();
    audio.src = effectiveUrl;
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
    audio.onended = ((web.Event _) {
      if (_player == audio) onStateChanged?.call('ended');
    }).toJS;
    audio.onerror = ((web.Event _) {
      if (_player == audio) onStateChanged?.call('error');
    }).toJS;
    audio.ontimeupdate = ((web.Event _) {
      if (_player == audio) {
        final pos = audio.currentTime;
        final dur = audio.duration.isFinite ? audio.duration : durationSeconds;
        _posCb?.call(pos, dur);
      }
    }).toJS;

    await audio.play().toDart;
    if (_player == audio) onStateChanged?.call('playing');
    return true;
  } catch (_) {
    onStateChanged?.call('error');
    return false;
  }
}

Future<void> pauseStreamUrl() async {
  try {
    _player?.pause();
  } catch (_) {}
}

Future<void> resumeStreamUrl() async {
  try {
    await _player?.play().toDart;
  } catch (_) {}
}

Future<void> seekStreamUrl(double seconds) async {
  try {
    if (_player != null) {
      _player!.currentTime = seconds.clamp(0.0, 86400.0);
    }
  } catch (_) {}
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
