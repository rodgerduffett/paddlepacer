import 'dart:math' as math;

import 'course.dart';
import 'geo.dart';

/// A long-event course made from a run, for courses that start and finish
/// at the same mark (a loop, or out and back round a turn buoy).
///
/// The start/finish mark is pinned once: by sitting still on it through
/// the countdown, as for any run. The recording run doesn't have to stop
/// on the mark at the end (hard in a boat after a big effort): it just
/// paddles on past, and the track is cut where it came closest to the mark
/// and closed back onto it. Later runs measure progress along this line,
/// so wandering off it adds nothing, and they finish back at the mark.
class SavedCourse {
  final String name;

  /// Event this course is for (5000, 10000). Progress along the line is
  /// stretched to this distance, so the finish is always the mark however
  /// long GPS measured the line.
  final double eventM;

  /// Start/finish mark first and last, simplified.
  final List<LatLng> points;
  final DateTime created;

  SavedCourse({
    required this.name,
    required this.eventM,
    required this.points,
    required this.created,
  }) {
    if (points.length < 3) {
      throw ArgumentError('A course needs at least three points');
    }
  }

  /// Length of the line as GPS measured it.
  late final double lengthM = _length(points);

  LatLng get mark => points.first;

  /// Progress along the course for a run of [eventM], in race metres.
  Course course() => _ScaledCourse(
    PolylineCourse(points, backWindowM: 25, aheadWindowM: 40),
    eventM / lengthM,
  );

  /// The point [raceM] race metres along the course (for practice runs).
  LatLng pointAt(double raceM) {
    var left = raceM * lengthM / eventM;
    if (left <= 0) return points.first;
    final frame = LocalFrame(points.first);
    for (var i = 1; i < points.length; i++) {
      final a = frame.toLocal(points[i - 1]), b = frame.toLocal(points[i]);
      final seg = (b - a).length;
      if (left <= seg || i == points.length - 1) {
        final t = seg == 0 ? 0.0 : left / seg;
        return frame.toLatLng(a + (b - a) * t);
      }
      left -= seg;
    }
    return points.last;
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'eventM': eventM,
    'created': created.toUtc().toIso8601String(),
    'points': [
      for (final p in points) [p.lat, p.lon],
    ],
  };

  static SavedCourse fromJson(Map<String, dynamic> j) => SavedCourse(
    name: j['name'] as String,
    eventM: (j['eventM'] as num).toDouble(),
    created: DateTime.parse(j['created'] as String),
    points: [
      for (final p in j['points'] as List<dynamic>)
        LatLng(
          ((p as List<dynamic>)[0] as num).toDouble(),
          (p[1] as num).toDouble(),
        ),
    ],
  );
}

/// Turning a run into a course: the result, or why it can't be one.
class CourseDraft {
  final List<LatLng>? points;

  /// Why this run can't be a course (null if it can).
  final String? error;

  /// Things to check before saving: the course can still be saved.
  final List<String> warnings;

  /// How close the run came back past the mark at the end.
  final double? closestReturnM;

  const CourseDraft._({
    this.points,
    this.error,
    this.warnings = const [],
    this.closestReturnM,
  });

  bool get ok => points != null;

  double get lengthM => _length(points!);

  /// Must come back within this distance of the mark to close the course.
  static const returnRadiusM = 40.0;

  /// Must get at least this far from the mark first (so the closing pass
  /// isn't just the start).
  static const minAwayM = 200.0;

