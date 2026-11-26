import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../audio/sound_set.dart';
import '../core/conditions.dart';
import '../core/profile.dart';
import '../core/geo.dart';
import '../core/race_tracker.dart';
import '../core/saved_course.dart';
import '../location/gps_monitor.dart';
import '../race/personal_bests.dart';
import '../race/run_history.dart';
import 'day_runs_page.dart';
import 'false_start_badge.dart';
import 'format.dart';
import 'gps_status_tile.dart';
import 'profile_message.dart';
import 'race_page.dart';

/// The in-boat screen: a huge START button and a large Back button, usable
/// with wet hands through a dry bag. Each run returns here with a summary,
/// ready to go again (e.g. back the other way).
///
/// With more than one rep it runs the set hands-free: after each rep the
/// button turns amber and counts down the rest, then the next countdown and
/// start beep happen by themselves.
///
/// Keeps the screen awake so it does not lock while paddling to the line.
class ReadyPage extends StatefulWidget {
  final RacePlan plan;
  final List<double> checkpoints;
  final Duration countdown;
  final SimulationSettings? simulation;

  /// The setup screen's GPS monitor (null when simulating). Paused while a
  /// race runs, since the race takes over the GPS.
  final GpsMonitor? gps;

  /// Settings signature (see [RunSets.signature]) used to pick the set.
  final String setSignature;
  final RunSets sets;
  final RunHistory history;

  /// Reps in the set (1 = single runs started by hand).
  final int reps;

  /// Rest from crossing the finish to the next start beep.
  final Duration rest;

  /// See [RaceSession.margin].
  final Duration margin;

  /// Must match the race's post-finish recording, which is part of the rest.
  final Duration postFinishRecording;

  /// Personal bests (null: not tracked, e.g. in tests).
  final PersonalBests? personalBests;

  /// Race against the personal best: target and profile come from it, and
  /// a new PB becomes the target for the next rep.
  final bool chasePersonalBest;

  /// Wind and water conditions for the set, saved with each run.
  final Conditions conditions;

  final SoundSet soundSet;

  /// Long events: the saved course to race on (null: path paddled).
  final SavedCourse? savedCourse;

  const ReadyPage({
    super.key,
    required this.plan,
    required this.checkpoints,
    required this.countdown,
    this.simulation,
    this.gps,
    required this.setSignature,
    required this.sets,
    required this.history,
    this.reps = 1,
    this.rest = const Duration(minutes: 2),
    this.margin = Duration.zero,
    this.postFinishRecording = const Duration(seconds: 10),
    this.personalBests,
    this.chasePersonalBest = false,
    this.conditions = const Conditions(),
    this.soundSet = SoundSet.classic,
    this.savedCourse,
  });

  @override
  State<ReadyPage> createState() => _ReadyPageState();
}

class _ReadyPageState extends State<ReadyPage> {
  List<CheckpointResult>? _last;
  bool _lastWasPb = false;
  bool _lastFalseStart = false;
  bool _lastMuted = false;

  /// Run without checkpoint tones (still recorded). Applies to every run
  /// started from here, including the rest of a hands-free set.
  bool _muted = false;

  /// The plan for the next run (changes when chasing a PB that improves).
  late RacePlan _plan = widget.plan;
  PersonalBest? _pb;
  int _runsInSet = 0;
  int _runsHere = 0;
  String? _setId;

  /// Reps completed in the current hands-free run-through.
  int _repsDone = 0;
  bool _setComplete = false;

  /// When the next countdown starts by itself (null if not resting).
  DateTime? _restEnd;
  Timer? _restTimer;

  /// Label for the button to the day's runs, picked fresh each visit.
  final _dayLabel = randomDayLabel();

  bool get _isSet => widget.reps > 1;
  bool get _resting => _restEnd != null;
  double get _speed => widget.simulation?.speed ?? 1;

  Duration _scaled(Duration d) =>
      Duration(microseconds: (d.inMicroseconds / _speed).round());

  @override
  void initState() {
    super.initState();
    _setWakelock(true);
    _loadSet();
    _loadPb();
  }

  Future<void> _loadPb() async {
    final store = widget.personalBests;
    if (store == null) return;
    final pb = await store.forDistance(widget.plan.distanceM);
    if (!mounted) return;
    setState(() {
      _pb = pb;
      if (widget.chasePersonalBest && pb != null) {
        _plan = RacePlan(
          profile: pb.toProfile(),
          distanceM: pb.distanceM,
          targetTime: pb.time,
        );
      }
    });
  }

  @override
  void dispose() {
    _restTimer?.cancel();
    _setWakelock(false);
    super.dispose();
  }

  /// Finds the current set and how many runs it already has today.
  Future<void> _loadSet() async {
    final id = await widget.sets.currentFor(widget.setSignature);
    final today = await widget.history.loadDay(DateTime.now());
    if (!mounted) return;
    setState(() {
      _setId = id;
      _runsInSet = today.where((r) => r.setId == id).length;
    });
  }

