import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/course.dart';
import '../core/saved_course.dart';
import '../courses/course_from_run.dart';
import '../courses/course_store.dart';
import 'save_course_page.dart';
import '../core/profile.dart';
import '../race/personal_bests.dart';
import '../race/run_history.dart';
import '../settings/app_settings.dart';
import 'send_profile_page.dart';
import 'false_start_badge.dart';
import 'share_preview_page.dart';
import 'format.dart';

/// Fun names for the day's runs, shown on the button and in the title.
const dayLabels = [
  'Streak',
  'Glory',
  'Flex',
  'Misery',
  'Pain',
  'Grind',
  'Hope',
  'Loot',
  'Burn',
  'Agony',
  'Darkness',
  'Wall',
  'Sweat',
];

String randomDayLabel() => dayLabels[math.Random().nextInt(dayLabels.length)];

/// Today's runs, grouped into sets (newest first): one line per run with
/// its time, ± target, direction and a dot per checkpoint.
class DayRunsPage extends StatefulWidget {
  final RunHistory history;

  /// The set new runs will go into, highlighted in the list.
  final String? currentSetId;

  /// If given, shows a "Start new set" action; returns the new set id.
  final Future<String> Function()? onStartNewSet;

  /// One of [dayLabels]; the title reads e.g. "Today's glory".
  final String label;

  const DayRunsPage({
    super.key,
    required this.history,
    this.currentSetId,
    this.onStartNewSet,
    this.label = 'Glory',
  });

  @override
  State<DayRunsPage> createState() => _DayRunsPageState();
}

class _RunSet {
  final String key;
  final List<RunSummary> runs = [];
  _RunSet(this.key);
  RunSummary get first => runs.first;
}

class _DayRunsPageState extends State<DayRunsPage> {
  List<_RunSet>? _sets;
  String? _currentSetId;

  /// The day shown (local midnight); today by default.
  DateTime _day = _today();
  List<DateTime> _days = const [];

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isToday => _day == _today();

  /// Nearest earlier / later day that has runs, if any.
  DateTime? get _earlier {
    for (final d in _days) {
      if (d.isBefore(_day)) return d;
    }
    return null;
  }

  DateTime? get _later {
    DateTime? found;
    for (final d in _days) {
      if (d.isAfter(_day)) found = d;
    }
    if (found == null && !_isToday) return _today();
    return found;
  }

  Future<void> _go(DateTime day) async {
    setState(() {
      _day = day;
      _sets = null;
    });
    await _load();
  }

  @override
  void initState() {
    super.initState();
    _currentSetId = widget.currentSetId;
    _load();
  }

  Future<void> _load() async {
    final days = await widget.history.daysWithRuns();
    final runs = await widget.history.loadDay(_day);
    if (mounted) _days = days;
    final byKey = <String, _RunSet>{};
    for (final r in runs) {
      // Runs saved before sets existed are grouped by their settings.
      final key =
          r.setId ??
          'legacy|${r.distanceM}|${r.target.inMilliseconds}|${r.profileName}|'
              '${r.checkpointsM.length}|${r.simulated}';
      byKey.putIfAbsent(key, () => _RunSet(key)).runs.add(r);
    }
    final sets = byKey.values.toList()
      ..sort((a, b) => b.first.startTime.compareTo(a.first.startTime));
    if (mounted) setState(() => _sets = sets);
  }

