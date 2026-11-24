import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../core/section_profile.dart';
import '../profiles/profile_store.dart';
import '../settings/app_settings.dart';
import 'send_profile_page.dart';
import 'format.dart';
import 'profile_chart.dart';

/// Edit a pace profile by section: drag the handles on the chart or use
/// the sliders. Returns the saved [PaceProfile], or null if cancelled.
class ProfileEditorPage extends StatefulWidget {
  final PaceProfile initial;
  final double distanceM;
  final Duration targetTime;
  final ProfileStore store;

  const ProfileEditorPage({
    super.key,
    required this.initial,
    required this.distanceM,
    required this.targetTime,
    required this.store,
  });

  @override
  State<ProfileEditorPage> createState() => _ProfileEditorPageState();
}

class _ProfileEditorPageState extends State<ProfileEditorPage> {
  // Wide enough for the slow first 10m off a standing start.
  static const _minSpeed = 0.4, _maxSpeed = 1.3;

  List<double> get _boundaries =>
      SectionProfile.boundariesFor(widget.distanceM);

  /// Start-phase sections are named for what happens there; the long later
  /// sections just by position.
  String _sectionName(int i) {
    final endM = _sections.boundaries[i + 1] * widget.distanceM;
    if (i == 0) return 'Start';
    if (i == _sections.length - 1) return 'Finish';
    if (endM <= 50) return 'Acceleration';
    if (endM <= 100) return 'Settling';
    return 'Middle';
  }

  late SectionProfile _sections;
  late final TextEditingController _name;
  bool _dirty = false;

  bool get _editingBuiltIn => ProfileStore.isBuiltIn(widget.initial.name);

  @override
  void initState() {
    super.initState();
    _sections = SectionProfile.fromPaceProfile(widget.initial, _boundaries);
    _name = TextEditingController(
      text: _editingBuiltIn
          ? 'My ${widget.initial.name.toLowerCase()}'
          : widget.initial.name,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _setSpeed(int i, double v) => setState(() {
    _sections = _sections.withSpeed(i, v.clamp(_minSpeed, _maxSpeed));
    _dirty = true;
  });

  String? get _nameError {
    final n = _name.text.trim();
    if (n.isEmpty) return 'Give the profile a name';
    if (ProfileStore.isBuiltIn(n)) return 'That name is a built-in profile';
    return null;
  }

  Future<void> _save() async {
    if (_nameError != null) return;
    // Keeps the target it was edited against, and where it came from.
    final profile = _sections
        .toPaceProfile(_name.text.trim(), distanceM: widget.distanceM)
        .copyWith(
          targetTime: widget.targetTime,
          author: widget.initial.author,
          note: widget.initial.note,
          kind: widget.initial.kind,
          category: widget.initial.category,
        );
    final nav = Navigator.of(context);
    final oldName = widget.initial.name;
    await widget.store.save(profile);
    // Renaming a saved profile replaces it rather than leaving a copy.
    if (!_editingBuiltIn && oldName != profile.name) {
      await widget.store.delete(oldName, distanceM: widget.initial.distanceM);
    }
    nav.pop(profile);
  }

  /// Send the profile as it is now, with the target it's being edited for.
  void _send() {
    final name = _name.text.trim().isEmpty
        ? widget.initial.name
        : _name.text.trim();
    final profile = _sections
        .toPaceProfile(name, distanceM: widget.distanceM)
        .copyWith(targetTime: widget.targetTime, kind: widget.initial.kind);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SendProfilePage(profile: profile, settings: AppSettings()),
      ),
    );
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete "${widget.initial.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.delete(
      widget.initial.name,
      distanceM: widget.initial.distanceM,
    );
    nav.pop(ProfileStore.builtInsFor(widget.distanceM).first);
  }

  void _reset(PaceProfile p) => setState(() {
    _sections = SectionProfile.fromPaceProfile(p, _boundaries);
    _dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = _sections.boundaries;
    final tf = _sections.timeFractions;
    final totalS = widget.targetTime.inMilliseconds / 1000;
    final avgMps = widget.distanceM / totalS;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        final discard = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Discard changes?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Keep editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (discard == true) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pace profile'),
          actions: [
            IconButton(
              onPressed: _send,
              icon: const Icon(Icons.send),
              tooltip: 'Send as pace plan or challenge',
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'even':
                    _reset(PaceProfile.even());
                  case 'generic':
                    _reset(ProfileStore.builtInsFor(widget.distanceM).first);
                  case 'delete':
                    _delete();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'generic',
                  child: Text('Reset to generic sprint'),
                ),
                const PopupMenuItem(
                  value: 'even',
                  child: Text('Reset to even pace'),
                ),
                if (!_editingBuiltIn)
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete profile'),
                  ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding:
              const EdgeInsets.all(16) +
              MediaQuery.paddingOf(context).copyWith(top: 0),
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Profile name',
                border: const OutlineInputBorder(),
                errorText: _nameError,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: 16),
            Text(
              'Speed through the race for ${widget.distanceM.round()}m in '
              '${formatRaceTime(widget.targetTime)}. Drag a handle up to go '
              'faster there; the others adjust to keep the target time.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ProfileChart(
              sections: _sections,
              distanceM: widget.distanceM,
              targetTime: widget.targetTime,
              minSpeed: _minSpeed,
              maxSpeed: _maxSpeed,
              onChanged: _setSpeed,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _sections.length; i++)
              _SectionRow(
                name: _sectionName(i),
                range:
                    '${(b[i] * widget.distanceM).round()}–'
                    '${(b[i + 1] * widget.distanceM).round()} m',
                seconds: tf[i] * totalS,
                kmh: _sections.speeds[i] * avgMps * 3.6,
                relative: _sections.speeds[i],
                min: _minSpeed,
                max: _maxSpeed,
                onChanged: (v) => _setSpeed(i, v),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _nameError == null ? _save : null,
              icon: const Icon(Icons.save),
              label: const Text('Save profile'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  final String name;
  final String range;
  final double seconds;
  final double kmh;
  final double relative;
  final double min, max;
  final ValueChanged<double> onChanged;

  const _SectionRow({
    required this.name,
    required this.range,
    required this.seconds,
    required this.kmh,
    required this.relative,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = ((relative - 1) * 100).round();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: theme.textTheme.titleSmall)),
              Text(
                '${pct >= 0 ? '+' : ''}$pct%',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Text(
            '$range  ·  ${seconds.toStringAsFixed(1)} s  ·  '
            '${kmh.toStringAsFixed(1)} km/h',
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Slider(
            value: relative.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
