import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// Real inline mobile WebView player (`WKWebView` on iOS + `AndroidWebView` on
/// Android) so YouTube/Spotify/SoundCloud links ALWAYS play directly INSIDE
/// Dotaro without ever forcing you to leave the app!
Widget? buildWebMediaEmbed({
  required String embedUrl,
  required double height,
}) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android)) {
    return null;
  }
  return _MobileInlineMediaWebView(
    key: ValueKey<String>(embedUrl),
    embedUrl: embedUrl,
    height: height,
  );
}

class _MobileInlineMediaWebView extends StatefulWidget {
  const _MobileInlineMediaWebView({
    super.key,
    required this.embedUrl,
    required this.height,
  });

  final String embedUrl;
  final double height;

  @override
  State<_MobileInlineMediaWebView> createState() =>
      _MobileInlineMediaWebViewState();
}

class _MobileInlineMediaWebViewState extends State<_MobileInlineMediaWebView> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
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
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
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

    final uri = Uri.tryParse(widget.embedUrl);
    if (uri != null) {
      ctrl.loadRequest(uri);
    }
    _controller = ctrl;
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
