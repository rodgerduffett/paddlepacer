import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/distance_filter.dart';

void main() {
  test('tracks constant speed exactly with clean measurements', () {
    final f = DistanceFilter();
    for (var t = 1; t <= 60; t++) {
      f.update(t.toDouble(), 4.5 * t, measuredSpeed: 4.5);
    }
    expect(f.distance, closeTo(270, 0.5));
    expect(f.speed, closeTo(4.5, 0.05));
  });

  test('converges without speed measurements', () {
    final f = DistanceFilter();
    for (var t = 1; t <= 60; t++) {
      f.update(t.toDouble(), 4.5 * t);
    }
    expect(f.distance, closeTo(270, 1.0));
    expect(f.speed, closeTo(4.5, 0.1));
  });

  test('accurate speed smooths noisy positions', () {
    final rng = math.Random(7);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - rng.nextDouble())) *
        math.cos(2 * math.pi * rng.nextDouble());
    var rawErr2 = 0.0, filtErr2 = 0.0;
    final f = DistanceFilter();
    for (var t = 1; t <= 100; t++) {
      final truth = 4.5 * t;
      final measured = truth + 3 * gauss();
      f.update(
        t.toDouble(),
        measured,
        positionAccuracyM: 4.2,
        measuredSpeed: 4.5 + 0.1 * gauss(),
        speedAccuracyMps: 0.1,
      );
      if (t > 10) {
        rawErr2 += math.pow(measured - truth, 2);
        filtErr2 += math.pow(f.distance - truth, 2);
      }
    }
    expect(math.sqrt(filtErr2 / 90), lessThan(0.5 * math.sqrt(rawErr2 / 90)));
  });

  test('uncertainty grows between fixes and shrinks with them', () {
    final f = DistanceFilter();
    f.update(1, 4.5, measuredSpeed: 4.5);
    final after1 = f.distanceSigma;
    f.update(10, 45); // long gap, position only
    expect(f.distanceSigma, lessThan(10));
    expect(after1, greaterThan(0));
  });
}
