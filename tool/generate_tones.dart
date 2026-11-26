// Regenerates the race sound assets.
//
//   dart run tool/generate_tones.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:pacemaker/audio/tone_synth.dart';

void main() {
  const synth = ToneSynth();
  final dir = Directory('assets/sounds')..createSync(recursive: true);
  final sounds = {
    'chime': synth.chime(),
    'warning': synth.warning(),
    'tick': synth.tick(),
    'go': synth.go(),
    'finish': synth.finish(),
    'pb': synth.personalBest(),
  };
  // Sound sets (see SoundSet): their own checkpoint and finish sounds.
  final sets = {
    'bells': {
      'chime': synth.bellDing(),
      'warning': synth.bellTriple(),
      'finish': synth.bellFinish(),
    },
    'arcade': {
      'chime': synth.arcadeBlip(),
      'warning': synth.arcadeWah(),
      'finish': synth.arcadeFinish(),
    },
  };
  void write(Directory d, Map<String, Float64List> sounds) {
    d.createSync(recursive: true);
    sounds.forEach((name, samples) {
      final file = File('${d.path}/$name.wav')
        ..writeAsBytesSync(synth.toWav(samples));
      stdout.writeln('wrote ${file.path} (${file.lengthSync()} bytes)');
    });
  }

  write(dir, sounds);
  sets.forEach((set, s) => write(Directory('${dir.path}/$set'), s));
}
