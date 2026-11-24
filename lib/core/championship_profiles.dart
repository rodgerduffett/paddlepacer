import 'profile.dart';
import 'section_profile.dart';

/// Built-in 500m profiles for South African Sprint Championship times:
/// the generic sprint shape with the championship time as the target.
/// They are all 500m, so the distance is left out of the name.
class ChampionshipProfiles {
  static const _k500 = [
    ('SA Sprint Champs Men U23 - VLC 2023', Duration(minutes: 1, seconds: 40)),
    ('SA Sprint Champs Boys U16 - VLC 2023', Duration(minutes: 1, seconds: 51)),
    (
      'SA Sprint Champs Ladies U23 - VLC 2023',
      Duration(minutes: 2, seconds: 9),
    ),
    (
      'SA Sprint Champs Girls U16 - VLC 2023',
      Duration(minutes: 2, seconds: 14),
    ),
    (
      'SA Sprint Champs Men U23 - Roodeplaat 2026',
      Duration(minutes: 1, seconds: 48),
    ),
    (
      'SA Sprint Champs Boys U16 - Roodeplaat 2026',
      Duration(minutes: 1, seconds: 48),
    ),
    (
      'SA Sprint Champs Girls U16 - Roodeplaat 2026',
      Duration(minutes: 2, seconds: 6),
    ),
    (
      'SA Sprint Champs Ladies U23 - Roodeplaat 2026',
      Duration(minutes: 2, seconds: 1),
    ),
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
