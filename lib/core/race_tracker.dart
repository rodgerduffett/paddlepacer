import 'course.dart';
import 'geo.dart';
import 'profile.dart';

/// Outcome at one checkpoint.
class CheckpointResult {
  final double distanceM;
  final Duration actual;
  final Duration expected;

  const CheckpointResult({
    required this.distanceM,
    required this.actual,
    required this.expected,
  });

  /// Positive = behind plan, negative = ahead.
  Duration get delta => actual - expected;

  /// Ahead or on pace → chime. Behind → warning beeps.
  bool get onPace => actual <= expected;

  @override
  String toString() =>
      'CheckpointResult(${distanceM}m actual=$actual expected=$expected)';
}

/// One sample of the athlete's actual distance/time profile, kept so a run
/// can be saved and analysed afterwards.
class TrackSample {
  final Duration elapsed;
  final double distanceM;
  final LatLng position;
  final double? accuracyM;

  const TrackSample(this.elapsed, this.distanceM, this.position,
      {this.accuracyM});
}

/// Follows a race from the start beep: feed it GPS fixes and it reports each
/// checkpoint as it is crossed.
///
/// The crossing time is interpolated between the fixes either side of the
/// checkpoint, so results are finer than the ~1s GPS update interval.
class RaceTracker {
  final RacePlan plan;
  final Course course;
  final List<double> checkpoints;
  final DateTime startTime;

  final List<CheckpointResult> results = [];
  final List<TrackSample> samples = [];

  Duration _lastElapsed = Duration.zero;
  double _lastDistance = 0;
  int _next = 0;

  RaceTracker({
    required this.plan,
    required this.course,
    required this.checkpoints,
    required this.startTime,
  }) {
    for (var i = 1; i < checkpoints.length; i++) {
      if (checkpoints[i] <= checkpoints[i - 1]) {
        throw ArgumentError('Checkpoints must be strictly increasing');
      }
    }
  }

  bool get finished => _next >= checkpoints.length;

  /// Furthest distance reached so far, in metres.
  double get distanceM => _lastDistance;

  /// Processes a fix and returns any checkpoints crossed since the last one
  /// (usually zero or one). Fixes from before the start are ignored.
  List<CheckpointResult> addFix(GpsFix fix) {
    final elapsed = fix.time.difference(startTime);
    if (elapsed <= Duration.zero || elapsed <= _lastElapsed) return const [];

    final raw = course.distanceAlong(fix.position);
    samples.add(
        TrackSample(elapsed, raw, fix.position, accuracyM: fix.accuracyM));

    // GPS jitter can make distance dip briefly; progress only moves forward.
    final distance = raw > _lastDistance ? raw : _lastDistance;

    final crossed = <CheckpointResult>[];
    while (_next < checkpoints.length && distance >= checkpoints[_next]) {
      final cp = checkpoints[_next];
      final span = distance - _lastDistance;
      final f = span <= 0 ? 1.0 : (cp - _lastDistance) / span;
      final t0 = _lastElapsed.inMicroseconds;
      final t1 = elapsed.inMicroseconds;
      final actual = Duration(microseconds: (t0 + f * (t1 - t0)).round());
      final result = CheckpointResult(
        distanceM: cp,
        actual: actual,
        expected: plan.expectedTimeAt(cp),
      );
      results.add(result);
      crossed.add(result);
      _next++;
    }

    _lastElapsed = elapsed;
    _lastDistance = distance;
    return crossed;
  }
}
