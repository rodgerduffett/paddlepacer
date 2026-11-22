import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../race/personal_bests.dart';
import '../race/run_history.dart';
import '../settings/app_settings.dart';
import 'send_profile_page.dart';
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

  @override
  void initState() {
    super.initState();
    _currentSetId = widget.currentSetId;
    _load();
  }

  Future<void> _load() async {
    final runs = await widget.history.loadDay(DateTime.now());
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
        title: Text("Today's ${widget.label.toLowerCase()}"),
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
      body: sets == null
          ? const Center(child: CircularProgressIndicator())
          : sets.isEmpty
          ? const Center(child: Text('No runs yet today'))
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
              '${f.profileName}${step != null ? '  ·  every $step m' : ''}'
              '  ·  from ${_clock(f.startTime)}',
              style: theme.textTheme.bodySmall,
            ),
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
      onLongPress: () => _sendRunAsChallenge(context, run),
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

  const _Dot({this.result});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final outline = Theme.of(context).colorScheme.outline;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: r == null
            ? null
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
