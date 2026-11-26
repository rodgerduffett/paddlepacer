import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/race_tracker.dart';
import 'package:pacemaker/race/run_history.dart';
import 'package:pacemaker/race/run_record.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('pacemaker_hist'));
  tearDown(() => dir.deleteSync(recursive: true));

  const origin = LatLng(49.25, -123.10);
  final frame = LocalFrame(origin);

  Future<void> writeRun(
    DateTime start, {
    String? setId,
    double east = 0,
    double north = 100,
    bool completed = true,
    bool muted = false,
    double distanceM = 100,
  }) async {
    final plan = RacePlan(
      profile: PaceProfile.even(),
      distanceM: distanceM,
      targetTime: const Duration(seconds: 50),
    );
    final record = RunRecord(
      plan: plan,
      checkpoints: plan.checkpointsEvery(50),
      startTime: start,
      startPoint: origin,
      simulated: false,
      completed: completed,
      setId: setId,
      muted: muted,
      results: [
        const CheckpointResult(
          distanceM: 50,
          actual: Duration(seconds: 24),
          expected: Duration(seconds: 25),
        ),
        if (completed)
          const CheckpointResult(
            distanceM: 100,
            actual: Duration(seconds: 51),
            expected: Duration(seconds: 50),
          ),
      ],
      fixes: [
        GpsFix(
          start.add(const Duration(seconds: 50)),
          frame.toLatLng(LocalPoint(east, north)),
        ),
      ],
      samples: const [],
    );
    final runs = Directory('${dir.path}/runs')..createSync(recursive: true);
    File(
      '${runs.path}/${start.millisecondsSinceEpoch}.json',
    ).writeAsStringSync(jsonEncode(record.toJson()));
  }

  test('loads only the given day, oldest first, with summaries', () async {
    final day = DateTime(2026, 11, 22, 14);
    await writeRun(day.add(const Duration(minutes: 5)), setId: 'a');
    await writeRun(day, setId: 'a', north: -100); // back the other way
    await writeRun(day.subtract(const Duration(days: 1)), setId: 'old');
    File('${dir.path}/runs/junk.json').writeAsStringSync('{broken');

    final runs = await RunHistory(
      documents: () async => dir,
    ).loadDay(DateTime(2026, 11, 22));
    expect(runs, hasLength(2));
    expect(runs.first.startTime.isBefore(runs.last.startTime), isTrue);
    final r = runs.last;
    expect(r.setId, 'a');
    expect(r.distanceM, 100);
    expect(r.target, const Duration(seconds: 50));
    expect(r.checkpointsM, [50, 100]);
    expect(r.finish!.actual, const Duration(seconds: 51));
    expect(r.finish!.onPace, isFalse);
    expect(r.headingDeg, closeTo(0, 1)); // north
    expect(runs.first.headingDeg, closeTo(180, 1)); // south
  });

  test('lists the days that have runs, newest first', () async {
    await writeRun(DateTime(2026, 11, 22, 14), setId: 'a');
    await writeRun(DateTime(2026, 11, 22, 15), setId: 'a');
    await writeRun(DateTime(2026, 11, 23, 7), setId: 'b');
    // The record names files by UTC start; use the app's own naming.
    final runs = Directory('${dir.path}/runs');
    for (final f in runs.listSync().whereType<File>()) {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final t = DateTime.parse(j['startTime'] as String).toUtc();
      final stamp = t
          .toIso8601String()
          .replaceAll(RegExp(r'[-:]'), '')
          .split('.')
          .first;
      f.renameSync('${runs.path}/${stamp}_100m.json');
    }
    final days = await RunHistory(documents: () async => dir).daysWithRuns();
    expect(days, [DateTime(2026, 11, 23), DateTime(2026, 11, 22)]);
  });

  test(
    'muted flag and course type are saved; long runs have no heading',
    () async {
      final day = DateTime(2026, 11, 22, 15);
      await writeRun(day, muted: true);
      await writeRun(day.add(const Duration(hours: 1)), distanceM: 5000);
      final runs = await RunHistory(documents: () async => dir).loadDay(day);
      final sprint = runs.firstWhere((r) => r.distanceM == 100);
      final long = runs.firstWhere((r) => r.distanceM == 5000);
      expect(sprint.muted, isTrue);
      expect(sprint.headingDeg, isNotNull);
      expect(long.muted, isFalse);
      expect(long.headingDeg, isNull); // no one direction along a path
      final json = jsonDecode(
        File(
          '${dir.path}/runs/${day.millisecondsSinceEpoch}.json',
        ).readAsStringSync(),
      );
      expect(json['course'], 'straight');
    },
  );

  test('abandoned run has no finish', () async {
    final day = DateTime(2026, 11, 22, 14);
    await writeRun(day, completed: false);
    final r = (await RunHistory(
      documents: () async => dir,
    ).loadDay(day)).single;
    expect(r.finish, isNull);
    expect(r.results, hasLength(1));
  });

  group('RunSets', () {
    test(
      'same settings and day share a set; changes start a new one',
      () async {
        final sets = RunSets(documents: () async => dir);
        final t = DateTime(2026, 11, 22, 10);
        final a = await sets.currentFor('500|110000', now: t);
        expect(await sets.currentFor('500|110000', now: t), a);
        final b = await sets.currentFor('200|45000', now: t);
        expect(b, isNot(a));
        final c = await sets.startNew(
          '200|45000',
          now: t.add(const Duration(minutes: 1)),
        );
        expect(c, isNot(b));
        expect(await sets.currentFor('200|45000', now: t), c);
        final nextDay = await sets.currentFor(
          '200|45000',
          now: t.add(const Duration(days: 1)),
        );
        expect(nextDay, isNot(c));
      },
    );

    test('signature covers the settings that define a set', () {
      String sig({
        double d = 500,
        int t = 110,
        String p = 'g',
        double i = 100,
        bool sim = false,
      }) => RunSets.signature(
        distanceM: d,
        target: Duration(seconds: t),
        profileName: p,
        intervalM: i,
        simulated: sim,
      );
      final base = sig();
      expect(sig(d: 200), isNot(base));
      expect(sig(t: 100), isNot(base));
      expect(sig(p: 'x'), isNot(base));
      expect(sig(i: 50), isNot(base));
      expect(sig(sim: true), isNot(base));
      expect(sig(), base);
    });
  });
}
