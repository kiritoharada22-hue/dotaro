import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _audioChannel = MethodChannel('app.dotaro/audio');

bool get isAmbientAudioSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

double _lastVolume = 0.55;

void startAmbient(String mode, {double volume = 0.55}) {
  _lastVolume = volume.clamp(0.0, 1.0);
  if (!isAmbientAudioSupported) return;
  _audioChannel.invokeMethod<void>('startAmbient', {
    'mode': mode,
    'volume': _lastVolume,
  }).catchError((_) {});
}

void setAmbientVolume(double volume) {
  _lastVolume = volume.clamp(0.0, 1.0);
  if (!isAmbientAudioSupported) return;
  _audioChannel.invokeMethod<void>('setAmbientVolume', {
    'volume': _lastVolume,
  }).catchError((_) {});
}

void stopAmbient() {
  if (!isAmbientAudioSupported) return;
  _audioChannel.invokeMethod<void>('stopAmbient').catchError((_) {});
}
