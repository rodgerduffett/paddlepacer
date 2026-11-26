import 'package:flutter/material.dart';

import '../audio/race_sounds.dart';
import '../audio/sound_set.dart';
import '../core/clock.dart';
import '../core/profile.dart';
import '../core/race_tracker.dart';
import '../core/saved_course.dart';
import '../location/device_fix_source.dart';
import '../location/fix_source.dart';
import '../location/simulated_fix_source.dart';
import '../core/conditions.dart';
import '../race/personal_bests.dart';
import '../race/race_session.dart';
import 'false_start_badge.dart';
import 'format.dart';

/// What a run returns to the Ready screen.
class RunOutcome {
  final List<CheckpointResult> results;

  /// True if the run reached the finish (not abandoned or failed).
  final bool finished;

  /// True if the run set a new personal best (including the first
  /// completed run at a distance).
  final bool personalBest;

  /// The boat was moving at the start: a DQ in a real race.
  final bool falseStart;

  /// Run without checkpoint tones.
  final bool muted;

  const RunOutcome(
    this.results, {
    required this.finished,
    this.personalBest = false,
    this.falseStart = false,
    this.muted = false,
  });
}

class SimulationSettings {
  final double paceFactor;
  final double speed;

  const SimulationSettings({required this.paceFactor, required this.speed});
}

/// Countdown, live race status and checkpoint results.
class RacePage extends StatefulWidget {
  final RacePlan plan;
  final List<double> checkpoints;
  final Duration countdown;
  final SimulationSettings? simulation;

  /// Go back (returning the checkpoint results) automatically once a
  /// finished run has been saved, i.e. after the post-finish recording.
  final bool returnWhenDone;

  /// Set this run belongs to (see RunSets).
  final String? setId;

  /// See [RaceSession.margin].
  final Duration margin;

  /// Started automatically (sets): tick at the start of the countdown.
  final bool autoStarted;

  /// Where personal bests are kept (null: don't track, e.g. in tests).
  final PersonalBests? personalBests;

  /// Current personal best at this distance, for the fanfare.
  final Duration? personalBestTime;

  /// Wind and water conditions, saved with the run.
  final Conditions? conditions;

  final SoundSet soundSet;

  /// No checkpoint tones (see [RaceSession.muted]).
  final bool muted;

  /// Long events: the course to measure along (see [RaceSession]).
  final SavedCourse? savedCourse;

  const RacePage({
    super.key,
    required this.plan,
    required this.checkpoints,
    required this.countdown,
    this.simulation,
    this.returnWhenDone = false,
    this.setId,
    this.margin = Duration.zero,
    this.autoStarted = false,
    this.personalBests,
    this.personalBestTime,
    this.conditions,
    this.soundSet = SoundSet.classic,
    this.muted = false,
    this.savedCourse,
  });

  @override
  State<RacePage> createState() => _RacePageState();
}

class _RacePageState extends State<RacePage> {
  late final RaceSession _session;
  late final _sounds = AssetRaceSounds(set: widget.soundSet);
  String? _savedName;

  bool get _simulated => widget.simulation != null;

  @override
  void initState() {
    super.initState();
    final sim = widget.simulation;
    final Clock clock;
    final FixSource source;
    if (sim != null) {
      clock = ScaledClock(sim.speed);
      source = SimulatedFixSource(
        plan: widget.plan,
        clock: clock,
        paceFactor: sim.paceFactor,
        route: widget.savedCourse,
      );
    } else {
      clock = const SystemClock();
      source = DeviceFixSource();
    }
    _session = RaceSession(
      plan: widget.plan,
      checkpoints: widget.checkpoints,
      source: source,
      sounds: _sounds,
      clock: clock,
      countdown: widget.countdown,
      margin: widget.margin,
      announceCountdown: widget.autoStarted,
      muted: widget.muted,
      savedCourse: widget.savedCourse,
      personalBest: widget.simulation == null ? widget.personalBestTime : null,
    );
    _session.addListener(_onSessionChanged);
    _sounds.load().then((_) {
      if (mounted) _session.start();
    });
  }

  void _onSessionChanged() {
    final p = _session.phase;
    final done =
        (p == RacePhase.finished && !_session.recordingAfterFinish) ||
        p == RacePhase.failed;
    if (done) _save();
    if (widget.returnWhenDone &&
        p == RacePhase.finished &&
        !_session.recordingAfterFinish) {
      _save().then((_) => _leave());
    }
  }

  bool _left = false;

