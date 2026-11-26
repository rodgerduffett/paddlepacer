import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/audio/sound_set.dart';
import 'package:pacemaker/audio/tone_synth.dart';

void main() {
  const sounds = ['tick', 'go', 'chime', 'warning', 'finish', 'pb'];

  test('every sound of every set is a bundled asset', () {
    for (final set in SoundSet.values) {
      for (final s in sounds) {
        final f = File('assets/${set.asset(s)}');
        expect(f.existsSync(), isTrue, reason: f.path);
      }
    }
  });

  test('the start sounds are shared; checkpoint sounds differ', () {
    for (final set in SoundSet.values) {
      expect(set.asset('go'), 'sounds/go.wav');
      expect(set.asset('tick'), 'sounds/tick.wav');
    }
    expect(SoundSet.bells.asset('chime'), 'sounds/bells/chime.wav');
    expect(SoundSet.classic.asset('chime'), 'sounds/chime.wav');
    expect(SoundSet.byName('arcade'), SoundSet.arcade);
    expect(SoundSet.byName('gone'), SoundSet.classic);
  });

  test('new sounds are loud, unclipped and short enough to not overlap', () {
    const synth = ToneSynth();
    final all = {
      'bellDing': synth.bellDing(),
      'bellTriple': synth.bellTriple(),
      'bellFinish': synth.bellFinish(),
      'arcadeBlip': synth.arcadeBlip(),
      'arcadeWah': synth.arcadeWah(),
      'arcadeFinish': synth.arcadeFinish(),
    };
    all.forEach((name, s) {
      final peak = s.fold(0.0, (m, v) => v.abs() > m ? v.abs() : m);
      expect(peak, closeTo(0.98, 0.001), reason: name);
      expect(s.length / synth.sampleRate, lessThan(2), reason: name);
    });
  });
}
