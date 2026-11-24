import 'dart:math' as math;

/// A key point on a pace profile: at [distance] (fraction of the race
/// distance, 0..1) the athlete should have used [time] (fraction of the
/// total target time, 0..1).
class ProfilePoint {
  final double distance;
  final double time;

  const ProfilePoint(this.distance, this.time);

  @override
  String toString() => 'ProfilePoint($distance, $time)';
}

/// A normalised distance-vs-time shape, independent of event length and
/// target time.
///
/// It is defined by a few interior key points (the slider handles of a
/// future editor). The curve through them always passes through (0, 0) and
/// (1, 1) and uses monotone cubic (Fritsch–Carlson) interpolation, so it
/// can never make time run backwards however the points are dragged.
class PaceProfile {
  final String name;

  /// Event distance this profile was made for, or null if it applies to any
  /// distance (e.g. even pace).
  final double? distanceM;

  /// Target time this profile was made for (e.g. a coach's "hit 1:45").
  /// Picking the profile fills in the target, which stays editable.
  final Duration? targetTime;

  /// Who made it, if it came from someone else.
  final String? author;

  /// Message that came with it ("focus on the last 200 m").
  final String? note;

  /// [kindPlan] (a coach's session plan) or [kindChallenge] (a time to
  /// beat), or null for the athlete's own profiles.
  final String? kind;

  static const kindPlan = 'plan';
  static const kindChallenge = 'challenge';

  /// Stored group for the picker when it can't be worked out otherwise
  /// (e.g. [categoryRaceTarget] for a profile made from race splits), or
  /// null.
  final String? category;

  static const categoryRaceTarget = 'race';

  /// Interior key points, strictly increasing in both distance and time,
  /// with every coordinate strictly between 0 and 1.
  final List<ProfilePoint> keyPoints;

  late final List<ProfilePoint> _nodes;
  late final List<double> _tangents;

  PaceProfile(
    this.name,
    List<ProfilePoint> keyPoints, {
    this.distanceM,
    this.targetTime,
    this.author,
    this.note,
    this.kind,
    this.category,
  }) : keyPoints = List.unmodifiable(keyPoints) {
    _nodes = [const ProfilePoint(0, 0), ...keyPoints, const ProfilePoint(1, 1)];
    for (var i = 1; i < _nodes.length; i++) {
      final a = _nodes[i - 1], b = _nodes[i];
      if (!(b.distance > a.distance) || !(b.time > a.time)) {
        throw ArgumentError(
          'Profile key points must strictly increase in distance and time '
          '(got $a then $b)',
        );
      }
    }
    // Prefer a natural cubic spline: its speed curve is smooth through the
    // key points (no cusps). If that would ever make time stand still or
    // run backwards (extreme profiles), fall back to the Fritsch–Carlson
    // monotone tangents, which always keep time moving forward.
    final spline = _naturalSplineTangents(_nodes);
    _smooth = _isIncreasing(_nodes, spline);
    _tangents = _smooth ? spline : _fritschCarlson(_nodes);
  }

  late final bool _smooth;

  /// True if the smooth (natural spline) curve is in use; false if the
  /// profile was extreme enough to need the monotone fallback.
  bool get isSmooth => _smooth;

  /// Even pace from start to finish.
  factory PaceProfile.even() => PaceProfile('Even pace', const []);

  /// A first-pass generic sprint shape: a slow first 50m off a standing
  /// start, fastest through 100–300m, then a gradual fade. Placeholder
  /// until real club split data is available.
  factory PaceProfile.genericSprint() => PaceProfile('Generic sprint', const [
    ProfilePoint(0.1, 0.112),
    ProfilePoint(0.2, 0.202),
    ProfilePoint(0.4, 0.393),
    ProfilePoint(0.6, 0.591),
    ProfilePoint(0.8, 0.794),
  ]);

  /// Fraction of total time elapsed when [distanceFraction] of the race has
  /// been covered. Inputs outside 0..1 are clamped.
  double timeFractionAt(double distanceFraction) {
    final d = distanceFraction.clamp(0.0, 1.0);
    var i = 1;
    while (i < _nodes.length - 1 && _nodes[i].distance < d) {
      i++;
    }
    final a = _nodes[i - 1], b = _nodes[i];
    final h = b.distance - a.distance;
    final t = (d - a.distance) / h;
    final t2 = t * t, t3 = t2 * t;
    // Cubic Hermite basis.
    return (2 * t3 - 3 * t2 + 1) * a.time +
        (t3 - 2 * t2 + t) * h * _tangents[i - 1] +
        (-2 * t3 + 3 * t2) * b.time +
        (t3 - t2) * h * _tangents[i];
  }

  /// Returns a copy with key point [index] moved, for slider editing.
  /// Throws [ArgumentError] if the move would break monotonicity.
  PaceProfile withKeyPoint(int index, ProfilePoint point) {
    final pts = [...keyPoints];
    pts[index] = point;
    return copyWith(keyPoints: pts);
  }