  /// Pops once, returning this run's checkpoint results.
  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).pop(
      RunOutcome(
        List.of(_session.results),
        finished: _session.phase == RacePhase.finished,
        personalBest: _newPersonalBest,
        falseStart: _session.falseStart,
        muted: widget.muted,
      ),
    );
  }

  /// Saves the run once, whether finished, failed or abandoned mid-race.
  Future<void>? _saving;
  bool _newPersonalBest = false;

  /// Saves the run once; every caller waits for the same save.
  Future<void> _save() => _saving ??= _doSave();

  Future<void> _doSave() async {
    final finished = _session.phase == RacePhase.finished;
    final results = _session.results;
    final pbs = widget.personalBests;
    // A finished real run is a personal best if it beats the stored one
    // (or is the first at this distance).
    var isPb = false;
    if (pbs != null &&
        !_simulated &&
        finished &&
        !_session.falseStart &&
        results.isNotEmpty) {
      try {
        isPb = await pbs.wouldBeBest(
          widget.plan.distanceM,
          results.last.actual,
        );
      } catch (_) {}
    }
    final record = _session.toRecord(
      simulated: _simulated,
      setId: widget.setId,
      personalBest: isPb,
      conditions: widget.conditions?.toJson(),
    );
    if (record == null) return; // never got past the countdown
    try {
      final file = await record.save();
      final name = file.uri.pathSegments.last;
      if (isPb && pbs != null) {
        final pb = personalBestFromRunJson(name, record.toJson());
        if (pb != null) await pbs.offer(pb);
        _newPersonalBest = true;
      }
      if (mounted) setState(() => _savedName = name);
    } catch (e) {
      if (mounted) setState(() => _savedName = 'not saved: $e');
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    _sounds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.plan.distanceM.round()}m in '
          '${formatRaceTime(widget.plan.targetTime)}'
          '${widget.simulation != null ? ' (practice)' : ''}',
        ),
        actions: [
          if (widget.muted)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Icon(Icons.volume_off, semanticLabel: 'Muted'),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _session,
        builder: (context, _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    final s = _session;
    final colour = _statusColour(s);
    TextStyle huge(double size) => TextStyle(
      fontSize: size,
      height: 1.0,
      fontWeight: FontWeight.w700,
      color: colour,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final header = switch (s.phase) {
      RacePhase.idle => Text('Loading…', style: theme.textTheme.headlineMedium),
      RacePhase.countdown => Column(
        children: [
          Text('Starting in', style: theme.textTheme.titleLarge),
          FittedBox(
            child: Text(
              '${(s.countdownRemaining.inMilliseconds / 1000).ceil()}',
              style: huge(180),
            ),
          ),
        ],
      ),
      RacePhase.racing || RacePhase.finished => Column(
        children: [
          FittedBox(child: Text(formatRaceTime(s.elapsed), style: huge(96))),
          Text(
            '${s.distanceM.clamp(0, double.infinity).round()} m'
            '${s.phase == RacePhase.finished ? ' · finished' : ''}',
            style: theme.textTheme.headlineSmall,
          ),
          if (s.falseStart) const FalseStartBadge(large: true),
        ],
      ),
      RacePhase.failed => Text(
        'Error: ${s.error}',
        style: TextStyle(color: theme.colorScheme.error),
      ),
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: header),
        ),
        if (s.recordingAfterFinish)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Still recording for a few seconds: stop on the real finish '
              'mark and stand still',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        if (_savedName != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Saved $_savedName', style: theme.textTheme.bodySmall),
          ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: [
              for (var i = 0; i < widget.checkpoints.length; i++)
                _checkpointTile(
                  context,
                  widget.checkpoints[i],
                  i < s.results.length ? s.results[i] : null,
                ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: s.phase == RacePhase.finished || s.phase == RacePhase.failed
                ? FilledButton(
                    onPressed: () async {
                      s.stopRecording(); // triggers the save if still recording
                      await _save();
                      _leave();
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(80),
                      textStyle: theme.textTheme.headlineSmall,
                    ),
                    child: const Text('Done'),
                  )
                : OutlinedButton(
                    onPressed: () async {
                      await _save();
                      await s.cancel();
                      _leave();
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(80),
                      textStyle: theme.textTheme.headlineSmall,
                    ),
                    child: Text(
                      s.phase == RacePhase.countdown ? 'Cancel' : 'Abandon',
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  /// Red while waiting to start, green from the go beep and while on pace,
  /// amber after a checkpoint that was behind pace.
  static Color? _statusColour(RaceSession s) {
    switch (s.phase) {
      case RacePhase.countdown:
        return _red;
      case RacePhase.racing:
      case RacePhase.finished:
        if (s.results.isEmpty) return _green;
        return s.results.last.onPace ? _green : _amber;
      default:
        return null;
    }
  }

  // A strong, pure red so the countdown cannot be mistaken for amber.
  static const _red = Color(0xFFE00000);
  static final _green = Colors.green.shade600;
  static final _amber = Colors.amber.shade800;

  Widget _checkpointTile(
    BuildContext context,
    double cp,
    CheckpointResult? result,
  ) {
    final theme = Theme.of(context);
    final expected = widget.plan.expectedTimeAt(cp);
    if (result == null) {
      return ListTile(
        leading: const Icon(Icons.radio_button_unchecked),
        title: Text('${cp.round()} m'),
        trailing: Text(
          'target ${formatRaceTime(expected)}',
          style: theme.textTheme.bodyLarge,
        ),
      );
    }
    final good = result.onPace;
    final colour = good ? _green : _amber;
    return ListTile(
      leading: Icon(
        good ? Icons.check_circle : Icons.warning_amber_rounded,
        color: colour,
      ),
      title: Text('${cp.round()} m'),
      subtitle: Text('target ${formatRaceTime(expected)}'),
      trailing: Text(
        '${formatRaceTime(result.actual)}  ${formatDelta(result.delta)}',
        style: theme.textTheme.titleMedium?.copyWith(color: colour),
      ),
    );
  }
}