  Future<void> _startNewSet() async {
    final id = await widget.onStartNewSet!();
    if (!mounted) return;
    setState(() => _currentSetId = id);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('New set started: the next run begins it')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isToday ? "Today's ${widget.label.toLowerCase()}" : _dayTitle(_day),
        ),
        actions: [
          if (sets != null && sets.isNotEmpty)
            IconButton(
              onPressed: () =>
                  _openShare(context, [for (final s in sets.reversed) s.runs]),
              icon: const Icon(Icons.share),
              tooltip: "Share all today's runs",
            ),
          if (widget.onStartNewSet != null)
            TextButton.icon(
              onPressed: _startNewSet,
              icon: const Icon(Icons.playlist_add),
              label: const Text('New set'),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _earlier == null ? null : () => _go(_earlier!),
                  icon: const Icon(Icons.chevron_left),
                  label: Text(
                    _earlier == null ? 'Earlier' : _dayTitle(_earlier!),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _later == null ? null : () => _go(_later!),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          _later == null
                              ? 'Later'
                              : _later == _today()
                              ? 'Today'
                              : _dayTitle(_later!),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: sets == null
          ? const Center(child: CircularProgressIndicator())
          : sets.isEmpty
          ? Center(
              child: Text(_isToday ? 'No runs yet today' : 'No runs that day'),
            )
          : ListView(
              padding:
                  const EdgeInsets.all(12) +
                  MediaQuery.paddingOf(context).copyWith(top: 0),
              children: [
                for (final s in sets)
                  _SetCard(set: s, current: s.key == _currentSetId),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'Long-press a run to send it to someone as a challenge.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
    );
  }
}

class _SetCard extends StatelessWidget {
  final _RunSet set;
  final bool current;

  const _SetCard({required this.set, required this.current});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = set.first;
    final step = f.checkpointsM.isNotEmpty
        ? f.checkpointsM.first.round()
        : null;
    final finished = [
      for (final r in set.runs)
        if (r.finish != null) r.finish!,
    ];
    final best = finished.isEmpty
        ? null
        : finished.reduce((a, b) => a.actual <= b.actual ? a : b);

    return Card(
      shape: current
          ? RoundedRectangleBorder(
              side: BorderSide(color: theme.colorScheme.primary, width: 2),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${f.distanceM.round()} m  ·  target '
                    '${formatRaceTime(f.target)}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (f.simulated) const _Tag('practice'),
                if (current) const _Tag('current'),
                IconButton(
                  onPressed: () => _openShare(context, [set.runs]),
                  icon: const Icon(Icons.share),
                  tooltip: 'Share this set',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Text(
              '${f.courseName != null ? '${f.courseName}  ·  ' : ''}'
              '${f.profileName}${step != null ? '  ·  every $step m' : ''}'
              '  ·  from ${_clock(f.startTime)}',
              style: theme.textTheme.bodySmall,
            ),
            if (f.conditions != null)
              Text(f.conditions!.describe(), style: theme.textTheme.bodySmall),
            Text(
              '${set.runs.length} run${set.runs.length == 1 ? '' : 's'}'
              '${best != null ? '  ·  best ${formatRaceTime(best.actual)} '
                        '(${formatDelta(best.delta)})' : ''}',
              style: theme.textTheme.bodyMedium,
            ),
            const Divider(),
            for (var i = 0; i < set.runs.length; i++)
              _RunRow(run: set.runs[i], number: i + 1),
          ],
        ),
      ),
    );
  }
}

class _RunRow extends StatelessWidget {
  final RunSummary run;
  final int number;

  const _RunRow({required this.run, required this.number});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = run.finish;
    final last = run.results.isEmpty ? null : run.results.last;
    final colour = fin == null
        ? theme.colorScheme.onSurfaceVariant
        : fin.onPace
        ? Colors.green.shade600
        : Colors.amber.shade800;
    final tabular = const [FontFeature.tabularFigures()];

