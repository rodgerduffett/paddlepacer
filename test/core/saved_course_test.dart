import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/saved_course.dart';

void main() {
  const mark = LatLng(-34.4363, 19.4462);
  final frame = LocalFrame(mark);
  LatLng at(double east, double north) =>
      frame.toLatLng(LocalPoint(east, north));

  /// A track at 4 m/s through [legs] (local points), one fix a second,
  /// with a little sideways weave.
  List<(Duration, LatLng)> paddle(List<LocalPoint> legs, {double weave = 1}) {
    final out = <(Duration, LatLng)>[];
    var t = 0;
    for (var i = 1; i < legs.length; i++) {
      final a = legs[i - 1], b = legs[i];
      final len = (b - a).length;
      final side = LocalPoint(-(b - a).y / len, (b - a).x / len);
      for (var d = 0.0; d < len; d += 4) {
        final w = weave * ((t % 6) < 3 ? 1 : -1);
        out.add((
          Duration(seconds: t++),
          frame.toLatLng(a + (b - a) * (d / len) + side * w),
        ));
      }
    }
    return out;
  }

  test('out and back: closes at the mark, about the right length', () {
    // 2500 m north round a buoy and back, carrying on 30 m past the mark.
    final track = paddle(const [
      LocalPoint(0, 0),
      LocalPoint(0, 2500),
      LocalPoint(6, 2500),
      LocalPoint(6, -30),
    ]);
    final d = CourseDraft.fromRun(mark: mark, track: track, eventM: 5000);
    expect(d.ok, isTrue, reason: d.error);
    expect(d.points!.first, mark);
    expect(d.points!.last, mark);
    expect(d.lengthM, closeTo(5012, 25));
    expect(d.closestReturnM, lessThan(10));
    expect(d.warnings, isEmpty);
    expect(d.points!.length, lessThan(track.length ~/ 5)); // simplified
  });

  test('a loop with a lap through the mark closes at the end, not '
      'half way', () {
    // Two laps of a 1250 m square loop = 2500 m... as a 5 km course
    // that's 50% short, so it also warns.
    const lap = [
      LocalPoint(0, 0),
      LocalPoint(0, 312.5),
      LocalPoint(312.5, 312.5),
      LocalPoint(312.5, 0),
      LocalPoint(0, 0),
    ];
    final track = paddle([...lap, ...lap.skip(1), const LocalPoint(-30, 0)]);
    final d = CourseDraft.fromRun(mark: mark, track: track, eventM: 5000);
    expect(d.ok, isTrue, reason: d.error);
    expect(d.lengthM, closeTo(2500, 40));
    expect(d.warnings.single, contains('under'));
  });

  test("can't be a course: never came back, or never left", () {
    final away = paddle(const [LocalPoint(0, 0), LocalPoint(0, 3000)]);
    expect(
      CourseDraft.fromRun(mark: mark, track: away, eventM: 5000).error,
      contains("didn't come back"),
    );
    final idle = paddle(const [LocalPoint(0, 0), LocalPoint(0, 100)]);
    expect(
      CourseDraft.fromRun(mark: mark, track: idle, eventM: 5000).error,
      contains('never went far'),
    );
  });

  test('a moving start and a GPS dropout are flagged', () {
    final track = paddle(const [
      LocalPoint(0, 0),
      LocalPoint(0, 2500),
      LocalPoint(6, 2500),
      LocalPoint(6, -30),
    ]);
    track.removeRange(100, 110); // 10 s with no fixes
    final d = CourseDraft.fromRun(
      mark: mark,
      track: track,
      eventM: 5000,
      startWasMoving: true,
    );
    expect(d.ok, isTrue);
    expect(d.warnings, hasLength(2));
  });

  group('racing on a course', () {
    final course = SavedCourse(
      name: 'Out and back',
      eventM: 5000,
      created: DateTime(2026, 11, 26),
      points: [at(0, 0), at(0, 2490), at(6, 2500), at(6, 10), at(0, 0)],
    );

    test('wandering off the line adds nothing; finishes back at the mark', () {
      final c = course.course();
      // Out 20 m off the line on the way up.
      var d = 0.0;
      for (var n = 0; n <= 2400; n += 4) {
        d = c.distanceAlong(at(20, n.toDouble()));
      }
      final scale = 5000 / course.lengthM;
      expect(d, closeTo(2400 * scale, 1));
      // Back onto the line, round the buoy and back to the mark.
      for (var n = 2400; n <= 2496; n += 4) {
        c.distanceAlong(at(0, n.toDouble()));
      }
      c.distanceAlong(at(3, 2500));
      for (var n = 2496; n >= 0; n -= 4) {
        d = c.distanceAlong(at(6, n.toDouble()));
      }
      expect(d, closeTo(5000, 15));
      expect(c.distanceAlong(at(6, -8)), greaterThan(5000)); // past the mark
    });

    test('points along it, and survives JSON', () {
      expect(haversineM(course.pointAt(0), course.mark), lessThan(0.01));
      expect(haversineM(course.pointAt(5000), course.mark), lessThan(0.01));
      final back = SavedCourse.fromJson(course.toJson());
      expect(back.name, course.name);
      expect(back.lengthM, closeTo(course.lengthM, 0.01));
    });
  });
}
