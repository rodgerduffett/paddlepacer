import 'geo.dart';

/// Turns GPS positions into distance covered along a race course.
///
/// Implementations are stateful (they may track progress to avoid jumping
/// to the wrong part of a twisting course), so use a fresh instance per run.
abstract class Course {
  /// Distance in metres along the course for [position].
  double distanceAlong(LatLng position);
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
/// To stay robust where the course doubles back near itself, it only
/// searches segments within [searchWindowM] of the last known progress.
class PolylineCourse implements Course {
  final List<LatLng> points;
  final double searchWindowM;

  final LocalFrame _frame;
  late final List<LocalPoint> _local;
  late final List<double> _cumulative; // distance at the start of each vertex
  double _progress = 0;

  PolylineCourse(this.points, {this.searchWindowM = 100})
      : _frame = LocalFrame(points.first) {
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
    for (var i = 0; i < _local.length - 1; i++) {
      final segStart = _cumulative[i], segEnd = _cumulative[i + 1];
      if (segEnd < _progress - searchWindowM ||
          segStart > _progress + searchWindowM) {
        continue;
      }
      final a = _local[i], b = _local[i + 1];
      final ab = b - a;
      final len2 = ab.dot(ab);
      var t = len2 == 0 ? 0.0 : (p - a).dot(ab) / len2;
      // Allow running past either end of the line (before the start, beyond
      // the finish) on the first and last segments only.
      final isFirst = i == 0, isLast = i == _local.length - 2;
      if (!isFirst && t < 0) t = 0;
      if (!isLast && t > 1) t = 1;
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
