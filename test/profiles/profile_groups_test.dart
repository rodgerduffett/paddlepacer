import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/profiles/profile_groups.dart';
import 'package:pacemaker/profiles/profile_store.dart';

void main() {
  PaceProfile p(String name, {String? kind, String? category}) => PaceProfile(
    name,
    const [ProfilePoint(0.5, 0.5)],
    distanceM: 500,
    kind: kind,
    category: category,
  );

  test('built-ins, received and own profiles land in their groups', () {
    final all = [
      ...ProfileStore.builtInsFor(500),
      p('Week 3', kind: PaceProfile.kindPlan),
      p('Beat me', kind: PaceProfile.kindChallenge),
      p('WC final', category: PaceProfile.categoryRaceTarget),
      p('Fast start'),
    ];
    final groups = {
      for (final (g, ps) in ProfileGroup.group(all))
        g: [for (final x in ps) x.name],
    };
    expect(groups.keys, ProfileGroup.values); // in display order
    expect(groups[ProfileGroup.mine], ['Fast start']);
    expect(groups[ProfileGroup.generic], [
      'Generic sprint',
      "Women's K1 500 (study mean)",
      'Even pace',
    ]);
    expect(groups[ProfileGroup.raceTargets]!.first, startsWith('SA Champs'));
    expect(groups[ProfileGroup.raceTargets]!.last, 'WC final');
    expect(groups[ProfileGroup.coachPlans], ['Week 3']);
    expect(groups[ProfileGroup.challenges], ['Beat me']);
  });

  test('empty groups are left out', () {
    final groups = ProfileGroup.group(ProfileStore.builtInsFor(200));
    expect(groups.map((g) => g.$1), [ProfileGroup.generic]);
  });

  test('a stored category survives saving and loading', () async {
    final dir = await Directory.systemTemp.createTemp('groups');
    addTearDown(() => dir.delete(recursive: true));
    final store = ProfileStore(directory: () async => dir);
    await store.save(p('WC final', category: PaceProfile.categoryRaceTarget));
    final loaded = (await store.loadFor(
      500,
    )).firstWhere((x) => x.name == 'WC final');
    expect(loaded.category, PaceProfile.categoryRaceTarget);
    expect(ProfileGroup.of(loaded), ProfileGroup.raceTargets);
  });
}