  /// From a run: [mark] is its start point (pinned while still on the
  /// line), [track] its fixes from the start beep on, with their times.
  static CourseDraft fromRun({
    required LatLng mark,
    required List<(Duration, LatLng)> track,
    required double eventM,
    bool startWasMoving = false,
  }) {
    if (track.length < 10) {
      return const CourseDraft._(error: 'Too few GPS fixes in this run');
    }
    final away = [for (final (_, p) in track) haversineM(mark, p)];
    final furthest = away.indexOf(away.reduce(math.max));
    if (away[furthest] < minAwayM) {
      return const CourseDraft._(
        error: 'This run never went far from the start',
      );
    }
    // The last pass back near the mark, after the furthest point.
    var last = -1;
    for (var i = away.length - 1; i > furthest; i--) {
      if (away[i] <= returnRadiusM) {
        last = i;
        break;
      }
    }
    if (last < 0) {
      return CourseDraft._(
        error:
            'This run didn\'t come back within ${returnRadiusM.round()} m '
            'of the start, so it can\'t be a start-and-finish course',
      );
    }
    // Within that pass, the closest approach is where the run finished.
    var first = last;
    while (first - 1 > furthest && away[first - 1] <= returnRadiusM) {
      first--;
    }
    var finish = first;
    for (var i = first; i <= last; i++) {
      if (away[i] < away[finish]) finish = i;
    }

    final warnings = <String>[];
    if (startWasMoving) {
      warnings.add(
        'The boat wasn\'t still at the start, so the start/finish mark may '
        'be a few metres out',
      );
    }
    var gap = Duration.zero;
    for (var i = 1; i <= finish; i++) {
      final g = track[i].$1 - track[i - 1].$1;
      if (g > gap) gap = g;
    }
    if (gap > const Duration(seconds: 5)) {
      warnings.add(
        'GPS dropped out for ${gap.inSeconds} s: the course may cut a '
        'corner there',
      );
    }

    final frame = LocalFrame(mark);
    final local = [
      const LocalPoint(0, 0),
      for (var i = 0; i <= finish; i++) frame.toLocal(track[i].$2),
      const LocalPoint(0, 0),
    ];
    final smooth = _simplify(_smooth(local), 2.0);
    final points = [for (final p in smooth) frame.toLatLng(p)];
    final draft = CourseDraft._(
      points: points,
      warnings: warnings,
      closestReturnM: away[finish],
    );
    final off = (draft.lengthM - eventM) / eventM * 100;
    if (off.abs() > 3) {
      warnings.add(
        'Measures ${(draft.lengthM / 1000).toStringAsFixed(2)} km, '
        '${off.abs().toStringAsFixed(0)}% ${off > 0 ? 'over' : 'under'} '
        '${(eventM / 1000).round()} km. Pacing is stretched to finish at '
        'the mark either way',
      );
    }
    return draft;
  }
}

/// Wraps a course, scaling its distances.
class _ScaledCourse implements Course {
  final Course inner;
  final double scale;

  _ScaledCourse(this.inner, this.scale);

  @override
  double distanceAlong(LatLng position) =>
      inner.distanceAlong(position) * scale;
}

double _length(List<LatLng> pts) {
  var d = 0.0;
  for (var i = 1; i < pts.length; i++) {
    d += haversineM(pts[i - 1], pts[i]);
  }
  return d;
}

/// Centred moving average over five fixes, removing stroke-scale weaving
/// and GPS jitter. The ends (the mark) stay put.
List<LocalPoint> _smooth(List<LocalPoint> p) {
  const half = 2;
  return [
    for (var i = 0; i < p.length; i++)
      if (i == 0 || i == p.length - 1)
        p[i]
      else
        () {
          final lo = math.max(1, i - half);
          final hi = math.min(p.length - 2, i + half);
          var x = 0.0, y = 0.0;
          for (var k = lo; k <= hi; k++) {
            x += p[k].x;
            y += p[k].y;
          }
          final n = hi - lo + 1;
          return LocalPoint(x / n, y / n);
        }(),
  ];
}

/// Douglas–Peucker: drops points within [tolerance] metres of the line
/// through their neighbours.
List<LocalPoint> _simplify(List<LocalPoint> p, double tolerance) {
  if (p.length < 3) return p;
  final keep = List.filled(p.length, false)
    ..[0] = true
    ..[p.length - 1] = true;
  final stack = <(int, int)>[(0, p.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    var worst = -1.0, at = -1;
    for (var i = a + 1; i < b; i++) {
      final d = _offLine(p[i], p[a], p[b]);
      if (d > worst) {
        worst = d;
        at = i;
      }
    }
    if (at >= 0 && worst > tolerance) {
      keep[at] = true;
      stack
        ..add((a, at))
        ..add((at, b));
    }
  }
  return [
    for (var i = 0; i < p.length; i++)
      if (keep[i]) p[i],
  ];
}

double _offLine(LocalPoint p, LocalPoint a, LocalPoint b) {
  final ab = b - a;
  final len2 = ab.dot(ab);
  if (len2 == 0) return (p - a).length;
  final t = ((p - a).dot(ab) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).length;
}
