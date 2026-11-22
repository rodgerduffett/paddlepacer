import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/section_profile.dart';

void main() {
  test('even sections give an even profile', () {
    final p = SectionProfile.even().toPaceProfile('e');
    for (final d in [0.0, 0.15, 0.5, 0.9, 1.0]) {
      expect(p.timeFractionAt(d), closeTo(d, 1e-9));
    }
  });

  test('speeds are normalised so total time is unchanged', () {
    final s = SectionProfile(SectionProfile.defaultBoundaries, [
      2,
      2,
      2,
      2,
      2,
      2,
    ]);
    expect(s.speeds, everyElement(closeTo(1, 1e-12)));
    final t = s.timeFractions.reduce((a, b) => a + b);
    expect(t, closeTo(1, 1e-12));
  });

  test('round-trips the generic sprint profile', () {
    final g = PaceProfile.genericSprint();
    final back = SectionProfile.fromPaceProfile(g).toPaceProfile('g');
    for (final k in g.keyPoints) {
      expect(back.timeFractionAt(k.distance), closeTo(k.time, 1e-9));
    }
  });

  test('generic sprint has a slow start and a fade', () {
    final s = SectionProfile.fromPaceProfile(PaceProfile.genericSprint());
    expect(s.speeds.first, lessThan(1)); // standing start
    expect(s.speeds[1], greaterThan(1)); // fastest early
    expect(s.speeds.last, lessThan(s.speeds[2])); // fade
  });

  test('speeding up one section slows the others to keep the target', () {
    final s = SectionProfile.even().withSpeed(5, 1.2);
    expect(s.speeds[5], greaterThan(1.1));
    for (var i = 0; i < 5; i++) {
      expect(s.speeds[i], lessThan(1));
    }
    expect(s.timeFractions.reduce((a, b) => a + b), closeTo(1, 1e-12));
    // Finish section really is faster in the resulting pace profile.
    final p = s.toPaceProfile('x');
    final finishTime = 1 - p.timeFractionAt(0.8);
    expect(finishTime, lessThan(0.2));
  });

  test('boundaries are fine at the start and coarse later', () {
    List<int> metres(double d) => [
      for (final f in SectionProfile.boundariesFor(d)) (f * d).round(),
    ];
    expect(metres(100), [0, 10, 25, 50, 75, 100]);
    expect(metres(200), [0, 10, 25, 50, 100, 150, 200]);
    expect(metres(500), [0, 10, 25, 50, 100, 225, 375, 500]);
    expect(metres(1000), [0, 10, 25, 50, 100, 250, 500, 750, 875, 1000]);
  });

  test('generic sprint per distance: slow start, peak, gentle decline', () {
    for (final d in [100.0, 200.0, 500.0, 1000.0]) {
      final s = SectionProfile.genericSprint(d);
      final v = s.speeds;
      expect(v.first, lessThan(0.7), reason: '$d start');
      final peak = v.indexOf(v.reduce((a, b) => a > b ? a : b));
      expect(peak, inInclusiveRange(2, 3), reason: '$d peak');
      for (var i = peak + 1; i < v.length; i++) {
        expect(v[i], lessThanOrEqualTo(v[i - 1]), reason: '$d decline');
      }
      // Usable as a pace profile, and monotone.
      final p = s.toPaceProfile('g', distanceM: d);
      var prev = 0.0;
      for (var k = 1; k <= 1000; k++) {
        final t = p.timeFractionAt(k / 1000);
        expect(t, greaterThanOrEqualTo(prev));
        prev = t;
      }
    }
  });

  test('rejects bad input', () {
    expect(() => SectionProfile([0, 0.5], [1]), throwsArgumentError);
    expect(() => SectionProfile([0, 1], [1, 1]), throwsArgumentError);
    expect(() => SectionProfile([0, 1], [0]), throwsArgumentError);
  });

  group('fromSplits', () {
    test('matches the split times and keeps the race time as target', () {
      final (p, finish) = SectionProfile.fromSplits(500, const [
        (250.0, Duration(milliseconds: 52300)),
        (500.0, Duration(milliseconds: 107800)),
      ], name: 'WC final');
      expect(finish, const Duration(milliseconds: 107800));
      expect(p.targetTime, finish);
      expect(p.distanceM, 500);
      // At the 250 m split the profile has used 52.3 of 107.8 s.
      expect(p.timeFractionAt(0.5), closeTo(52.3 / 107.8, 0.002));
      // The start is a standing start, not even pace.
      final s = SectionProfile.fromPaceProfile(
        p,
        SectionProfile.boundariesFor(500),
      );
      expect(s.speeds.first, lessThan(0.7));
      // Second half slower than first (52.3 vs 55.5 s) shows in the shape.
      expect(s.speeds.last, lessThan(s.speeds[3]));
    });

    test('rejects bad splits', () {
      expect(
        () => SectionProfile.fromSplits(500, const [
          (250.0, Duration(seconds: 50)),
        ], name: 'x'),
        throwsArgumentError,
      );
      expect(
        () => SectionProfile.fromSplits(500, const [
          (250.0, Duration(seconds: 60)),
          (500.0, Duration(seconds: 55)),
        ], name: 'x'),
        throwsArgumentError,
      );
    });
  });
}
