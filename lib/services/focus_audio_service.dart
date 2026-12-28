import 'package:flutter/foundation.dart';

import '../domain/models.dart';
import 'focus_audio_native.dart'
    if (dart.library.js_interop) 'focus_audio_web.dart' as impl;
import 'song_resolver_service.dart';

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

/// Manages Dotaro's Built-In 24/7 Commercial-Free Focus Radio AND Discord-Bot
/// YouTube/Spotify Track & Playlist Audio Queue with full Spotify-style Lock
/// Screen artwork, scrubbing, and AirPods Prev/Play-Pause/Next controls!
class FocusAudioService extends ChangeNotifier {
  FocusAudioService._() {
    impl.registerRemoteHandlers(
      onRemoteCommand: (cmd) {
        if (cmd == 'next') {
          skipNext();
        } else if (cmd == 'previous') {
          skipPrevious();
        }
      },
      onPositionUpdate: (pos, dur) {
        if (_activeId == null || !_isPlaying) return;
        _positionSeconds = pos;
        positionNotifier.value = pos;
        final prevDur = _durationSeconds;
        if (dur > 1.0) _durationSeconds = dur;
        // Only broadcast full ChangeNotifier update when duration first resolves!
        // Scrubber listens directly to `positionNotifier` with 0 shell rebuilds!
        if (prevDur <= 1.0 && _durationSeconds > 1.0) {
          notifyListeners();
        }
      },
    );
  }
  static final FocusAudioService instance = FocusAudioService._();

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

  int _playGeneration = 0;

  String? _activeId;
  String? get activeId => _activeId;

  String? _activeSourceLinkId;
  String? get activeSourceLinkId => _activeSourceLinkId;

  String _activeTitle = '';
  String get activeTitle => _activeTitle;

  String _activeArtist = 'Dotaro Focus Studio';
  String get activeArtist => _activeArtist;

  String? _activeArtworkUrl;
  String? get activeArtworkUrl => _activeArtworkUrl;

  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  bool _isBuffering = false;
  bool get isBuffering => _isBuffering;

  bool _isResolvingLink = false;
  bool get isResolvingLink => _isResolvingLink;

  bool _shouldUseInlineWebView = false;
  bool get shouldUseInlineWebView => _shouldUseInlineWebView;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  double _volume = 0.72;
  double get volume => _volume;

  double _positionSeconds = 0.0;
  double get positionSeconds => _positionSeconds;
  final ValueNotifier<double> positionNotifier = ValueNotifier<double>(0.0);

  double _durationSeconds = 0.0;
  double get durationSeconds => _durationSeconds;

  List<ResolvedSongTrack> _queue = const [];
  List<ResolvedSongTrack> get queue => List.unmodifiable(_queue);

  int _queueIndex = 0;
  int get queueIndex => _queueIndex;
  final Set<String> _retriedTrackIds = <String>{};

  bool get hasActiveSession =>
      _activeId != null &&
      !_shouldUseInlineWebView &&
      (_isPlaying || _isBuffering || _activeTitle.isNotEmpty);

  bool get hasQueue => _queue.length > 1;

  FocusRadioStation? get activeStation =>
      builtInStations.where((s) => s.id == _activeId).firstOrNull;

  Future<void> toggleStation(FocusRadioStation station) async {
    if (_activeId == station.id && (_isPlaying || _isBuffering)) {
      await stop();
      return;
    }
    _queue = const [];
    _queueIndex = 0;
    _activeSourceLinkId = null;
    _shouldUseInlineWebView = false;
    await playDirectStream(
      id: station.id,
      title: station.name,
      artist: 'Dotaro 24/7 Radio · ${station.tagline}',
      url: station.streamUrl,
    );
  }

