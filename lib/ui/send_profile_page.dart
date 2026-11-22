import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../settings/app_settings.dart';
import '../sharing/profile_file.dart';
import 'target_time_field.dart';

/// Send a profile to someone: a coach's pace plan ("hit 1:45, focus on the
/// last 200 m") or a challenge ("beat my 1:52.3"). Both carry a target
/// time, which the recipient can still change.
class SendProfilePage extends StatefulWidget {
  final PaceProfile profile;
  final AppSettings settings;

  const SendProfilePage({
    super.key,
    required this.profile,
    required this.settings,
  });

  @override
  State<SendProfilePage> createState() => _SendProfilePageState();
}

class _SendProfilePageState extends State<SendProfilePage> {
  late final _name = TextEditingController(text: widget.profile.name);
  final _from = TextEditingController();
  final _note = TextEditingController();
  late String _kind = widget.profile.kind ?? PaceProfile.kindPlan;
  late Duration? _target =
      widget.profile.targetTime ?? const Duration(minutes: 1, seconds: 50);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.settings.yourName().then((n) {
      if (n != null && mounted && _from.text.isEmpty) {
        setState(() => _from.text = n);
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _from.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _from.text.trim().isNotEmpty &&
      _target != null;

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await widget.settings.setYourName(_from.text);
      final p = PaceProfile(
        _name.text.trim(),
        widget.profile.keyPoints,
        distanceM: widget.profile.distanceM,
        targetTime: _target,
        author: _from.text.trim(),
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        kind: _kind,
      );
      await ProfileFile.share(p);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final challenge = _kind == PaceProfile.kindChallenge;
    return Scaffold(
      appBar: AppBar(title: const Text('Send profile')),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: PaceProfile.kindPlan,
                label: Text('Pace plan'),
                icon: Icon(Icons.assignment),
              ),
              ButtonSegment(
                value: PaceProfile.kindChallenge,
                label: Text('Challenge'),
                icon: Icon(Icons.sports_score),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.single),
          ),
          const SizedBox(height: 8),
          Text(
            challenge
                ? 'A time for them to beat, with the pacing that got it.'
                : 'A target and pacing for them to train to, e.g. for this '
                      'week or session.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          Text(
            '${widget.profile.distanceM?.round() ?? '?'} m',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TargetTimeField(
            value: _target ?? const Duration(minutes: 1, seconds: 50),
            onChanged: (d) => setState(() => _target = d),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Profile name',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 300,
            decoration: InputDecoration(
              labelText: 'Message (optional)',
              hintText: challenge
                  ? 'Think you can beat it?'
                  : 'Focus on holding the pace in the last 200 m',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _from,
            decoration: const InputDecoration(
              labelText: 'Your name',
              helperText: 'Shown to the people you send it to',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _valid && !_busy ? _send : null,
            icon: const Icon(Icons.send),
            label: Text(challenge ? 'Send challenge' : 'Send pace plan'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
        ],
      ),
    );
  }
}
