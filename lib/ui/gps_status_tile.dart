import 'package:flutter/material.dart';

import '../location/gps_monitor.dart';

/// GPS readiness, with a way to fix permission or settings problems.
class GpsStatusTile extends StatelessWidget {
  final GpsMonitor gps;

  const GpsStatusTile({super.key, required this.gps, this.large = false});

  /// Bigger icon and text, for the Ready screen.
  final bool large;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gps,
      builder: (context, _) {
        final acc = gps.accuracyM;
        final accText = acc == null ? '' : ' (±${acc.round()} m)';
        final (
          IconData icon,
          Color colour,
          String text,
          String? action,
        ) = switch (gps.status) {
          GpsStatus.checking => (
            Icons.gps_not_fixed,
            Colors.grey,
            'Checking GPS…',
            null,
          ),
          GpsStatus.unsupported => (
            Icons.gps_off,
            Colors.grey,
            'No GPS on this device',
            null,
          ),
          GpsStatus.serviceDisabled => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location is turned off',
            'Settings',
          ),
          GpsStatus.permissionDenied => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location permission needed',
            'Allow',
          ),
          GpsStatus.permissionDeniedForever => (
            Icons.location_disabled,
            Colors.red.shade700,
            'Location permission denied',
            'Settings',
          ),
          GpsStatus.searching => (
            Icons.gps_not_fixed,
            Colors.amber.shade800,
            acc == null ? 'Searching for GPS…' : 'Weak GPS$accText',
            null,
          ),
          GpsStatus.ready => (
            Icons.gps_fixed,
            Colors.green.shade600,
            'GPS ready$accText',
            null,
          ),
        };
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: colour, size: large ? 40 : null),
          title: Text(
            text,
            style: large ? Theme.of(context).textTheme.headlineSmall : null,
          ),
          trailing: action == null
              ? null
              : TextButton(
                  onPressed: () => gps.status == GpsStatus.permissionDenied
                      ? gps.start()
                      : gps.openSettings(),
                  child: Text(action),
                ),
        );
      },
    );
  }
}
