import 'dart:convert';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../domain/models.dart';

/// Voice quick-add service using device / browser speech recognition.
class VoiceCaptureService {
  final SpeechToText _speech = SpeechToText();
  bool _available = false;

  bool get isListening => _speech.isListening;

  Future<bool> ensureInitialized() async {
    if (_available) return true;
    try {
      _available = await _speech.initialize();
    } catch (_) {
      _available = false;
    }
    return _available;
  }

  Future<bool> startListening({
    required void Function(String transcript, bool isFinal) onResult,
  }) async {
    final ok = await ensureInitialized();
    if (!ok) return false;
    await _speech.listen(
      onResult: (res) => onResult(res.recognizedWords, res.finalResult),
      listenOptions: SpeechListenOptions(
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
      ),
    );
    return true;
  }

  Future<void> stop() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }
}

/// Location reminder proximity service (GPS capture + Haversine geofence check).
class LocationProximityService {
  Future<(bool, String, double?, double?)> captureCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return (false, 'Location services are disabled on this device.', null, null);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return (false, 'Location permission was denied.', null, null);
      }
      final pos = await Geolocator.getCurrentPosition();
      return (true, 'Captured current GPS coordinates.', pos.latitude, pos.longitude);
    } catch (e) {
      return (false, 'Location unavailable here: $e', null, null);
    }
  }

  /// Haversine distance in meters between two lat/lng coordinates.
  static double distanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLng = _deg2rad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_deg2rad(lat1)) *
            cos(_deg2rad(lat2)) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  static double _deg2rad(double deg) => deg * (pi / 180.0);

  static List<(TempoItemModel, double)> findTriggeredItems({
    required List<TempoItemModel> items,
    required double currentLat,
    required double currentLng,
  }) {
    final hits = <(TempoItemModel, double)>[];
    for (final item in items) {
      final loc = item.locationReminder;
      if (item.isDeleted || item.status != ItemStatus.active || loc == null) {
        continue;
      }
      final dist = distanceMeters(currentLat, currentLng, loc.lat, loc.lng);
      final matched = loc.triggerOnEnter
          ? dist <= loc.radiusMeters
          : dist > loc.radiusMeters;
      if (matched) {
        hits.add((item, dist));
      }
    }
    return hits;
  }
}

/// Timetable photo picker + optional cloud OCR extractor (e.g. OCR.space / Vision).
class TimetablePhotoService {
  final ImagePicker _picker = ImagePicker();

  Future<XFile?> pickImage({bool fromCamera = false}) async {
    try {
      return await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 85,
      );
    } catch (_) {
      return null;
    }
  }

  /// If user configured an OCR endpoint + API key in Settings, sends base64 image
  /// and returns recognized text lines.
  Future<(bool, String)> extractTextWithEndpoint({
    required XFile image,
    required AppSettings settings,
  }) async {
    if (settings.ocrApiEndpoint.trim().isEmpty) {
      return (
        false,
        'Photo selected (${image.name}). Paste/edit timetable lines below or add an OCR API endpoint in Settings for auto-extraction.',
      );
    }
    try {
      final bytes = await image.readAsBytes();
      final b64 = base64Encode(bytes);
      final res = await http
          .post(
            Uri.parse(settings.ocrApiEndpoint.trim()),
            headers: {
              'Content-Type': 'application/json',
              if (settings.ocrApiKey.trim().isNotEmpty)
                'Authorization': 'Bearer ${settings.ocrApiKey.trim()}',
            },
            body: jsonEncode({
              'imageBase64': b64,
              'fileName': image.name,
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['text'] is String) {
          return (true, decoded['text'] as String);
        }
        return (true, res.body);
      }
      return (false, 'OCR endpoint returned HTTP ${res.statusCode}.');
    } catch (e) {
      return (false, 'OCR request failed: $e');
    }
  }
}
