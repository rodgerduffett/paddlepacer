import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/audio/tone_synth.dart';

void main() {
  const synth = ToneSynth();

  test('tones are short and normalised near full scale', () {
    final tones = {
      'chime': synth.chime(),
      'warning': synth.warning(),
      'tick': synth.tick(),
      'go': synth.go(),
      'finish': synth.finish(),
      'pb': synth.personalBest(),
    };
    tones.forEach((name, s) {
      final secs = s.length / synth.sampleRate;
      expect(
        secs,
        inInclusiveRange(0.1, name == 'pb' ? 2.0 : 1.0),
        reason: name,
      );
      final peak = s.map((v) => v.abs()).reduce((a, b) => a > b ? a : b);
      expect(peak, closeTo(0.98, 1e-9), reason: name);
    });
  });

  test('warning is two beeps with silence between', () {
    final s = synth.warning();
    final mid = (0.14 + 0.04) * synth.sampleRate; // centre of the gap
    expect(s[mid.round()], 0);
    expect(s[(0.07 * synth.sampleRate).round()].abs(), greaterThan(0));
    expect(s[(0.29 * synth.sampleRate).round()].abs(), greaterThan(0));
  });

  test('writes a valid 16-bit mono WAV header', () {
    final wav = synth.toWav(synth.tick());
    final b = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(b.getUint16(22, Endian.little), 1); // channels
    expect(b.getUint32(24, Endian.little), 44100);
    expect(b.getUint16(34, Endian.little), 16);
    expect(b.getUint32(40, Endian.little), wav.length - 44);
  });
}
