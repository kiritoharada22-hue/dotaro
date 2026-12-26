import 'dart:math';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
final _rng = Random();

web.AudioContext? _ensureCtx() {
  try {
    _ctx ??= web.AudioContext();
    if (_ctx!.state == 'suspended') {
      _ctx!.resume();
    }
    return _ctx;
  } catch (_) {
    return null;
  }
}

void playClayTone({
  required double freq,
  required int durationMs,
  required double gain,
  double? slideTo,
}) {
  final ctx = _ensureCtx();
  if (ctx == null) return;
  try {
    final now = ctx.currentTime;
    final dur = durationMs / 1000.0;
    // Slight generative pitch variation (+/- 5%) so clicks never feel repetitive
    final jitter = 0.95 + _rng.nextDouble() * 0.10;
    final osc = ctx.createOscillator();
    final amp = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(freq * jitter, now);
    if (slideTo != null) {
      osc.frequency.exponentialRampToValueAtTime(
        (slideTo * jitter).clamp(80.0, 4000.0),
        now + dur,
      );
    }
    amp.gain.setValueAtTime(0.0001, now);
    amp.gain.linearRampToValueAtTime(gain, now + 0.012);
    amp.gain.exponentialRampToValueAtTime(0.0001, now + dur);

    osc.connect(amp);
    amp.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + dur + 0.02);
  } catch (_) {}
}

void playClayChord(List<double> notes) {
  final ctx = _ensureCtx();
  if (ctx == null) return;
  try {
    final baseNow = ctx.currentTime;
    for (var i = 0; i < notes.length; i++) {
      final start = baseNow + i * 0.055;
      const dur = 0.16;
      final osc = ctx.createOscillator();
      final amp = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(notes[i], start);
      amp.gain.setValueAtTime(0.0001, start);
      amp.gain.linearRampToValueAtTime(0.08, start + 0.015);
      amp.gain.exponentialRampToValueAtTime(0.0001, start + dur);
      osc.connect(amp);
      amp.connect(ctx.destination);
      osc.start(start);
      osc.stop(start + dur + 0.02);
    }
  } catch (_) {}
}
