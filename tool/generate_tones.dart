// Regenerates the race sound assets.
//
//   dart run tool/generate_tones.dart
import 'dart:io';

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
  sounds.forEach((name, samples) {
    final file = File('${dir.path}/$name.wav')
      ..writeAsBytesSync(synth.toWav(samples));
    stdout.writeln('wrote ${file.path} (${file.lengthSync()} bytes)');
  });
}
