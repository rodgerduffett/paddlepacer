import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/profile.dart';
import '../core/race_tracker.dart';
import '../location/gps_monitor.dart';
import '../race/run_history.dart';
import 'day_runs_page.dart';
import 'format.dart';
import 'gps_status_tile.dart';
import 'race_page.dart';

/// The in-boat screen: a huge START button and a large Back button, usable
/// with wet hands through a dry bag. Each run returns here with a summary,
/// ready to go again (e.g. back the other way).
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
  });

  @override
  State<ReadyPage> createState() => _ReadyPageState();
}

class _ReadyPageState extends State<ReadyPage> {
  List<CheckpointResult>? _last;
  int _runsInSet = 0;
  int _runsHere = 0;
  String? _setId;

  @override
  void initState() {
    super.initState();
    _setWakelock(true);
    _loadSet();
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
        ),
      ),
    );
    // A new set may have been started.
    await _loadSet();
    if (mounted && _runsInSet == 0) setState(() => _last = null);
  }

  @override
  void dispose() {
    _setWakelock(false);
    super.dispose();
  }

  static void _setWakelock(bool on) {
    // Not available in every environment (e.g. tests); never fatal.
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }

  Future<void> _go() async {
    final gps = widget.gps;
    if (gps != null) await gps.stop();
    if (!mounted) return;
    final results = await Navigator.of(context).push<List<CheckpointResult>>(
      MaterialPageRoute(
        builder: (_) => RacePage(
          plan: widget.plan,
          checkpoints: widget.checkpoints,
          countdown: widget.countdown,
          simulation: widget.simulation,
          returnWhenDone: true,
          setId: _setId,
        ),
      ),
    );
    if (!mounted) return;
    if (gps != null) unawaited(gps.start());
    if (results != null && results.isNotEmpty) {
      setState(() {
        _last = results;
        _runsHere++;
      });
      await _loadSet(); // run number within the set, from the saved files
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gps = widget.gps;
    final plan = widget.plan;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${plan.distanceM.round()} m  ·  target '
                '${formatRaceTime(plan.targetTime)}'
                '${widget.simulation != null ? '  ·  sim' : ''}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              if (gps != null) GpsStatusTile(gps: gps, large: true),
              if (_last != null)
                _LastRun(
                  results: _last!,
                  run: _runsInSet,
                  onTap: _openDay,
                  complete: _last!.length == widget.checkpoints.length,
                ),
              const SizedBox(height: 12),
              Expanded(
                child: gps == null
                    ? _startButton(context, enabled: true)
                    : ListenableBuilder(
                        listenable: gps,
                        builder: (context, _) =>
                            _startButton(context, enabled: gps.hasFix),
                      ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 88,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back, size: 32),
                        label: Text(
                          _runsHere > 0 ? 'Done' : 'Back',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: _openDay,
                        icon: const Icon(Icons.list, size: 32),
                        label: Text('Today', style: theme.textTheme.titleLarge),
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

  Widget _startButton(BuildContext context, {required bool enabled}) {
    return FilledButton(
      onPressed: enabled ? _go : null,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.green.shade700,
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
                enabled ? 'START' : 'WAITING\nFOR GPS',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              if (enabled)
                Text(
                  '${widget.countdown.inSeconds} s countdown',
                  style: const TextStyle(fontSize: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Summary of the previous run: finish time, ± target, a dot per checkpoint.
class _LastRun extends StatelessWidget {
  final List<CheckpointResult> results;
  final int run;

  /// False if the run was abandoned before the finish.
  final bool complete;
  final VoidCallback onTap;

  const _LastRun({
    required this.results,
    required this.run,
    required this.complete,
    required this.onTap,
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
                  Text(
                    complete
                        ? 'Run $run'
                        : 'Run $run · stopped at ${last.distanceM.round()} m',
                    style: theme.textTheme.titleMedium,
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
                  for (final r in results)
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: r.onPace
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
