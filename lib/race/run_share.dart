import 'package:share_plus/share_plus.dart';

import '../ui/format.dart';
import 'run_history.dart';

/// A short, human-readable summary of [runs] for the message body, e.g.
///
///     PaddlePacer · 22 Nov 2026 · 500 m, target 1:50.0
///     1. 14:37  1:52.3 (+2.3s)  ●●●○○
///     2. 14:41  stopped at 300 m  ●●○
String shareText(List<RunSummary> runs) {
  if (runs.isEmpty) return 'PaddlePacer: no runs';
  final b = StringBuffer();
  String? lastHeader;
  for (var i = 0; i < runs.length; i++) {
    final r = runs[i];
    final header =
        '${r.distanceM.round()} m, target ${formatRaceTime(r.target)}'
        '${r.simulated ? ' (practice)' : ''}';
    if (header != lastHeader) {
      if (lastHeader != null) b.writeln();
      b.writeln('PaddlePacer · ${_date(r.startTime)} · $header');
      lastHeader = header;
    }
    final fin = r.finish;
    final last = r.results.isEmpty ? null : r.results.last;
    final outcome = fin != null
        ? '${formatRaceTime(fin.actual)} (${formatDelta(fin.delta)})'
        : last != null
        ? 'stopped at ${last.distanceM.round()} m'
        : 'no checkpoints';
    final dots = [
      for (var k = 0; k < r.checkpointsM.length; k++)
        k >= r.results.length
            ? '○'
            : r.results[k].onPace
            ? '🟢'
            : '🟠',
    ].join();
    b.writeln('${i + 1}. ${_clock(r.startTime)}  $outcome  $dots');
  }
  return b.toString().trimRight();
}

/// Opens the system share sheet with the summary text and the run files
/// attached (JSON, for analysis).
Future<void> shareRuns(List<RunSummary> runs, {String? subject}) async {
  final files = [
    for (final r in runs)
      if (r.filePath != null) XFile(r.filePath!, mimeType: 'application/json'),
  ];
  await SharePlus.instance.share(
    ShareParams(
      text: shareText(runs),
      subject: subject ?? 'PaddlePacer runs',
      files: files.isEmpty ? null : files,
    ),
  );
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

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
