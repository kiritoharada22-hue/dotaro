import 'ambient_sound_stub.dart'
    if (dart.library.js_interop) 'ambient_sound_web.dart' as impl;

enum FocusSoundscape {
  off('off', 'Off'),
  rain('rain', 'Soft Rain'),
  brown('brown', 'Warm Brown'),
  drone('drone', 'Ceramic Drone');

  const FocusSoundscape(this.key, this.label);
  final String key;
  final String label;

  static FocusSoundscape fromKey(String? key) =>
      FocusSoundscape.values.firstWhere(
        (e) => e.key == key,
        orElse: () => FocusSoundscape.off,
      );
}

/// Generative soothing ambient soundscapes for Focus Room (zero giant MP3s).
class AmbientSoundService {
  AmbientSoundService._();

  static bool get isSupported => impl.isAmbientAudioSupported;

  static void setSoundscape(FocusSoundscape mode, {required bool playing}) {
    if (!playing || mode == FocusSoundscape.off) {
      impl.stopAmbient();
    } else {
      impl.startAmbient(mode.key);
    }
  }

  static void stop() => impl.stopAmbient();
}
