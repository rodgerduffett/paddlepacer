/// A choice of checkpoint and finish sounds. The countdown ticks, the go
/// beep and the personal-best fanfare are the same in every set, so the
/// start always sounds the same.
enum SoundSet {
  classic('Classic', 'Chime on pace · two harsh beeps behind'),
  bells('Bells', 'Ding on pace · ding-ding-ding behind'),
  arcade('Arcade', 'Rising blip on pace · falling wah-wah behind');

  final String label;
  final String description;
  const SoundSet(this.label, this.description);

  /// The sounds that differ between sets.
  static const varying = {'chime', 'warning', 'finish'};

  /// Asset path (under assets/) of [sound] in this set.
  String asset(String sound) => this == classic || !varying.contains(sound)
      ? 'sounds/$sound.wav'
      : 'sounds/$name/$sound.wav';

  static SoundSet byName(Object? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => classic);
}
