import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/profile.dart';
import '../core/section_profile.dart';

/// Speed-versus-distance chart of a [SectionProfile]: a bar per section, the
/// smooth speed curve the race actually paces against, and a handle on each
/// bar that can be dragged up (faster) or down (slower).
///
/// Every section gets an equal-width column (the distance axis is not to
/// scale), so the short start sections are as easy to adjust as the long
/// later ones.
class ProfileChart extends StatefulWidget {
  final SectionProfile sections;
  final double distanceM;
  final Duration targetTime;

  /// Relative speed range shown (and allowed when dragging).
  final double minSpeed;
  final double maxSpeed;

  /// Called with (section index, new relative speed) while dragging.
  final void Function(int index, double speed) onChanged;

  const ProfileChart({
    super.key,
    required this.sections,
    required this.distanceM,
    required this.targetTime,
    required this.onChanged,
    this.minSpeed = 0.8,
    this.maxSpeed = 1.2,
  });

  @override
  State<ProfileChart> createState() => _ProfileChartState();
}

class _ProfileChartState extends State<ProfileChart> {
  int? _dragging;

  static const _pad = EdgeInsets.fromLTRB(44, 12, 12, 28);

  double get _avgKmh =>
      widget.distanceM / (widget.targetTime.inMilliseconds / 1000) * 3.6;

  int _sectionAt(double x, double width) {
    final f = ((x - _pad.left) / (width - _pad.horizontal)).clamp(0.0, 0.9999);
    return (f * widget.sections.length).floor();
  }

  double _speedAt(double y, double height) {
    final f = 1 - ((y - _pad.top) / (height - _pad.vertical)).clamp(0.0, 1.0);
    return widget.minSpeed + f * (widget.maxSpeed - widget.minSpeed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, 220);
        return GestureDetector(
          onPanStart: (d) => setState(
            () => _dragging = _sectionAt(d.localPosition.dx, size.width),
          ),
          onPanUpdate: (d) {
            final i = _dragging;
            if (i == null) return;
            widget.onChanged(i, _speedAt(d.localPosition.dy, size.height));
          },
          onPanEnd: (_) => setState(() => _dragging = null),
          onTapDown: (d) {
            final i = _sectionAt(d.localPosition.dx, size.width);
            widget.onChanged(i, _speedAt(d.localPosition.dy, size.height));
          },
          child: CustomPaint(
            size: size,
            painter: _ChartPainter(
              sections: widget.sections,
              profile: widget.sections.toPaceProfile(''),
              distanceM: widget.distanceM,
              avgKmh: _avgKmh,
              minSpeed: widget.minSpeed,
              maxSpeed: widget.maxSpeed,
              active: _dragging,
              pad: _pad,
              scheme: scheme,
              textStyle: Theme.of(context).textTheme.labelSmall!,
            ),
          ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  final SectionProfile sections;
  final PaceProfile profile;
  final double distanceM;
  final double avgKmh;
  final double minSpeed, maxSpeed;
  final int? active;
  final EdgeInsets pad;
  final ColorScheme scheme;
  final TextStyle textStyle;

  _ChartPainter({
    required this.sections,
    required this.profile,
    required this.distanceM,
    required this.avgKmh,
    required this.minSpeed,
    required this.maxSpeed,
    required this.active,
    required this.pad,
    required this.scheme,
    required this.textStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      pad.left,
      pad.top,
      size.width - pad.right,
      size.height - pad.bottom,
    );
    final b = sections.boundaries;
    final n = sections.length;
    // Distance fraction → screen x. Each section is an equal-width column,
    // so the axis is stretched; the stretch is a smooth monotone curve
    // through the column edges (not straight pieces), so the speed line
    // has no artificial kinks where column widths change.
    final axis = PaceProfile('axis', [
      for (var i = 1; i < n; i++) ProfilePoint(b[i], i / n),
    ]);
    double x(double f) => plot.left + axis.timeFractionAt(f) * plot.width;

    double y(double rel) {
      final f = (rel - minSpeed) / (maxSpeed - minSpeed);
      return plot.bottom - f.clamp(0.0, 1.0) * plot.height;
    }

    final grid = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;

    // Horizontal grid and speed labels (km/h) at 90%, 100%, 110%.
    for (final rel in [0.6, 0.8, 1.0, 1.2]) {
      final yy = y(rel);
      if (rel == 1.0) {
        _dashed(
          canvas,
          Offset(plot.left, yy),
          Offset(plot.right, yy),
          Paint()
            ..color = scheme.outline
            ..strokeWidth = 1.5,
        );
      } else {
        canvas.drawLine(Offset(plot.left, yy), Offset(plot.right, yy), grid);
      }
      _label(
        canvas,
        (avgKmh * rel).toStringAsFixed(1),
        Offset(plot.left - 6, yy),
        align: Alignment.centerRight,
      );
    }
    _label(
      canvas,
      'km/h',
      Offset(plot.left - 6, plot.top - 2),
      align: Alignment.topRight,
    );

    // Section bars.
    for (var i = 0; i < sections.length; i++) {
      final r = Rect.fromLTRB(
        x(b[i]) + 1.5,
        y(sections.speeds[i]),
        x(b[i + 1]) - 1.5,
        plot.bottom,
      );
      final isActive = active == i;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          r,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()
          ..color = (isActive ? scheme.primary : scheme.primaryContainer)
              .withValues(alpha: isActive ? 0.45 : 0.7),
      );
    }

    // Smooth speed curve actually used for pacing.
    // Sampled evenly across each column, since columns are not to scale.
    final path = Path();
    const perSection = 40;
    var first = true;
    for (var i = 0; i < n; i++) {
      final w = b[i + 1] - b[i];
      final h = w * 0.01;
      for (var k = 0; k <= perSection; k++) {
        final f = b[i] + w * k / perSection;
        final a = math.max(0.0, f - h), c = math.min(1.0, f + h);
        final rel =
            (c - a) / (profile.timeFractionAt(c) - profile.timeFractionAt(a));
        final p = Offset(x(f), y(rel));
        first ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        first = false;
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = scheme.primary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    // Drag handles.
    for (var i = 0; i < sections.length; i++) {
      final c = Offset((x(b[i]) + x(b[i + 1])) / 2, y(sections.speeds[i]));
      canvas.drawCircle(
        c,
        active == i ? 11 : 8,
        Paint()..color = scheme.primary,
      );
      canvas.drawCircle(
        c,
        active == i ? 5 : 3.5,
        Paint()..color = scheme.onPrimary,
      );
    }

    // Distance labels at section boundaries.
    for (var i = 0; i < b.length; i++) {
      _label(
        canvas,
        '${(b[i] * distanceM).round()}',
        Offset(x(b[i]), plot.bottom + 4),
        align: Alignment.topCenter,
      );
    }
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 6.0, gap = 4.0;
    final len = (b - a).distance;
    final dir = (b - a) / len;
    for (var d = 0.0; d < len; d += dash + gap) {
      canvas.drawLine(a + dir * d, a + dir * math.min(len, d + dash), paint);
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    Alignment align = Alignment.center,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: textStyle.copyWith(color: scheme.onSurfaceVariant),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = at.dx - tp.width * (align.x + 1) / 2;
    final dy = at.dy - tp.height * (align.y + 1) / 2;
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.sections != sections ||
      old.active != active ||
      old.distanceM != distanceM ||
      old.avgKmh != avgKmh ||
      old.scheme != scheme;
}
