import 'dart:async';

import 'package:flutter/foundation.dart';

import '../audio/race_sounds.dart';
import '../core/clock.dart';
import '../core/course.dart';
import '../core/distance_filter.dart';
import '../core/geo.dart';
import '../core/profile.dart';
import '../core/race_tracker.dart';
import '../core/saved_course.dart';
import '../location/fix_source.dart';
import 'run_record.dart';

enum RacePhase { idle, countdown, racing, finished, failed }

/// Runs one race: countdown with start beep, then GPS tracking with a tone
/// at each checkpoint.
///
/// The countdown gives the athlete time to stow the phone and pick up the
/// paddle; short ticks at [countdownTicks] before the start (by default
/// T-4s and T-2s) lead into the long go beep.
/// Fixes received while waiting on the line are averaged to fix the start
/// point accurately.
class RaceSession extends ChangeNotifier {
  final RacePlan plan;
  final List<double> checkpoints;
  final FixSource source;
  final RaceSounds sounds;
  final Clock clock;
  final Duration countdown;

  /// When to tick, measured back from the go beep.
  final List<Duration> countdownTicks;

  /// Only fixes from this final part of the countdown are averaged for the
  /// start point, after the athlete has settled on the line.
  final Duration startAveragingWindow;

  /// Moving further than this across [startAveragingWindow] counts as not
  /// settled: the start point is then interpolated to the beep instead.
  final double startMovementM;

  /// Moving further than this in the [startAveragingWindow] before the beep
  /// is a false start (a DQ in a real race). Allows for GPS wobble and a
  /// little drift; a boat rolling up to the line goes well past it.
  final double falseStartM;

  /// After the finish, keep recording GPS (silently) for this long. For
  /// calibration: walk on, stop exactly on the real finish mark and stand
  /// still, and the run file shows where the app placed that mark.
  final Duration postFinishRecording;

  /// Fuse GPS Doppler speed with position (see [DistanceFilter]). Off by
  /// default: on the Galaxy A16 the chip already smooths positions, which
  /// were within ±3.6m at a measured 100m mark, while its speed reading lags
  /// several seconds behind changes and has no direction, so fusing it made
  /// the estimate lag at the start and overshoot after stopping.
  final bool useSpeedFilter;

  /// How far behind plan still counts as on pace.
  final Duration margin;

  /// The athlete's personal best at this distance (null if none, or for
  /// practice). Finishing faster plays the personal-best fanfare.
  final Duration? personalBest;

  /// No checkpoint tones: the run is tracked and recorded as usual, but
  /// the athlete paddles without pace feedback (to see where they are
  /// unaided). The countdown, go beep and finish still sound.
  final bool muted;

  /// Long events: measure progress along this course (finishing back at
  /// its mark) instead of along the path paddled.
  final SavedCourse? savedCourse;

  /// Tick at the very start of the countdown too: when the countdown
  /// starts by itself (sets), the athlete needs to hear that it has begun.
  final bool announceCountdown;

  RacePhase _phase = RacePhase.idle;
  String? _error;
  DateTime? _countdownEnd;
  DateTime? _startTime;
  RaceTracker? _tracker;
  final List<GpsFix> _lineFixes = [];
  final List<GpsFix> _allFixes = [];
  LatLng? _startPoint;
  StreamSubscription<GpsFix>? _sub;
  final List<Timer> _timers = [];
  Timer? _ticker;
  bool _recordingAfterFinish = false;
  bool _newPersonalBest = false;
  bool _falseStart = false;

  RaceSession({
    required this.plan,
    required this.checkpoints,
    required this.source,
    required this.sounds,
    this.clock = const SystemClock(),
    this.countdown = const Duration(seconds: 15),
    this.countdownTicks = const [Duration(seconds: 4), Duration(seconds: 2)],
    this.startAveragingWindow = const Duration(seconds: 5),
    this.startMovementM = 2.0,
    this.falseStartM = 3.0,
    this.postFinishRecording = const Duration(seconds: 10),
    this.useSpeedFilter = false,
    this.margin = Duration.zero,
    this.announceCountdown = false,
    this.muted = false,
    this.savedCourse,
    this.personalBest,
  });

  RacePhase get phase => _phase;
  String? get error => _error;
  List<CheckpointResult> get results => _tracker?.results ?? const [];
  List<TrackSample> get samples => _tracker?.samples ?? const [];
  double get distanceM => _tracker?.distanceM ?? 0;
  DateTime? get startTime => _startTime;

  /// True if the boat was moving at the start (see [falseStartM]).
  bool get falseStart => _falseStart;

  /// True if this run beat [personalBest].
  bool get newPersonalBest => _newPersonalBest;

  /// True during the silent recording period after the finish.
  bool get recordingAfterFinish => _recordingAfterFinish;

  /// Everything about this run so far, for saving.
  RunRecord? toRecord({
    required bool simulated,
    String? setId,
    bool personalBest = false,
    Map<String, Object?>? conditions,
  }) {
    final start = _startTime;
    if (start == null) return null;
    return RunRecord(
      plan: plan,
      checkpoints: checkpoints,
      startTime: start,
      startPoint: _startPoint,
      simulated: simulated,
      completed: _phase == RacePhase.finished,
      results: List.of(results),
      fixes: List.of(_allFixes),
      samples: List.of(samples),
      setId: setId,
      margin: margin,
      personalBest: personalBest,
      falseStart: _falseStart,
      conditions: conditions,
      muted: muted,
      courseName: savedCourse?.name,
    );
  }

