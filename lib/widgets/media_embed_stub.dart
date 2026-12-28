import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// Real inline mobile WebView player (`WKWebView` on iOS + `AndroidWebView` on
/// Android) engineered to eliminate YouTube Error 153 ("Watch on YouTube") and
/// NEVER kick the user out to YouTube, Spotify, or the App Store:
/// 1. Loads YouTube via official IFrame Player API with `baseUrl: 'https://www.youtube.com'`,
///    `<meta name="referrer" content="strict-origin-when-cross-origin">`, and `origin`.
/// 2. Listens via `DotaroPlayer` JS channel for:
///    - `ended` -> automatically advances Spotify / YouTube playlist queues!
///    - `error:101|150|152|153` (owner disabled embedding) -> automatically tries
///      next embeddable fallback YouTube match, or seamlessly switches to
///      `https://m.youtube.com/watch?v=...` inside Dotaro!
/// 3. Blocks external app redirects (`youtube://`, `vnd.youtube://`, `intent://`,
///    `spotify://`, `itms-apps://`) so playback ALWAYS stays inside Dotaro.
Widget? buildWebMediaEmbed({
  required String embedUrl,
  required double height,
  String? youtubeVideoId,
  List<String> fallbackYoutubeIds = const [],
  bool forceMobileWebView = false,
  VoidCallback? onTrackEnded,
  ValueChanged<bool>? onSwitchedToMobileWeb,
}) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android)) {
    return null;
  }
  final keyId = youtubeVideoId != null && youtubeVideoId.isNotEmpty
      ? 'yt_${youtubeVideoId}_$forceMobileWebView'
      : embedUrl;
  return _MobileInlineMediaWebView(
    key: ValueKey<String>(keyId),
    embedUrl: embedUrl,
    height: height,
    youtubeVideoId: youtubeVideoId,
    fallbackYoutubeIds: fallbackYoutubeIds,
    forceMobileWebView: forceMobileWebView,
    onTrackEnded: onTrackEnded,
    onSwitchedToMobileWeb: onSwitchedToMobileWeb,
  );
}

class _MobileInlineMediaWebView extends StatefulWidget {
  const _MobileInlineMediaWebView({
    super.key,
    required this.embedUrl,
    required this.height,
    this.youtubeVideoId,
    this.fallbackYoutubeIds = const [],
    this.forceMobileWebView = false,
    this.onTrackEnded,
    this.onSwitchedToMobileWeb,
  });

  final String embedUrl;
  final double height;
  final String? youtubeVideoId;
  final List<String> fallbackYoutubeIds;
  final bool forceMobileWebView;
  final VoidCallback? onTrackEnded;
  final ValueChanged<bool>? onSwitchedToMobileWeb;

  @override
  State<_MobileInlineMediaWebView> createState() =>
      _MobileInlineMediaWebViewState();
}

class _MobileInlineMediaWebViewState extends State<_MobileInlineMediaWebView> {
  late final WebViewController _controller;
  bool _loading = true;
  late List<String> _ytCandidates;
  int _candidateIndex = 0;
  bool _inMobileWebMode = false;

