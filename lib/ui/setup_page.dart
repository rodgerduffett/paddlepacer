import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../location/gps_monitor.dart';
import 'format.dart';
import 'race_page.dart';

/// Pick the event, target time and checkpoints, then start.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> with WidgetsBindingObserver {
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

  final _gps = GpsMonitor();
  // Real GPS on phones; desktop builds can only simulate.
  bool _simulate = !GpsMonitor.platformSupported;
  double _simPace = 1.0; // 1.0 = exactly on plan
  double _simSpeed = 4;

  Duration? get _targetTime => parseRaceTime(_target.text);

  List<double> get _intervals => switch (_distance) {
    200 => [50, 100],
    500 => [50, 100, 250],
    _ => [100, 250, 500],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_simulate) _gps.start();
  }

  /// Re-check after the athlete returns from location or app settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _simulate) return;
    final s = _gps.status;
    if (s != GpsStatus.searching && s != GpsStatus.ready) _gps.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _target.dispose();
    _gps.dispose();
    super.dispose();
  }

  void _setSimulate(bool v) {
    setState(() => _simulate = v);
    v ? _gps.stop() : _gps.start();
  }

  Future<void> _start() async {
    final target = _targetTime;
    if (target == null) return;
    // The race takes over the GPS (as a foreground service) while it runs.
    if (!_simulate) await _gps.stop();
    if (!mounted) return;
    final plan = RacePlan(
      profile: PaceProfile.genericSprint(),
      distanceM: _distance,
      targetTime: target,
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RacePage(
          plan: plan,
          checkpoints: plan.checkpointsEvery(_interval),
          countdown: Duration(seconds: _countdownS),
          simulation: _simulate
              ? SimulationSettings(paceFactor: _simPace, speed: _simSpeed)
              : null,
        ),
      ),
    );
    if (mounted && !_simulate) _gps.start();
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
            onChanged: GpsMonitor.platformSupported ? _setSimulate : null,
          ),
          if (!_simulate) _GpsStatusTile(gps: _gps),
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
            Text(
              'Speed: ${_simSpeed.round()}×',
              style: theme.textTheme.bodyLarge,
            ),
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
          ListenableBuilder(
            listenable: _gps,
            builder: (context, _) {
              final canStart = targetValid && (_simulate || _gps.hasFix);
              return FilledButton.icon(
                onPressed: canStart ? _start : null,
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  _simulate || _gps.hasFix ? 'Start' : 'Waiting for GPS…',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              );
            },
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

/// GPS readiness, with a way to fix permission or settings problems.
class _GpsStatusTile extends StatelessWidget {
  final GpsMonitor gps;

  const _GpsStatusTile({required this.gps});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gps,
      builder: (context, _) {
        final acc = gps.accuracyM;
        final accText = acc == null ? '' : ' (±${acc.round()} m)';
        final (
          IconData icon,
          Color colour,
          String text,
          String? action,
        ) = switch (gps.status) {
          GpsStatus.checking => (
            Icons.gps_not_fixed,
            Colors.grey,
            'Checking GPS…',
            null,
          ),
          GpsStatus.unsupported => (
            Icons.gps_off,
            Colors.grey,
            'No GPS on this device',
            null,
          ),
          GpsStatus.serviceDisabled => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location is turned off',
            'Settings',
          ),
          GpsStatus.permissionDenied => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location permission needed',
            'Allow',
          ),
          GpsStatus.permissionDeniedForever => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location permission denied',
            'Settings',
          ),
          GpsStatus.searching => (
            Icons.gps_not_fixed,
            Colors.amber.shade800,
            acc == null ? 'Searching for GPS…' : 'Weak GPS$accText',
            null,
          ),
          GpsStatus.ready => (
            Icons.gps_fixed,
            Colors.green.shade600,
            'GPS ready$accText',
            null,
          ),
        };
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: colour),
          title: Text(text),
          trailing: action == null
              ? null
              : TextButton(
                  onPressed: () => gps.status == GpsStatus.permissionDenied
                      ? gps.start()
                      : gps.openSettings(),
                  child: Text(action),
                ),
        );
      },
    );
  }
}
