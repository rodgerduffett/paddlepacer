import 'profile.dart';
import 'section_profile.dart';

/// Built-in 500m profiles for South African Sprint Championship times:
/// the generic sprint shape with the championship time as the target.
/// They are all 500m, so the distance is left out of the name.
class ChampionshipProfiles {
  static const _k500 = [
    ('SA Champs U23 Men · VLC 23', Duration(minutes: 1, seconds: 40)),
    ('SA Champs U16 Boys · VLC 23', Duration(minutes: 1, seconds: 51)),
    ('SA Champs U23 Ladies · VLC 23', Duration(minutes: 2, seconds: 9)),
    ('SA Champs U16 Girls · VLC 23', Duration(minutes: 2, seconds: 14)),
    ('SA Champs U23 Men · Roodeplaat 26', Duration(minutes: 1, seconds: 48)),
    ('SA Champs U16 Boys · Roodeplaat 26', Duration(minutes: 1, seconds: 48)),
    ('SA Champs U16 Girls · Roodeplaat 26', Duration(minutes: 2, seconds: 6)),
    ('SA Champs U23 Ladies · Roodeplaat 26', Duration(minutes: 2, seconds: 1)),
  ];

  static final names = {for (final (n, _) in _k500) n};

  /// Championship profiles for an event of [distanceM] (empty if none).
  static List<PaceProfile> forDistance(double distanceM) {
    if (distanceM != 500) return [];
    final shape = SectionProfile.genericSprint(500);
    return [
      for (final (name, time) in _k500)
        shape.toPaceProfile(name, distanceM: 500).copyWith(targetTime: time),
    ];
  }
}