    return InkWell(
      onLongPress: () => _runActions(context, run),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text('$number', style: theme.textTheme.titleMedium),
                ),
                Text(
                  _clock(run.startTime),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(width: 8),
                if (run.headingDeg != null)
                  Transform.rotate(
                    angle: run.headingDeg! * math.pi / 180,
                    child: Icon(
                      Icons.navigation,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (run.conditions?.effectFor(run.headingDeg) case final e?)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(e.label, style: theme.textTheme.bodySmall),
                  ),
                if (run.falseStart)
                  const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: FalseStartBadge(),
                  ),
                if (run.muted)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.volume_off,
                      size: 18,
                      semanticLabel: 'Muted',
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const Spacer(),
                if (run.personalBest)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.emoji_events,
                      size: 22,
                      color: Colors.amber.shade700,
                    ),
                  ),
                Text(
                  fin != null
                      ? '${formatRaceTime(fin.actual)}  ${formatDelta(fin.delta)}'
                      : last != null
                      ? 'stopped at ${last.distanceM.round()} m'
                      : 'no checkpoints',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colour,
                    fontWeight: fin != null ? FontWeight.w700 : null,
                    fontFeatures: tabular,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (var i = 0; i < run.checkpointsM.length; i++)
                    _Dot(
                      result: i < run.results.length ? run.results[i] : null,
                      falseStart: i == 0 && run.falseStart,
                      size: dotSize(run.checkpointsM.length, 12),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A checkpoint dot: green on pace, amber behind, hollow if not reached.
class _Dot extends StatelessWidget {
  final SavedCheckpoint? result;

  /// First dot of a false-start run: red.
  final bool falseStart;

  final double size;

  const _Dot({this.result, this.falseStart = false, this.size = 12});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final outline = Theme.of(context).colorScheme.outline;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: r == null
            ? null
            : falseStart
            ? FalseStartBadge.red
            : r.onPace
            ? Colors.green.shade600
            : Colors.amber.shade800,
        border: r == null ? Border.all(color: outline) : null,
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
      ),
    );
  }
}

/// Long-press on a run: send it (its time and pacing) as a challenge.
/// Long-press on a run: what can be done with it.
Future<void> _runActions(BuildContext context, RunSummary run) async {
  final canBeCourse =
      isPathCourse(run.distanceM) && !run.simulated && run.filePath != null;
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.flag),
            title: const Text('Send as a challenge'),
            subtitle: const Text('Someone races your time and pacing'),
            onTap: () => Navigator.pop(context, 'challenge'),
          ),
          if (canBeCourse)
            ListTile(
              leading: const Icon(Icons.route),
              title: const Text('Save as course'),
              subtitle: const Text(
                'Later runs measure along this line and finish back at '
                'the start mark',
              ),
              onTap: () => Navigator.pop(context, 'course'),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'challenge':
      await _sendRunAsChallenge(context, run);
    case 'course':
      await _saveAsCourse(context, run);
  }
}

Future<void> _saveAsCourse(BuildContext context, RunSummary run) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  CourseDraft draft;
  try {
    draft = courseDraftFromRunJson(
      jsonDecode(await File(run.filePath!).readAsString())
          as Map<String, dynamic>,
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not read run: $e')));
    return;
  }
  final saved = await nav.push<SavedCourse>(
    MaterialPageRoute(
      builder: (_) => SaveCoursePage(
        draft: draft,
        eventM: run.distanceM,
        store: CourseStore(),
      ),
    ),
  );
  if (saved != null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Saved "${saved.name}". Choose it in setup under Course.',
        ),
      ),
    );
  }
}

Future<void> _sendRunAsChallenge(BuildContext context, RunSummary run) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  PersonalBest? asPb;
  if (run.filePath != null) {
    try {
      asPb = personalBestFromRunJson(
        run.fileName,
        jsonDecode(await File(run.filePath!).readAsString())
            as Map<String, dynamic>,
      );
    } catch (_) {}
  }
  if (asPb == null) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Only finished, non-practice runs can be sent'),
      ),
    );
    return;
  }
  nav.push(
    MaterialPageRoute(
      builder: (_) => SendProfilePage(
        profile: asPb!.toProfile().copyWith(
          name: '${run.distanceM.round()} m ${formatRaceTime(asPb.time)}',
          targetTime: asPb.time,
          kind: PaceProfile.kindChallenge,
        ),
        settings: AppSettings(),
      ),
    ),
  );
}

void _openShare(BuildContext context, List<List<RunSummary>> sets) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => SharePreviewPage(sets: sets)));
}

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthShort = [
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

String _dayTitle(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_monthShort[d.month - 1]}';
