import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../profiles/profile_groups.dart';
import 'format.dart';

String _icon(PaceProfile p) => switch (p.kind) {
  PaceProfile.kindPlan => '📋 ',
  PaceProfile.kindChallenge => '🎯 ',
  _ => '',
};

/// Shows the selected profile; tap to choose another from the grouped
/// picker sheet.
class ProfilePickerField extends StatelessWidget {
  final List<PaceProfile> profiles;
  final PaceProfile selected;
  final ValueChanged<PaceProfile> onChanged;

  const ProfilePickerField({
    super.key,
    required this.profiles,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final p = await showProfilePicker(context, profiles, selected);
        if (p != null) onChanged(p);
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.fromLTRB(12, 10, 4, 10),
          isDense: true,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${_icon(selected)}${selected.name}',
                style: theme.textTheme.bodyLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}

/// A bottom sheet listing [profiles] in their groups; returns the one
/// tapped, or null if dismissed.
Future<PaceProfile?> showProfilePicker(
  BuildContext context,
  List<PaceProfile> profiles,
  PaceProfile selected,
) {
  return showModalBottomSheet<PaceProfile>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => ProfilePickerList(
        profiles: profiles,
        selected: selected,
        controller: scroll,
        onSelected: (p) => Navigator.of(context).pop(p),
      ),
    ),
  );
}

/// The grouped list itself: a header per group, then its profiles with
/// any target time on the right.
class ProfilePickerList extends StatelessWidget {
  final List<PaceProfile> profiles;
  final PaceProfile selected;
  final ScrollController? controller;
  final ValueChanged<PaceProfile> onSelected;

  const ProfilePickerList({
    super.key,
    required this.profiles,
    required this.selected,
    required this.onSelected,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = ProfileGroup.group(profiles);
    return ListView(
      controller: controller,
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Pace profile', style: theme.textTheme.titleLarge),
        ),
        for (final (i, (group, ps)) in groups.indexed) ...[
          if (i > 0) const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              group.label.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                letterSpacing: 1.2,
              ),
            ),
          ),
          for (final p in ps)
            ListTile(
              selected: p.name == selected.name,
              leading: Icon(
                p.name == selected.name
                    ? Icons.check_circle
                    : Icons.circle_outlined,
                size: 20,
              ),
              title: Text('${_icon(p)}${p.name}'),
              subtitle: p.author != null ? Text('from ${p.author}') : null,
              trailing: p.targetTime != null
                  ? Text(
                      formatRaceTime(p.targetTime!),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    )
                  : null,
              onTap: () => onSelected(p),
            ),
        ],
      ],
    );
  }
}