  Future<void> _openDay() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DayRunsPage(
          history: widget.history,
          currentSetId: _setId,
          onStartNewSet: () => widget.sets.startNew(widget.setSignature),
          label: _dayLabel,
        ),
      ),
    );
    // A new set may have been started.
    await _loadSet();
    if (mounted && _runsInSet == 0) setState(() => _last = null);
  }

  static void _setWakelock(bool on) {
    // Not available in every environment (e.g. tests); never fatal.
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }

  void _startRest() {
    // The rest runs from the finish to the start beep. The post-finish
    // recording has already used part of it, and the countdown is the last
    // part, so wait for whatever is left before starting the countdown.
    final wait = widget.rest - widget.postFinishRecording - widget.countdown;
    _restEnd = DateTime.now().add(
      _scaled(wait.isNegative ? Duration.zero : wait),
    );
    _restTimer?.cancel();
    _restTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final end = _restEnd;
      if (end == null) return;
      if (!DateTime.now().isBefore(end)) {
        _go(auto: true);
      } else {
        setState(() {}); // update the rest display
      }
    });
  }

  void _stopRest() {
    _restTimer?.cancel();
    _restTimer = null;
    _restEnd = null;
  }

  void _stopSet() => setState(() {
    _stopRest();
    _repsDone = 0;
  });

  Future<void> _go({bool auto = false}) async {
    _stopRest();
    if (!_isSet || _setComplete) {
      _setComplete = false;
      if (!auto) _repsDone = 0;
    }
    final gps = widget.gps;
    if (gps != null) await gps.stop();
    if (!mounted) return;
    final outcome = await Navigator.of(context).push<RunOutcome>(
      MaterialPageRoute(
        builder: (_) => RacePage(
          plan: _plan,
          checkpoints: widget.checkpoints,
          countdown: widget.countdown,
          simulation: widget.simulation,
          returnWhenDone: true,
          setId: _setId,
          margin: widget.margin,
          autoStarted: auto,
          personalBests: widget.personalBests,
          personalBestTime: _pb?.time,
          conditions: widget.conditions,
          soundSet: widget.soundSet,
          muted: _muted,
          savedCourse: widget.savedCourse,
        ),
      ),
    );
    if (!mounted) return;
    if (gps != null) unawaited(gps.start());
    final results = outcome?.results ?? const [];
    setState(() {
      if (results.isNotEmpty) {
        _last = results;
        _lastWasPb = outcome?.personalBest ?? false;
        _lastFalseStart = outcome?.falseStart ?? false;
        _lastMuted = outcome?.muted ?? false;
        _runsHere++;
      }
      if (!_isSet) return;
      if (outcome == null || !outcome.finished) {
        _repsDone = 0; // abandoned: stop the hands-free sequence
        return;
      }
      _repsDone++;
      if (_repsDone >= widget.reps) {
        _setComplete = true;
        _repsDone = 0;
      } else {
        _startRest();
      }
    });
    if (outcome?.personalBest ?? false) await _loadPb();
    if (results.isNotEmpty) await _loadSet();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gps = widget.gps;
    final plan = _plan;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${_isSet ? '${widget.reps} × ' : ''}${plan.distanceM.round()} m'
                '  ·  ${widget.chasePersonalBest ? 'PB' : 'target'} '
                '${formatRaceTime(plan.targetTime)}'
                '${widget.simulation != null ? '  ·  practice' : ''}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              if (_isSet)
                Text(
                  _setComplete
                      ? 'Set complete'
                      : 'Rep ${_repsDone + 1} of ${widget.reps}'
                            '  ·  rest ${_mmss(widget.rest)}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: _setComplete ? FontWeight.w700 : null,
                  ),
                ),
              if (!widget.conditions.isEmpty)
                Text(
                  widget.conditions.describe(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              ProfileMessage(profile: plan.profile),
              if (widget.savedCourse case final course?)
                gps == null
                    ? _CourseLine(course: course)
                    : ListenableBuilder(
                        listenable: gps,
                        builder: (context, _) =>
                            _CourseLine(course: course, here: gps.position),
                      ),
              if (gps != null) GpsStatusTile(gps: gps, large: true),
              if (_last != null)
                _LastRun(
                  results: _last!,
                  run: _runsInSet,
                  onTap: _openDay,
                  complete: _last!.length == widget.checkpoints.length,
                  personalBest: _lastWasPb,
                  falseStart: _lastFalseStart,
                  muted: _lastMuted,
                ),
              const SizedBox(height: 12),
              _muteButton(theme),
              const SizedBox(height: 12),
              Expanded(
                child: _resting
                    ? _restButton()
                    : gps == null
                    ? _startButton(enabled: true)
                    : ListenableBuilder(
                        listenable: gps,
                        builder: (context, _) =>
                            _startButton(enabled: gps.hasFix),
                      ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 88,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _resting
                            ? _stopSet
                            : () => Navigator.of(context).pop(),
                        icon: Icon(
                          _resting ? Icons.stop : Icons.arrow_back,
                          size: 32,
                        ),
                        label: _OneLine(
                          _resting
                              ? 'Stop set'
                              : _runsHere > 0
                              ? 'Done'
                              : 'Back',
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openDay,
                        icon: const Icon(Icons.emoji_events, size: 32),
                        label: _OneLine(
                          _dayLabel,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bigButton({
    required Color colour,
    required VoidCallback? onPressed,
    required String title,
    String? subtitle,
  }) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colour,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Large enough to hit through a dry bag. Off is loud and obvious, so a
  /// muted run is never a surprise.
  Widget _muteButton(ThemeData theme) {
    final style = theme.textTheme.titleLarge;
    return SizedBox(
      height: 64,
      child: _muted
          ? FilledButton.icon(
              onPressed: () => setState(() => _muted = false),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.inverseSurface,
                foregroundColor: theme.colorScheme.onInverseSurface,
              ),
              icon: const Icon(Icons.volume_off, size: 28),
              label: _OneLine('Pacing tones OFF · tap for on', style: style),
            )
          : OutlinedButton.icon(
              onPressed: () => setState(() => _muted = true),
              icon: const Icon(Icons.volume_up, size: 28),
              label: _OneLine('Pacing tones on · tap to mute', style: style),
            ),
    );
  }

  Widget _startButton({required bool enabled}) => _bigButton(
    colour: Colors.green.shade700,
    onPressed: enabled ? _go : null,
    title: enabled ? 'START' : 'WAITING\nFOR GPS',
    subtitle: enabled
        ? _isSet && !_setComplete && _repsDone == 0
              ? 'Rep 1 of ${widget.reps}  ·  ${widget.countdown.inSeconds} s countdown'
              : '${widget.countdown.inSeconds} s countdown'
        : null,
  );

  /// Amber while resting: shows time until the start beep; tap to start
  /// the countdown now.
  Widget _restButton() {
    final left = _restEnd!.difference(DateTime.now());
    // Time to the start beep, in race time (scaled back up in simulation).
    final toGo =
        Duration(microseconds: (left.inMicroseconds * _speed).round()) +
        widget.countdown;
    return _bigButton(
      colour: Colors.amber.shade800,
      onPressed: () => _go(auto: true),
      title: 'REST\n${_mmss(toGo.isNegative ? Duration.zero : toGo)}',
      subtitle:
          'Rep ${_repsDone + 1} of ${widget.reps} next  ·  tap to start now',
    );
  }
}

/// Button text kept on one line, shrinking a little if space is tight.
class _OneLine extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const _OneLine(this.text, {this.style});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false, style: style),
  );
}

String _mmss(Duration d) {
  final s = (d.inMilliseconds / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Summary of the previous run: finish time, ± target, a dot per checkpoint.
class _LastRun extends StatelessWidget {
  final List<CheckpointResult> results;
  final int run;

  /// False if the run was abandoned before the finish.
  final bool complete;
  final VoidCallback onTap;
  final bool personalBest;
  final bool falseStart;
  final bool muted;

  const _LastRun({
    required this.results,
    required this.run,
    required this.complete,
    required this.onTap,
    this.personalBest = false,
    this.falseStart = false,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = results.last;
    final good = last.onPace;
    final colour = good ? Colors.green.shade600 : Colors.amber.shade800;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (falseStart)
                    const FalseStartBadge(large: true)
                  else if (personalBest)
                    Row(
                      children: [
                        Icon(
                          Icons.emoji_events,
                          color: Colors.amber.shade700,
                          size: 28,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'New PB!',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Text(
                          complete
                              ? 'Run $run'
                              : 'Run $run · stopped at ${last.distanceM.round()} m',
                          style: theme.textTheme.titleMedium,
                        ),
                        if (muted) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.volume_off, size: 20),
                        ],
                      ],
                    ),
                  Text(
                    '${formatRaceTime(last.actual)}  ${formatDelta(last.delta)}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: colour,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < results.length; i++)
                    Container(
                      width: dotSize(results.length, 14),
                      height: dotSize(results.length, 14),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        // A false start makes the first dot red.
                        color: i == 0 && falseStart
                            ? FalseStartBadge.red
                            : results[i].onPace
                            ? Colors.green.shade600
                            : Colors.amber.shade800,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The course being raced and, with GPS, how far the boat is from its
/// start/finish mark (amber when too far to start there).
class _CourseLine extends StatelessWidget {
  final SavedCourse course;
  final LatLng? here;

  const _CourseLine({required this.course, this.here});

  /// Further than this from the mark and the start is in the wrong place.
  static const nearM = 25.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = here;
    final away = p == null ? null : haversineM(p, course.mark);
    final far = away != null && away > nearM;
    return Text(
      'Course: ${course.name}'
      '${away == null ? '' : '  ·  mark ${away.round()} m away'}',
      textAlign: TextAlign.center,
      style: theme.textTheme.titleMedium?.copyWith(
        color: far ? Colors.amber.shade800 : null,
        fontWeight: far ? FontWeight.w700 : null,
      ),
    );
  }
}
