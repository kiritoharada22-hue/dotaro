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

/// Manages Dotaro's Built-In 24/7 Commercial-Free Focus Radio AND 2-Tier
/// YouTube/Spotify Track & Playlist Audio Queue:
/// - **Tier 3 (Optional Private Audio Server):** Native iOS `AVPlayer` / Android
///   `MediaPlayer` playback with full Spotify-style Lock Screen artwork, live
///   scrubber, AirPods Prev/Play-Pause/Next, and screen-off streaming.
/// - **Tier 1 (Zero-Setup Full-Length In-App Player):** Full-length YouTube &
///   Spotify-matched tracks + full playlist queues right inside Dotaro with
///   automatic track-end advance and zero 30s Spotify previews.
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

  AudioServerConfig _serverConfig = const AudioServerConfig();
  AudioServerConfig get serverConfig => _serverConfig;

  void configureAudioServer({
    required String url,
    required String token,
  }) {
    _serverConfig = AudioServerConfig(url: url, token: token);
  }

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

  String? _activeYoutubeVideoId;
  String? get activeYoutubeVideoId => _activeYoutubeVideoId;

  List<String> _activeFallbackYoutubeIds = const [];
  List<String> get activeFallbackYoutubeIds =>
      List.unmodifiable(_activeFallbackYoutubeIds);

  bool _usedPrivateServer = false;
  bool get usedPrivateServer => _usedPrivateServer;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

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
    _activeYoutubeVideoId = null;
    _activeFallbackYoutubeIds = const [];
    _usedPrivateServer = false;
    _statusMessage = null;
    _shouldUseInlineWebView = false;
    await playDirectStream(
      id: station.id,
      title: station.name,
      artist: 'Dotaro 24/7 Radio · ${station.tagline}',
      url: station.streamUrl,
    );
  }

  /// Resolves ANY YouTube, YT Music, Spotify, SoundCloud, or direct audio link:
  /// - Uses Tier 3 native Lock Screen audio when a Private Audio Server is set.
  /// - Automatically runs Tier 1 full-length in-app YouTube/Spotify-matched
  ///   queue playback when no server is configured (never a 30s Spotify preview!).
  Future<void> playSavedLink(FocusMediaLink link) async {
    final gen = ++_playGeneration;
    await impl.stopStreamUrl();
    if (gen != _playGeneration) return;

    _activeSourceLinkId = link.id;
    _activeId = link.id;
    _activeTitle = link.title;
    _activeArtist = link.platform.label;
    _activeArtworkUrl = null;
    _activeYoutubeVideoId = null;
    _activeFallbackYoutubeIds = const [];
    _usedPrivateServer = false;
    _statusMessage = _serverConfig.isConfigured
        ? 'Waking private audio server...'
        : 'Preparing full track...';
    _errorMessage = null;
    _shouldUseInlineWebView = false;
    _isResolvingLink = true;
    _isBuffering = true;
    _isPlaying = false;
    _positionSeconds = 0.0;
    positionNotifier.value = 0.0;
    _durationSeconds = 0.0;
    notifyListeners();

    final resolved = await SongResolverService.resolveLink(
      link,
      server: _serverConfig,
      onStatus: (msg) {
        if (gen != _playGeneration || _activeSourceLinkId != link.id) return;
        _statusMessage = msg;
        notifyListeners();
      },
    );
    if (gen != _playGeneration || _activeSourceLinkId != link.id) return;

    _isResolvingLink = false;
    if (resolved.tracks.isEmpty) {
      _activeId = null;
      _activeYoutubeVideoId = null;
      _activeFallbackYoutubeIds = const [];
      _isBuffering = false;
      _isPlaying = false;
      _queue = const [];
      _queueIndex = 0;
      _statusMessage = resolved.note;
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
    _statusMessage = _serverConfig.isConfigured
        ? 'Loading track via server...'
        : 'Matching full track...';
    notifyListeners();

    final needsResolve = !track.hasDirectStream &&
        (track.youtubeVideoId == null ||
            track.youtubeVideoId!.isEmpty ||
            _serverConfig.isConfigured);
    if (needsResolve) {
      track = await SongResolverService.resolveTrackStream(
        track,
        server: _serverConfig,
        onStatus: (msg) {
          if (gen != _playGeneration || _queueIndex != index) return;
          _statusMessage = msg;
          notifyListeners();
        },
      );
      if (gen != _playGeneration || _queueIndex != index) return;
      _queue[index] = track;
    }

    // Update metadata in case resolution enriched title / artist / artwork
    _activeTitle = track.title;
    _activeArtist = track.artist;
    _activeArtworkUrl = track.artworkUrl;
    _durationSeconds = track.durationSeconds;
    _activeYoutubeVideoId = track.youtubeVideoId;
    _activeFallbackYoutubeIds = track.fallbackYoutubeIds;
    _usedPrivateServer = track.usedPrivateServer;

    // Tier 3 (or Direct Stream / Local File): play natively with Lock Screen controls!
    if (track.hasDirectStream) {
      _shouldUseInlineWebView = false;
      _statusMessage = track.usedPrivateServer
          ? 'Lock Screen Audio · Server'
          : 'Lock Screen ready';
      await playDirectStream(
        id: track.id,
        title: track.title,
        artist: track.artist,
        artworkUrl: track.artworkUrl,
        durationSeconds: track.durationSeconds,
        url: track.streamUrl!,
        authHeader: track.authHeader,
        preserveQueue: true,
        expectedGen: gen,
      );
      return;
    }

    // Tier 1: Play full-length matched YouTube video right inside Dotaro's
    // Referer-fixed in-app player (with Up Next queue + auto-advance)!
    if (track.youtubeVideoId != null && track.youtubeVideoId!.isNotEmpty) {
      await impl.stopStreamUrl();
      if (gen != _playGeneration || _queueIndex != index) return;
      _isBuffering = false;
      _isPlaying = false;
      _shouldUseInlineWebView = true;
      _statusMessage = track.platform == FocusMediaPlatform.spotify
          ? 'Full Track · Matched In-App'
          : 'Full Track · In-App Player';
      notifyListeners();
      return;
    }

    // If this track couldn't match anything and there are more tracks, advance cleanly
    if (_queue.length > 1 && index + 1 < _queue.length) {
      await _playQueueIndex(index + 1, expectedGen: gen);
      return;
    }
    _activeId = null;
    _isBuffering = false;
    _shouldUseInlineWebView = true;
    _statusMessage = 'Playing inside Dotaro';
    notifyListeners();
  }

  /// Called by Tier 1's in-app YouTube player when the current song finishes!
  Future<void> handleInlineTrackEnded() async {
    if (_queue.length > 1 && _queueIndex + 1 < _queue.length) {
      await _playQueueIndex(_queueIndex + 1);
    }
  }

  /// Switches the currently loaded Tier 3 track to Tier 1 in-app playback
  /// WITHOUT losing the resolved YouTube ID or Spotify playlist queue.
  Future<void> switchActiveTrackToInline() async {
    await impl.stopStreamUrl();
    _isPlaying = false;
    _isBuffering = false;
    _usedPrivateServer = false;
    _shouldUseInlineWebView = true;
    _statusMessage = 'Full Track · In-App Player';
    notifyListeners();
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
      if (!_shouldUseInlineWebView) await seekTo(0);
      return;
    }
    if (!_shouldUseInlineWebView && _positionSeconds > 4.0) {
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
    String? authHeader,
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
      authHeader: authHeader,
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
          _playGeneration++;
          _activeId = null;
          _activeSourceLinkId = null;
          _activeTitle = '';
          _activeArtist = 'Dotaro Focus Studio';
          _activeArtworkUrl = null;
          _activeYoutubeVideoId = null;
          _activeFallbackYoutubeIds = const [];
          _usedPrivateServer = false;
          _statusMessage = null;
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
          // Retry once via server if cached URL expired, else seamlessly drop
          // to Tier 1 full-length in-app YouTube player (never a 30s preview!).
          if (_queue.isNotEmpty &&
              _queueIndex >= 0 &&
              _queueIndex < _queue.length &&
              !_retriedTrackIds.contains(id) &&
              _queue[_queueIndex].id == id &&
              (_queue[_queueIndex].platform == FocusMediaPlatform.youtube ||
                  _queue[_queueIndex].platform == FocusMediaPlatform.spotify)) {
            _retriedTrackIds.add(id);
            _queue[_queueIndex] = _queue[_queueIndex].copyWith(
              clearStreamUrl: true,
              clearAuthHeader: true,
              usedPrivateServer: false,
            );
            _usedPrivateServer = false;
            _shouldUseInlineWebView = true;
            _statusMessage = 'Switched to In-App Full Player';
            notifyListeners();
            return;
          }
          if (_activeSourceLinkId != null) {
            _usedPrivateServer = false;
            _shouldUseInlineWebView = true;
            _statusMessage = 'Playing inside Dotaro';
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
        _usedPrivateServer = false;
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
    _activeYoutubeVideoId = null;
    _activeFallbackYoutubeIds = const [];
    _usedPrivateServer = false;
    _statusMessage = null;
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
