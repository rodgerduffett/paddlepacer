import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../location/gps_monitor.dart';
import '../profiles/profile_store.dart';
import '../core/conditions.dart';
import '../race/personal_bests.dart';
import '../audio/race_sounds.dart';
import '../audio/sound_set.dart';
import '../core/course.dart';
import '../core/saved_course.dart';
import '../courses/course_store.dart';
import '../settings/app_settings.dart';
import 'conditions_picker.dart';
import '../sharing/course_file.dart';
import '../sharing/incoming_files.dart';
import '../race/run_history.dart';
import 'day_runs_page.dart';
import 'profile_editor_page.dart';
import 'profile_picker.dart';
import 'format.dart';
import 'gps_status_tile.dart';
import 'help_page.dart';
import 'personal_bests_page.dart';
import 'profile_message.dart';
import 'splits_profile_page.dart';
import 'race_page.dart';
import 'ready_page.dart';
import 'target_time_field.dart';

/// Pick the event, target time and checkpoints, then start.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> with WidgetsBindingObserver {
  static const _sprintEvents = [100.0, 200.0, 500.0, 1000.0];

  /// Measured along the path paddled (see isPathCourse).
  static const _longEvents = [5000.0, 10000.0];
  static const _events = [..._sprintEvents, ..._longEvents];
  static final _defaultTargets = <double, Duration>{
    100.0: const Duration(seconds: 22),
    200.0: const Duration(seconds: 45),
    500.0: const Duration(minutes: 1, seconds: 50),
    1000.0: const Duration(minutes: 4),
    5000.0: const Duration(minutes: 24),
    10000.0: const Duration(minutes: 50),
  };
  static final _intervalOptions = <double, List<double>>{
    100.0: [10, 20, 25, 50],
    200.0: [10, 20, 25, 50, 100],
    500.0: [10, 20, 50, 100, 250],
    1000.0: [20, 50, 100, 250, 500],
    5000.0: [100, 250, 500, 1000],
    10000.0: [100, 250, 500, 1000],
  };
  static final _defaultIntervals = <double, double>{
    100.0: 20,
    200.0: 20,
    500.0: 20,
    1000.0: 20,
    5000.0: 500,
    10000.0: 500,
  };

  double _distance = 500;
  double _interval = 20;
  Duration _targetValue = _defaultTargets[500.0]!;
  Duration? _targetTime = _defaultTargets[500.0]!;
  int _countdownS = 15;

  /// Behind by more than this counts as behind (tenths of a second).
  int _marginTenths = 3;

  /// Set: reps and rest (from finish to the next start beep).
  int _reps = 1;
  Duration _rest = const Duration(minutes: 2);

  Duration get _margin => Duration(milliseconds: _marginTenths * 100);

  final _store = ProfileStore();
  final _history = RunHistory();
  final _sets = RunSets();
  final _pbs = PersonalBests();
  final _settings = AppSettings();
  Conditions _conditions = const Conditions();
  SoundSet _soundSet = SoundSet.classic;
  final _courseStore = CourseStore();

  /// Saved courses for the selected long event, and the one in use (null:
  /// measure the path paddled).
  List<SavedCourse> _courses = [];
  SavedCourse? _course;
  final _preview = SoundPreview();
  PersonalBest? _pb;
  bool _chasePb = false;

  /// Racing the personal best: its time and shape replace target/profile.
  bool get _chasing => _chasePb && _pb != null;
  List<PaceProfile> _profiles = ProfileStore.builtInsFor(500);
  PaceProfile _profile = ProfileStore.builtInsFor(500).first;

  final _gps = GpsMonitor();
  // Real GPS on phones; desktop builds can only simulate.
  bool _simulate = !GpsMonitor.platformSupported;
  double _simPace = 1.0; // 1.0 = exactly on plan
  double _simSpeed = 1; // real time by default, as on the water

  List<double> get _intervals => _intervalOptions[_distance]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _firstRunThenGps();
    _loadProfiles();
    _loadPb();
    _settings.conditions().then((c) {
      if (mounted) setState(() => _conditions = c);
    });
    _settings.soundSet().then((s) {
      if (mounted) setState(() => _soundSet = s);
    });
    profileToUse.addListener(_useImported);
    courseToUse.addListener(_useImportedCourse);
  }

  /// [select]: name to select; [applyTarget]: also take the selected
  /// profile's own target time, if it has one.
  Future<void> _loadProfiles({String? select, bool applyTarget = false}) async {
    final all = await _store.loadFor(_distance);
    if (!mounted) return;
    final want = select ?? _profile.name;
    setState(() {
      _profiles = all;
      _profile = all.firstWhere((p) => p.name == want, orElse: () => all.first);
      if (applyTarget) _applyProfileTarget();
    });
  }

  /// A profile made for a target time (e.g. a coach's plan) fills it in;
  /// it stays editable.
  void _applyProfileTarget() {
    final t = _profile.targetTime;
    if (t == null) return;
    _targetValue = t;
    _targetTime = t;
  }

  /// A received pace plan or challenge to use now: switch to its event and
  /// select it, with its target time.
  void _useImported() {
    final p = profileToUse.value;
    if (p == null) return;
    profileToUse.value = null;
    final d = p.distanceM;
    if (d != null && _events.contains(d)) {
      setState(() {
        _distance = d;
        if (!_intervals.contains(_interval)) {
          _interval = _defaultIntervals[_distance]!;
        }
        _chasePb = false;
      });
      _loadPb();
      _loadCourses();
    }
    _loadProfiles(select: p.name, applyTarget: true);
  }

  /// A received course to use now: switch to its event and select it.
  Future<void> _useImportedCourse() async {
    final c = courseToUse.value;
    if (c == null) return;
    courseToUse.value = null;
    await _settings.setCourseFor(c.eventM, c.name);
    if (!mounted) return;
    if (_distance != c.eventM && _events.contains(c.eventM)) {
      _selectEvent(c.eventM); // loads its courses, selecting this one
    } else {
      await _loadCourses();
    }
  }

  /// First run: show the guide before Android asks for location, so the
  /// request makes sense. Then start watching the GPS.
  Future<void> _firstRunThenGps() async {
    if (!await _settings.seenHelp()) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const HelpPage(firstRun: true)));
      await _settings.setSeenHelp();
    }
    if (mounted && !_simulate) _gps.start();
  }

  void _openHelp() => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const HelpPage()));

  Future<void> _loadPb() async {
    final pb = await _pbs.forDistance(_distance);
    if (!mounted) return;
    setState(() => _pb = pb);
  }

  Future<void> _openPbs() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PersonalBestsPage(store: _pbs)));
    await _loadPb();
  }

  Future<void> _fromSplits() async {
    final saved = await Navigator.of(context).push<PaceProfile>(
      MaterialPageRoute(
        builder: (_) => SplitsProfilePage(distanceM: _distance, store: _store),
      ),
    );
    if (saved != null) {
      await _loadProfiles(select: saved.name, applyTarget: true);
    }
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
    profileToUse.removeListener(_useImported);
    courseToUse.removeListener(_useImportedCourse);
    _gps.dispose();
    _preview.dispose();
    super.dispose();
  }

  void _setSimulate(bool v) {
    setState(() => _simulate = v);
    v ? _gps.stop() : _gps.start();
  }

  /// The settings that define a set; changing any of them starts a new one.
  String _signature(Duration target) => RunSets.signature(
    distanceM: _distance,
    target: _chasing ? Duration.zero : target,
    profileName: _chasing ? PersonalBest.profileName : _profile.name,
    intervalM: _interval,
    simulated: _simulate,
    margin: _margin,
    reps: _reps,
    rest: _rest,
    conditions: _conditions,
    courseName: _course?.name,
  );

  void _openDay() {
    final target = _targetTime;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DayRunsPage(
          history: _history,
          onStartNewSet: target == null
              ? null
              : () => _sets.startNew(_signature(target)),
          label: randomDayLabel(),
        ),
      ),
    );
  }

  /// Opens the Ready screen: big START / Back buttons for use in the boat.
  Future<void> _start() async {
    final target = _chasing ? _pb!.time : _targetTime;
    if (target == null) return;
    final plan = RacePlan(
      profile: _chasing ? _pb!.toProfile() : _profile,
      distanceM: _distance,
      targetTime: target,
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReadyPage(
          plan: plan,
          checkpoints: plan.checkpointsEvery(_interval),
          countdown: Duration(seconds: _countdownS),
          simulation: _simulate
              ? SimulationSettings(paceFactor: _simPace, speed: _simSpeed)
              : null,
          gps: _simulate ? null : _gps,
          setSignature: _signature(target),
          sets: _sets,
          history: _history,
          reps: _reps,
          rest: _rest,
          margin: _margin,
          conditions: _conditions,
          personalBests: _pbs,
          chasePersonalBest: _chasing,
          soundSet: _soundSet,
          savedCourse: _course,
        ),
      ),
    );
    await _loadPb(); // the session may have set a new one
  }

  void _selectEvent(double d) => setState(() {
    _distance = d;
    _targetValue = _defaultTargets[_distance]!;
    _targetTime = _targetValue;
    if (!_intervals.contains(_interval)) {
      _interval = _defaultIntervals[_distance]!;
    }
    // Profiles are per event; keep the same name if there is one.
    _loadProfiles(select: _profile.name);
    _loadPb();
    _loadCourses();
  });

  Future<void> _loadCourses() async {
    final event = _distance;
    if (!isPathCourse(event)) {
      setState(() {
        _courses = [];
        _course = null;
      });
      return;
    }
    final courses = await _courseStore.forEvent(event);
    final want = await _settings.courseFor(event);
    if (!mounted || _distance != event) return;
    setState(() {
      _courses = courses;
      _course = courses.where((c) => c.name == want).firstOrNull;
    });
  }

  void _chooseCourse(SavedCourse? c) {
    setState(() => _course = c);
    _settings.setCourseFor(_distance, c?.name);
  }

  Future<void> _shareCourse(SavedCourse c) async {
    await CourseFile.share(c, from: await _settings.yourName());
  }

  Future<void> _deleteCourse(SavedCourse c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${c.name}"?'),
        content: const Text('Runs already done on it are kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _courseStore.delete(c.name, c.eventM);
    if (_course?.name == c.name) _chooseCourse(null);
    await _loadCourses();
  }

  Widget _coursePicker(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Course', style: theme.textTheme.titleMedium),
          Row(
            children: [
              Expanded(
                child: DropdownButton<SavedCourse?>(
                  isExpanded: true,
                  value: _course,
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('None: measure the path paddled'),
                    ),
                    for (final c in _courses)
                      DropdownMenuItem(
                        value: c,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _chooseCourse,
                ),
              ),
              if (_course case final c?) ...[
                IconButton(
                  onPressed: () => _shareCourse(c),
                  icon: const Icon(Icons.share),
                  tooltip: 'Send to the squad',
                ),
                IconButton(
                  onPressed: () => _deleteCourse(c),
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete course',
                ),
              ],
            ],
          ),
          Text(
            _course != null
                ? 'Measured along the course, finishing back at its '
                      'start/finish mark. Wandering off the line adds '
                      'nothing. Share sends it to the squad.'
                : _courses.isEmpty
                ? 'Distance follows the path you paddle. To fix it to a '
                      'course: after a run that starts and finishes at the '
                      'same mark, long-press it in the day\'s runs and '
                      'choose Save as course, or open a course sent by '
                      'a squad mate.'
                : 'Distance follows the path you paddle.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _eventButtons(List<double> events, {String Function(double)? label}) =>
      SegmentedButton<double>(
        showSelectedIcon: false,
        emptySelectionAllowed: true,
        segments: [
          for (final d in events)
            ButtonSegment(
              value: d,
              label: Text(label?.call(d) ?? '${d.round()}m'),
            ),
        ],
        selected: {if (events.contains(_distance)) _distance},
        onSelectionChanged: (s) {
          if (s.isNotEmpty) _selectEvent(s.single);
        },
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetValid = _chasing || _targetTime != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('PaddlePacer'),
        actions: [
          IconButton(
            onPressed: _openDay,
            icon: const Icon(Icons.list),
            tooltip: "Today's glory",
          ),
          IconButton(
            onPressed: _openPbs,
            icon: const Icon(Icons.emoji_events),
            tooltip: 'Personal bests',
          ),
          IconButton(
            onPressed: _openHelp,
            icon: const Icon(Icons.help_outline),
            tooltip: 'How it works',
          ),
        ],
      ),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          Text('Event', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _eventButtons(_sprintEvents),
          const SizedBox(height: 8),
          _eventButtons(_longEvents, label: (d) => '${(d / 1000).round()} km'),
          if (isPathCourse(_distance)) _coursePicker(theme),
          const SizedBox(height: 24),
          Text('Pace profile', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          // Chasing the PB: target and profile come from it.
          IgnorePointer(
            ignoring: _chasing,
            child: Opacity(
              opacity: _chasing ? 0.4 : 1,
              child: Row(
                children: [
                  Expanded(
                    child: ProfilePickerField(
                      profiles: _profiles,
                      selected: _profile,
                      onChanged: (p) => setState(() {
                        _profile = p;
                        _applyProfileTarget();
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
            ),
          ),
          if (!_chasing) ProfileMessage(profile: _profile),
          if (!_chasing)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _fromSplits,
                icon: const Icon(Icons.format_list_numbered),
                label: const Text('Make a profile from race splits'),
              ),
            ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              Icons.emoji_events,
              color: _pb != null ? Colors.amber.shade700 : null,
            ),
            title: const Text('Chase my personal best'),
            subtitle: Text(
              _pb == null
                  ? 'No personal best yet at ${_distance.round()} m: '
                        'finish a run to set one'
                  : 'PB ${formatRaceTime(_pb!.time)} · ${_shortDate(_pb!.achieved)}'
                        '${_chasing ? '\nTarget and pacing follow your PB; a new PB becomes the next target' : ''}',
            ),
            value: _chasing,
            onChanged: _pb == null ? null : (v) => setState(() => _chasePb = v),
          ),
          if (_pb != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _openPbs,
                child: const Text('Manage personal bests'),
              ),
            ),
          const SizedBox(height: 12),
          // Chasing the PB: the target comes from it too.
          IgnorePointer(
            ignoring: _chasing,
            child: Opacity(
              opacity: _chasing ? 0.4 : 1,
              child: TargetTimeField(
                value: _targetValue,
                onChanged: (d) => setState(() {
                  _targetTime = d;
                  if (d != null) _targetValue = d;
                }),
              ),
            ),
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
          Text('Sounds', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final set in SoundSet.values)
                ChoiceChip(
                  label: Text(set.label),
                  selected: _soundSet == set,
                  onSelected: (_) {
                    setState(() => _soundSet = set);
                    _settings.setSoundSet(set);
                    _preview.play(set);
                  },
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${_soundSet.description}. Tap to hear it.',
            style: theme.textTheme.bodySmall,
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
          Text(
            'On-pace margin: ${(_marginTenths / 10).toStringAsFixed(1)} s',
            style: theme.textTheme.titleMedium,
          ),
          Text(
            'Up to this far behind plan still sounds the on-pace chime, so '
            'GPS wobble does not flip the tone.',
            style: theme.textTheme.bodySmall,
          ),
          Slider(
            value: _marginTenths.toDouble(),
            min: 0,
            max: 10,
            divisions: 10,
            label: '${(_marginTenths / 10).toStringAsFixed(1)} s',
            onChanged: (v) => setState(() => _marginTenths = v.round()),
          ),
          const Divider(height: 32),
          Text('Set', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          _Stepper(
            label: 'Reps',
            value: _reps == 1 ? '1 (single runs)' : '$_reps',
            onMinus: _reps > 1 ? () => setState(() => _reps--) : null,
            onPlus: _reps < 20 ? () => setState(() => _reps++) : null,
          ),
          if (_reps > 1) ...[
            _Stepper(
              label: 'Rest',
              value:
                  '${_rest.inMinutes}:${(_rest.inSeconds % 60).toString().padLeft(2, '0')}',
              onMinus: _rest > const Duration(seconds: 30)
                  ? () => setState(() => _rest -= const Duration(seconds: 15))
                  : null,
              onPlus: _rest < const Duration(minutes: 10)
                  ? () => setState(() => _rest += const Duration(seconds: 15))
                  : null,
            ),
            Text(
              'From crossing the finish to the next start beep. After each '
              'rep the countdown and start happen by themselves.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          Text('Conditions', style: theme.textTheme.titleMedium),
          Text(
            'Saved with each run, so headwind and tailwind legs can be '
            'compared afterwards.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          ConditionsPicker(
            value: _conditions,
            onChanged: (c) {
              setState(() => _conditions = c);
              _settings.setConditions(c);
            },
          ),
          const Divider(height: 32),
          if (!_simulate) GpsStatusTile(gps: _gps),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: _gps,
            builder: (context, _) {
              // GPS can still be finding a fix: the Ready screen waits for it.
              final canStart = targetValid;
              return FilledButton.icon(
                onPressed: canStart ? _start : null,
                icon: Icon(_simulate ? Icons.school : Icons.kayaking),
                label: Text(_simulate ? 'Practice' : 'Ready to go'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              );
            },
          ),
          const Divider(height: 40),
          // Practice mode: learn the app and hear the tones on land.
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.school),
            title: const Text('Practice mode'),
            subtitle: const Text(
              'A virtual paddler and pretend GPS, to learn the screens and '
              'hear the tones on land. Runs are marked as practice.',
            ),
            value: _simulate,
            onChanged: GpsMonitor.platformSupported ? _setSimulate : null,
          ),
          if (_simulate) ...[
            Text(
              'Virtual paddler: ${_simPaceLabel(_simPace)}',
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
              _simSpeed.round() == 1
                  ? 'Speed: real time'
                  : 'Speed: ${_simSpeed.round()}× faster than real time',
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

/// A labelled value with large − / + buttons.
class _Stepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _Stepper({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(label, style: theme.textTheme.bodyLarge),
          ),
          IconButton.filledTonal(
            onPressed: onMinus,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ),
          IconButton.filledTonal(
            onPressed: onPlus,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _shortDate(DateTime t) =>
    '${t.day} ${_monthNames[t.month - 1]} ${t.year}';
