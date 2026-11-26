import 'package:flutter/material.dart';

import '../race/run_history.dart';
import 'format.dart';

/// A self-contained summary of one or more sets, drawn to be shared as an
/// image (e.g. in a WhatsApp chat straight after a session). Always uses a
/// light theme so it reads well in any chat app.
class ShareCard extends StatelessWidget {
  /// Sets to show, each a list of runs (oldest first).
  final List<List<RunSummary>> sets;

  /// Width in logical pixels; the image is rendered at a higher pixel ratio.
  static const width = 400.0;

  const ShareCard({super.key, required this.sets});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
    );
    final first = sets.first.first.startTime;
    return Theme(
      data: theme,
      child: Material(
        color: Colors.white,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: DefaultTextStyle(
              style: theme.textTheme.bodyMedium!.copyWith(
                color: Colors.black87,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(Icons.timer, color: Colors.teal.shade700, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        'PACEMAKER',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: Colors.teal.shade700,
                        ),
                      ),
                      const Spacer(),
                      Text(_date(first), style: theme.textTheme.bodySmall),
                    ],
                  ),
                  for (final s in sets) _SetSection(runs: s),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SetSection extends StatelessWidget {
  final List<RunSummary> runs;

  const _SetSection({required this.runs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = runs.first;
    final finished = [
      for (final r in runs)
        if (r.finish != null) r,
    ];
    final best = finished.isEmpty
        ? null
        : finished.reduce(
            (a, b) => a.finish!.actual <= b.finish!.actual ? a : b,
          );

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${runs.length} × ${f.distanceM.round()} m  ·  target '
            '${formatRaceTime(f.target)}'
            '${f.simulated ? '  ·  practice' : ''}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${f.courseName != null ? '${f.courseName}  ·  ' : ''}'
            '${f.profileName}'
            '${f.margin > Duration.zero ? '  ·  margin ${(f.margin.inMilliseconds / 1000).toStringAsFixed(1)} s' : ''}',
            style: theme.textTheme.bodySmall,
          ),
          if (f.conditions != null)
            Text(f.conditions!.describe(), style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          SizedBox(
            height: 150,
            child: CustomPaint(
              painter: _DeltaChartPainter(runs: runs, best: best),
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < runs.length; i++)
            _RunLine(run: runs[i], number: i + 1, best: runs[i] == best),
        ],
      ),
    );
  }
}

class _RunLine extends StatelessWidget {
  final RunSummary run;
  final int number;
  final bool best;

  const _RunLine({required this.run, required this.number, required this.best});

  @override
  Widget build(BuildContext context) {
    final fin = run.finish;
    final last = run.results.isEmpty ? null : run.results.last;
    final colour = fin == null
        ? Colors.black45
        : fin.onPace
        ? Colors.green.shade700
        : Colors.amber.shade900;
    const tabular = [FontFeature.tabularFigures()];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _runColour(number - 1),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 128,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fin != null
                      ? '${formatRaceTime(fin.actual)}  ${formatDelta(fin.delta)}'
                      : last != null
                      ? 'stopped ${last.distanceM.round()} m'
                      : '—',
                  style: TextStyle(
                    color: colour,
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabular,
                  ),
                ),
                if (run.falseStart ||
                    run.muted ||
                    run.conditions?.effectFor(run.headingDeg) != null)
                  Text(
                    [
                      if (run.falseStart) 'FALSE START',
                      if (run.muted) 'muted',
                      if (run.conditions?.effectFor(run.headingDeg)
                          case final e?)
                        e.label,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: run.falseStart ? FontWeight.w800 : null,
                      color: run.falseStart
                          ? const Color(0xFFD50000)
                          : Colors.black54,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                for (var k = 0; k < run.checkpointsM.length; k++)
                  _dot(
                    k < run.results.length ? run.results[k] : null,
                    falseStart: k == 0 && run.falseStart,
                    size: dotSize(run.checkpointsM.length, 9),
                  ),
              ],
            ),
          ),
          if (run.personalBest)
            Icon(Icons.emoji_events, size: 18, color: Colors.amber.shade700)
          else if (best)
            Icon(Icons.star, size: 16, color: Colors.amber.shade700),
        ],
      ),
    );
  }

  Widget _dot(SavedCheckpoint? r, {bool falseStart = false, double size = 9}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: r == null
              ? null
              : falseStart
              ? const Color(0xFFD50000)
              : r.onPace
              ? Colors.green.shade600
              : Colors.amber.shade800,
          border: r == null ? Border.all(color: Colors.black26) : null,
        ),
      );
}

