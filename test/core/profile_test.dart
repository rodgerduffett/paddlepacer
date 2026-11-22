import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';

void main() {
  group('PaceProfile', () {
    test('even profile is linear', () {
      final p = PaceProfile.even();
      for (final d in [0.0, 0.1, 0.25, 0.5, 0.9, 1.0]) {
        expect(p.timeFractionAt(d), closeTo(d, 1e-12));
      }
    });

    test('passes through endpoints and key points', () {
      final p = PaceProfile.genericSprint();
      expect(p.timeFractionAt(0), 0);
      expect(p.timeFractionAt(1), closeTo(1, 1e-12));
      for (final k in p.keyPoints) {
        expect(p.timeFractionAt(k.distance), closeTo(k.time, 1e-12));
      }
    });

    test('clamps out-of-range distance', () {
      final p = PaceProfile.genericSprint();
      expect(p.timeFractionAt(-0.5), 0);
      expect(p.timeFractionAt(1.5), closeTo(1, 1e-12));
    });

    test('stays monotone even with extreme key points', () {
      final profiles = [
        PaceProfile.genericSprint(),
        // Very fast start, then crawl, then sprint: a nasty shape for
        // ordinary splines, which would overshoot and go backwards.
        PaceProfile('extreme', const [
          ProfilePoint(0.05, 0.01),
          ProfilePoint(0.1, 0.6),
          ProfilePoint(0.9, 0.62),
          ProfilePoint(0.95, 0.99),
        ]),
      ];
      for (final p in profiles) {
        var prev = -1.0;
        for (var i = 0; i <= 10000; i++) {
          final v = p.timeFractionAt(i / 10000);
          expect(
            v,
            greaterThanOrEqualTo(prev - 1e-12),
            reason: '${p.name} went backwards at ${i / 10000}',
          );
          prev = v;
        }
      }
    });

    test('rejects non-increasing key points', () {
      expect(
        () => PaceProfile('bad', const [
          ProfilePoint(0.5, 0.5),
          ProfilePoint(0.4, 0.6),
        ]),
        throwsArgumentError,
      );
      expect(
        () => PaceProfile('bad', const [ProfilePoint(0.5, 0)]),
        throwsArgumentError,
      );
    });

    test('withKeyPoint moves a handle and validates', () {
      final p = PaceProfile.genericSprint();
      final moved = p.withKeyPoint(0, const ProfilePoint(0.1, 0.13));
      expect(moved.timeFractionAt(0.1), closeTo(0.13, 1e-12));
      expect(p.timeFractionAt(0.1), closeTo(0.112, 1e-12)); // original intact
      expect(
        () => p.withKeyPoint(0, const ProfilePoint(0.1, 0.3)),
        throwsArgumentError,
      );
    });
  });

  group('RacePlan', () {
    final plan = RacePlan(
      profile: PaceProfile.genericSprint(),
      distanceM: 500,
      targetTime: const Duration(minutes: 1, seconds: 30),
    );

    test('scales profile to distance and target time', () {
      expect(plan.expectedTimeAt(0), Duration.zero);
      expect(plan.expectedTimeAt(500), const Duration(seconds: 90));
      // 0.202 of 90s at 100m.
      expect(plan.expectedTimeAt(100).inMilliseconds, 18180);
    });

    test('generic sprint splits look like a sprint', () {
      final cps = plan.checkpointsEvery(100);
      final splits = <double>[];
      var prev = Duration.zero;
      for (final cp in cps) {
        final t = plan.expectedTimeAt(cp);
        splits.add((t - prev).inMilliseconds / 1000);
        prev = t;
      }
      // Middle 100m is the fastest, final 100m slower than the middle.
      final fastest = splits.reduce(math.min);
      expect(splits[1], fastest);
      expect(splits.last, greaterThan(splits[2]));
    });

    test('checkpointsEvery includes the finish', () {
      expect(plan.checkpointsEvery(100), [100, 200, 300, 400, 500]);
      expect(plan.checkpointsEvery(150), [150, 300, 450, 500]);
      expect(plan.checkpointsEvery(500), [500]);
    });
  });
}
