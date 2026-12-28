import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/life_os_models.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

const MethodChannel _mediaExportChannel =
    MethodChannel('app.dotaro/media_export');

/// Offloads CPU-heavy GIF color quantization & LZW compression off the main UI isolate.
Uint8List? _encodeGifIsolate(Map<String, dynamic> payload) {
  final width = payload['width'] as int;
  final height = payload['height'] as int;
  final durationCs = payload['durationCs'] as int;
  final rawFrames = payload['frames'] as List<Uint8List>;
  final encoder = img.GifEncoder(repeat: 0, samplingFactor: 10);
  for (final rgba in rawFrames) {
    final frame = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    encoder.addFrame(frame, duration: durationCs);
  }
  return encoder.finish();
}

/// Strava-beating Share Run Studio:
/// 1. `Motion` — live moving glowing orb + comet trail + KM shockwave ripples +
///    rolling stats + Dotaro watermark -> exports native 30fps `.mp4` (iOS
///    AVAssetWriter, ready for IG Stories / Reels / Photos) or looping `.gif`!
/// 2. `Map Card` — crisp 3x Retina HD PNG over your real Esri Terrain/Clean/Sat map.
/// 3. `Sticker` — 100% transparent PNG route + stats + Dotaro watermark for selfies!
class RunShareStudioSheet extends StatefulWidget {
  const RunShareStudioSheet({
    super.key,
    required this.run,
    this.initialMapStyle = 0,
  });

  final RunSessionLog run;
  final int initialMapStyle;

  static Future<void> show(
    BuildContext context, {
    required RunSessionLog run,
    int initialMapStyle = 0,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RunShareStudioSheet(
        run: run,
        initialMapStyle: initialMapStyle,
      ),
    );
  }

  @override
  State<RunShareStudioSheet> createState() => _RunShareStudioSheetState();
}