/// Seconds ahead (up) or behind (down) of target at each checkpoint, one
/// line per run. The margin is shaded as part of the "on pace" zone.
class _DeltaChartPainter extends CustomPainter {
  final List<RunSummary> runs;
  final RunSummary? best;

  _DeltaChartPainter({required this.runs, required this.best});

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0, bottom = 16.0, top = 4.0, right = 4.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final distance = runs.first.distanceM;
    final margin = runs.first.margin.inMilliseconds / 1000;

    // Range: at least ±2 s, enough for every point, symmetric about 0.
    var maxAbs = 2.0;
    for (final r in runs) {
      for (final c in r.results) {
        maxAbs = maxAbs < c.delta.inMilliseconds.abs() / 1000
            ? c.delta.inMilliseconds.abs() / 1000
            : maxAbs;
      }
    }
    maxAbs = (maxAbs * 1.15).ceilToDouble();
    double x(double d) => plot.left + d / distance * plot.width;
    // Ahead (negative delta) is drawn above the line.
    double y(double deltaS) =>
        plot.center.dy + deltaS / maxAbs * (plot.height / 2);

    // Zones: green above (ahead), within-margin band, amber below.
    canvas.drawRect(
      Rect.fromLTRB(plot.left, plot.top, plot.right, y(0)),
      Paint()..color = Colors.green.withValues(alpha: 0.07),
    );
    if (margin > 0) {
      canvas.drawRect(
        Rect.fromLTRB(plot.left, y(0), plot.right, y(margin)),
        Paint()..color = Colors.green.withValues(alpha: 0.12),
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(plot.left, y(margin), plot.right, plot.bottom),
      Paint()..color = Colors.amber.withValues(alpha: 0.10),
    );
    canvas.drawLine(
      Offset(plot.left, y(0)),
      Offset(plot.right, y(0)),
      Paint()
        ..color = Colors.black54
        ..strokeWidth = 1,
    );

    _text(canvas, 'ahead', Offset(plot.right - 2, plot.top + 2), right: true);
    _text(
      canvas,
      'behind',
      Offset(plot.right - 2, plot.bottom - 14),
      right: true,
    );
    _text(canvas, '-${maxAbs.round()} s', Offset(2, plot.top));
    _text(canvas, '0', Offset(2, y(0) - 7));
    _text(canvas, '+${maxAbs.round()} s', Offset(2, plot.bottom - 14));
    _text(canvas, '0 m', Offset(plot.left, plot.bottom + 2));
    _text(
      canvas,
      '${distance.round()} m',
      Offset(plot.right, plot.bottom + 2),
      right: true,
    );

    // Best run drawn last (on top) and thicker.
    final ordered = [
      for (var i = 0; i < runs.length; i++)
        if (runs[i] != best) i,
      for (var i = 0; i < runs.length; i++)
        if (runs[i] == best) i,
    ];
    for (final i in ordered) {
      final r = runs[i];
      if (r.results.isEmpty) continue;
      final path = Path()..moveTo(x(0), y(0));
      for (final c in r.results) {
        path.lineTo(x(c.distanceM), y(c.delta.inMilliseconds / 1000));
      }
      final paint = Paint()
        ..color = _runColour(i)
        ..strokeWidth = r == best ? 3 : 1.8
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paint);
      for (final c in r.results) {
        canvas.drawCircle(
          Offset(x(c.distanceM), y(c.delta.inMilliseconds / 1000)),
          r == best ? 3 : 2,
          Paint()..color = _runColour(i),
        );
      }
    }
  }

  void _text(Canvas canvas, String s, Offset at, {bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: const TextStyle(fontSize: 10, color: Colors.black54),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, right ? at.translate(-tp.width, 0) : at);
  }

  @override
  bool shouldRepaint(_DeltaChartPainter old) => old.runs != runs;
}

/// Distinct, colour-blind-friendly line colours for runs within a set.
Color _runColour(int i) => const [
  Color(0xFF00796B), // teal
  Color(0xFF3949AB), // indigo
  Color(0xFFD81B60), // pink
  Color(0xFF6D4C41), // brown
  Color(0xFF8E24AA), // purple
  Color(0xFF00897B),
  Color(0xFF546E7A), // blue grey
  Color(0xFFF4511E), // deep orange
][i % 8];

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

String _date(DateTime t) =>
    '${t.day} ${_months[t.month - 1]} ${t.year}  ·  '
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
