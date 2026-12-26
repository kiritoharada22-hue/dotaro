import 'package:flutter/foundation.dart';

import 'focus_audio_native.dart'
    if (dart.library.js_interop) 'focus_audio_web.dart' as impl;

@immutable
class FocusRadioStation {
  const FocusRadioStation({
    required this.id,
    required this.name,
    required this.tagline,
    required this.streamUrl,
    required this.accentHex,
  });

  final String id;
  final String name;
  final String tagline;
  final String streamUrl;
  final int accentHex;
}

/// Manages Dotaro's Built-In 24/7 Commercial-Free Focus Radio & Direct Stream
/// audio playback across Web (`HTMLAudioElement`), iOS (`AVPlayer`), and
/// Android (`MediaPlayer`). Runs cleanly alongside offline Ambient soundscapes!
class FocusAudioService extends ChangeNotifier {
  FocusAudioService._();
  static final FocusAudioService instance = FocusAudioService._();

  /// Curated commercial-free, zero-login 24/7 listener-supported focus stations
  /// (SomaFM direct HTTPS MP3 streams — zero ads, screen-off playback).
  static const List<FocusRadioStation> builtInStations = [
    FocusRadioStation(
      id: 'groove_salad',
      name: 'Groove Salad',
      tagline: 'Downtempo ambient beats',
      streamUrl: 'https://ice1.somafm.com/groovesalad-128-mp3',
      accentHex: 0xFF47A67D,
    ),
    FocusRadioStation(
      id: 'drone_zone',
      name: 'Drone Zone',
      tagline: 'Atmospheric stillness',
      streamUrl: 'https://ice1.somafm.com/dronezone-128-mp3',
      accentHex: 0xFF4A7FB5,
    ),
    FocusRadioStation(
      id: 'lush',
      name: 'Lush',
      tagline: 'Dreamy velvet chill',
      streamUrl: 'https://ice1.somafm.com/lush-128-mp3',
      accentHex: 0xFFD96452,
    ),
    FocusRadioStation(
      id: 'fluid',
      name: 'Fluid',
      tagline: 'Instrumental lo-fi soul',
      streamUrl: 'https://ice1.somafm.com/fluid-128-mp3',
      accentHex: 0xFF8B6A9E,
    ),
    FocusRadioStation(
      id: 'deep_space',
      name: 'Deep Space One',
      tagline: 'Zero-vocal ambient drift',
      streamUrl: 'https://ice1.somafm.com/deepspaceone-128-mp3',
      accentHex: 0xFFDFAB42,
    ),
  ];

  bool get isSupported => impl.isNativeStreamSupported;

  String? _activeId;
  String? get activeId => _activeId;

  String _activeTitle = '';
  String get activeTitle => _activeTitle;

  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  bool _isBuffering = false;
  bool get isBuffering => _isBuffering;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  double _volume = 0.72;
  double get volume => _volume;

  FocusRadioStation? get activeStation => builtInStations
      .where((s) => s.id == _activeId)
      .firstOrNull;

  Future<void> toggleStation(FocusRadioStation station) async {
    if (_activeId == station.id && (_isPlaying || _isBuffering)) {
      await stop();
      return;
    }
    await playDirectStream(
      id: station.id,
      title: station.name,
      url: station.streamUrl,
    );
  }

  Future<void> playDirectStream({
    required String id,
    required String title,
    required String url,
  }) async {
    _activeId = id;
    _activeTitle = title;
    _errorMessage = null;
    _isBuffering = true;
    _isPlaying = false;
    notifyListeners();

    final ok = await impl.playStreamUrl(
      url,
      title: title,
      volume: _volume,
      onStateChanged: (state) {
        if (_activeId != id) return;
        if (state == 'playing') {
          _isBuffering = false;
          _isPlaying = true;
          _errorMessage = null;
        } else if (state == 'buffering') {
          _isBuffering = true;
        } else if (state == 'paused') {
          _isBuffering = false;
          _isPlaying = false;
        } else if (state == 'error') {
          _isBuffering = false;
          _isPlaying = false;
          _errorMessage = 'Stream unreachable right now — check internet or try another channel.';
        }
        notifyListeners();
      },
    );

    if (!ok && _activeId == id) {
      _isBuffering = false;
      _isPlaying = false;
      _errorMessage ??= 'Could not start stream right now.';
      notifyListeners();
    }
  }

  Future<void> setVolume(double vol) async {
    _volume = vol.clamp(0.0, 1.0);
    await impl.setStreamVolume(_volume);
    notifyListeners();
  }

  Future<void> stop() async {
    _activeId = null;
    _activeTitle = '';
    _isPlaying = false;
    _isBuffering = false;
    _errorMessage = null;
    await impl.stopStreamUrl();
    notifyListeners();
  }
}