class _RunShareStudioSheetState extends State<RunShareStudioSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  final MapController _mapCtrl = MapController();
  final GlobalKey _mapCaptureKey = GlobalKey();
  final GlobalKey _staticCardKey = GlobalKey();
  final GlobalKey _stickerKey = GlobalKey();

  int _tab = 0; // 0 = Motion, 1 = Map Card, 2 = Sticker
  late int _mapStyle; // 0 = Terrain, 1 = Clean, 2 = Sat
  DateTime _mapStyleChangedAt = DateTime.now();
  bool _exporting = false;
  String? _statusMsg;

  Future<void> _waitForTilesIfStyleRecentlyChanged() async {
    final elapsedMs =
        DateTime.now().difference(_mapStyleChangedAt).inMilliseconds;
    if (elapsedMs < 950) {
      await Future<void>.delayed(Duration(milliseconds: 950 - elapsedMs));
    }
  }

  List<LatLng> get _latLngs =>
      widget.run.points.map((pt) => LatLng(pt.lat, pt.lng)).toList();

  @override
  void initState() {
    super.initState();
    _mapStyle = widget.initialMapStyle;
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitMap());
  }

  void _fitMap() {
    if (!mounted) return;
    final pts = _latLngs;
    if (pts.length >= 2) {
      try {
        _mapCtrl.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(pts),
            padding: const EdgeInsets.fromLTRB(36, 56, 36, 94),
          ),
        );
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _mapCtrl.dispose();
    super.dispose();
  }

  /// Projects GPS points onto normalized [0..1] card canvas coordinates using the
  /// exact viewport bounds (or local min/max bounds for Sticker mode).
  List<Offset> _projectPoints(Size size, {bool padForCard = true}) {
    final pts = _latLngs;
    if (pts.isEmpty) return const [];
    var minLat = pts.first.latitude;
    var maxLat = pts.first.latitude;
    var minLng = pts.first.longitude;
    var maxLng = pts.first.longitude;
    for (final pt in pts) {
      if (pt.latitude < minLat) minLat = pt.latitude;
      if (pt.latitude > maxLat) maxLat = pt.latitude;
      if (pt.longitude < minLng) minLng = pt.longitude;
      if (pt.longitude > maxLng) maxLng = pt.longitude;
    }
    final padL = padForCard ? size.width * 0.14 : size.width * 0.12;
    final padR = padForCard ? size.width * 0.14 : size.width * 0.12;
    final padT = padForCard ? size.height * 0.19 : size.height * 0.16;
    final padB = padForCard ? size.height * 0.27 : size.height * 0.28;
    final availW = math.max(1.0, size.width - padL - padR);
    final availH = math.max(1.0, size.height - padT - padB);

    final latSpan = math.max(0.0008, maxLat - minLat);
    final midLatRad = ((minLat + maxLat) / 2.0) * math.pi / 180.0;
    final lngScale = math.cos(midLatRad).abs().clamp(0.2, 1.0);
    final lngSpan = math.max(0.0008, (maxLng - minLng) * lngScale);

    final scale = math.min(availW / lngSpan, availH / latSpan);
    final usedW = lngSpan * scale;
    final usedH = latSpan * scale;
    final offX = padL + (availW - usedW) / 2.0;
    final offY = padT + (availH - usedH) / 2.0;

    return pts.map((pt) {
      final x = offX + ((pt.longitude - minLng) * lngScale) * scale;
      final y = offY + (maxLat - pt.latitude) * scale;
      return Offset(x, y);
    }).toList();
  }

  /// Maps screen-accurate LatLng positions if the FlutterMap camera is ready,
  /// otherwise falls back cleanly to `_projectPoints`.
  List<Offset> _projectOnMap(Size size) {
    final pts = _latLngs;
    if (pts.isEmpty) return const [];
    try {
      final cam = _mapCtrl.camera;
      final out = pts.map((pt) => cam.latLngToScreenOffset(pt)).toList();
      if (out.every((o) => o.dx.isFinite && o.dy.isFinite)) {
        return out;
      }
    } catch (_) {}
    return _projectPoints(size, padForCard: true);
  }

  Future<ui.Image?> _captureBoundaryImage(
    GlobalKey key, {
    double pixelRatio = 2.0,
  }) async {
    try {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      return await boundary.toImage(pixelRatio: pixelRatio);
    } catch (_) {
      return null;
    }
  }

  Future<ui.Image?> _loadLogoUiImage() async {
    try {
      final bd = await rootBundle.load('assets/clay/app_icon.png');
      final codec = await ui.instantiateImageCodec(
        bd.buffer.asUint8List(),
        targetWidth: 96,
        targetHeight: 96,
      );
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  Future<void> _exportStaticPng({required bool transparentSticker}) async {
    if (_exporting) return;
    setState(() {
      _exporting = true;
      _statusMsg = transparentSticker
          ? 'Rendering transparent sticker...'
          : 'Rendering HD Map Card...';
    });
    try {
      if (!transparentSticker) {
        await _waitForTilesIfStyleRecentlyChanged();
      }
      final key = transparentSticker ? _stickerKey : _staticCardKey;
      final image = await _captureBoundaryImage(key, pixelRatio: 3.0);
      if (image == null) throw StateError('Could not capture card image');
      final bd = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bd == null) throw StateError('PNG encoding failed');
      final bytes = bd.buffer.asUint8List();

      final fileName = transparentSticker
          ? 'dotaro_run_sticker_${widget.run.startedAt.millisecondsSinceEpoch}.png'
          : 'dotaro_run_card_${widget.run.startedAt.millisecondsSinceEpoch}.png';
      await _shareBytes(bytes, fileName: fileName, mime: 'image/png');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export image: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
          _statusMsg = null;
        });
      }
    }
  }

  /// Exports a silky animated Motion Replay with moving glowing orb, comet
  /// trail, KM ripple bursts, live rolling stats, and crisp Dotaro watermark!
  /// - `preferMp4OnIos: true` -> native 30fps H.264 `.mp4` via iOS `AVAssetWriter`
  ///   (ready for Instagram Stories, TikTok, Reels & Photos!)
  /// - Otherwise -> looping animated `.gif` (works on Android, iOS & Web!).
  Future<void> _exportMotionReplay({bool preferMp4 = false}) async {
    if (_exporting) return;
    final useNativeMp4 = preferMp4 &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS;
    final isDarkCard = TempoPalette.of(context).isDark || _mapStyle == 2;
    final shareOrigin = _shareOriginRect();

    // Pause live 60fps preview loop while rendering frames to keep GPU/UI smooth
    _animCtrl.stop();

    setState(() {
      _exporting = true;
      _statusMsg = useNativeMp4
          ? 'Rendering Motion Reel (.mp4)...'
          : 'Rendering Motion Replay (.gif)...';
    });

    ui.Image? mapBg;
    ui.Image? logoImg;
    final tempFrameFiles = <io.File>[];

    try {
      // Strictly EVEN dimensions required by iOS Hardware H.264 (4:2:0 YUV);
      // use leaner 420x526 @ 24 frames for software GIF to cut peak RAM ~4x!
      final outW = useNativeMp4 ? 540 : 420;
      final outH = useNativeMp4 ? 676 : 526;
      final canvasSize = Size(outW.toDouble(), outH.toDouble());

      // Give freshly switched Esri map tiles a brief settle window before snapshotting
      await _waitForTilesIfStyleRecentlyChanged();

      // Capture the clean Esri map backdrop once (scaled cleanly onto canvas)
      mapBg = await _captureBoundaryImage(_mapCaptureKey, pixelRatio: 2.0);
      logoImg = await _loadLogoUiImage();

      // Project route coordinates onto our export canvas cleanly
      final mapBox =
          _mapCaptureKey.currentContext?.findRenderObject() as RenderBox?;
      final List<Offset> canvasPts;
      if (mapBg != null && mapBox != null && mapBox.size.width > 10) {
        final screenPts = _projectOnMap(mapBox.size);
        final sx = canvasSize.width / mapBox.size.width;
        final sy = canvasSize.height / mapBox.size.height;
        canvasPts = screenPts.map((o) => Offset(o.dx * sx, o.dy * sy)).toList();
      } else {
        canvasPts = _projectPoints(canvasSize, padForCard: true);
      }

      final frameCount = useNativeMp4 ? 60 : 24;
      final fps = useNativeMp4 ? 20 : 10;
      final rawGifFrames = useNativeMp4 ? null : <Uint8List>[];
      final tempDir = !kIsWeb ? await getTemporaryDirectory() : null;
      final stamp = DateTime.now().millisecondsSinceEpoch;

      for (var i = 0; i < frameCount; i++) {
        // First 75% draws the glowing dot from 0 -> 1; last 25% holds & pulses cleanly
        final rawT = i / (frameCount - 1);
        final progress = (rawT / 0.76).clamp(0.0, 1.0);
        final pulsePhase = (rawT * 3.0) % 1.0;

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(
          recorder,
          Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height),
        );

        _paintMotionExportFrame(
          canvas: canvas,
          size: canvasSize,
          mapBg: mapBg,
          logoImg: logoImg,
          pts: canvasPts,
          run: widget.run,
          progress: progress,
          pulsePhase: pulsePhase,
          isDark: isDarkCard,
        );

        final picture = recorder.endRecording();
        final frameImg = await picture.toImage(outW, outH);
        picture.dispose();

        if (useNativeMp4 && tempDir != null) {
          final bd = await frameImg.toByteData(format: ui.ImageByteFormat.png);
          frameImg.dispose();
          if (bd != null) {
            final f = io.File('${tempDir.path}/dotaro_f_${stamp}_$i.png');
            await f.writeAsBytes(bd.buffer.asUint8List(), flush: false);
            tempFrameFiles.add(f);
          }
        } else {
          final bd =
              await frameImg.toByteData(format: ui.ImageByteFormat.rawRgba);
          frameImg.dispose();
          if (bd != null && rawGifFrames != null) {
            rawGifFrames.add(Uint8List.fromList(bd.buffer.asUint8List()));
          }
        }
        // Yield every 4 frames so live progress paints smoothly without UI jank
        if (mounted && (i % 4 == 0 || i == frameCount - 1)) {
          final pct = (((i + 1) / frameCount) * 100).round();
          setState(() {
            _statusMsg = useNativeMp4
                ? 'Rendering Motion Reel ($pct%)...'
                : 'Rendering Motion GIF ($pct%)...';
          });
          await Future<void>.delayed(Duration.zero);
        }
      }

      if (useNativeMp4 && tempDir != null && tempFrameFiles.isNotEmpty) {
        if (mounted) {
          setState(() => _statusMsg = 'Encoding H.264 MP4...');
        }
        final outMp4Path = '${tempDir.path}/dotaro_run_motion_$stamp.mp4';
        final encodedPath = await _mediaExportChannel.invokeMethod<String>(
          'encodeFramesToMp4',
          {
            'framePaths': tempFrameFiles.map((f) => f.path).toList(),
            'outputPath': outMp4Path,
            'fps': fps,
            'width': outW,
            'height': outH,
          },
        );
        if (encodedPath != null && encodedPath.isNotEmpty) {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(encodedPath, mimeType: 'video/mp4')],
              text:
                  '${widget.run.distanceKm.toStringAsFixed(2)} km run tracked with Dotaro',
              sharePositionOrigin: shareOrigin,
            ),
          );
          return;
        }
      }

      if (rawGifFrames != null && rawGifFrames.isNotEmpty) {
        if (mounted) {
          setState(() => _statusMsg = 'Encoding animated GIF...');
        }
        final gifBytes = await compute(_encodeGifIsolate, {
          'width': outW,
          'height': outH,
          'durationCs': (100 / fps).round(),
          'frames': rawGifFrames,
        });
        if (gifBytes == null || gifBytes.isEmpty) {
          throw StateError('GIF encoding failed');
        }
        await _shareBytes(
          gifBytes,
          fileName: 'dotaro_run_motion_$stamp.gif',
          mime: 'image/gif',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export motion replay: $e')),
        );
      }
    } finally {
      mapBg?.dispose();
      logoImg?.dispose();
      for (final f in tempFrameFiles) {
        try {
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
      if (mounted) {
        if (_tab == 0 && !_animCtrl.isAnimating) _animCtrl.repeat();
        setState(() {
          _exporting = false;
          _statusMsg = null;
        });
      }
    }
  }

  Rect _shareOriginRect() {
    try {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && box.size.width > 0) {
        final topLeft = box.localToGlobal(Offset.zero);
        return topLeft & box.size;
      }
    } catch (_) {}
    return const Rect.fromLTWH(0, 0, 120, 120);
  }

  Future<void> _shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mime,
  }) async {
    final origin = _shareOriginRect();
    final text =
        '${widget.run.distanceKm.toStringAsFixed(2)} km · ${RunRouteService.formatPace(widget.run.paceMinPerKm)}/km · tracked with Dotaro';
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: fileName, mimeType: mime)],
          text: text,
          sharePositionOrigin: origin,
        ),
      );
      return;
    }
    final dir = await getTemporaryDirectory();
    final file = io.File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mime)],
        text: text,
        sharePositionOrigin: origin,
      ),
    );
  }

  ({String baseUrl, List<String> overlays, int maxNativeZoom, bool dark})
      _layers(bool isDark) {
    if (_mapStyle == 2) {
      return (
        baseUrl:
            'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        overlays: const [
          'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
          'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
        ],
        maxNativeZoom: 17,
        dark: true,
      );
    }
    if (_mapStyle == 1) {
      return isDark
          ? (
              baseUrl:
                  'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
              overlays: const [],
              maxNativeZoom: 16,
              dark: true,
            )
          : (
              baseUrl:
                  'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}',
              overlays: const [
                'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
              ],
              maxNativeZoom: 16,
              dark: false,
            );
    }
    return isDark
        ? (
            baseUrl:
                'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
            overlays: const [
              'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
            ],
            maxNativeZoom: 16,
            dark: true,
          )
        : (
            baseUrl:
                'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}',
            overlays: const [],
            maxNativeZoom: 17,
            dark: false,
          );
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final run = widget.run;
    final layers = _layers(p.isDark);
    const stravaFlame = Color(0xFFFC4C02);
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

    return Container(
      margin: EdgeInsets.only(top: MediaQuery.sizeOf(context).height * 0.08),
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: p.canvasBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: p.clayBorder),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.textMuted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SHARE RUN STUDIO',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: stravaFlame,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                      ),
                      Text(
                        run.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
                ClayIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Mode Tabs: Motion Replay · HD Map Card · Clear Sticker
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: p.clayWell,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.clayBorder),
              ),
              child: Row(
                children: [
                  for (final opt in const [
                    (0, 'Motion', LucideIcons.sparkles),
                    (1, 'Map Card', LucideIcons.map),
                    (2, 'Sticker', LucideIcons.layers),
                  ])
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          SoundHaptics.tap();
                          setState(() => _tab = opt.$1);
                          if (opt.$1 == 0) {
                            if (!_animCtrl.isAnimating) _animCtrl.repeat();
                          } else {
                            if (_animCtrl.isAnimating) _animCtrl.stop();
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _tab == opt.$1
                                ? p.claySurface
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                opt.$3,
                                size: 13,
                                color: _tab == opt.$1
                                    ? stravaFlame
                                    : p.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                opt.$2,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: _tab == opt.$1
                                          ? p.textPrimary
                                          : p.textMuted,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Live 4:5 Share Card Preview
            AspectRatio(
              aspectRatio: 4 / 5,
              child: _tab == 2
                  ? _buildTransparentStickerPreview(p)
                  : RepaintBoundary(
                      key: _staticCardKey,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Clean Esri Map Backdrop (separately capturable for Motion export!)
                            RepaintBoundary(
                              key: _mapCaptureKey,
                              child: FlutterMap(
                                mapController: _mapCtrl,
                                options: MapOptions(
                                  initialCenter: _latLngs.isNotEmpty
                                      ? _latLngs.first
                                      : const LatLng(35.6762, 139.6503),
                                  initialZoom: 14.0,
                                  backgroundColor: layers.dark
                                      ? const Color(0xFF14161B)
                                      : const Color(0xFFECEAE3),
                                  interactionOptions: const InteractionOptions(
                                    flags: InteractiveFlag.none,
                                  ),
                                ),
                                children: [
                                  TileLayer(
                                    key: ValueKey<String>('sh-${layers.baseUrl}'),
                                    urlTemplate: layers.baseUrl,
                                    maxNativeZoom: layers.maxNativeZoom,
                                    userAgentPackageName: 'app.dotaro.dotaro',
                                  ),
                                  for (final ov in layers.overlays)
                                    TileLayer(
                                      key: ValueKey<String>('sh-$ov'),
                                      urlTemplate: ov,
                                      maxNativeZoom: layers.maxNativeZoom,
                                      userAgentPackageName: 'app.dotaro.dotaro',
                                    ),
                                ],
                              ),
                            ),

                            // Animated or Static Route + Moving Glowing Dot + Scrim + Dotaro Watermark!
                            AnimatedBuilder(
                              animation: _animCtrl,
                              builder: (context, _) {
                                final rawT = _animCtrl.value;
                                final progress = _tab == 0
                                    ? (rawT / 0.76).clamp(0.0, 1.0)
                                    : 1.0;
                                final pulse = (rawT * 3.0) % 1.0;
                                return LayoutBuilder(
                                  builder: (context, box) {
                                    final pts = _projectOnMap(box.biggest);
                                    return Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CustomPaint(
                                          painter: _RunMotionOverlayPainter(
                                            pts: pts,
                                            progress: progress,
                                            pulsePhase: pulse,
                                            showMovingOrb: _tab == 0,
                                            darkBackdrop: layers.dark,
                                          ),
                                        ),
                                        _DotaroWatermarkHeader(
                                          dateLabel: DateFormat('d MMM yyyy')
                                              .format(run.startedAt),
                                        ),
                                        _BottomShareTelemetryScrim(
                                          run: run,
                                          progress: progress,
                                        ),
                                      ],
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
            ),

            // Map Style Picker (for Motion & Map Card)
            if (_tab != 2) ...[
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final opt in const [
                    (0, 'Terrain'),
                    (1, 'Clean'),
                    (2, 'Satellite'),
                  ])
                    ClayChip(
                      label: opt.$2,
                      selected: _mapStyle == opt.$1,
                      color: stravaFlame,
                      onTap: () {
                        SoundHaptics.tap();
                        setState(() {
                          _mapStyle = opt.$1;
                          _mapStyleChangedAt = DateTime.now();
                        });
                      },
                    ),
                ],
              ),
            ],

            const SizedBox(height: 14),
            if (_statusMsg != null) ...[
              Text(
                _statusMsg!,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: stravaFlame, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
            ],

            // Export Buttons
            if (_tab == 0)
              Row(
                children: [
                  Expanded(
                    child: ClayButton(
                      label: isIos ? 'Share Motion Video' : 'Share Motion GIF',
                      icon: LucideIcons.video,
                      color: stravaFlame,
                      expanded: true,
                      loading: _exporting,
                      onPressed: () => _exportMotionReplay(preferMp4: isIos),
                    ),
                  ),
                  if (isIos) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _exporting
                          ? null
                          : () => _exportMotionReplay(preferMp4: false),
                      icon: const Icon(LucideIcons.sparkles, size: 15),
                      label: const Text('GIF'),
                    ),
                  ],
                ],
              )
            else if (_tab == 1)
              ClayButton(
                label: 'Share HD Map Card',
                icon: LucideIcons.share2,
                color: stravaFlame,
                expanded: true,
                loading: _exporting,
                onPressed: () => _exportStaticPng(transparentSticker: false),
              )
            else
              ClayButton(
                label: 'Share Transparent PNG Sticker',
                icon: LucideIcons.layers,
                color: stravaFlame,
                expanded: true,
                loading: _exporting,
                onPressed: () => _exportStaticPng(transparentSticker: true),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransparentStickerPreview(TempoPalette p) {
    final run = widget.run;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Subtle dark studio backdrop ONLY for preview visibility (excluded from PNG!)
          CustomPaint(painter: _CheckerboardBgPainter()),
          RepaintBoundary(
            key: _stickerKey,
            child: LayoutBuilder(
              builder: (context, box) {
                final pts = _projectPoints(box.biggest, padForCard: false);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _RunMotionOverlayPainter(
                        pts: pts,
                        progress: 1.0,
                        pulsePhase: 0.0,
                        showMovingOrb: false,
                        darkBackdrop: true,
                      ),
                    ),
                    _DotaroWatermarkHeader(
                      dateLabel: DateFormat('d MMM yyyy').format(run.startedAt),
                      transparentMode: true,
                    ),
                    _BottomShareTelemetryScrim(
                      run: run,
                      progress: 1.0,
                      transparentMode: true,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DotaroWatermarkHeader extends StatelessWidget {
  const _DotaroWatermarkHeader({
    required this.dateLabel,
    this.transparentMode = false,
  });

  final String dateLabel;
  final bool transparentMode;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 14,
      right: 14,
      top: 14,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: transparentMode
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0xFF14161C).withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Image.asset(
                    'assets/clay/app_icon.png',
                    width: 18,
                    height: 18,
                    cacheWidth: 64,
                    cacheHeight: 64,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'DOTARO',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: transparentMode
                  ? Colors.black.withValues(alpha: 0.28)
                  : const Color(0xFF14161C).withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              dateLabel,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.90),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomShareTelemetryScrim extends StatelessWidget {
  const _BottomShareTelemetryScrim({
    required this.run,
    required this.progress,
    this.transparentMode = false,
  });

  final RunSessionLog run;
  final double progress;
  final bool transparentMode;

  @override
  Widget build(BuildContext context) {
    final shownKm = run.distanceKm * progress;
    final shownSec = (run.durationSeconds * progress).round();
    final shownElev = (run.elevationGainMeters * progress).round();
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
        decoration: transparentMode
            ? null
            : BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    const Color(0xFF0E1015).withValues(alpha: 0.68),
                    const Color(0xFF0E1015).withValues(alpha: 0.92),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
        child: Row(
          children: [
            _ShareStatCell(
              label: 'Distance',
              value: '${shownKm.toStringAsFixed(2)} km',
              big: true,
            ),
            const SizedBox(width: 10),
            _ShareStatCell(
              label: 'Pace',
              value: '${RunRouteService.formatPace(run.paceMinPerKm)}/km',
            ),
            const SizedBox(width: 10),
            _ShareStatCell(
              label: 'Elev',
              value: '${shownElev}m',
            ),
            const SizedBox(width: 10),
            _ShareStatCell(
              label: 'Time',
              value: RunRouteService.formatDuration(shownSec),
              alignEnd: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareStatCell extends StatelessWidget {
  const _ShareStatCell({
    required this.label,
    required this.value,
    this.big = false,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool big;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: big ? 3 : 2,
      child: Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: Colors.white,
                fontSize: big ? 18 : 14.5,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
                shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RunMotionOverlayPainter extends CustomPainter {
  const _RunMotionOverlayPainter({
    required this.pts,
    required this.progress,
    required this.pulsePhase,
    required this.showMovingOrb,
    required this.darkBackdrop,
  });

  final List<Offset> pts;
  final double progress;
  final double pulsePhase;
  final bool showMovingOrb;
  final bool darkBackdrop;

  @override
  void paint(Canvas canvas, Size size) {
    _drawAnimatedRoute(
      canvas: canvas,
      pts: pts,
      progress: progress,
      pulsePhase: pulsePhase,
      showMovingOrb: showMovingOrb,
      scale: 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _RunMotionOverlayPainter old) =>
      old.progress != progress ||
      old.pulsePhase != pulsePhase ||
      old.showMovingOrb != showMovingOrb ||
      old.pts != pts;
}

class _CheckerboardBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 14.0;
    final p1 = Paint()..color = const Color(0xFF1F222A);
    final p2 = Paint()..color = const Color(0xFF2A2E38);
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        final odd = (((x ~/ cell) + (y ~/ cell)) % 2) == 0;
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), odd ? p1 : p2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void _drawAnimatedRoute({
  required Canvas canvas,
  required List<Offset> pts,
  required double progress,
  required double pulsePhase,
  required bool showMovingOrb,
  required double scale,
}) {
  if (pts.length < 2) return;
  const flame = Color(0xFFFC4C02);
  const blaze = Color(0xFFFF6A2B);

  // Subtle ghost preview of the full track so viewer sees the complete loop silhouette
  final ghostPath = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length; i++) {
    ghostPath.lineTo(pts[i].dx, pts[i].dy);
  }
  if (progress < 0.99) {
    canvas.drawPath(
      ghostPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  // Exact partial path up to [progress]
  final exactIdx = (pts.length - 1) * progress.clamp(0.0, 1.0);
  final fullIdx = exactIdx.floor();
  final frac = exactIdx - fullIdx;
  final drawn = <Offset>[];
  for (var i = 0; i <= fullIdx; i++) {
    drawn.add(pts[i]);
  }
  Offset head = pts[fullIdx];
  if (fullIdx + 1 < pts.length && frac > 0.0001) {
    head = Offset.lerp(pts[fullIdx], pts[fullIdx + 1], frac)!;
    drawn.add(head);
  }

  if (drawn.length >= 2) {
    final activePath = Path()..moveTo(drawn.first.dx, drawn.first.dy);
    for (var i = 1; i < drawn.length; i++) {
      activePath.lineTo(drawn[i].dx, drawn[i].dy);
    }

    // Soft Strava Flame glow halo
    canvas.drawPath(
      activePath,
      Paint()
        ..color = flame.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12.5 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.5 * scale),
    );
    // Crisp white casing border
    canvas.drawPath(
      activePath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Razor-sharp Strava Flame core
    canvas.drawPath(
      activePath,
      Paint()
        ..color = flame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  // Luminous comet tail directly behind the moving orb
  if (showMovingOrb && drawn.length >= 3) {
    final tailStart = math.max(0, drawn.length - 8);
    final comet = Path()..moveTo(drawn[tailStart].dx, drawn[tailStart].dy);
    for (var i = tailStart + 1; i < drawn.length; i++) {
      comet.lineTo(drawn[i].dx, drawn[i].dy);
    }
    canvas.drawPath(
      comet,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * scale
        ..strokeCap = StrokeCap.round,
    );
  }

  // Emerald Start Pin
  canvas.drawCircle(
    pts.first,
    5.5 * scale,
    Paint()..color = const Color(0xFF10B981),
  );
  canvas.drawCircle(
    pts.first,
    5.5 * scale,
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scale,
  );

  // Moving Glowing Runner Orb + Expanding Ripple Shockwave!
  if (showMovingOrb) {
    final rippleR = (9.0 + pulsePhase * 18.0) * scale;
    final rippleAlpha = (1.0 - pulsePhase) * 0.55;
    canvas.drawCircle(
      head,
      rippleR,
      Paint()
        ..color = blaze.withValues(alpha: rippleAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * scale,
    );
    canvas.drawCircle(
      head,
      11.0 * scale,
      Paint()
        ..color = flame.withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * scale),
    );
    canvas.drawCircle(head, 6.8 * scale, Paint()..color = Colors.white);
    canvas.drawCircle(head, 4.4 * scale, Paint()..color = flame);
  }
}

void _paintMotionExportFrame({
  required Canvas canvas,
  required Size size,
  required ui.Image? mapBg,
  required ui.Image? logoImg,
  required List<Offset> pts,
  required RunSessionLog run,
  required double progress,
  required double pulsePhase,
  required bool isDark,
}) {
  // 1. Background (Real Esri map capture or sleek obsidian/porcelain canvas)
  canvas.drawRect(
    Offset.zero & size,
    Paint()..color = isDark ? const Color(0xFF14161B) : const Color(0xFFECEAE3),
  );
  if (mapBg != null) {
    final src = Rect.fromLTWH(
      0,
      0,
      mapBg.width.toDouble(),
      mapBg.height.toDouble(),
    );
    canvas.drawImageRect(
      mapBg,
      src,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  // 2. Animated glowing route + moving orb + ripple pulse
  _drawAnimatedRoute(
    canvas: canvas,
    pts: pts,
    progress: progress,
    pulsePhase: pulsePhase,
    showMovingOrb: true,
    scale: 1.45,
  );

  // 3. Top editorial gradient feather
  canvas.drawRect(
    Rect.fromLTWH(0, 0, size.width, 96),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(0, 96),
        [Colors.black.withValues(alpha: 0.34), Colors.transparent],
      ),
  );

  // 4. Crisp Dotaro Watermark Pill (Top-Left)
  const pillRect = Rect.fromLTWH(20, 20, 146, 40);
  canvas.drawRRect(
    RRect.fromRectAndRadius(pillRect, const Radius.circular(18)),
    Paint()..color = const Color(0xFF14161C).withValues(alpha: 0.84),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(pillRect, const Radius.circular(18)),
    Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4,
  );
  if (logoImg != null) {
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(30, 27, 26, 26),
        const Radius.circular(7),
      ),
    );
    canvas.drawImageRect(
      logoImg,
      Rect.fromLTWH(0, 0, logoImg.width.toDouble(), logoImg.height.toDouble()),
      const Rect.fromLTWH(30, 27, 26, 26),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }
  _paintText(
    canvas,
    'DOTARO',
    const Offset(64, 31),
    fontSize: 15,
    weight: FontWeight.w900,
    color: Colors.white,
    letterSpacing: 1.8,
  );

  // Date pill (Top-Right)
  final dateStr = DateFormat('d MMM yyyy').format(run.startedAt);
  _paintText(
    canvas,
    dateStr,
    Offset(size.width - 134, 32),
    fontSize: 13.5,
    weight: FontWeight.w700,
    color: Colors.white.withValues(alpha: 0.92),
    maxWidth: 114,
    align: TextAlign.right,
  );

  // 5. Bottom Strava Smoked Telemetry Scrim with live rolling stats!
  final scrimTop = size.height - 172;
  canvas.drawRect(
    Rect.fromLTWH(0, scrimTop, size.width, 172),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, scrimTop),
        Offset(0, size.height),
        [
          Colors.transparent,
          const Color(0xFF0E1015).withValues(alpha: 0.72),
          const Color(0xFF0E1015).withValues(alpha: 0.94),
        ],
        const [0.0, 0.45, 1.0],
      ),
  );

  final shownKm = run.distanceKm * progress;
  final shownSec = (run.durationSeconds * progress).round();
  final shownElev = (run.elevationGainMeters * progress).round();
  final labelY = size.height - 78;
  final valY = size.height - 58;

  // Proportional 4-column telemetry layout so ultra-long runs (100+ km / 10h+)
  // NEVER overlap across columns on the 540px export canvas!
  const padX = 22.0;
  final usableW = size.width - padX * 2;
  final col1X = padX;
  final col1W = usableW * 0.32;
  final col2X = col1X + col1W + 6;
  final col2W = usableW * 0.25;
  final col3X = col2X + col2W + 6;
  final col3W = usableW * 0.17;
  final col4X = col3X + col3W + 6;
  final col4W = size.width - padX - col4X;

  final distStr = '${shownKm.toStringAsFixed(2)} km';
  final paceStr = '${RunRouteService.formatPace(run.paceMinPerKm)}/km';
  final elevStr = '${shownElev}m';
  final timeStr = RunRouteService.formatDuration(shownSec);

  _paintText(canvas, 'Distance', Offset(col1X, labelY),
      fontSize: 12.5, weight: FontWeight.w700, color: Colors.white70, maxWidth: col1W);
  _paintText(canvas, distStr, Offset(col1X, valY),
      fontSize: distStr.length > 8 ? 22 : 26,
      weight: FontWeight.w900,
      color: Colors.white,
      maxWidth: col1W);

  _paintText(canvas, 'Avg Pace', Offset(col2X, labelY),
      fontSize: 12.5, weight: FontWeight.w700, color: Colors.white70, maxWidth: col2W);
  _paintText(canvas, paceStr, Offset(col2X, valY + 3),
      fontSize: paceStr.length > 8 ? 18 : 20,
      weight: FontWeight.w800,
      color: Colors.white,
      maxWidth: col2W);

  _paintText(canvas, 'Elev', Offset(col3X, labelY),
      fontSize: 12.5, weight: FontWeight.w700, color: Colors.white70, maxWidth: col3W);
  _paintText(canvas, elevStr, Offset(col3X, valY + 3),
      fontSize: elevStr.length > 5 ? 18 : 20,
      weight: FontWeight.w800,
      color: Colors.white,
      maxWidth: col3W);

  _paintText(
    canvas,
    'Time',
    Offset(col4X, labelY),
    fontSize: 12.5,
    weight: FontWeight.w700,
    color: Colors.white70,
    maxWidth: col4W,
    align: TextAlign.right,
  );
  _paintText(
    canvas,
    timeStr,
    Offset(col4X, valY + 3),
    fontSize: timeStr.length > 5 ? 18 : 20,
    weight: FontWeight.w800,
    color: Colors.white,
    maxWidth: col4W,
    align: TextAlign.right,
  );
}

void _paintText(
  Canvas canvas,
  String text,
  Offset offset, {
  required double fontSize,
  required FontWeight weight,
  required Color color,
  double letterSpacing = 0.0,
  double maxWidth = 220,
  TextAlign align = TextAlign.left,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: ui.TextDirection.ltr,
    textAlign: align,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);
  tp.paint(canvas, offset);
}
