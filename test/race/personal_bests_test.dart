import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/section_profile.dart';
import 'package:pacemaker/race/personal_bests.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('pacemaker_pb'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// A run file at constant [mps] over [distance].
  Map<String, Object?> run(
    double distance,
    double mps, {
    bool practice = false,
    bool completed = true,
    int day = 22,
  }) {
    final finishMs = (distance / mps * 1000).round();
    return {
      'startTime': DateTime.utc(2026, 11, day, 10).toIso8601String(),
      'simulated': practice,
      'completed': completed,
      'plan': {'distanceM': distance, 'targetMs': finishMs},
      'results': [
        for (final d in [distance / 2, if (completed) distance])
          {
            'distanceM': d,
            'actualMs': (d / mps * 1000).round(),
            'expectedMs': (d / mps * 1000).round(),
            'onPace': true,
          },
      ],
      'samples': [
        for (var t = 1; t * mps <= distance + 10; t++)
          {'t': t * 1000, 'raw': t * mps, 'dist': t * mps},
      ],
    };
  }

  void write(String name, Map<String, Object?> j) {
    final runs = Directory('${dir.path}/runs')..createSync(recursive: true);
    File('${runs.path}/$name.json').writeAsStringSync(jsonEncode(j));
  }

  test('constant pace gives an even pacing shape', () {
    final pb = personalBestFromRunJson('r', run(500, 4.5))!;
    expect(pb.time.inMilliseconds, closeTo(111111, 1));
    expect(
      pb.keyPoints,
      hasLength(SectionProfile.boundariesFor(500).length - 2),
    );
    for (final k in pb.keyPoints) {
      expect(k.time, closeTo(k.distance, 0.01));
    }
    // Usable as a profile.
    final p = pb.toProfile();
    expect(p.name, 'Personal best');
    expect(p.distanceM, 500);
  });

  test('a slow start shows up in the shape', () {
    final j = run(100, 2);
    // First 10 m took 10 s instead of 5 s; everything after is 5 s later.
    j['samples'] = [
      {'t': 10000, 'raw': 10.0},
      for (var t = 11; t <= 55; t++)
        {'t': t * 1000, 'raw': 10.0 + (t - 10) * 2},
    ];
    (j['results'] as List).last['actualMs'] = 55000;
    final pb = personalBestFromRunJson('r', j)!;
    final p = pb.toProfile();
    expect(p.timeFractionAt(0.1), closeTo(10 / 55, 0.01));
  });

  test('practice and unfinished runs are never PBs', () {
    expect(personalBestFromRunJson('r', run(500, 5, practice: true)), isNull);
    expect(personalBestFromRunJson('r', run(500, 5, completed: false)), isNull);
    // A false start is a DQ: never a PB.
    expect(
      personalBestFromRunJson('r', run(500, 5)..['falseStart'] = true),
      isNull,
    );
  });

  test('builds PBs from existing runs, fastest per distance', () async {
    write('a', run(500, 4.2));
    write('b', run(500, 4.5)); // fastest real 500
    write('c', run(500, 5.0, practice: true)); // practice: ignored
    write('d', run(500, 6.0, completed: false)); // abandoned: ignored
    write('e', run(200, 4.8));
    final pbs = PersonalBests(documents: () async => dir);
    final all = await pbs.loadAll();
    expect(all.keys.toSet(), {500.0, 200.0});
    expect(all[500]!.runFile, 'b.json');
    expect(File('${dir.path}/personal_bests.json').existsSync(), isTrue);
  });

  test('offer keeps only improvements', () async {
    final pbs = PersonalBests(documents: () async => dir);
    PersonalBest pb(int ms) => PersonalBest(
      distanceM: 500,
      time: Duration(milliseconds: ms),
      achieved: DateTime(2026, 11, 22),
      keyPoints: const [ProfilePoint(0.5, 0.5)],
    );
    expect(await pbs.wouldBeBest(500, const Duration(seconds: 120)), isTrue);
    expect(await pbs.offer(pb(115000)), isTrue);
    expect(await pbs.wouldBeBest(500, const Duration(seconds: 116)), isFalse);
    expect(await pbs.offer(pb(116000)), isFalse);
    expect(await pbs.offer(pb(112000)), isTrue);
    expect((await pbs.forDistance(500))!.time.inMilliseconds, 112000);
    // Persisted.
    final again = PersonalBests(documents: () async => dir);
    expect((await again.forDistance(500))!.time.inMilliseconds, 112000);
  });

  test('reset clears a PB without rebuilding it from old runs', () async {
    write('a', run(500, 4.5));
    write('b', run(200, 4.8));
    final pbs = PersonalBests(documents: () async => dir);
    expect(await pbs.forDistance(500), isNotNull);
    await pbs.reset(500);
    expect(await pbs.forDistance(500), isNull);
    expect(await pbs.forDistance(200), isNotNull);
    // A fresh instance reads the file: still cleared.
    final again = PersonalBests(documents: () async => dir);
    expect(await again.forDistance(500), isNull);
    await again.resetAll();
    expect(await again.loadAll(), isEmpty);
    // Any finished run now sets a new PB.
    expect(await again.wouldBeBest(500, const Duration(minutes: 9)), isTrue);
  });
}
