import 'course.dart';
import 'distance_filter.dart';
import 'geo.dart';
import 'profile.dart';

/// Outcome at one checkpoint.
class CheckpointResult {
  final double distanceM;
  final Duration actual;
  final Duration expected;

  /// How far behind plan still counts as on pace, so GPS wobble of a few
  /// tenths does not flip the tone.
  final Duration margin;

  const CheckpointResult({
    required this.distanceM,
    required this.actual,
    required this.expected,
    this.margin = Duration.zero,
  });

  /// Positive = behind plan, negative = ahead.
  Duration get delta => actual - expected;

  /// Ahead, on pace, or behind by no more than [margin] → chime. Further
  /// behind → warning beeps.
  bool get onPace => actual <= expected + margin;

  @override
  String toString() =>
      'CheckpointResult(${distanceM}m actual=$actual expected=$expected)';
}

/// One sample of the athlete's actual distance/time profile, kept so a run
/// can be saved and analysed afterwards.
class TrackSample {
  final Duration elapsed;

  /// Distance along the course from this fix's position alone.
  final double rawDistanceM;

  /// Best estimate of distance (filtered, if a filter is in use).
  final double distanceM;
  final LatLng position;
  final double? accuracyM;
  final double? speedMps;

  const TrackSample(
    this.elapsed,
    this.rawDistanceM,
    this.distanceM,
    this.position, {
    this.accuracyM,
    this.speedMps,
  });
}

/// Follows a race from the start beep: feed it GPS fixes and it reports each
/// checkpoint as it is crossed.
///
/// The crossing time is interpolated between the fixes either side of the
/// checkpoint, so results are finer than the ~1s GPS update interval.
///
/// With a [filter], distances are smoothed by fusing GPS speed; without
/// one, each fix's raw position is used directly.
class RaceTracker {
  final RacePlan plan;
  final Course course;
  final List<double> checkpoints;
  final DateTime startTime;
  final DistanceFilter? filter;

  /// See [CheckpointResult.margin].
  final Duration margin;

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
    this.filter,
    this.margin = Duration.zero,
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
    var estimate = raw;
    final f = filter;
    if (f != null) {
      f.update(
        elapsed.inMicroseconds / 1e6,
        raw,
        positionAccuracyM: fix.accuracyM,
        measuredSpeed: fix.speedMps,
        speedAccuracyMps: fix.speedAccuracyMps,
      );
      estimate = f.distance;
    }
    samples.add(
      TrackSample(
        elapsed,
        raw,
        estimate,
        fix.position,
        accuracyM: fix.accuracyM,
        speedMps: fix.speedMps,
      ),
    );

    // GPS jitter can make distance dip briefly; progress only moves forward.
    final distance = estimate > _lastDistance ? estimate : _lastDistance;

    final crossed = <CheckpointResult>[];
    while (_next < checkpoints.length && distance >= checkpoints[_next]) {
      final cp = checkpoints[_next];
      final span = distance - _lastDistance;
      final frac = span <= 0 ? 1.0 : (cp - _lastDistance) / span;
      final t0 = _lastElapsed.inMicroseconds;
      final t1 = elapsed.inMicroseconds;
      final actual = Duration(microseconds: (t0 + frac * (t1 - t0)).round());
      final result = CheckpointResult(
        distanceM: cp,
        actual: actual,
        expected: plan.expectedTimeAt(cp),
        margin: margin,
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