  /// Time left in the countdown (zero once racing).
  Duration get countdownRemaining {
    final end = _countdownEnd;
    if (end == null || _phase != RacePhase.countdown) return Duration.zero;
    final left = end.difference(clock.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Race time since the start beep.
  Duration get elapsed {
    final start = _startTime;
    if (start == null) return Duration.zero;
    if (_phase == RacePhase.finished && results.isNotEmpty) {
      return results.last.actual;
    }
    return clock.now().difference(start);
  }

  Future<void> start() async {
    if (_phase != RacePhase.idle) return;
    _phase = RacePhase.countdown;
    _countdownEnd = clock.now().add(countdown);
    _sub = source.start().listen(_onFix, onError: _fail);

    if (announceCountdown) sounds.tick();
    for (final before in countdownTicks) {
      final at = countdown - before;
      if (!at.isNegative) _timers.add(clock.timer(at, sounds.tick));
    }
    _timers.add(clock.timer(countdown, _go));
    _ticker = clock.periodic(
      const Duration(milliseconds: 100),
      (_) => notifyListeners(),
    );
    notifyListeners();
  }

  void _go() {
    if (_phase != RacePhase.countdown) return;
    final now = clock.now();
    sounds.go();
    _startTime = now;
    source.raceStarted(now);
    _phase = RacePhase.racing;
    // Sitting still on the line: average the recent fixes for the start
    // point. Moving (drifting or rolling up to the line): wait for the
    // first fix after the beep and interpolate where the boat was at the
    // beep, since an average would sit metres behind it.
    _falseStart = _movedAtStart() > falseStartM;
    if (_lineFixes.isNotEmpty && !_movingAtStart()) _beginTracking();
    notifyListeners();
  }

  List<GpsFix> get _settlingFixes {
    final windowStart = _startTime!.subtract(startAveragingWindow);
    return [
      for (final f in _lineFixes)
        if (!f.time.isBefore(windowStart)) f,
    ];
  }

  /// Whether the boat moved more than [startMovementM] across the
  /// averaging window (e.g. drifting, or rolling up to the line).
  bool _movingAtStart() => _movedAtStart() > startMovementM;

  /// How far the boat moved (metres) across the settling window.
  double _movedAtStart() {
    final w = _settlingFixes;
    if (w.length < 2) return 0;
    return haversineM(w.first.position, w.last.position);
  }

  /// Start point: the average of the settling fixes, or — with [after], the
  /// first fix after the beep — the position interpolated to the beep.
  void _beginTracking({GpsFix? after}) {
    final LatLng startPoint;
    final before = _lineFixes.isEmpty ? null : _lineFixes.last;
    if (after != null && before != null) {
      final span = after.time.difference(before.time).inMicroseconds;
      final f = span <= 0
          ? 1.0
          : (_startTime!.difference(before.time).inMicroseconds / span).clamp(
              0.0,
              1.0,
            );
      startPoint = LatLng(
        before.position.lat + (after.position.lat - before.position.lat) * f,
        before.position.lon + (after.position.lon - before.position.lon) * f,
      );
    } else if (after != null) {
      startPoint = after.position;
    } else {
      final w = _settlingFixes;
      startPoint = meanPosition(
        (w.isNotEmpty ? w : [_lineFixes.last]).map((f) => f.position),
      );
    }
    _startPoint = startPoint;
    _tracker = RaceTracker(
      plan: plan,
      course: savedCourse?.course() ?? courseFor(plan.distanceM, startPoint),
      checkpoints: checkpoints,
      startTime: _startTime!,
      filter: useSpeedFilter ? DistanceFilter() : null,
      margin: margin,
    );
  }

  void _onFix(GpsFix fix) {
    if (_phase == RacePhase.countdown ||
        _phase == RacePhase.racing ||
        _recordingAfterFinish) {
      _allFixes.add(fix);
    }
    switch (_phase) {
      case RacePhase.countdown:
        _lineFixes.add(fix);
      case RacePhase.racing:
        if (_tracker == null) {
          _beginTracking(after: fix);
        }
        final crossed = _tracker!.addFix(fix);
        if (crossed.isNotEmpty) {
          // If one fix crosses two checkpoints, only the latest matters.
          if (_tracker!.finished) {
            final pb = personalBest;
            if (pb != null && !_falseStart && crossed.last.actual < pb) {
              _newPersonalBest = true;
              sounds.personalBest();
            } else {
              sounds.finish();
            }
          } else if (!muted) {
            crossed.last.onPace ? sounds.onPace() : sounds.behind();
          }
          notifyListeners();
        }
        if (_tracker!.finished) _finish();
      case RacePhase.finished:
        if (_recordingAfterFinish) {
          _tracker?.addFix(fix); // extends the recorded samples only
          notifyListeners();
        }
      default:
        break;
    }
  }

  void _finish() {
    _phase = RacePhase.finished;
    if (postFinishRecording > Duration.zero) {
      _recordingAfterFinish = true;
      _ticker?.cancel();
      _ticker = null;
      _timers.add(clock.timer(postFinishRecording, stopRecording));
    } else {
      _shutdown();
    }
    notifyListeners();
  }

  /// Ends the post-finish recording early (or when its time is up).
  void stopRecording() {
    if (!_recordingAfterFinish) return;
    _recordingAfterFinish = false;
    _shutdown();
    notifyListeners();
  }

  void _fail(Object e) {
    _phase = RacePhase.failed;
    _error = e.toString();
    _shutdown();
    notifyListeners();
  }

  /// Abandons the race.
  Future<void> cancel() async {
    if (_phase == RacePhase.finished || _phase == RacePhase.failed) return;
    _phase = RacePhase.idle;
    _shutdown();
    notifyListeners();
  }

  void _shutdown() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _ticker?.cancel();
    _ticker = null;
    _sub?.cancel();
    _sub = null;
    source.stop();
  }

  @override
  void dispose() {
    _shutdown();
    super.dispose();
  }
}
