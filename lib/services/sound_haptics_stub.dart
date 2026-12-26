import 'package:flutter/services.dart';

void playClayTone({
  required double freq,
  required int durationMs,
  required double gain,
  double? slideTo,
}) {
  SystemSound.play(SystemSoundType.click);
}

void playClayChord(List<double> notes) {
  SystemSound.play(SystemSoundType.click);
}
