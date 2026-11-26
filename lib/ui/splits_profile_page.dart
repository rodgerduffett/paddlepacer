import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../core/section_profile.dart';
import '../profiles/profile_store.dart';
import 'format.dart';
import 'profile_chart.dart';

/// Make a profile from race splits, e.g. a world championship final's
/// published 250 m splits: enter the time at each split and save it as a
/// profile (with the race time as its target) to race against or share.
class SplitsProfilePage extends StatefulWidget {
  final double distanceM;
  final ProfileStore store;

  const SplitsProfilePage({
    super.key,
    required this.distanceM,
    required this.store,
  });

  /// Typical split distances in published results.
  static List<double> defaultSplits(double distanceM) => switch (distanceM) {
    100 => [50, 100],
    200 => [50, 100, 150, 200],
    500 => [250, 500],
    >= 5000 => [for (var d = 1000.0; d < distanceM; d += 1000) d, distanceM],
    _ => [for (var d = 250.0; d < distanceM; d += 250) d, distanceM],
  };

  @override
  State<SplitsProfilePage> createState() => _SplitsProfilePageState();
}

class _Row {
  final distance = TextEditingController();
  final time = TextEditingController();
  void dispose() {
    distance.dispose();
    time.dispose();
  }
}

class _SplitsProfilePageState extends State<SplitsProfilePage> {
  final _name = TextEditingController();
  final _source = TextEditingController();
  late final List<_Row> _rows = [
    for (final d in SplitsProfilePage.defaultSplits(widget.distanceM))
      _Row()..distance.text = d.round().toString(),
  ];
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _source.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  /// The profile from the current entries, or an error message.
  (PaceProfile?, String?) _build() {
    final splits = <(double, Duration)>[];
    for (final r in _rows) {
      final d = double.tryParse(r.distance.text.trim());
      final t = parseRaceTime(r.time.text);
      if (d == null || t == null) return (null, 'Enter every split time');
      splits.add((d, t));
    }
    try {
      final (p, _) = SectionProfile.fromSplits(
        widget.distanceM,
        splits,
        name: _name.text.trim().isEmpty ? 'From splits' : _name.text.trim(),
      );
      return (p, null);
    } on ArgumentError catch (e) {
      return (null, e.message.toString());
    }
  }

  Future<void> _save() async {
    final (p, _) = _build();
    if (p == null || _name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final name = await widget.store.freeName(
      ProfileStore.isBuiltIn(p.name) ? '${p.name} (splits)' : p.name,
      widget.distanceM,
    );
    final saved = p.copyWith(
      name: name,
      note: _source.text.trim().isEmpty ? null : _source.text.trim(),
      category: PaceProfile.categoryRaceTarget,
    );
    await widget.store.save(saved);
    nav.pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (profile, error) = _build();
    final distance = widget.distanceM;
    return Scaffold(
      appBar: AppBar(title: Text('${distance.round()} m from splits')),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          Text(
            'Enter the time at each split, e.g. from a championship '
            'result. Pace between splits is taken as even; the first split '
            'uses a standing-start shape.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: TextField(
                      controller: _rows[i].distance,
                      // The finish is fixed at the event distance.
                      enabled: i < _rows.length - 1,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'at (m)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _rows[i].time,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: i == _rows.length - 1
                            ? 'Finish time (m:ss.s)'
                            : 'Time (m:ss.s)',
                        hintText: 'e.g. 0:52.3',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton(
                    onPressed: i < _rows.length - 1
                        ? () => setState(() => _rows.removeAt(i).dispose())
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Remove split',
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => _rows.insert(_rows.length - 1, _Row())),
              icon: const Icon(Icons.add),
              label: const Text('Add a split'),
            ),
          ),
          const SizedBox(height: 8),
          if (profile != null && error == null) ...[
            Text(
              '${distance.round()} m in ${formatRaceTime(profile.targetTime!)}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            IgnorePointer(
              child: ProfileChart(
                sections: SectionProfile.fromPaceProfile(
                  profile,
                  SectionProfile.boundariesFor(distance),
                ),
                distanceM: distance,
                targetTime: profile.targetTime!,
                minSpeed: 0.4,
                maxSpeed: 1.3,
                onChanged: (_, _) {},
              ),
            ),
          ] else if (error != null)
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Profile name',
              hintText: 'e.g. WC 2025 final winner',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _source,
            decoration: const InputDecoration(
              labelText: 'Source (optional)',
              hintText: 'e.g. ICF results, 2025 World Championships',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: profile != null && _name.text.trim().isNotEmpty && !_busy
                ? _save
                : null,
            icon: const Icon(Icons.save),
            label: const Text('Save profile'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
        ],
      ),
    );
  }
}
