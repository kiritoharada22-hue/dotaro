import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../domain/life_os_models.dart';

/// Smart Running Route Recommendation & GPS Math Engine.
/// Uses free, zero-API-key OpenStreetMap OSRM pedestrian routing to generate
/// 3 real street/footpath loop candidates around any GPS coordinate for a chosen
/// distance (e.g. 3km, 5km, 10km), with a seamless offline geometric compass
/// loop fallback whenever the device is offline.
class RunRouteService {
  const RunRouteService._();

  static const double _earthRadiusM = 6371000.0;

  /// Accurate Haversine distance in meters between two GPS coordinates.
  static double haversineMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusM * c;
  }

  static double totalPathMeters(List<GpsTrackPoint> points) {
    if (points.length < 2) return 0;
    var sum = 0.0;
    for (var i = 1; i < points.length; i++) {
      sum += haversineMeters(
        points[i - 1].lat,
        points[i - 1].lng,
        points[i].lat,
        points[i].lng,
      );
    }
    return sum;
  }

  static String formatPace(double paceMinPerKm) {
    if (paceMinPerKm <= 0 || paceMinPerKm.isNaN || paceMinPerKm.isInfinite) {
      return '--:--';
    }
    final clamped = paceMinPerKm.clamp(2.0, 25.0);
    final totalSecs = (clamped * 60).round();
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  static String formatDuration(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// Generates 3 ranked route recommendations (Scenic Loop, Fast Loop, Out & Back)
  /// tailored to [targetKm] from [startLat]/[startLng].
  static Future<List<RunRouteRecommendation>> recommendRoutes({
    required double startLat,
    required double startLng,
    required double targetKm,
    double paceMinPerKm = 5.75,
  }) async {
    final safeKm = targetKm.clamp(1.0, 42.2);
    final candidates = [
      (
        id: 'scenic_ne',
        title: 'Morning Park Loop',
        vibe: 'Scenic · Balanced Loop',
        bearingDeg: 35.0,
        outAndBack: false,
      ),
      (
        id: 'fast_sw',
        title: 'Smooth Pace Loop',
        vibe: 'Fast · Wide Corners',
        bearingDeg: 215.0,
        outAndBack: false,
      ),
      (
        id: 'tempo_outback',
        title: 'Direct Out & Back',
        vibe: 'Simple · Easy Pacing',
        bearingDeg: 118.0,
        outAndBack: true,
      ),
    ];

    final results = await Future.wait(
      candidates.map((c) async {
        var bestOsrm = await _queryOsrmFootRoute(
          _buildWaypoints(
            startLat: startLat,
            startLng: startLng,
            targetKm: safeKm,
            bearingDeg: c.bearingDeg,
            outAndBack: c.outAndBack,
          ),
        );
        // Up to 2 fast proportional scale refinements (plus alternate bearing if
        // river/highway forced a huge detour) so 5 km picks cluster near 4.6–5.4 km!
        var tunedKm = safeKm;
        var activeBearing = c.bearingDeg;
        for (var attempt = 0; attempt < 2; attempt++) {
          if (bestOsrm == null || bestOsrm.distanceMeters <= 200) break;
          final actualKm = bestOsrm.distanceMeters / 1000.0;
          final errFrac = (actualKm - safeKm).abs() / safeKm;
          if (errFrac <= 0.10) break;

          // If street topology caused >25% error on first pass, rotate bearing slightly
          if (attempt == 1 && errFrac > 0.25) {
            activeBearing = (c.bearingDeg + 52.0) % 360.0;
            tunedKm = safeKm;
          } else {
            final ratio = (safeKm / actualKm).clamp(0.45, 2.2);
            tunedKm = (tunedKm * ratio).clamp(0.5, 42.2);
          }

          final next = await _queryOsrmFootRoute(
            _buildWaypoints(
              startLat: startLat,
              startLng: startLng,
              targetKm: tunedKm,
              bearingDeg: activeBearing,
              outAndBack: c.outAndBack,
            ),
          );
          if (next != null && next.points.length >= 4) {
            final nextErr = ((next.distanceMeters / 1000.0) - safeKm).abs();
            final prevErr = ((bestOsrm.distanceMeters / 1000.0) - safeKm).abs();
            if (nextErr < prevErr) {
              bestOsrm = next;
            }
          }
        }
        final osrm = bestOsrm;
        if (osrm != null && osrm.points.length >= 4) {
          final distKm = osrm.distanceMeters / 1000.0;
          final estMin = math.max(4, (distKm * paceMinPerKm).round());
          return RunRouteRecommendation(
            id: c.id,
            title: c.title,
            vibe: c.vibe,
            distanceKm: distKm,
            estimatedMinutes: estMin,
            points: osrm.points,
            summary:
                'Snapped to real footpaths · ${distKm.toStringAsFixed(2)} km · ~$estMin min',
            isOfflineFallback: false,
          );
        }
        // Seamless offline compass loop fallback
        final smoothPts = _buildSmoothOfflineLoop(
          startLat: startLat,
          startLng: startLng,
          targetKm: safeKm,
          bearingDeg: c.bearingDeg,
          outAndBack: c.outAndBack,
        );
        final estMin = math.max(4, (safeKm * paceMinPerKm).round());
        return RunRouteRecommendation(
          id: c.id,
          title: c.title,
          vibe: c.vibe,
          distanceKm: safeKm,
          estimatedMinutes: estMin,
          points: smoothPts,
          summary:
              'Compass guide ready offline · ${safeKm.toStringAsFixed(1)} km · ~$estMin min',
          isOfflineFallback: true,
        );
      }),
    );

    // Rank closest to targetKm first!
    results.sort(
      (a, b) => (a.distanceKm - safeKm)
          .abs()
          .compareTo((b.distanceKm - safeKm).abs()),
    );
    return results;
  }

  /// Generates a realistic smooth demo route (for testing on Web or indoors).
  static List<GpsTrackPoint> buildDemoTrack({
    required double startLat,
    required double startLng,
    double targetKm = 5.0,
  }) {
    return _buildSmoothOfflineLoop(
      startLat: startLat,
      startLng: startLng,
      targetKm: targetKm,
      bearingDeg: 40.0,
      outAndBack: false,
      segments: 48,
    );
  }

  static List<GpsTrackPoint> _buildWaypoints({
    required double startLat,
    required double startLng,
    required double targetKm,
    required double bearingDeg,
    required bool outAndBack,
  }) {
    final start = GpsTrackPoint(lat: startLat, lng: startLng);
    if (outAndBack) {
      // Real pedestrian streets add ~1.42x detour over straight line
      final legM = (targetKm * 1000.0) / (2.0 * 1.42);
      final turn = _offsetPoint(startLat, startLng, legM, bearingDeg);
      return [start, turn, start];
    }
    // Circular 4-point loop: real street grids add ~1.62x factor over chord polygon
    final r = (targetKm * 1000.0) / (2 * math.pi * 1.62);
    final center = _offsetPoint(startLat, startLng, r, bearingDeg);
    final p1 = _offsetPoint(center.lat, center.lng, r, bearingDeg - 90);
    final p2 = _offsetPoint(center.lat, center.lng, r, bearingDeg);
    final p3 = _offsetPoint(center.lat, center.lng, r, bearingDeg + 90);
    return [start, p1, p2, p3, start];
  }

  static List<GpsTrackPoint> _buildSmoothOfflineLoop({
    required double startLat,
    required double startLng,
    required double targetKm,
    required double bearingDeg,
    required bool outAndBack,
    int segments = 32,
  }) {
    final pts = <GpsTrackPoint>[];
    if (outAndBack) {
      final halfM = targetKm * 500.0;
      for (var i = 0; i <= 16; i++) {
        final f = i / 16.0;
        final wiggle = math.sin(f * math.pi * 3) * 35.0;
        final p = _offsetPoint(startLat, startLng, halfM * f, bearingDeg);
        pts.add(_offsetPoint(p.lat, p.lng, wiggle, bearingDeg + 90));
      }
      for (var i = 15; i >= 0; i--) {
        pts.add(pts[i]);
      }
      return pts;
    }
    final r = (targetKm * 1000.0) / (2 * math.pi);
    final center = _offsetPoint(startLat, startLng, r, bearingDeg);
    final startAngle = bearingDeg + 180;
    for (var i = 0; i <= segments; i++) {
      final deg = startAngle + (360.0 * i / segments);
      // Slight organic park-path undulation so it looks natural
      final radMod = r * (1.0 + 0.08 * math.sin(i * 0.7));
      pts.add(_offsetPoint(center.lat, center.lng, radMod, deg));
    }
    return pts;
  }

  static GpsTrackPoint _offsetPoint(
    double lat,
    double lng,
    double distanceMeters,
    double bearingDeg,
  ) {
    final brng = _toRad(bearingDeg);
    final lat1 = _toRad(lat);
    final lng1 = _toRad(lng);
    final ang = distanceMeters / _earthRadiusM;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(ang) +
          math.cos(lat1) * math.sin(ang) * math.cos(brng),
    );
    final lng2 = lng1 +
        math.atan2(
          math.sin(brng) * math.sin(ang) * math.cos(lat1),
          math.cos(ang) - math.sin(lat1) * math.sin(lat2),
        );
    return GpsTrackPoint(lat: _toDeg(lat2), lng: _toDeg(lng2));
  }

  static Future<({double distanceMeters, List<GpsTrackPoint> points})?>
      _queryOsrmFootRoute(List<GpsTrackPoint> waypoints) async {
    try {
      final coordStr = waypoints
          .map((p) => '${p.lng.toStringAsFixed(5)},${p.lat.toStringAsFixed(5)}')
          .join(';');
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/foot/$coordStr'
        '?overview=full&geometries=geojson',
      );
      final resp = await http.get(
        uri,
        headers: const {'User-Agent': 'DotaroApp/3.0'},
      ).timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;
      final first = routes.first as Map<String, dynamic>;
      final dist = (first['distance'] as num?)?.toDouble() ?? 0;
      final geom = first['geometry'] as Map<String, dynamic>?;
      final coords = geom?['coordinates'] as List<dynamic>? ?? [];
      final pts = <GpsTrackPoint>[];
      for (final c in coords) {
        if (c is List && c.length >= 2) {
          pts.add(
            GpsTrackPoint(
              lat: (c[1] as num).toDouble(),
              lng: (c[0] as num).toDouble(),
            ),
          );
        }
      }
      if (pts.length < 4 || dist < 300) return null;
      return (distanceMeters: dist, points: pts);
    } catch (_) {
      return null;
    }
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;
  static double _toDeg(double rad) => rad * 180.0 / math.pi;
}
