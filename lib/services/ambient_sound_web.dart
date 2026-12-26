import 'dart:js_interop';
import 'dart:math' as math;

const bool isAmbientAudioSupported = true;

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext();
  external String get state;
  external double get sampleRate;
  external _AudioNode get destination;
  external JSPromise<JSAny?> resume();
  external _GainNode createGain();
  external _BiquadFilterNode createBiquadFilter();
  external _OscillatorNode createOscillator();
  external _AudioBuffer createBuffer(int channels, int length, double sampleRate);
  external _BufferSourceNode createBufferSource();
}

extension type _AudioNode._(JSObject _) implements JSObject {
  external void connect(_AudioNode target);
  external void disconnect();
}

extension type _AudioParam._(JSObject _) implements JSObject {
  external set value(double v);
}

extension type _GainNode._(JSObject _) implements _AudioNode {
  external _AudioParam get gain;
}

extension type _BiquadFilterNode._(JSObject _) implements _AudioNode {
  external set type(String v);
  external _AudioParam get frequency;
  external _AudioParam get Q;
}

extension type _OscillatorNode._(JSObject _) implements _AudioNode {
  external set type(String v);
  external _AudioParam get frequency;
  external void start();
  external void stop();
}

extension type _AudioBuffer._(JSObject _) implements JSObject {
  external JSFloat32Array getChannelData(int channel);
}

extension type _BufferSourceNode._(JSObject _) implements _AudioNode {
  external set buffer(_AudioBuffer b);
  external set loop(bool v);
  external void start();
  external void stop();
}

_AudioContext? _ctx;
_GainNode? _masterGain;
final List<void Function()> _stopCallbacks = [];
String? _activeMode;
double _volume = 0.55;

double _gainForVolume(double v) => (v.clamp(0.0, 1.0) * 0.16);

void setAmbientVolume(double volume) {
  _volume = volume.clamp(0.0, 1.0);
  try {
    if (_masterGain != null) {
      _masterGain!.gain.value = _gainForVolume(_volume);
    }
  } catch (_) {}
}

void startAmbient(String mode, {double volume = 0.55}) {
  _volume = volume.clamp(0.0, 1.0);
  if (_activeMode == mode && _stopCallbacks.isNotEmpty) {
    setAmbientVolume(_volume);
    return;
  }
  stopAmbient();
  try {
    _ctx ??= _AudioContext();
    final ctx = _ctx!;
    if (ctx.state == 'suspended') {
      ctx.resume();
    }

    final master = ctx.createGain();
    master.gain.value = _gainForVolume(_volume);
    master.connect(ctx.destination);
    _masterGain = master;
    _activeMode = mode;

    if (mode == 'rain' || mode == 'brown') {
      final sr = ctx.sampleRate;
      final length = (sr * 3.0).round();
      final buf = ctx.createBuffer(1, length, sr);
      final data = buf.getChannelData(0).toDart;
      final rng = math.Random(mode == 'rain' ? 42 : 99);
      var lastOut = 0.0;
      for (var i = 0; i < length; i++) {
        final white = rng.nextDouble() * 2.0 - 1.0;
        if (mode == 'brown') {
          lastOut = (lastOut + 0.02 * white) / 1.02;
          data[i] = (lastOut * 3.2).clamp(-1.0, 1.0);
        } else {
          lastOut = 0.85 * lastOut + 0.15 * white;
          data[i] = (lastOut * 1.4).clamp(-1.0, 1.0);
        }
      }

      final src = ctx.createBufferSource();
      src.buffer = buf;
      src.loop = true;

      final filter = ctx.createBiquadFilter();
      filter.type = mode == 'rain' ? 'bandpass' : 'lowpass';
      filter.frequency.value = mode == 'rain' ? 950.0 : 320.0;
      filter.Q.value = mode == 'rain' ? 0.55 : 0.7;

      src.connect(filter);
      filter.connect(master);
      src.start();
      _stopCallbacks.add(() {
        try {
          src.stop();
          src.disconnect();
        } catch (_) {}
      });
    } else if (mode == 'drone') {
      const freqs = [110.0, 164.81, 220.0];
      const gains = [0.45, 0.30, 0.20];
      for (var i = 0; i < freqs.length; i++) {
        final osc = ctx.createOscillator();
        osc.type = 'sine';
        osc.frequency.value = freqs[i];
        final g = ctx.createGain();
        g.gain.value = gains[i];
        osc.connect(g);
        g.connect(master);
        osc.start();
        _stopCallbacks.add(() {
          try {
            osc.stop();
            osc.disconnect();
          } catch (_) {}
        });
      }
    }
  } catch (_) {}
}

void stopAmbient() {
  for (final fn in _stopCallbacks) {
    fn();
  }
  _stopCallbacks.clear();
  try {
    _masterGain?.disconnect();
  } catch (_) {}
  _masterGain = null;
  _activeMode = null;
}