  /// Resolves ANY YouTube, YT Music, Spotify, or direct audio link directly
  /// into Dotaro's native audio engine (Discord-bot style) with full Lock
  /// Screen artwork & controls, falling back cleanly to inline WebView inside
  /// Dotaro if stream extraction is blocked (e.g. Web CORS).
  Future<void> playSavedLink(FocusMediaLink link) async {
    final gen = ++_playGeneration;
    _activeSourceLinkId = link.id;
    _activeId = link.id;
    _activeTitle = link.title;
    _activeArtist = link.platform.label;
    _activeArtworkUrl = null;
    _errorMessage = null;
    _shouldUseInlineWebView = false;
    _isResolvingLink = true;
    _isBuffering = true;
    _isPlaying = false;
    _positionSeconds = 0.0;
    positionNotifier.value = 0.0;
    _durationSeconds = 0.0;
    notifyListeners();

    final resolved = await SongResolverService.resolveLink(link);
    if (gen != _playGeneration || _activeSourceLinkId != link.id) return;

    _isResolvingLink = false;
    if (resolved.useInlineWebView || resolved.tracks.isEmpty) {
      _activeId = null;
      _isBuffering = false;
      _isPlaying = false;
      _queue = const [];
      _queueIndex = 0;
      _shouldUseInlineWebView = true;
      notifyListeners();
      return;
    }

    _queue = List<ResolvedSongTrack>.from(resolved.tracks);
    _queueIndex = 0;
    _retriedTrackIds.clear();
    await _playQueueIndex(0, expectedGen: gen);
  }

  Future<void> _playQueueIndex(int index, {int? expectedGen}) async {
    if (_queue.isEmpty || index < 0 || index >= _queue.length) return;
    final gen = expectedGen ?? ++_playGeneration;
    _queueIndex = index;
    var track = _queue[index];

    _activeId = track.id;
    _activeTitle = track.title;
    _activeArtist = track.artist;
    _activeArtworkUrl = track.artworkUrl;
    _durationSeconds = track.durationSeconds;
    _positionSeconds = 0.0;
    positionNotifier.value = 0.0;
    _errorMessage = null;
    _isBuffering = true;
    _isPlaying = false;
    notifyListeners();

    if (track.streamUrl == null || track.streamUrl!.isEmpty) {
      track = await SongResolverService.resolveTrackStream(track);
      if (gen != _playGeneration || _queueIndex != index) return;
      _queue[index] = track;
    }

    if (track.streamUrl == null || track.streamUrl!.isEmpty) {
      if (_queue.length > 1 && index + 1 < _queue.length) {
        await _playQueueIndex(index + 1, expectedGen: gen);
        return;
      }
      _activeId = null;
      _isBuffering = false;
      _shouldUseInlineWebView = true;
      notifyListeners();
      return;
    }

    await playDirectStream(
      id: track.id,
      title: track.title,
      artist: track.artist,
      artworkUrl: track.artworkUrl,
      durationSeconds: track.durationSeconds,
      url: track.streamUrl!,
      preserveQueue: true,
      expectedGen: gen,
    );
  }

  Future<void> playQueueTrackAt(int index) async {
    await _playQueueIndex(index);
  }

  Future<void> skipNext() async {
    if (_queue.length <= 1) return;
    final next = (_queueIndex + 1) % _queue.length;
    await _playQueueIndex(next);
  }

  Future<void> skipPrevious() async {
    if (_queue.length <= 1) {
      await seekTo(0);
      return;
    }
    if (_positionSeconds > 4.0) {
      await seekTo(0);
      return;
    }
    final prev = (_queueIndex - 1 + _queue.length) % _queue.length;
    await _playQueueIndex(prev);
  }

  Future<void> togglePlayPause() async {
    if (_activeId == null) return;
    if (_isPlaying) {
      _isPlaying = false;
      _isBuffering = false;
      notifyListeners();
      await impl.pauseStreamUrl();
    } else {
      _isPlaying = true;
      notifyListeners();
      await impl.resumeStreamUrl();
    }
  }

  Future<void> seekTo(double seconds) async {
    _positionSeconds = seconds.clamp(
      0.0,
      _durationSeconds > 0 ? _durationSeconds : 86400.0,
    );
    positionNotifier.value = _positionSeconds;
    await impl.seekStreamUrl(_positionSeconds);
  }

