import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/audio/race_sounds.dart';
import 'package:pacemaker/core/clock.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/saved_course.dart';
import 'package:pacemaker/location/fix_source.dart';
import 'package:pacemaker/location/simulated_fix_source.dart';
import 'package:pacemaker/race/race_session.dart';

class RecordingSounds extends RaceSounds {
  final Clock clock;
  final DateTime origin;
  final List<(Duration, String)> played = [];

  RecordingSounds(this.clock, this.origin);

  void _rec(String s) => played.add((clock.now().difference(origin), s));

  @override
  void tick() => _rec('tick');
  @override
  void go() => _rec('go');
  @override
  void onPace() => _rec('chime');
  @override
  void behind() => _rec('warning');
  @override
  void finish() => _rec('finish');
  @override
  void personalBest() => _rec('pb');
}

/// A clock driven by fake_async's virtual time.
class FakeClock implements Clock {
  final FakeAsync fake;
  final DateTime origin;

  FakeClock(this.fake, this.origin);

  @override
  DateTime now() => origin.add(fake.elapsed);

  @override
  Timer timer(Duration duration, void Function() callback) =>
      Timer(duration, callback);

  @override
  Timer periodic(Duration period, void Function(Timer) callback) =>
      Timer.periodic(period, callback);
}

void main() {
  final origin = DateTime.utc(2026, 11, 22, 10);
  final defaultPlan = RacePlan(
    profile: PaceProfile.genericSprint(),
    distanceM: 500,
    targetTime: const Duration(seconds: 110),
  );
  final plan = defaultPlan;

  (RaceSession, RecordingSounds) run(
    double paceFactor, {
    double noise = 2.5,
    double? speedNoise = 0.2,
    int seed = 1,
    bool muted = false,
    RacePlan? racePlan,
    double every = 100,
    Duration runFor = const Duration(minutes: 3),
    SavedCourse? course,
  }) {
    final plan = racePlan ?? defaultPlan;
    late RaceSession session;
    late RecordingSounds sounds;
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      sounds = RecordingSounds(clock, origin);
      session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(every),
        muted: muted,
        savedCourse: course,
        source: SimulatedFixSource(
          plan: plan,
          clock: clock,
          paceFactor: paceFactor,
          gpsNoiseM: noise,
          speedNoiseMps: speedNoise,
          seed: seed,
          route: course,
        ),
        sounds: sounds,
        clock: clock,
        countdown: const Duration(seconds: 15),
      );
      session.start();
      fake.elapse(runFor);
    });
    return (session, sounds);
  }

  test('countdown ticks at T-4 and T-2 then sounds go at the end', () {
    final (_, sounds) = run(1.0);
    final starts = sounds.played.take(3).toList();
    expect(starts, [
      (const Duration(seconds: 11), 'tick'),
      (const Duration(seconds: 13), 'tick'),
      (const Duration(seconds: 15), 'go'),
    ]);
  });

  test('athlete ahead of plan hears a chime at every checkpoint', () {
    final (session, sounds) = run(0.97);
    expect(session.phase, RacePhase.finished);
    final feedback = sounds.played.skip(3).map((e) => e.$2).toList();
    expect(feedback, [...List.filled(4, 'chime'), 'finish']);
    expect(session.results.length, 5);
  });

  test('muted: no checkpoint tones, but start and finish sound and the '
      'run is recorded', () {
    final (session, sounds) = run(1.03, muted: true);
    expect(session.phase, RacePhase.finished);
    expect(sounds.played.map((e) => e.$2), ['tick', 'tick', 'go', 'finish']);
    expect(session.results.length, 5); // still timed at every checkpoint
    expect(session.toRecord(simulated: true)!.muted, isTrue);
  });

  test('10 km is tracked along the path to the finish', () {
    final long = RacePlan(
      profile: PaceProfile.even(),
      distanceM: 10000,
      targetTime: const Duration(minutes: 50),
    );
    final (session, sounds) = run(
      1.0,
      racePlan: long,
      every: 1000,
      runFor: const Duration(minutes: 52),
    );
    expect(session.phase, RacePhase.finished);
    expect(session.results.length, 10);
    // Summing GPS wobble along the path must not finish far early: within
    // about 1% (30 s in 50 min).
    final err = session.results.last.actual - long.targetTime;
    expect(err.inSeconds.abs(), lessThan(30), reason: '$err');
    expect(sounds.played.last.$2, 'finish');
  });

  test('5 km practice 2% slow hears warnings, not chimes', () {
    final long = RacePlan(
      profile: PaceProfile.even(),
      distanceM: 5000,
      targetTime: const Duration(minutes: 24),
    );
    final (session, sounds) = run(
      1.02,
      racePlan: long,
      every: 500,
      runFor: const Duration(minutes: 26),
    );
    expect(session.phase, RacePhase.finished);
    final feedback = sounds.played.skip(3).map((e) => e.$2).toList();
    expect(feedback.where((s) => s == 'chime'), isEmpty, reason: '$feedback');
    expect(feedback.last, 'finish');
  });

  test('5 km on a saved out-and-back course: 2% slow, finishes at the '
      'mark on time', () {
    const mark = LatLng(-34.4363, 19.4462);
    final f = LocalFrame(mark);
    LatLng at(double e, double n) => f.toLatLng(LocalPoint(e, n));
    final course = SavedCourse(
      name: 'River',
      eventM: 5000,
      created: DateTime(2026, 11, 26),
      // GPS measured it 1% short: pacing is stretched to finish at the mark.
      points: [at(0, 0), at(0, 2470), at(6, 2476), at(6, 6), at(0, 0)],
    );
    final long = RacePlan(
      profile: PaceProfile.even(),
      distanceM: 5000,
      targetTime: const Duration(minutes: 24),
    );
    final (session, sounds) = run(
      1.02,
      racePlan: long,
      every: 500,
      runFor: const Duration(minutes: 26),
      course: course,
    );
    expect(session.phase, RacePhase.finished);
    final feedback = sounds.played.skip(3).map((e) => e.$2).toList();
    expect(feedback, [...List.filled(9, 'warning'), 'finish']);
    final finish = session.results.last.actual;
    final expected = long.targetTime * 1.02;
    expect((finish - expected).inSeconds.abs(), lessThan(5), reason: '$finish');
    expect(session.toRecord(simulated: true)!.courseName, 'River');
  });

  test('athlete behind plan hears warnings', () {
    final (session, sounds) = run(1.03);
    expect(session.phase, RacePhase.finished);
    final feedback = sounds.played.skip(3).map((e) => e.$2).toList();
    expect(feedback, [...List.filled(4, 'warning'), 'finish']);
  });

  test('finish time is unbiased and within GPS error bounds', () {
    // 3% slow on a 110s plan → 113.3s true finish time. With 2.5m GPS noise
    // individual runs scatter by about ±1s (≈ noise / boat speed), but must
    // not be biased early or late.
    final errors = <double>[];
    for (var seed = 0; seed < 40; seed++) {
      final (session, _) = run(1.03, seed: seed);
      final err = session.results.last.actual.inMilliseconds / 1000 - 113.3;
      expect(err.abs(), lessThan(2.5), reason: 'seed $seed');
      errors.add(err);
    }
    final mean = errors.reduce((a, b) => a + b) / errors.length;
    expect(mean.abs(), lessThan(0.3));
  });

  test('finish time is precise with clean GPS', () {
    final (session, _) = run(1.03, noise: 0, speedNoise: 0);
    expect(
      session.results.last.actual.inMilliseconds / 1000,
      closeTo(113.3, 0.05),
    );
  });

  test('keeps recording silently after the finish, then stops', () {
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      final sounds = RecordingSounds(clock, origin);
      final session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        source: SimulatedFixSource(plan: plan, clock: clock, seed: 1),
        sounds: sounds,
        clock: clock,
      );
      session.start();
      // Run until just after the finish (~110s + 15s countdown).
      while (session.phase != RacePhase.finished) {
        fake.elapse(const Duration(seconds: 1));
      }
      expect(session.recordingAfterFinish, isTrue);
      final atFinish = session.toRecord(simulated: true)!.fixes.length;
      final soundsAtFinish = sounds.played.length;
      fake.elapse(const Duration(seconds: 5));
      expect(
        session.toRecord(simulated: true)!.fixes.length,
        greaterThan(atFinish + 3),
      );
      fake.elapse(const Duration(seconds: 10));
      expect(session.recordingAfterFinish, isFalse);
      expect(sounds.played.length, soundsAtFinish); // silent afterwards
      expect(fake.periodicTimerCount, 0);
      expect(session.distanceM, greaterThan(500));
    });
  });

  test('auto-started countdown also ticks at its start', () {
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      final sounds = RecordingSounds(clock, origin);
      final session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        source: SimulatedFixSource(plan: plan, clock: clock, seed: 1),
        sounds: sounds,
        clock: clock,
        announceCountdown: true,
      );
      session.start();
      fake.elapse(const Duration(seconds: 16));
      expect(sounds.played.take(4).toList(), [
        (Duration.zero, 'tick'),
        (const Duration(seconds: 11), 'tick'),
        (const Duration(seconds: 13), 'tick'),
        (const Duration(seconds: 15), 'go'),
      ]);
      session.cancel();
    });
  });

  test('margin is applied to checkpoint results', () {
    late RaceSession session;
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        // 0.5% slow: well under a 1s margin at every checkpoint.
        source: SimulatedFixSource(
          plan: plan,
          clock: clock,
          paceFactor: 1.005,
          gpsNoiseM: 0,
          speedNoiseMps: 0,
          seed: 1,
        ),
        sounds: RecordingSounds(clock, origin),
        clock: clock,
        margin: const Duration(seconds: 1),
      );
      session.start();
      fake.elapse(const Duration(minutes: 3));
    });
    expect(session.results, hasLength(5));
    expect(session.results.every((r) => r.onPace), isTrue);
    expect(session.results.every((r) => r.delta > Duration.zero), isTrue);
  });

  for (final (pbSeconds, expected) in [(115, 'pb'), (110, 'finish')]) {
    test(
      'finishing in ${expected == 'pb' ? 'under' : 'over'} the PB plays $expected',
      () {
        late RecordingSounds sounds;
        late RaceSession session;
        fakeAsync((fake) {
          final clock = FakeClock(fake, origin);
          sounds = RecordingSounds(clock, origin);
          session = RaceSession(
            plan: plan,
            checkpoints: plan.checkpointsEvery(100),
            // On plan: finishes in ~110 s.
            source: SimulatedFixSource(
              plan: plan,
              clock: clock,
              gpsNoiseM: 0,
              speedNoiseMps: 0,
              seed: 1,
            ),
            sounds: sounds,
            clock: clock,
            personalBest: Duration(seconds: pbSeconds),
          );
          session.start();
          fake.elapse(const Duration(minutes: 3));
        });
        expect(sounds.played.last.$2, expected);
        expect(session.newPersonalBest, expected == 'pb');
      },
    );
  }

  test('moving at the beep: start point is where the boat was at the beep', () {
    // A rolling start: 4 m/s north the whole time, fixes every second but
    // offset by half a second from the beep.
    late RaceSession session;
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      final source = _SteadyBoat(clock, origin, mps: 4);
      session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        source: source,
        sounds: RecordingSounds(clock, origin),
        clock: clock,
        countdown: const Duration(milliseconds: 15500),
      );
      session.start();
      fake.elapse(const Duration(minutes: 3));
    });
    // Rolling up to the line is a false start.
    expect(session.falseStart, isTrue);
    expect(session.toRecord(simulated: false)!.falseStart, isTrue);
    final first = session.results.first;
    expect(first.distanceM, 100);
    expect(first.actual.inMilliseconds / 1000, closeTo(25, 0.1));
    expect(
      session.results.last.actual.inMilliseconds / 1000,
      closeTo(125, 0.1),
    );
  });

  test('sitting still at the beep: start point is averaged', () {
    late RaceSession session;
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        source: SimulatedFixSource(
          plan: plan,
          clock: clock,
          gpsNoiseM: 0,
          speedNoiseMps: 0,
          seed: 1,
        ),
        sounds: RecordingSounds(clock, origin),
        clock: clock,
      );
      session.start();
      fake.elapse(const Duration(seconds: 20));
    });
    expect(session.falseStart, isFalse);
    final start = session.toRecord(simulated: true)!.startPoint!;
    expect(haversineM(start, const LatLng(49.25, -123.10)), lessThan(0.01));
  });

  test('cancel stops everything', () {
    fakeAsync((fake) {
      final clock = FakeClock(fake, origin);
      final sounds = RecordingSounds(clock, origin);
      final session = RaceSession(
        plan: plan,
        checkpoints: plan.checkpointsEvery(100),
        source: SimulatedFixSource(plan: plan, clock: clock, seed: 1),
        sounds: sounds,
        clock: clock,
      );
      session.start();
      fake.elapse(const Duration(seconds: 5));
      session.cancel();
      fake.elapse(const Duration(minutes: 3));
      expect(session.phase, RacePhase.idle);
      expect(sounds.played, isEmpty);
      expect(fake.periodicTimerCount, 0);
    });
  });
}

/// A boat moving north at a constant speed from before the countdown,
/// reporting a fix every second starting half a second after [origin].
class _SteadyBoat extends FixSource {
  final FakeClock clock;
  final DateTime origin;
  final double mps;
  StreamController<GpsFix>? _c;
  Timer? _t;

  _SteadyBoat(this.clock, this.origin, {required this.mps});

  @override
  Stream<GpsFix> start() {
    _c = StreamController<GpsFix>();
    final frame = LocalFrame(const LatLng(49.25, -123.10));
    void emit() {
      final now = clock.now();
      final s = now.difference(origin).inMicroseconds / 1e6;
      _c?.add(GpsFix(now, frame.toLatLng(LocalPoint(0, mps * s))));
    }

    Timer(const Duration(milliseconds: 500), () {
      emit();
      _t = Timer.periodic(const Duration(seconds: 1), (_) => emit());
    });
    return _c!.stream;
  }

  @override
  Future<void> stop() async {
    _t?.cancel();
    await _c?.close();
    _c = null;
  }
}
