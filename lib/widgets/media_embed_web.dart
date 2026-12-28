import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

int _embedSeq = 0;

/// Wraps the inline iframe inside a properly sized `div` with CSS clipping so
/// Flutter Web CanvasKit never suffers replaced-element `300x150` sizing or
/// overlay-border compositing artifacts.
Widget? buildWebMediaEmbed({
  required String embedUrl,
  required double height,
  String? youtubeVideoId,
  List<String> fallbackYoutubeIds = const [],
  bool forceMobileWebView = false,
  VoidCallback? onTrackEnded,
  ValueChanged<bool>? onSwitchedToMobileWeb,
}) {
  final effectiveUrl = (youtubeVideoId != null && youtubeVideoId.isNotEmpty)
      ? 'https://www.youtube.com/embed/$youtubeVideoId?autoplay=1&playsinline=1&rel=0'
      : embedUrl;
  return _WebInlineIframe(
    key: ValueKey<String>(effectiveUrl),
    embedUrl: effectiveUrl,
    height: height,
  );
}

class _WebInlineIframe extends StatefulWidget {
  const _WebInlineIframe({
    super.key,
    required this.embedUrl,
    required this.height,
  });

  final String embedUrl;
  final double height;

  @override
  State<_WebInlineIframe> createState() => _WebInlineIframeState();
}

class _WebInlineIframeState extends State<_WebInlineIframe> {
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'dotaro-embed-${++_embedSeq}-${widget.embedUrl.hashCode}';
    final url = widget.embedUrl;
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final wrapper = web.HTMLDivElement()
        ..style.position = 'relative'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflow = 'hidden'
        ..style.borderRadius = '16px'
        ..style.backgroundColor = '#141418';
      final iframe = web.HTMLIFrameElement()
        ..src = url
        ..referrerPolicy = 'strict-origin-when-cross-origin'
        ..style.position = 'absolute'
        ..style.top = '0'
        ..style.left = '0'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.border = 'none'
        ..style.display = 'block'
        ..allow =
            'autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture';
      wrapper.append(iframe);
      return wrapper;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
