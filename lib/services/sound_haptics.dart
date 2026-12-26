import 'package:flutter/services.dart';

import 'sound_haptics_stub.dart'
    if (dart.library.js_interop) 'sound_haptics_web.dart' as audio;

/// Playful tactile haptics + generative marimba/clay audio pops (pitch-varied
/// subtly on every interaction so taps feel physical and alive, inspired by Not Boring Apps).
class SoundHaptics {
  SoundHaptics._();

  static bool enabled = true;

  static void tap() {
    if (!enabled) return;
    HapticFeedback.lightImpact();
    audio.playClayTone(freq: 520, durationMs: 55, gain: 0.06, slideTo: 660);
  }

  static void squish() {
    if (!enabled) return;
    HapticFeedback.selectionClick();
    audio.playClayTone(freq: 380, durationMs: 70, gain: 0.07, slideTo: 540);
  }

  static void boing() {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
    audio.playClayTone(freq: 320, durationMs: 130, gain: 0.09, slideTo: 760);
  }

  static void checkDone() {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
    audio.playClayChord(const [523.25, 659.25, 783.99]); // C5 - E5 - G5 marimba pop!
  }

  static void celebrate() {
    if (!enabled) return;
    HapticFeedback.heavyImpact();
    audio.playClayChord(const [523.25, 659.25, 783.99, 1046.5]); // Joyful sparkle arpeggio
  }

  static void snooze() {
    if (!enabled) return;
    HapticFeedback.lightImpact();
    audio.playClayTone(freq: 460, durationMs: 110, gain: 0.06, slideTo: 310);
  }
}
