import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../location/gps_monitor.dart';
import '../profiles/profile_store.dart';
import 'profile_editor_page.dart';
import 'race_page.dart';
import 'target_time_field.dart';

/// Pick the event, target time and checkpoints, then start.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> with WidgetsBindingObserver {
  static const _events = [100.0, 200.0, 500.0, 1000.0];
  static final _defaultTargets = <double, Duration>{
    100.0: const Duration(seconds: 22),
    200.0: const Duration(seconds: 45),
    500.0: const Duration(minutes: 1, seconds: 50),
    1000.0: const Duration(minutes: 4),
  };
  static final _intervalOptions = <double, List<double>>{
    100.0: [10, 20, 25, 50],
    200.0: [10, 20, 25, 50, 100],
    500.0: [10, 20, 50, 100, 250],
    1000.0: [20, 50, 100, 250, 500],
  };
  static final _defaultIntervals = <double, double>{
    100.0: 25,
    200.0: 50,
    500.0: 100,
    1000.0: 100,
  };

  double _distance = 500;
  double _interval = 100;
  Duration _targetValue = _defaultTargets[500.0]!;
  Duration? _targetTime = _defaultTargets[500.0]!;
  int _countdownS = 15;

  final _store = ProfileStore();
  List<PaceProfile> _profiles = ProfileStore.builtInsFor(500);
  PaceProfile _profile = ProfileStore.builtInsFor(500).first;

  final _gps = GpsMonitor();
  // Real GPS on phones; desktop builds can only simulate.
  bool _simulate = !GpsMonitor.platformSupported;
  double _simPace = 1.0; // 1.0 = exactly on plan
  double _simSpeed = 4;

  List<double> get _intervals => _intervalOptions[_distance]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_simulate) _gps.start();
    _loadProfiles();
  }

  Future<void> _loadProfiles({String? select}) async {
    final all = await _store.loadFor(_distance);
    if (!mounted) return;
    final want = select ?? _profile.name;
    setState(() {
      _profiles = all;
      _profile = all.firstWhere((p) => p.name == want, orElse: () => all.first);
    });
  }

  Future<void> _editProfile() async {
    final saved = await Navigator.of(context).push<PaceProfile>(
      MaterialPageRoute(
        builder: (_) => ProfileEditorPage(
          initial: _profile,
          distanceM: _distance,
          targetTime: _targetValue,
          store: _store,
        ),
      ),
    );
    if (saved != null) await _loadProfiles(select: saved.name);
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
      profile: _profile,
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
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          Text('Event', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<double>(
            showSelectedIcon: false,
            segments: [
              for (final d in _events)
                ButtonSegment(value: d, label: Text('${d.round()}m')),
            ],
            selected: {_distance},
            onSelectionChanged: (s) => setState(() {
              _distance = s.single;
              _targetValue = _defaultTargets[_distance]!;
              _targetTime = _targetValue;
              if (!_intervals.contains(_interval)) {
                _interval = _defaultIntervals[_distance]!;
              }
              // Profiles are per event; keep the same name if there is one.
              _loadProfiles(select: _profile.name);
            }),
          ),
          const SizedBox(height: 24),
          TargetTimeField(
            value: _targetValue,
            onChanged: (d) => setState(() {
              _targetTime = d;
              if (d != null) _targetValue = d;
            }),
          ),
          const SizedBox(height: 24),
          Text('Pace profile', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _profile.name,
                  items: [
                    for (final p in _profiles)
                      DropdownMenuItem(value: p.name, child: Text(p.name)),
                  ],
                  onChanged: (name) => setState(() {
                    _profile = _profiles.firstWhere((p) => p.name == name);
                  }),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _editProfile,
                icon: const Icon(Icons.tune),
                label: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Feedback every', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final i in _intervals)
                ChoiceChip(
                  label: Text('${i.round()}m'),
                  selected: _interval == i,
                  onSelected: (_) => setState(() => _interval = i),
                ),
            ],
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
