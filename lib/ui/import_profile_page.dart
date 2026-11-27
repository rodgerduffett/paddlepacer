import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../core/section_profile.dart';
import '../profiles/profile_store.dart';
import 'format.dart';
import 'profile_chart.dart';

/// What the athlete chose to do with a received profile.
class ImportResult {
  final PaceProfile saved;

  /// Go straight to setup with this profile (and its target) selected.
  final bool useNow;

  const ImportResult(this.saved, {required this.useNow});
}

/// Shown when a shared profile is opened with PaddlePacer: who it's from,
/// their message, the target and the pacing, with Save / Use now.
class ImportProfilePage extends StatefulWidget {
  final PaceProfile profile;
  final ProfileStore store;

  const ImportProfilePage({
    super.key,
    required this.profile,
    required this.store,
  });

  @override
  State<ImportProfilePage> createState() => _ImportProfilePageState();
}

class _ImportProfilePageState extends State<ImportProfilePage> {
  late final _name = TextEditingController(text: _defaultName());
  bool _busy = false;

  PaceProfile get p => widget.profile;
  bool get _challenge => p.kind == PaceProfile.kindChallenge;

  String _defaultName() {
    final from = p.author != null ? ' (${p.author})' : '';
    return '${p.name}$from';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save({required bool useNow}) async {
    final distance = p.distanceM;
    if (distance == null) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    var name = _name.text.trim().isEmpty ? _defaultName() : _name.text.trim();
    if (ProfileStore.isBuiltIn(name)) name = '$name (shared)';
    name = await widget.store.freeName(name, distance);
    final saved = p.copyWith(name: name);
    await widget.store.save(saved);
    nav.pop(ImportResult(saved, useNow: useNow));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distance = p.distanceM ?? 0;
    final target = p.targetTime ?? const Duration(minutes: 2);
    final sections = SectionProfile.fromPaceProfile(
      p,
      SectionProfile.boundariesFor(distance),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_challenge ? 'Challenge received' : 'Pace plan received'),
      ),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          Row(
            children: [
              Icon(
                _challenge ? Icons.sports_score : Icons.assignment,
                size: 36,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _challenge
                          ? 'Beat ${formatRaceTime(target)} over ${distance.round()} m'
                          : '${distance.round()} m in ${formatRaceTime(target)}',
                      style: theme.textTheme.titleLarge,
                    ),
                    if (p.author != null)
                      Text(
                        'From ${p.author}',
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (p.note != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '“${p.note}”',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          IgnorePointer(
            child: ProfileChart(
              sections: sections,
              distanceM: distance,
              targetTime: target,
              minSpeed: 0.4,
              maxSpeed: 1.3,
              onChanged: (_, _) {},
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < sections.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${(sections.boundaries[i] * distance).round()}–'
                      '${(sections.boundaries[i + 1] * distance).round()} m',
                    ),
                  ),
                  Text(
                    '${(sections.timeFractions[i] * target.inMilliseconds / 1000).toStringAsFixed(1)} s',
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Save as',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The target time is filled in when you pick this profile, and '
            'you can still change it.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : () => _save(useNow: true),
            icon: const Icon(Icons.kayaking),
            label: Text(_challenge ? 'Take the challenge' : 'Use it now'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : () => _save(useNow: false),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Just save it'),
          ),
        ],
      ),
    );
  }
}