  @override
  void initState() {
    super.initState();
    _ytCandidates = <String>[
      if (widget.youtubeVideoId != null && widget.youtubeVideoId!.isNotEmpty)
        widget.youtubeVideoId!,
      ...widget.fallbackYoutubeIds
          .where((id) => id.length == 11 && id != widget.youtubeVideoId),
    ];
    _inMobileWebMode = widget.forceMobileWebView;

    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final ctrl = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF141418))
      ..addJavaScriptChannel(
        'DotaroPlayer',
        onMessageReceived: _handleJsMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final url = req.url.toLowerCase();
            // Never allow custom app schemes or store links to kick user out of Dotaro!
            if (!url.startsWith('https://') &&
                !url.startsWith('http://') &&
                !url.startsWith('about:')) {
              return NavigationDecision.prevent;
            }
            if (url.contains('apps.apple.com') ||
                url.contains('play.google.com/store') ||
                url.contains('open.spotify.com/download')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      );

    final platformCtrl = ctrl.platform;
    if (platformCtrl is AndroidWebViewController) {
      platformCtrl.setMediaPlaybackRequiresUserGesture(false);
    }

    _controller = ctrl;
    _loadCurrentTarget();
  }

  void _handleJsMessage(JavaScriptMessage msg) {
    if (!mounted) return;
    final text = msg.message.trim();
    if (text == 'ready') {
      setState(() => _loading = false);
    } else if (text == 'ended') {
      widget.onTrackEnded?.call();
    } else if (text.startsWith('error:')) {
      // Embedding restricted on this video (Error 101 / 150 / 152 / 153):
      // 1) Try next embeddable candidate (e.g. Spotify full-length Official Audio / Lyrics mirror)
      if (_candidateIndex + 1 < _ytCandidates.length) {
        _candidateIndex++;
        setState(() => _loading = true);
        _loadYoutubeIframe(_ytCandidates[_candidateIndex]);
        return;
      }
      // 2) Otherwise load full m.youtube.com/watch directly inside Dotaro (never "Open YouTube"!)
      if (!_inMobileWebMode && _ytCandidates.isNotEmpty) {
        setState(() {
          _inMobileWebMode = true;
          _loading = true;
        });
        widget.onSwitchedToMobileWeb?.call(true);
        _loadYoutubeMobileWeb(_ytCandidates.first);
      }
    }
  }

  void _loadCurrentTarget() {
    if (_ytCandidates.isNotEmpty) {
      if (_inMobileWebMode) {
        _loadYoutubeMobileWeb(_ytCandidates.first);
      } else {
        _loadYoutubeIframe(_ytCandidates[_candidateIndex]);
      }
      return;
    }

    final uri = Uri.tryParse(widget.embedUrl);
    if (uri != null) {
      _controller.loadRequest(
        uri,
        headers: const {'Referer': 'https://www.youtube.com/'},
      );
    }
  }

  void _loadYoutubeIframe(String videoId) {
    final safeId = videoId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final html = '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <meta name="referrer" content="strict-origin-when-cross-origin" />
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body { width: 100%; height: 100%; background: #141418; overflow: hidden; }
    #player { position: fixed; inset: 0; width: 100%; height: 100%; }
  </style>
</head>
<body>
  <div id="player"></div>
  <script>
    var tag = document.createElement('script');
    tag.src = 'https://www.youtube.com/iframe_api';
    document.head.appendChild(tag);
    var ytPlayer = null;
    function postDotaro(msg) {
      try { if (window.DotaroPlayer) window.DotaroPlayer.postMessage(msg); } catch (e) {}
    }
    function onYouTubeIframeAPIReady() {
      ytPlayer = new YT.Player('player', {
        width: '100%',
        height: '100%',
        videoId: '$safeId',
        playerVars: {
          playsinline: 1,
          autoplay: 1,
          rel: 0,
          modestbranding: 1,
          fs: 0,
          enablejsapi: 1,
          origin: 'https://www.youtube.com'
        },
        events: {
          onReady: function(e) {
            postDotaro('ready');
            try { e.target.playVideo(); } catch (_) {}
          },
          onStateChange: function(e) {
            if (e.data === 0) postDotaro('ended');
          },
          onError: function(e) {
            postDotaro('error:' + e.data);
          }
        }
      });
    }
  </script>
</body>
</html>
''';
    _controller.loadHtmlString(html, baseUrl: 'https://www.youtube.com');
  }

  void _loadYoutubeMobileWeb(String videoId) {
    final safeId = videoId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    _controller.loadRequest(
      Uri.parse('https://m.youtube.com/watch?v=$safeId'),
      headers: const {'Referer': 'https://m.youtube.com/'},
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading)
              const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
