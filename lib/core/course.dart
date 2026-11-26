import 'geo.dart';

/// Turns GPS positions into distance covered along a race course.
///
/// Implementations are stateful (they may track progress to avoid jumping
/// to the wrong part of a twisting course), so use a fresh instance per run.
abstract class Course {
  /// Distance in metres along the course for [position].
  double distanceAlong(LatLng position);
}

/// Events this long (5 km, 10 km) are paddled along a river, round a
/// lake or up and back, so distance is measured along the path paddled
/// ([OdometerCourse]) rather than straight from the start.
const pathCourseFromM = 2000.0;

bool isPathCourse(double distanceM) => distanceM >= pathCourseFromM;

/// The course to use for an event of [distanceM] starting at [start].
Course courseFor(double distanceM, LatLng start) =>
    isPathCourse(distanceM) ? OdometerCourse(start) : StraightCourse(start);

/// Distance along the path actually paddled, wherever it goes: like a
/// bike computer. For long events on rivers and lakes.
///
/// GPS positions wobble by a metre or two even when still, and summing
/// every small wobble would add phantom distance. So distance is only
/// banked once the boat is at least [minStepM] from the last banked point
/// (straight-line chords, which on any real bend lose a negligible amount);
/// in between, the distance from that point is added provisionally, so
/// progress stays smooth for timing checkpoints.
class OdometerCourse implements Course {
  final double minStepM;
  LatLng _anchor;
  double _banked = 0;

  OdometerCourse(LatLng start, {this.minStepM = 5}) : _anchor = start;

  @override
  double distanceAlong(LatLng position) {
    final d = haversineM(_anchor, position);
    if (d >= minStepM) {
      _banked += d;
      _anchor = position;
      return _banked;
    }
    return _banked + d;
  }
}

/// A straight course measured as straight-line distance from the start.
///
/// No heading is needed: sideways GPS error only enters as a second-order
/// term (4m sideways at 100m adds 8cm), so this is robust for sprint lanes.
class StraightCourse implements Course {
  final LatLng start;

  StraightCourse(this.start);

  @override
  double distanceAlong(LatLng position) => haversineM(start, position);
}

/// A course defined by a polyline, e.g. a recorded run along a practice
/// stretch with river bends or kinks around obstacles. Positions are
/// projected onto the line and the distance to that projected point is
/// measured along the line.
///
/// To stay robust where the course doubles back near itself (an out-and-
/// back's return leg a few metres from the outbound one), each position may
/// only match the part of the line from [backWindowM] behind to
/// [aheadWindowM] ahead of the last progress. A match outside that is
/// clamped to its edge, so after a GPS dropout progress catches up over a
/// few fixes rather than jumping to another leg.
class PolylineCourse implements Course {
  final List<LatLng> points;
  final double backWindowM;
  final double aheadWindowM;

  final LocalFrame _frame;
  late final List<LocalPoint> _local;
  late final List<double> _cumulative; // distance at the start of each vertex
  double _progress = 0;

  PolylineCourse(
    this.points, {
    double searchWindowM = 100,
    double? backWindowM,
    double? aheadWindowM,
  }) : backWindowM = backWindowM ?? searchWindowM,
       aheadWindowM = aheadWindowM ?? searchWindowM,
       _frame = LocalFrame(points.first) {
    if (points.length < 2) {
      throw ArgumentError('A polyline course needs at least two points');
    }
    _local = [for (final p in points) _frame.toLocal(p)];
    _cumulative = [0];
    for (var i = 1; i < _local.length; i++) {
      _cumulative.add(_cumulative.last + (_local[i] - _local[i - 1]).length);
    }
  }

  /// A straight course from [start] to [finish], measured by projection.
  factory PolylineCourse.line(LatLng start, LatLng finish) =>
      PolylineCourse([start, finish]);

  double get lengthM => _cumulative.last;

  @override
  double distanceAlong(LatLng position) {
    final p = _frame.toLocal(position);
    var bestDist2 = double.infinity;
    var bestAlong = _progress;
    final lo = _progress - backWindowM, hi = _progress + aheadWindowM;
    for (var i = 0; i < _local.length - 1; i++) {
      final segStart = _cumulative[i], segEnd = _cumulative[i + 1];
      final isFirst = i == 0, isLast = i == _local.length - 2;
      // Skip segments wholly outside the window (the ends of the line
      // extend past it on the first and last segments).
      if ((segEnd < lo && !isLast) || (segStart > hi && !isFirst)) continue;
      final a = _local[i], b = _local[i + 1];
      final ab = b - a;
      final len2 = ab.dot(ab);
      final segLen = segEnd - segStart;
      var t = len2 == 0 ? 0.0 : (p - a).dot(ab) / len2;
      // Allow running past either end of the line (before the start, beyond
      // the finish) on the first and last segments only.
      if (!isFirst && t < 0) t = 0;
      if (!isLast && t > 1) t = 1;
      // Keep the match inside the window.
      if (segLen > 0) {
        final tLo = (lo - segStart) / segLen, tHi = (hi - segStart) / segLen;
        if (t < tLo) t = tLo;
        if (t > tHi) t = tHi;
      }
      final proj = a + ab * t;
      final d2 = (p - proj).dot(p - proj);
      if (d2 < bestDist2) {
        bestDist2 = d2;
        bestAlong = segStart + t * (segEnd - segStart);
      }
    }
    _progress = bestAlong;
    return bestAlong;
  }
}
