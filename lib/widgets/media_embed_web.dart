import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

final Set<String> _registeredViews = <String>{};

Widget? buildWebMediaEmbed({
  required String embedUrl,
  required double height,
}) {
  final viewType = 'dotaro-embed-${embedUrl.hashCode}';
  if (!_registeredViews.contains(viewType)) {
    _registeredViews.add(viewType);
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final iframe = web.HTMLIFrameElement()
        ..src = embedUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.borderRadius = '16px'
        ..allow =
            'autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture';
      return iframe;
    });
  }
  return ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: HtmlElementView(viewType: viewType),
    ),
  );
}
