import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/championship_profiles.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/profiles/profile_store.dart';

void main() {
  late Directory dir;
  late ProfileStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pacemaker_profiles');
    store = ProfileStore(directory: () async => dir);
  });
  tearDown(() => dir.delete(recursive: true));

  final custom = PaceProfile('Fast start', const [
    ProfilePoint(0.2, 0.18),
    ProfilePoint(0.8, 0.79),
  ], distanceM: 500);

  test('starts with only the built-ins', () async {
    final all = await store.loadFor(500);
    expect(all.map((p) => p.name), [
      'Generic sprint',
      "Women's K1 500 (study mean)",
      'Even pace',
      ...ChampionshipProfiles.names,
    ]);
    // Events without a study profile just get the two generic ones.
    expect((await store.loadFor(200)).map((p) => p.name), [
      'Generic sprint',
      'Even pace',
    ]);
    expect(
      (await store.loadFor(1000)).map((p) => p.name),
      contains("Men's K1 1000 (study mean)"),
    );
  });

  test('saves, reloads, replaces and deletes', () async {
    await store.save(custom);
    var all = await store.loadFor(500);
    expect(all.map((p) => p.name), contains('Fast start'));
    final loaded = all.firstWhere((p) => p.name == 'Fast start');
    expect(loaded.timeFractionAt(0.2), closeTo(0.18, 1e-12));

    await store.save(
      PaceProfile('Fast start', const [
        ProfilePoint(0.5, 0.45),
      ], distanceM: 500),
    );
    all = await store.loadFor(500);
    expect(all.where((p) => p.name == 'Fast start'), hasLength(1));
    expect(all.last.keyPoints, hasLength(1));

    await store.delete('Fast start', distanceM: 500);
    expect(
      (await store.loadFor(500)).map((p) => p.name),
      isNot(contains('Fast start')),
    );
  });

  test('only offers profiles made for the selected event', () async {
    await store.save(custom); // 500m
    await store.save(PaceProfile('Long', const [], distanceM: 1000));
    await store.save(PaceProfile('Any distance', const []));
    final for500 = (await store.loadFor(500)).map((p) => p.name);
    expect(for500, containsAll(['Fast start', 'Any distance']));
    expect(for500, isNot(contains('Long')));
    final for1000 = (await store.loadFor(1000)).map((p) => p.name);
    expect(for1000, containsAll(['Long', 'Any distance']));
    expect(for1000, isNot(contains('Fast start')));
  });

  test('generic sprint built-in is built for the distance', () async {
    final g = (await store.loadFor(1000)).first;
    expect(g.name, 'Generic sprint');
    expect(g.distanceM, 1000);
    // First key point is the 10m boundary.
    expect(g.keyPoints.first.distance, closeTo(0.01, 1e-12));
  });

  test('refuses to overwrite a built-in', () {
    expect(() => store.save(PaceProfile.even()), throwsArgumentError);
  });

  test('survives a corrupt file', () async {
    await File('${dir.path}/profiles.json').writeAsString('not json');
    expect(
      await store.loadFor(500),
      hasLength(ProfileStore.builtInsFor(500).length),
    );
  });

  test('keeps target, author, note and kind; finds free names', () async {
    await store.save(
      PaceProfile(
        'Week 3',
        const [ProfilePoint(0.5, 0.5)],
        distanceM: 500,
        targetTime: const Duration(seconds: 105),
        author: 'Coach Sam',
        note: 'Last 200 m',
        kind: PaceProfile.kindPlan,
      ),
    );
    final p = (await store.loadFor(500)).firstWhere((p) => p.name == 'Week 3');
    expect(p.targetTime, const Duration(seconds: 105));
    expect(p.author, 'Coach Sam');
    expect(p.note, 'Last 200 m');
    expect(p.kind, PaceProfile.kindPlan);
    expect(await store.freeName('Week 3', 500), 'Week 3 (2)');
    expect(await store.freeName('Week 4', 500), 'Week 4');
    expect(await store.freeName('Even pace', 500), 'Even pace (2)');
  });
}
