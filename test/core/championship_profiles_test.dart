import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/championship_profiles.dart';
import 'package:pacemaker/profiles/profile_store.dart';

void main() {
  test('eight 500m championship profiles with their target times', () {
    final ps = ChampionshipProfiles.forDistance(500);
    expect(ps, hasLength(8));
    for (final p in ps) {
      expect(p.distanceM, 500);
      expect(p.targetTime, isNotNull);
      expect(p.name, isNot(contains('500')));
      expect(ProfileStore.isBuiltIn(p.name), isTrue);
    }
    final men = ps.firstWhere(
      (p) => p.name == 'SA Sprint Champs Men U23 - VLC 2023',
    );
    expect(men.targetTime, const Duration(minutes: 1, seconds: 40));
  });

  test('only for 500m', () {
    for (final d in [100.0, 200.0, 1000.0]) {
      expect(ChampionshipProfiles.forDistance(d), isEmpty);
    }
    expect(
      ProfileStore.builtInsFor(500).map((p) => p.name),
      containsAll(ChampionshipProfiles.names),
    );
  });
}
