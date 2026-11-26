import 'dart:async';
import 'dart:math' as math;

import '../core/clock.dart';
import '../core/geo.dart';
import '../core/profile.dart';
import '../core/saved_course.dart';
import 'fix_source.dart';

/// A virtual athlete paddling a straight course, reported through noisy
/// 1 Hz GPS fixes, for testing at a desk.
///
/// The athlete follows [plan]'s profile shape, but [paceFactor] times
/// slower (1.03 = 3% behind target throughout; 0.98 = 2% ahead). They keep
/// paddling past the finish so the last checkpoint is always crossed.
class SimulatedFixSource extends FixSource {
  final RacePlan plan;
  final Clock clock;
  final double paceFactor;

  /// Standard deviation of GPS error per axis, in metres.
  final double gpsNoiseM;

  /// How much of each second's GPS error carries into the next (see
  /// [_emit]): near 1, the error wanders slowly like a real phone's.
  /// 0.97 matches the 2026-11-23 water runs, where the summed path was
  /// 0.6-1% longer than straight-line over 500 m; rougher noise (0.8 gave
  /// +4%) makes a long event's path distance read far too long.
  final double noiseKeep;

  /// Standard deviation of GPS Doppler speed error, in m/s. Null to report
  /// no speed at all (like a GPS that does not provide it).
  final double? speedNoiseMps;

  /// Start position and course heading (degrees clockwise from north).
  final LatLng startPosition;
  final double headingDeg;

  final Duration interval;

  /// Follow this course instead of a straight line (practice on a saved
  /// course).
  final SavedCourse? route;
  final math.Random _rng;

  StreamController<GpsFix>? _controller;
  Timer? _timer;
  DateTime? _raceStart;
  double _noiseX = 0, _noiseY = 0;

  SimulatedFixSource({
    required this.plan,
    required this.clock,
    this.paceFactor = 1.0,
    this.gpsNoiseM = 2.5,
    this.noiseKeep = 0.97,
    this.speedNoiseMps = 0.2,
    this.startPosition = const LatLng(49.25, -123.10),
    this.headingDeg = 20,
    this.interval = const Duration(seconds: 1),
    this.route,
    int? seed,
  }) : _rng = math.Random(seed);

  @override
  Stream<GpsFix> start() {
    _controller = StreamController<GpsFix>();
    _timer = clock.periodic(interval, (_) => _emit());
    return _controller!.stream;
  }

  @override
  void raceStarted(DateTime time) => _raceStart = time;

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _controller?.close();
    _controller = null;
  }

  void _emit() {
    final now = clock.now();
    final start = _raceStart;
    final distance = start == null ? 0.0 : distanceAt(now.difference(start));

    // GPS error wanders rather than jumping independently each second, so
    // model it as a first-order autoregressive process.
    final keep = noiseKeep;
    final fresh = gpsNoiseM * math.sqrt(1 - keep * keep);
    _noiseX = keep * _noiseX + fresh * _gaussian();
    _noiseY = keep * _noiseY + fresh * _gaussian();

    final h = headingDeg * math.pi / 180;
    final route = this.route;
    final LatLng p;
    if (route != null) {
      final frame = LocalFrame(route.mark);
      final onCourse = frame.toLocal(route.pointAt(distance));
      p = frame.toLatLng(onCourse + LocalPoint(_noiseX, _noiseY));
    } else {
      final frame = LocalFrame(startPosition);
      p = frame.toLatLng(
        LocalPoint(
          distance * math.sin(h) + _noiseX,
          distance * math.cos(h) + _noiseY,
        ),
      );
    }
    double? speed;
    final sn = speedNoiseMps;
    if (sn != null) {
      final trueSpeed = start == null ? 0.0 : speedAt(now.difference(start));
      speed = math.max(0, trueSpeed + sn * _gaussian());
    }
    _controller?.add(
      GpsFix(
        now,
        p,
        accuracyM: gpsNoiseM * 1.5,
        speedMps: speed,
        speedAccuracyMps: sn == null ? null : sn * 1.5,
      ),
    );
  }

  /// True distance covered by the virtual athlete after [elapsed].
  double distanceAt(Duration elapsed) {
    final total = plan.targetTime.inMicroseconds * paceFactor;
    final f = elapsed.inMicroseconds / total;
    if (f <= 0) return 0;
    if (f >= 1) {
      // Past the finish: carry on at final-section speed.
      final lastSpeed = _finishSpeed(total);
      return plan.distanceM + lastSpeed * (elapsed.inMicroseconds - total);
    }
    // Invert the profile (time fraction → distance fraction) by bisection;
    // it is monotone, so this always converges.
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (plan.profile.timeFractionAt(mid) < f) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2 * plan.distanceM;
  }

  /// True speed of the virtual athlete after [elapsed], in m/s.
  double speedAt(Duration elapsed) {
    const h = Duration(milliseconds: 100);
    final a = elapsed - h < Duration.zero ? Duration.zero : elapsed - h;
    final b = elapsed + h;
    return (distanceAt(b) - distanceAt(a)) / ((b - a).inMicroseconds / 1e6);
  }

  /// Speed over the last 5% of the race, in metres per microsecond.
  double _finishSpeed(double totalMicros) {
    final dt = 1 - plan.profile.timeFractionAt(0.95);
    return 0.05 * plan.distanceM / (dt * totalMicros);
  }

  double _gaussian() {
    // Box–Muller.
    final u = 1 - _rng.nextDouble();
    final v = _rng.nextDouble();
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }
}