  Future<void> playDirectStream({
    required String id,
    required String title,
    String artist = 'Dotaro Focus Studio',
    String? artworkUrl,
    double durationSeconds = 0.0,
    required String url,
    bool preserveQueue = false,
    int? expectedGen,
  }) async {
    final gen = expectedGen ?? ++_playGeneration;
    if (!preserveQueue) {
      _queue = const [];
      _queueIndex = 0;
    }
    _activeId = id;
    _activeTitle = title;
    _activeArtist = artist;
    _activeArtworkUrl = artworkUrl;
    _durationSeconds = durationSeconds;
    _positionSeconds = 0.0;
    positionNotifier.value = 0.0;
    _errorMessage = null;
    _isBuffering = true;
    _isPlaying = false;
    notifyListeners();

    final ok = await impl.playStreamUrl(
      url,
      title: title,
      artist: artist,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      hasQueue: _queue.length > 1,
      volume: _volume,
      onStateChanged: (state) {
        if (gen != _playGeneration || _activeId != id) return;
        if (state == 'playing') {
          _isBuffering = false;
          _isPlaying = true;
          _errorMessage = null;
        } else if (state == 'buffering') {
          _isBuffering = true;
        } else if (state == 'paused') {
          _isBuffering = false;
          _isPlaying = false;
        } else if (state == 'stopped') {
          // Native Lock Screen / Notification Stop released the player cleanly;
          // reset session state so tapping Play starts fresh instead of calling resume on null!
          _playGeneration++;
          _activeId = null;
          _activeSourceLinkId = null;
          _activeTitle = '';
          _activeArtist = 'Dotaro Focus Studio';
          _activeArtworkUrl = null;
          _isBuffering = false;
          _isPlaying = false;
          _positionSeconds = 0.0;
          positionNotifier.value = 0.0;
          _durationSeconds = 0.0;
          _queue = const [];
          _queueIndex = 0;
          _retriedTrackIds.clear();
        } else if (state == 'ended') {
          _isBuffering = false;
          _isPlaying = false;
          if (_queue.length > 1 && _queueIndex + 1 < _queue.length) {
            _playQueueIndex(_queueIndex + 1);
            return;
          }
        } else if (state == 'error') {
          _isBuffering = false;
          _isPlaying = false;
          // If a cached YouTube/Spotify stream URL expired (e.g. after hours paused),
          // retry extracting a fresh stream URL once before dropping to inline WebView.
          if (_queue.isNotEmpty &&
              _queueIndex >= 0 &&
              _queueIndex < _queue.length &&
              !_retriedTrackIds.contains(id) &&
              _queue[_queueIndex].id == id &&
              (_queue[_queueIndex].platform == FocusMediaPlatform.youtube ||
                  _queue[_queueIndex].platform == FocusMediaPlatform.spotify)) {
            _retriedTrackIds.add(id);
            _queue[_queueIndex] = _queue[_queueIndex].copyWith(streamUrl: '');
            _playQueueIndex(_queueIndex);
            return;
          }
          if (_activeSourceLinkId != null) {
            // Auto-fallback to inline WebView inside Dotaro!
            _activeId = null;
            _shouldUseInlineWebView = true;
          } else {
            _errorMessage =
                'Stream unreachable right now — check internet or try another channel.';
          }
        }
        notifyListeners();
      },
    );

    if (!ok && gen == _playGeneration && _activeId == id) {
      _isBuffering = false;
      _isPlaying = false;
      if (_activeSourceLinkId != null) {
        _activeId = null;
        _shouldUseInlineWebView = true;
      } else {
        _errorMessage ??= 'Could not start stream right now.';
      }
      notifyListeners();
    }
  }

  Future<void> setVolume(double vol) async {
    _volume = vol.clamp(0.0, 1.0);
    await impl.setStreamVolume(_volume);
    notifyListeners();
  }

  Future<void> stop() async {
    _playGeneration++;
    _activeId = null;
    _activeSourceLinkId = null;
    _activeTitle = '';
    _activeArtist = 'Dotaro Focus Studio';
    _activeArtworkUrl = null;
    _isPlaying = false;
    _isBuffering = false;
    _isResolvingLink = false;
    _shouldUseInlineWebView = false;
    _errorMessage = null;
    _positionSeconds = 0.0;
    positionNotifier.value = 0.0;
    _durationSeconds = 0.0;
    _queue = const [];
    _queueIndex = 0;
    _retriedTrackIds.clear();
    await impl.stopStreamUrl();
    notifyListeners();
  }
}
