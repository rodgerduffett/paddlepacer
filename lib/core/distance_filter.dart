import 'dart:math' as math;

/// Estimates distance along the course by fusing noisy GPS-derived distance
/// with the GPS chip's far more accurate Doppler speed, using a
/// constant-velocity Kalman filter with state (distance, speed).
///
/// Starts at distance 0, speed 0 at the start beep: the boat is sitting on
/// the start line, so that is known well.
class DistanceFilter {
  /// Process noise: spectral density of unmodelled acceleration, (m/s²)²/s.
  /// Covers the hard acceleration off the start and pace changes.
  final double accelNoise;

  /// Fallbacks when the GPS does not report accuracies.
  final double defaultPositionSigmaM;
  final double defaultSpeedSigmaMps;

  /// Uncertainty of the start point (it is averaged over several fixes).
  final double startSigmaM;

  /// Inflates position measurement noise beyond the GPS's reported value.
  /// GPS position errors drift slowly rather than being independent each
  /// second, so trusting each fix at face value lets that drift straight
  /// through; inflating it lets the accurate Doppler speed dominate
  /// short-term while positions still anchor the long-term distance.
  ///
  /// 4 was best against the simulator, but first real runs (Galaxy A16)
  /// showed the phone already smooths positions and under-reports speed
  /// while accelerating, so heavy de-weighting made the estimate lag by
  /// up to 8m off the start. 1 roughly halves that lag; re-tune with
  /// measured-distance runs.
  final double positionSigmaScale;

  double _d = 0, _v = 0;
  // Covariance [[p00, p01], [p01, p11]].
  late double _p00, _p01, _p11;
  double _t = 0;

  DistanceFilter({
    this.accelNoise = 1.0,
    this.defaultPositionSigmaM = 3.0,
    this.defaultSpeedSigmaMps = 0.3,
    this.startSigmaM = 2.0,
    this.positionSigmaScale = 1.0,
  }) {
    _p00 = startSigmaM * startSigmaM;
    _p01 = 0;
    _p11 = 0.05; // essentially stationary at the beep
  }

  double get distance => _d;
  double get speed => _v;

  /// Standard deviation of the distance estimate, in metres.
  double get distanceSigma => math.sqrt(_p00);

  /// Advances to [elapsedSeconds] (since the start beep) and incorporates a
  /// distance measurement and, if available, a speed measurement.
  ///
  /// [positionAccuracyM] is the GPS's reported horizontal accuracy. It is a
  /// radius; the along-course error is smaller, so it is scaled down.
  void update(
    double elapsedSeconds,
    double measuredDistance, {
    double? positionAccuracyM,
    double? measuredSpeed,
    double? speedAccuracyMps,
  }) {
    final dt = elapsedSeconds - _t;
    if (dt > 0) _predict(dt);
    _t = math.max(_t, elapsedSeconds);

    final sp = positionAccuracyM != null && positionAccuracyM > 0
        ? positionAccuracyM / math.sqrt2
        : defaultPositionSigmaM;
    final rp = sp * sp * positionSigmaScale * positionSigmaScale;

    if (measuredSpeed == null) {
      _updatePositionOnly(measuredDistance, rp);
      return;
    }
    final sv = speedAccuracyMps != null && speedAccuracyMps > 0
        ? speedAccuracyMps
        : defaultSpeedSigmaMps;
    _updateBoth(measuredDistance, measuredSpeed, rp, sv * sv);
  }

  void _predict(double dt) {
    _d += _v * dt;
    final q = accelNoise;
    final dt2 = dt * dt, dt3 = dt2 * dt;
    final p00 = _p00 + 2 * dt * _p01 + dt2 * _p11 + q * dt3 / 3;
    final p01 = _p01 + dt * _p11 + q * dt2 / 2;
    final p11 = _p11 + q * dt;
    _p00 = p00;
    _p01 = p01;
    _p11 = p11;
  }

  void _updatePositionOnly(double z, double r) {
    final s = _p00 + r;
    final k0 = _p00 / s, k1 = _p01 / s;
    final y = z - _d;
    _d += k0 * y;
    _v += k1 * y;
    final p00 = (1 - k0) * _p00;
    final p01 = (1 - k0) * _p01;
    final p11 = _p11 - k1 * _p01;
    _p00 = p00;
    _p01 = p01;
    _p11 = p11;
  }

  void _updateBoth(double zd, double zv, double rd, double rv) {
    // S = P + R (2x2), K = P S^-1.
    final s00 = _p00 + rd, s01 = _p01, s11 = _p11 + rv;
    final det = s00 * s11 - s01 * s01;
    final i00 = s11 / det, i01 = -s01 / det, i11 = s00 / det;
    final k00 = _p00 * i00 + _p01 * i01;
    final k01 = _p00 * i01 + _p01 * i11;
    final k10 = _p01 * i00 + _p11 * i01;
    final k11 = _p01 * i01 + _p11 * i11;
    final yd = zd - _d, yv = zv - _v;
    _d += k00 * yd + k01 * yv;
    _v += k10 * yd + k11 * yv;
    // P = (I - K) P
    final p00 = (1 - k00) * _p00 - k01 * _p01;
    final p01 = (1 - k00) * _p01 - k01 * _p11;
    final p11 = -k10 * _p01 + (1 - k11) * _p11;
    _p00 = p00;
    _p01 = p01;
    _p11 = p11;
  }
}
