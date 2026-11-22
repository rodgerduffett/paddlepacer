import 'package:flutter/material.dart';

import '../core/profile.dart';
import 'format.dart';
import 'race_page.dart';

/// Pick the event, target time and checkpoints, then start.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  static const _events = [200.0, 500.0, 1000.0];
  static final _defaultTargets = <double, String>{
    200.0: '0:40',
    500.0: '1:50',
    1000.0: '4:00',
  };

  double _distance = 500;
  double _interval = 100;
  final _target = TextEditingController(text: _defaultTargets[500]);
  int _countdownS = 15;

  bool _simulate = true;
  double _simPace = 1.0; // 1.0 = exactly on plan
  double _simSpeed = 4;

  Duration? get _targetTime => parseRaceTime(_target.text);

  List<double> get _intervals => switch (_distance) {
        200 => [50, 100],
        500 => [50, 100, 250],
        _ => [100, 250, 500],
      };

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  void _start() {
    final target = _targetTime;
    if (target == null) return;
    final plan = RacePlan(
      profile: PaceProfile.genericSprint(),
      distanceM: _distance,
      targetTime: target,
    );
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RacePage(
        plan: plan,
        checkpoints: plan.checkpointsEvery(_interval),
        countdown: Duration(seconds: _countdownS),
        simulation: _simulate
            ? SimulationSettings(paceFactor: _simPace, speed: _simSpeed)
            : null,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetValid = _targetTime != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Pacemaker')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Event', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<double>(
            segments: [
              for (final d in _events)
                ButtonSegment(value: d, label: Text('${d.round()}m')),
            ],
            selected: {_distance},
            onSelectionChanged: (s) => setState(() {
              _distance = s.single;
              _target.text = _defaultTargets[_distance]!;
              if (!_intervals.contains(_interval)) _interval = _intervals[1];
            }),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _target,
            keyboardType: TextInputType.datetime,
            decoration: InputDecoration(
              labelText: 'Target time (m:ss)',
              border: const OutlineInputBorder(),
              errorText: targetValid ? null : 'Enter a time like 1:50',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),
          Text('Feedback every', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<double>(
            segments: [
              for (final i in _intervals)
                ButtonSegment(value: i, label: Text('${i.round()}m')),
            ],
            selected: {_interval},
            onSelectionChanged: (s) => setState(() => _interval = s.single),
          ),
          const SizedBox(height: 24),
          Text('Countdown: $_countdownS s', style: theme.textTheme.titleMedium),
          Slider(
            value: _countdownS.toDouble(),
            min: 5,
            max: 60,
            divisions: 11,
            label: '$_countdownS s',
            onChanged: (v) => setState(() => _countdownS = v.round()),
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Simulate'),
            subtitle: const Text('Virtual athlete and fake GPS, for testing'),
            value: _simulate,
            onChanged: (v) => setState(() => _simulate = v),
          ),
          if (_simulate) ...[
            Text(
              'Athlete pace: ${_simPaceLabel(_simPace)}',
              style: theme.textTheme.bodyLarge,
            ),
            Slider(
              value: _simPace,
              min: 0.95,
              max: 1.05,
              divisions: 20,
              label: _simPaceLabel(_simPace),
              onChanged: (v) => setState(() => _simPace = v),
            ),
            Text('Speed: ${_simSpeed.round()}×',
                style: theme.textTheme.bodyLarge),
            Slider(
              value: _simSpeed,
              min: 1,
              max: 10,
              divisions: 9,
              label: '${_simSpeed.round()}×',
              onChanged: (v) => setState(() => _simSpeed = v),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: targetValid && _simulate ? _start : null,
            icon: const Icon(Icons.play_arrow),
            label: Text(_simulate ? 'Start' : 'Real GPS coming soon'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56)),
          ),
        ],
      ),
    );
  }

  static String _simPaceLabel(double f) {
    final pct = ((f - 1) * 100).round();
    if (pct == 0) return 'on plan';
    return pct > 0 ? '$pct% slower' : '${-pct}% faster';
  }
}
