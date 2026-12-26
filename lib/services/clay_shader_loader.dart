import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Pre-bakes seamless velvety matte polymer-clay micro-grain tiles once at
/// startup (zero per-frame shader allocations, zero WebGL uniform races,
/// 100% consistent across Impeller Android/iOS and CanvasKit Web).
class ClayShaderLoader {
  ClayShaderLoader._();

  static ui.ImageShader? _lightGrainShader;
  static ui.ImageShader? _darkGrainShader;

  static ui.ImageShader? grainShader({required bool isDark}) =>
      isDark ? _darkGrainShader : _lightGrainShader;

  static Future<void> preload() async {
    if (_lightGrainShader != null && _darkGrainShader != null) return;
    try {
      final lightImg = await _buildCeramicGrainTile(isDark: false);
      final darkImg = await _buildCeramicGrainTile(isDark: true);
      final matrix = Float64List.fromList(Matrix4.identity().storage);
      _lightGrainShader = ui.ImageShader(
        lightImg,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        matrix,
      );
      _darkGrainShader = ui.ImageShader(
        darkImg,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        matrix,
      );
    } catch (e) {
      debugPrint('ClayShaderLoader fallback (no grain tile): $e');
    }
  }

  /// Generates a deterministic 128×128 seamless premultiplied-alpha ceramic
  /// micro-grain texture with whisper-subtle matte tactile warmth.
  static Future<ui.Image> _buildCeramicGrainTile({required bool isDark}) {
    const size = 128;
    final pixels = Uint8List(size * size * 4);
    var seed = isDark ? 0x5A17C931 : 0x3D91E4A7;

    for (var i = 0; i < size * size; i++) {
      // Deterministic LCG + triangular PDF (smooth velvet noise, no harsh salt-and-pepper)
      seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
      final r1 = (seed >>> 16) / 65536.0;
      seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
      final r2 = (seed >>> 16) / 65536.0;
      final tri = (r1 + r2) - 1.0; // [-1.0, +1.0], peaked gently around 0

      final offset = i * 4;
      if (tri >= 0) {
        // Warm porcelain highlight micro-speck (strictly premultiplied: rgb <= a)
        final maxA = isDark ? 6.0 : 8.5;
        final a = (tri * maxA).round().clamp(0, 12);
        pixels[offset] = a;
        pixels[offset + 1] = (a * 250) ~/ 255;
        pixels[offset + 2] = (a * 240) ~/ 255;
        pixels[offset + 3] = a;
      } else {
        // Warm taupe/espresso matte pore (strictly premultiplied: rgb <= a)
        final maxA = isDark ? 8.0 : 7.0;
        final a = ((-tri) * maxA).round().clamp(0, 12);
        pixels[offset] = (a * 52) ~/ 255;
        pixels[offset + 1] = (a * 40) ~/ 255;
        pixels[offset + 2] = (a * 32) ~/ 255;
        pixels[offset + 3] = a;
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      size,
      size,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}
