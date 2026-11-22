import 'package:flutter/material.dart';

import '../audio/race_sounds.dart';
import '../core/clock.dart';
import '../core/profile.dart';
import '../core/race_tracker.dart';
import '../location/simulated_fix_source.dart';
import '../race/race_session.dart';
import 'format.dart';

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

  const RacePage({
    super.key,
    required this.plan,
    required this.checkpoints,
    required this.countdown,
    this.simulation,
  });

  @override
  State<RacePage> createState() => _RacePageState();
}

class _RacePageState extends State<RacePage> {
  late final RaceSession _session;
  final _sounds = AssetRaceSounds();

  @override
  void initState() {
    super.initState();
    final sim = widget.simulation;
    // Only simulation exists so far; real GPS arrives with the foreground
    // service.
    final clock = ScaledClock(sim?.speed ?? 1);
    _session = RaceSession(
      plan: widget.plan,
      checkpoints: widget.checkpoints,
      source: SimulatedFixSource(
        plan: widget.plan,
        clock: clock,
        paceFactor: sim?.paceFactor ?? 1,
      ),
      sounds: _sounds,
      clock: clock,
      countdown: widget.countdown,
    );
    _sounds.load().then((_) => _session.start());
  }

  @override
  void dispose() {
    _session.dispose();
    _sounds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.plan.distanceM.round()}m in '
            '${formatRaceTime(widget.plan.targetTime)}'
            '${widget.simulation != null ? ' (sim)' : ''}'),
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
      RacePhase.countdown => Column(children: [
          Text('Starting in', style: theme.textTheme.titleLarge),
          FittedBox(
            child: Text(
                '${(s.countdownRemaining.inMilliseconds / 1000).ceil()}',
                style: huge(180)),
          ),
        ]),
      RacePhase.racing || RacePhase.finished => Column(children: [
          FittedBox(
              child: Text(formatRaceTime(s.elapsed), style: huge(96))),
          Text(
            '${s.distanceM.clamp(0, double.infinity).round()} m'
            '${s.phase == RacePhase.finished ? ' · finished' : ''}',
            style: theme.textTheme.headlineSmall,
          ),
        ]),
      RacePhase.failed =>
        Text('Error: ${s.error}', style: TextStyle(color: theme.colorScheme.error)),
    };

    return Column(
      children: [
        Padding(padding: const EdgeInsets.all(24), child: Center(child: header)),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: [
              for (var i = 0; i < widget.checkpoints.length; i++)
                _checkpointTile(
                    context,
                    widget.checkpoints[i],
                    i < s.results.length ? s.results[i] : null),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: s.phase == RacePhase.finished || s.phase == RacePhase.failed
                ? FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56)),
                    child: const Text('Done'),
                  )
                : OutlinedButton(
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await s.cancel();
                      nav.pop();
                    },
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56)),
                    child: const Text('Abandon'),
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

  static final _red = Colors.red.shade700;
  static final _green = Colors.green.shade600;
  static final _amber = Colors.amber.shade800;

  Widget _checkpointTile(
      BuildContext context, double cp, CheckpointResult? result) {
    final theme = Theme.of(context);
    final expected = widget.plan.expectedTimeAt(cp);
    if (result == null) {
      return ListTile(
        leading: const Icon(Icons.radio_button_unchecked),
        title: Text('${cp.round()} m'),
        trailing: Text('target ${formatRaceTime(expected)}',
            style: theme.textTheme.bodyLarge),
      );
    }
    final good = result.onPace;
    final colour = good ? _green : _amber;
    return ListTile(
      leading: Icon(good ? Icons.check_circle : Icons.warning_amber_rounded,
          color: colour),
      title: Text('${cp.round()} m'),
      subtitle: Text('target ${formatRaceTime(expected)}'),
      trailing: Text(
        '${formatRaceTime(result.actual)}  ${formatDelta(result.delta)}',
        style: theme.textTheme.titleMedium?.copyWith(color: colour),
      ),
    );
  }
}
