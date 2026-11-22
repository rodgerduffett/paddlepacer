import 'dart:async';

/// Source of time and timers, so a race can run in real time on the water
/// or sped up in the simulator (and under fake time in tests).
abstract class Clock {
  DateTime now();

  /// Fires [callback] after [duration] of clock time.
  Timer timer(Duration duration, void Function() callback);

  /// Fires [callback] every [period] of clock time.
  Timer periodic(Duration period, void Function(Timer) callback);
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();

  @override
  Timer timer(Duration duration, void Function() callback) =>
      Timer(duration, callback);

  @override
  Timer periodic(Duration period, void Function(Timer) callback) =>
      Timer.periodic(period, callback);
}

/// A clock that runs [speed] times faster than real time, for simulation.
class ScaledClock implements Clock {
  final double speed;
  final DateTime _origin;
  final Stopwatch _watch = Stopwatch()..start();

  ScaledClock(this.speed, {DateTime? origin})
    : _origin = origin ?? DateTime.now() {
    if (speed <= 0) throw ArgumentError('speed must be positive');
  }

  @override
  DateTime now() => _origin.add(
    Duration(microseconds: (_watch.elapsedMicroseconds * speed).round()),
  );

  Duration _real(Duration d) =>
      Duration(microseconds: (d.inMicroseconds / speed).round());

  @override
  Timer timer(Duration duration, void Function() callback) =>
      Timer(_real(duration), callback);

  @override
  Timer periodic(Duration period, void Function(Timer) callback) =>
      Timer.periodic(_real(period), callback);
}
