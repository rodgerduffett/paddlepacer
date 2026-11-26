import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/course.dart';
import 'package:pacemaker/core/geo.dart';

void main() {
  // Somewhere on a lake; any mid-latitude origin will do.
  const origin = LatLng(49.25, -123.10);
  final frame = LocalFrame(origin);
  LatLng at(double east, double north) =>
      frame.toLatLng(LocalPoint(east, north));

  group('geo', () {
    test('local frame round-trips and matches haversine', () {
      final p = at(300, 400);
      final back = frame.toLocal(p);
      expect(back.x, closeTo(300, 1e-6));
      expect(back.y, closeTo(400, 1e-6));
      expect(haversineM(origin, p), closeTo(500, 0.05));
    });

    test('meanPosition averages', () {
      final m = meanPosition([at(-2, 0), at(2, 0), at(0, 3), at(0, -3)]);
      expect(haversineM(m, origin), lessThan(0.01));
    });
  });

  group('StraightCourse', () {
    test('measures distance from start in any direction', () {
      final c = StraightCourse(origin);
      final heading = 37 * math.pi / 180;
      final p = at(250 * math.sin(heading), 250 * math.cos(heading));
      expect(c.distanceAlong(p), closeTo(250, 0.05));
    });

    test('sideways error barely matters', () {
      final c = StraightCourse(origin);
      // 4m off the lane centre at 100m.
      expect(c.distanceAlong(at(4, 100)), closeTo(100.08, 0.01));
    });
  });

  group('PolylineCourse', () {
    test('straight line projects sideways error away', () {
      final c = PolylineCourse.line(origin, at(0, 500));
      expect(c.lengthM, closeTo(500, 0.01));
      expect(c.distanceAlong(at(5, 100)), closeTo(100, 0.01));
      expect(c.distanceAlong(at(-5, 200)), closeTo(200, 0.01));
    });

    test('allows positions before start and past finish', () {
      final c = PolylineCourse.line(origin, at(0, 500));
      // Paddled up to and past the finish, a fix every few metres.
      for (var n = 0; n < 510; n += 5) {
        c.distanceAlong(at(0, n.toDouble()));
      }
      expect(c.distanceAlong(at(0, 510)), closeTo(510, 0.01));
      final c2 = PolylineCourse.line(origin, at(0, 500));
      expect(c2.distanceAlong(at(0, -3)), closeTo(-3, 0.01));
    });

    test('follows a kinked course', () {
      // 200m north, dog-leg 100m east, then 200m north again.
      final c = PolylineCourse([
        origin,
        at(0, 200),
        at(100, 200),
        at(100, 400),
      ]);
      expect(c.lengthM, closeTo(500, 0.01));
      // Paddled along it, a fix every few metres, a little off the line.
      final track = [
        for (var n = 0; n <= 150; n += 5) at(1, n.toDouble()),
        for (var e = 0; e <= 50; e += 5) at(e.toDouble(), 202),
        for (var e = 54; e <= 98; e += 4) at(e.toDouble(), 202),
        for (var n = 205; n <= 350; n += 5) at(98, n.toDouble()),
      ];
      final seen = <double>[];
      for (final p in track) {
        final d = c.distanceAlong(p);
        if (p == at(1, 150) || p == at(50, 202) || p == at(98, 350)) {
          seen.add(d);
        }
      }
      expect(seen[0], closeTo(150, 0.01));
      expect(seen[1], closeTo(250, 0.01));
      expect(seen[2], closeTo(450, 0.01));
    });

    test('does not jump to a nearby later section of the course', () {
      // Out 300m north and back down a parallel lane 10m away.
      final c = PolylineCourse([
        origin,
        at(0, 300),
        at(10, 300),
        at(10, 0),
      ], searchWindowM: 100);
      // At 50m on the outbound leg, slightly toward the return leg. The
      // return leg at this spot is ~560m along: it must not be chosen.
      expect(c.distanceAlong(at(4, 50)), closeTo(50, 0.01));
      expect(c.distanceAlong(at(6, 120)), closeTo(120, 0.01));
    });
  });

  group('OdometerCourse', () {
    test('sums the legs of a path with a turn', () {
      final c = OdometerCourse(at(0, 0));
      for (var n = 1; n <= 100; n++) {
        c.distanceAlong(at(0, n * 4.0)); // 400 m north
      }
      double d = 0;
      for (var e = 1; e <= 75; e++) {
        d = c.distanceAlong(at(e * 4.0, 400)); // then 300 m east
      }
      expect(d, closeTo(700, 0.5)); // straight-line distance would be 500
    });

    test('progress is smooth between banked steps', () {
      final c = OdometerCourse(at(0, 0));
      expect(c.distanceAlong(at(0, 2)), closeTo(2, 0.01));
      expect(c.distanceAlong(at(0, 4)), closeTo(4, 0.01));
      expect(c.distanceAlong(at(0, 6)), closeTo(6, 0.01));
      expect(c.distanceAlong(at(0, 8)), closeTo(8, 0.01));
    });

    test('GPS wobble while sitting still adds next to nothing', () {
      final c = OdometerCourse(at(0, 0));
      final rng = math.Random(3);
      var d = 0.0;
      for (var i = 0; i < 600; i++) {
        // Ten minutes of ±1.5 m wobble around one spot.
        d = c.distanceAlong(
          at((rng.nextDouble() - 0.5) * 3, (rng.nextDouble() - 0.5) * 3),
        );
      }
      expect(d, lessThan(5));
    });

    test('courseFor: straight for sprints, path for 5 km and up', () {
      expect(courseFor(1000, at(0, 0)), isA<StraightCourse>());
      expect(courseFor(5000, at(0, 0)), isA<OdometerCourse>());
      expect(courseFor(10000, at(0, 0)), isA<OdometerCourse>());
    });
  });
}
