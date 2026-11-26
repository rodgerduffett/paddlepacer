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

  // --- Bells ---------------------------------------------------------

  /// One struck bell: partials in church-bell ratios (hum, prime, tierce,
  /// quint, nominal) around a nominal of [nominal] Hz, ringing out at
  /// [decay] per second.
  static double _bell(double t, double nominal, double decay) {
    if (t < 0) return 0;
    final env = _attack(t, 0.002);
    const parts = [
      (0.25, 0.10, 0.6), // hum (ratio to nominal, level, decay factor)
      (0.5, 0.20, 0.8), // prime
      (0.6, 0.25, 1.0), // tierce: the bell's minor-third colour
      (0.75, 0.15, 1.2), // quint
      (1.0, 0.45, 1.0), // nominal: the strike note
      (1.5, 0.12, 2.0), // upper partial: the "clang" of the strike
    ];
    var v = 0.0;
    for (final (ratio, level, k) in parts) {
      v += level * math.exp(-t * decay * k) * _sin(nominal * ratio, t);
    }
    return env * v;
  }

  /// Bells, on pace: a single clear ding that rings on.
  Float64List bellDing() => _render(1.0, (t) => _bell(t, 2637, 3.5));

  /// Bells, behind: three rapid, damped dings.
  Float64List bellTriple() {
    const step = 0.14;
    return _render(step * 2 + 0.35, (t) {
      var v = 0.0;
      for (var i = 0; i < 3; i++) {
        v += _bell(t - i * step, 2794, 11);
      }
      return v;
    });
  }

  /// Bells, finish: ding-dong-DING, the last one ringing out.
  Float64List bellFinish() {
    const step = 0.22;
    const notes = [2637.0, 2093.0, 3136.0];
    return _render(step * 2 + 1.2, (t) {
      var v = 0.0;
      for (var i = 0; i < 3; i++) {
        v += _bell(t - i * step, notes[i], i == 2 ? 2.5 : 6);
      }
      return v;
    });
  }

  // --- Arcade --------------------------------------------------------

  /// Arcade, on pace: a quick rising two-note blip.
  Float64List arcadeBlip() {
    const a = 0.07, b = 0.22;
    return _render(a + b, (t) {
      final second = t >= a;
      final local = second ? t - a : t;
      final dur = second ? b : a;
      final env = _attack(local, 0.003) * _release(local, dur, 0.03);
      return env * _squareish(second ? 2093 : 1568, t);
    });
  }

  /// Arcade, behind: two falling "wah" sweeps, buzzy so they carry.
  Float64List arcadeWah() {
    const sweep = 0.26, gap = 0.06;
    return _render(sweep * 2 + gap, (t) {
      final second = t >= sweep + gap;
      if (!second && t >= sweep) return 0;
      final local = second ? t - sweep - gap : t;
      // Exponential glide down from 1400 to 700 Hz; phase is the integral.
      const f0 = 1400.0, f1 = 700.0;
      final k = math.log(f1 / f0) / sweep;
      final phase = f0 * (math.exp(k * local) - 1) / k;
      final env = _attack(local, 0.005) * _release(local, sweep, 0.04);
      var v = 0.0;
      for (var h = 1; h <= 5; h++) {
        v += math.sin(2 * math.pi * h * phase) / h; // sawtooth-ish
      }
      return env * v;
    });
  }

  /// Arcade, finish: a fast rising four-note run with the top note held.
  Float64List arcadeFinish() {
    const note = 0.08, last = 0.45;
    const freqs = [1568.0, 2093.0, 2637.0, 3136.0];
    return _render(note * 3 + last, (t) {
      final i = math.min(3, (t / note).floor());
      final local = t - i * note;
      final dur = i == 3 ? last : note;
      final env = _attack(local, 0.003) * _release(local, dur, 0.03);
      return env * _squareish(freqs[i], t);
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
