import 'package:flutter/material.dart';

import '../core/profile.dart';

/// Who a received pace plan or challenge is from, and their message
/// ("focus on the last 200 m"), so it is in front of the athlete when it
/// matters. Shows nothing for the athlete's own profiles.
class ProfileMessage extends StatelessWidget {
  final PaceProfile profile;

  const ProfileMessage({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    if (p.author == null && p.note == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final challenge = p.kind == PaceProfile.kindChallenge;
    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              challenge ? Icons.sports_score : Icons.assignment,
              color: theme.colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${challenge ? 'Challenge' : 'Pace plan'}'
                    '${p.author != null ? ' from ${p.author}' : ''}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  if (p.note != null)
                    Text(
                      '“${p.note}”',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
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
