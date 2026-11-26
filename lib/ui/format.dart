/// Formats a race time as m:ss.t (e.g. 1:30.4).
String formatRaceTime(Duration d) {
  final tenths = (d.inMilliseconds.abs() / 100).round();
  final m = tenths ~/ 600;
  final s = (tenths % 600) / 10;
  final sign = d.isNegative ? '-' : '';
  return '$sign$m:${s.toStringAsFixed(1).padLeft(4, '0')}';
}

/// Formats a pace difference as +1.2s / -0.4s.
String formatDelta(Duration d) {
  // Round first, so e.g. -0.04 s shows as "0.0s" rather than "-0.0s".
  final tenths = (d.inMilliseconds / 100).round();
  if (tenths == 0) return '0.0s';
  return '${tenths > 0 ? '+' : '-'}${(tenths.abs() / 10).toStringAsFixed(1)}s';
}

/// Parses "1:30", "1:30.5" or "90" into a duration. Returns null if invalid.
Duration? parseRaceTime(String text) {
  final t = text.trim();
  final parts = t.split(':');
  double? secs;
  if (parts.length == 1) {
    secs = double.tryParse(parts[0]);
  } else if (parts.length == 2) {
    final m = int.tryParse(parts[0]);
    final s = double.tryParse(parts[1]);
    if (m != null && s != null && s >= 0 && s < 60) secs = m * 60 + s;
  }
  if (secs == null || secs <= 0) return null;
  return Duration(milliseconds: (secs * 1000).round());
}

/// Size for a run's checkpoint dots: smaller when there are many (e.g.
/// every 100 m of a 10 km run), so they don't fill the screen.
double dotSize(int count, double base) => count > 50
    ? base * 0.5
    : count > 20
    ? base * 0.7
    : base;
