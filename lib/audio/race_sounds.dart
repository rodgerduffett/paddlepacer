import 'package:audioplayers/audioplayers.dart';

/// The sounds a race makes. Abstract so tests and the simulator can swap in
/// a silent or recording implementation.
abstract class RaceSounds {
  Future<void> load() async {}
  void tick();
  void go();
  void onPace();
  void behind();

  /// Crossing the finish line.
  void finish();

  /// Crossing the finish line in a new personal best.
  void personalBest() => finish();
  Future<void> dispose() async {}
}

/// Plays the bundled WAV assets (see tool/generate_tones.dart).
class AssetRaceSounds extends RaceSounds {
  final _players = <String, AudioPlayer>{};

  static const _names = ['tick', 'go', 'chime', 'warning', 'finish', 'pb'];

  @override
  Future<void> load() async {
    // Take full audio focus so other apps go quiet, and keep the device
    // awake while a sound is playing.
    final context = AudioContextConfig(
      focus: AudioContextConfigFocus.gain,
      stayAwake: true,
    ).build();
    for (final name in _names) {
      final player = AudioPlayer(playerId: 'pacemaker-$name');
      await player.setAudioContext(context);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setSource(AssetSource('sounds/$name.wav'));
      await player.setVolume(1.0);
      _players[name] = player;
    }
  }

  void _play(String name) {
    final p = _players[name];
    if (p == null) return;
    p.stop().then((_) => p.resume());
  }

  @override
  void tick() => _play('tick');
  @override
  void go() => _play('go');
  @override
  void onPace() => _play('chime');
  @override
  void behind() => _play('warning');
  @override
  void finish() => _play('finish');
  @override
  void personalBest() => _play('pb');

  @override
  Future<void> dispose() async {
    for (final p in _players.values) {
      await p.dispose();
    }
    _players.clear();
  }
}
