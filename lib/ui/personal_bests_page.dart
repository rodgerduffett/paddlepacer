import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../race/personal_bests.dart';
import '../settings/app_settings.dart';
import 'send_profile_page.dart';
import 'format.dart';

/// Lists personal bests per distance, with reset controls (e.g. to clear
/// test runs or start a new season).
class PersonalBestsPage extends StatefulWidget {
  final PersonalBests store;

  const PersonalBestsPage({super.key, required this.store});

  @override
  State<PersonalBestsPage> createState() => _PersonalBestsPageState();
}

class _PersonalBestsPageState extends State<PersonalBestsPage> {
  List<PersonalBest>? _pbs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.store.loadAll();
    if (!mounted) return;
    setState(
      () =>
          _pbs = all.values.toList()
            ..sort((a, b) => a.distanceM.compareTo(b.distanceM)),
    );
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Reset'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _reset(PersonalBest pb) async {
    final ok = await _confirm(
      'Reset ${pb.distanceM.round()} m PB?',
      'Clears ${formatRaceTime(pb.time)}. Your next finished '
          '${pb.distanceM.round()} m run becomes the new PB.',
    );
    if (!ok) return;
    await widget.store.reset(pb.distanceM);
    await _load();
  }

  void _challenge(PersonalBest pb) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SendProfilePage(
          profile: pb.toProfile().copyWith(
            name: 'PB ${pb.distanceM.round()} m ${formatRaceTime(pb.time)}',
            targetTime: pb.time,
            kind: PaceProfile.kindChallenge,
          ),
          settings: AppSettings(),
        ),
      ),
    );
  }

  Future<void> _resetAll() async {
    final ok = await _confirm(
      'Reset all personal bests?',
      'Clears every PB. Your next finished run at each distance becomes '
          'the new PB. Saved runs are kept.',
    );
    if (!ok) return;
    await widget.store.resetAll();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pbs = _pbs;
    return Scaffold(
      appBar: AppBar(title: const Text('Personal bests')),
      body: pbs == null
          ? const Center(child: CircularProgressIndicator())
          : pbs.isEmpty
          ? const Center(child: Text('No personal bests yet'))
          : ListView(
              padding:
                  const EdgeInsets.all(12) +
                  MediaQuery.paddingOf(context).copyWith(top: 0),
              children: [
                for (final pb in pbs)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.emoji_events,
                        color: Colors.amber.shade700,
                        size: 32,
                      ),
                      title: Text(
                        '${pb.distanceM.round()} m  ·  ${formatRaceTime(pb.time)}',
                        style: theme.textTheme.titleMedium,
                      ),
                      subtitle: Text(_date(pb.achieved)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () => _challenge(pb),
                            icon: const Icon(Icons.sports_score),
                            tooltip: 'Send as a challenge',
                          ),
                          TextButton(
                            onPressed: () => _reset(pb),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _resetAll,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset all personal bests'),
                ),
              ],
            ),
    );
  }
}

const _months = [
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

String _date(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';
