import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/course.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/race_tracker.dart';

void main() {
  const origin = LatLng(49.25, -123.10);
  final frame = LocalFrame(origin);
  final start = DateTime.utc(2026, 11, 22, 10);

  /// One fix per second for a boat moving north at a constant speed.
  List<GpsFix> constantSpeedFixes(
    double mps,
    int seconds, {
    double sideways = 0,
  }) {
    return [
      for (var s = 1; s <= seconds; s++)
        GpsFix(
          start.add(Duration(seconds: s)),
          frame.toLatLng(LocalPoint(sideways, mps * s)),
        ),
    ];
  }

  RaceTracker tracker(Duration target, {PaceProfile? profile}) {
    final plan = RacePlan(
      profile: profile ?? PaceProfile.even(),
      distanceM: 500,
      targetTime: target,
    );
    return RaceTracker(
      plan: plan,
      course: StraightCourse(origin),
      checkpoints: plan.checkpointsEvery(100),
      startTime: start,
    );
  }

  test('interpolates checkpoint times between 1Hz fixes', () {
    // 5.5 m/s → 100m at 18.18s, between the 18s and 19s fixes.
    final t = tracker(const Duration(seconds: 100));
    for (final f in constantSpeedFixes(5.5, 95)) {
      t.addFix(f);
    }
    expect(t.finished, isTrue);
    expect(t.results.map((r) => r.distanceM), [100, 200, 300, 400, 500]);
    for (final r in t.results) {
      final exact = r.distanceM / 5.5;
      expect(r.actual.inMicroseconds / 1e6, closeTo(exact, 0.01));
    }
  });

  test('on pace when faster than plan, behind when slower', () {
    final fast = tracker(const Duration(seconds: 100));
    for (final f in constantSpeedFixes(5.5, 95)) {
      fast.addFix(f);
    }
    expect(fast.results.every((r) => r.onPace), isTrue);
    expect(fast.results.last.delta.isNegative, isTrue);

    final slow = tracker(const Duration(seconds: 85));
    for (final f in constantSpeedFixes(5.5, 95)) {
      slow.addFix(f);
    }
    expect(slow.results.every((r) => !r.onPace), isTrue);
  });

  test('reports each checkpoint once, as it is crossed', () {
    final t = tracker(const Duration(seconds: 90));
    final perFix = [
      for (final f in constantSpeedFixes(5.5, 95)) t.addFix(f).length,
    ];
    expect(perFix.where((n) => n == 1).length, 5);
    expect(perFix.where((n) => n > 1), isEmpty);
  });

  test('a fast GPS gap can cross two checkpoints in one fix', () {
    final t = tracker(const Duration(seconds: 90));
    t.addFix(
      GpsFix(
        start.add(const Duration(seconds: 10)),
        frame.toLatLng(const LocalPoint(0, 50)),
      ),
    );
    final crossed = t.addFix(
      GpsFix(
        start.add(const Duration(seconds: 50)),
        frame.toLatLng(const LocalPoint(0, 250)),
      ),
    );
    expect(crossed.map((r) => r.distanceM), [100, 200]);
    expect(crossed[0].actual, const Duration(seconds: 20));
    expect(crossed[1].actual, const Duration(seconds: 40));
  });

  test('ignores fixes before the start and backwards jitter', () {
    final t = tracker(const Duration(seconds: 90));
    // Drifting forward during the countdown must not count.
    expect(
      t.addFix(
        GpsFix(
          start.subtract(const Duration(seconds: 1)),
          frame.toLatLng(const LocalPoint(0, 120)),
        ),
      ),
      isEmpty,
    );
    t.addFix(
      GpsFix(
        start.add(const Duration(seconds: 17)),
        frame.toLatLng(const LocalPoint(0, 95)),
      ),
    );
    // Jitter back to 93m, then on to 105m.
    t.addFix(
      GpsFix(
        start.add(const Duration(seconds: 18)),
        frame.toLatLng(const LocalPoint(0, 93)),
      ),
    );
    final crossed = t.addFix(
      GpsFix(
        start.add(const Duration(seconds: 19)),
        frame.toLatLng(const LocalPoint(0, 105)),
      ),
    );
    expect(crossed.single.distanceM, 100);
    // Interpolated from the furthest point (95m at 18s after the dip), not
    // from 93m.
    expect(crossed.single.actual.inMilliseconds, 18500);
  });

  test('records the actual profile for later analysis', () {
    final t = tracker(const Duration(seconds: 90));
    for (final f in constantSpeedFixes(5.5, 95, sideways: 3)) {
      t.addFix(f);
    }
    expect(t.samples.length, 95);
    expect(t.samples.first.elapsed, const Duration(seconds: 1));
    expect(t.samples.first.distanceM, closeTo(6.27, 0.01)); // √(5.5² + 3²)
  });

  test('margin: slightly behind still counts as on pace', () {
    const r = CheckpointResult(
      distanceM: 100,
      actual: Duration(milliseconds: 20250),
      expected: Duration(seconds: 20),
      margin: Duration(milliseconds: 300),
    );
    expect(r.onPace, isTrue);
    const r2 = CheckpointResult(
      distanceM: 100,
      actual: Duration(milliseconds: 20350),
      expected: Duration(seconds: 20),
      margin: Duration(milliseconds: 300),
    );
    expect(r2.onPace, isFalse);
    const noMargin = CheckpointResult(
      distanceM: 100,
      actual: Duration(milliseconds: 20050),
      expected: Duration(seconds: 20),
    );
    expect(noMargin.onPace, isFalse);
  });
}
