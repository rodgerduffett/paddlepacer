import 'dart:math' as math;
import 'dart:typed_data';

/// Synthesises the race feedback sounds as 16-bit mono PCM WAV files.
///
/// The tones are tuned for a phone speaker inside a dry bag: short, loud
/// and in the 2–4 kHz band where small speakers are most efficient and
/// which cuts through splashing and wind best.
class ToneSynth {
  final int sampleRate;

  const ToneSynth({this.sampleRate = 44100});

  /// On or ahead of pace: a single bright bell-like chime.
  Float64List chime() {
    const dur = 0.6;
    return _render(dur, (t) {
      final env = _attack(t, 0.004) * math.exp(-t * 7);
      return env *
          (0.65 * _sin(2093, t) + // C7
              0.25 * _sin(3136, t) + // G7
              0.10 * _sin(4186, t)); // C8
    });
  }

  /// Behind pace: two harsh, louder beeps (odd harmonics, near the 2.7 kHz
  /// resonance typical of alarm buzzers).
  Float64List warning() {
    const beep = 0.14, gap = 0.08;
    return _render(beep * 2 + gap, (t) {
      final inFirst = t < beep;
      final inSecond = t >= beep + gap;
      if (!inFirst && !inSecond) return 0;
      final local = inFirst ? t : t - beep - gap;
      final env = _attack(local, 0.003) * _release(local, beep, 0.01);
      return env * _squareish(2700, t);
    });
  }

  /// Finish line: a rising three-note fanfare (C7–E7–G7), clearly
  /// different from the single checkpoint chime.
  Float64List finish() {
    const note = 0.16, last = 0.6;
    const freqs = [2093.0, 2637.0, 3136.0];
    return _render(note * 2 + last, (t) {
      final i = t < note ? 0 : (t < note * 2 ? 1 : 2);
      final local = t - i * note;
      final dur = i == 2 ? last : note;
      final env =
          _attack(local, 0.004) *
          (i == 2 ? math.exp(-local * 5) : _release(local, dur, 0.02));
      final f = freqs[i];
      return env * (0.75 * _sin(f, t) + 0.25 * _sin(f * 2, t));
    });
  }

  /// New personal best: "da-da-da-DAAA" — three quick notes, then a long
  /// bright major chord. Longer and grander than the finish fanfare.
  Float64List personalBest() {
    const note = 0.11, gap = 0.04, chord = 1.0;
    const intro = 3 * (note + gap);
    return _render(intro + chord, (t) {
      if (t < intro) {
        final local = t % (note + gap);
        if (local >= note) return 0;
        final env = _attack(local, 0.003) * _release(local, note, 0.015);
        return env * (0.7 * _sin(1568, t) + 0.3 * _sin(3136, t)); // G6
      }
      final local = t - intro;
      final env = _attack(local, 0.004) * math.exp(-local * 2.2);
      return env *
          (0.40 * _sin(2093, t) + // C7
              0.30 * _sin(2637, t) + // E7
              0.30 * _sin(3136, t)); // G7
    });
  }

  /// "Ready" / "set" countdown tick.
  Float64List tick() {
    const dur = 0.15;
    return _render(dur, (t) {
      final env = _attack(t, 0.003) * _release(t, dur, 0.02);
      return env * 0.8 * _sin(1320, t); // ~E6
    });
  }

  /// Start signal: a long, high, unmistakable beep.
  Float64List go() {
    const dur = 0.7;
    return _render(dur, (t) {
      final env = _attack(t, 0.003) * _release(t, dur, 0.04);
      return env * (0.75 * _sin(2640, t) + 0.25 * _sin(1320, t));
    });
  }

  Float64List _render(double seconds, double Function(double t) fn) {
    final n = (seconds * sampleRate).round();
    final out = Float64List(n);
    var peak = 0.0;
    for (var i = 0; i < n; i++) {
      out[i] = fn(i / sampleRate);
      peak = math.max(peak, out[i].abs());
    }
    // Normalise to just under full scale: a dry bag needs every decibel.
    if (peak > 0) {
      final k = 0.98 / peak;
      for (var i = 0; i < n; i++) {
        out[i] *= k;
      }
    }
    return out;
  }

  /// Encodes samples in -1..1 as a 16-bit mono PCM WAV file.
  Uint8List toWav(Float64List samples) {
    final dataLen = samples.length * 2;
    final b = ByteData(44 + dataLen);
    void ascii(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    b.setUint32(4, 36 + dataLen, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    b.setUint32(16, 16, Endian.little); // PCM chunk size
    b.setUint16(20, 1, Endian.little); // PCM format
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little); // byte rate
    b.setUint16(32, 2, Endian.little); // block align
    b.setUint16(34, 16, Endian.little); // bits per sample
    ascii(36, 'data');
    b.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      b.setInt16(44 + i * 2, v, Endian.little);
    }
    return b.buffer.asUint8List();
  }
}

double _sin(double hz, double t) => math.sin(2 * math.pi * hz * t);

/// Band-limited square-ish wave: fundamental plus a few odd harmonics.
double _squareish(double hz, double t) =>
    _sin(hz, t) + _sin(3 * hz, t) / 3 + _sin(5 * hz, t) / 5;

double _attack(double t, double len) => t >= len ? 1 : t / len;

double _release(double t, double dur, double len) {
  final remaining = dur - t;
  return remaining >= len ? 1 : math.max(0, remaining / len);
}