  /// Copy with some fields replaced.
  PaceProfile copyWith({
    String? name,
    List<ProfilePoint>? keyPoints,
    double? distanceM,
    Duration? targetTime,
    String? author,
    String? note,
    String? kind,
    String? category,
  }) {
    return PaceProfile(
      name ?? this.name,
      keyPoints ?? this.keyPoints,
      distanceM: distanceM ?? this.distanceM,
      targetTime: targetTime ?? this.targetTime,
      author: author ?? this.author,
      note: note ?? this.note,
      kind: kind ?? this.kind,
      category: category ?? this.category,
    );
  }
}

/// Slopes of the natural cubic spline through [p] (second derivative zero
/// at both ends). Used as Hermite tangents they reproduce the spline, whose
/// first derivative (pace) is continuous and smooth at every node.
List<double> _naturalSplineTangents(List<ProfilePoint> p) {
  final n = p.length - 1; // intervals
  final h = [for (var i = 0; i < n; i++) p[i + 1].distance - p[i].distance];
  final secant = [
    for (var i = 0; i < n; i++) (p[i + 1].time - p[i].time) / h[i],
  ];
  if (n == 1) return [secant[0], secant[0]];
  // Solve the tridiagonal system for second derivatives m[1..n-1]
  // (m[0] = m[n] = 0) with the Thomas algorithm.
  final m = List<double>.filled(n + 1, 0);
  final diag = List<double>.filled(n + 1, 0);
  final rhs = List<double>.filled(n + 1, 0);
  for (var i = 1; i < n; i++) {
    diag[i] = 2 * (h[i - 1] + h[i]);
    rhs[i] = 6 * (secant[i] - secant[i - 1]);
  }
  for (var i = 2; i < n; i++) {
    final w = h[i - 1] / diag[i - 1];
    diag[i] -= w * h[i - 1];
    rhs[i] -= w * rhs[i - 1];
  }
  for (var i = n - 1; i >= 1; i--) {
    m[i] = (rhs[i] - (i < n - 1 ? h[i] * m[i + 1] : 0)) / diag[i];
  }
  return [
    for (var i = 0; i < n; i++) secant[i] - h[i] * (2 * m[i] + m[i + 1]) / 6,
    secant[n - 1] + h[n - 1] * (m[n - 1] + 2 * m[n]) / 6,
  ];
}

/// Whether the Hermite curve with these tangents keeps time strictly
/// increasing: its slope (pace) is checked across every interval.
bool _isIncreasing(List<ProfilePoint> p, List<double> tangents) {
  for (var i = 0; i < p.length - 1; i++) {
    final a = p[i], b = p[i + 1];
    final h = b.distance - a.distance;
    final secant = (b.time - a.time) / h;
    for (var k = 0; k <= 40; k++) {
      final t = k / 40;
      final slope =
          ((6 * t * t - 6 * t) * a.time +
              (3 * t * t - 4 * t + 1) * h * tangents[i] +
              (-6 * t * t + 6 * t) * b.time +
              (3 * t * t - 2 * t) * h * tangents[i + 1]) /
          h;
      // Pace must stay positive, and not collapse to near zero (which
      // would show as an absurd speed spike).
      if (!(slope > 0.2 * secant)) return false;
    }
  }
  return true;
}

/// Monotone cubic tangents (Fritsch & Carlson, 1980).
List<double> _fritschCarlson(List<ProfilePoint> p) {
  final n = p.length;
  final secants = List<double>.generate(
    n - 1,
    (i) => (p[i + 1].time - p[i].time) / (p[i + 1].distance - p[i].distance),
  );
  final m = List<double>.filled(n, 0);
  m[0] = secants.first;
  m[n - 1] = secants.last;
  for (var i = 1; i < n - 1; i++) {
    // All secants are positive (strictly increasing data); start from their
    // mean and let the limiter below enforce monotonicity.
    m[i] = (secants[i - 1] + secants[i]) / 2;
  }
  for (var i = 0; i < n - 1; i++) {
    final a = m[i] / secants[i];
    final b = m[i + 1] / secants[i];
    final s = a * a + b * b;
    if (s > 9) {
      final tau = 3 / math.sqrt(s);
      m[i] = tau * a * secants[i];
      m[i + 1] = tau * b * secants[i];
    }
  }
  return m;
}

/// A [PaceProfile] applied to a concrete event distance and target time.
class RacePlan {
  final PaceProfile profile;
  final double distanceM;
  final Duration targetTime;

  RacePlan({
    required this.profile,
    required this.distanceM,
    required this.targetTime,
  }) {
    if (distanceM <= 0) throw ArgumentError('distanceM must be positive');
    if (targetTime <= Duration.zero) {
      throw ArgumentError('targetTime must be positive');
    }
  }

  /// Planned elapsed time on reaching [metres] from the start.
  Duration expectedTimeAt(double metres) {
    final f = profile.timeFractionAt(metres / distanceM);
    return Duration(microseconds: (targetTime.inMicroseconds * f).round());
  }

  /// Evenly spaced checkpoints every [intervalM], always including the
  /// finish. E.g. 500m every 100m → 100, 200, 300, 400, 500.
  List<double> checkpointsEvery(double intervalM) {
    if (intervalM <= 0) throw ArgumentError('intervalM must be positive');
    final cps = <double>[];
    for (var d = intervalM; d < distanceM - 1e-6; d += intervalM) {
      cps.add(d);
    }
    cps.add(distanceM);
    return cps;
  }
}
