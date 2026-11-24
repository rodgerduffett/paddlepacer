import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/conditions.dart';

/// Wind (direction it blows from, on a rose with north at the top, and a
/// rough strength) and water depth, side by side.
class ConditionsPicker extends StatelessWidget {
  final Conditions value;
  final ValueChanged<Conditions> onChanged;

  const ConditionsPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final still = value.wind == WindStrength.still;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Text('Wind from', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            WindRose(
              size: 132,
              selectedDeg: still ? null : value.windFromDeg,
              enabled: !still,
              onSelected: (deg) => onChanged(
                deg == value.windFromDeg
                    ? value.copyWith(clearWindFrom: true)
                    : value.copyWith(windFromDeg: deg),
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Options<WindStrength>(
            title: 'Wind',
            values: WindStrength.values,
            selected: value.wind,
            label: (w) => w.label,
            onSelected: (w) => onChanged(value.copyWith(wind: w)),
          ),
        ),
        Expanded(
          child: _Options<WaterDepth>(
            title: 'Water',
            values: WaterDepth.values,
            selected: value.depth,
            label: (d) => d.label,
            onSelected: (d) => onChanged(value.copyWith(depth: d)),
          ),
        ),
      ],
    );
  }
}

class _Options<T> extends StatelessWidget {
  final String title;
  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  const _Options({
    required this.title,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.labelLarge),
        for (final v in values)
          InkWell(
            onTap: () => onSelected(v),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    v == selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: v == selected ? theme.colorScheme.primary : null,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(label(v), overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Eight compass points around a circle, north at the top. Tap one to say
/// the wind blows from there; tap it again to clear.
class WindRose extends StatelessWidget {
  final double size;
  final int? selectedDeg;
  final bool enabled;
  final ValueChanged<int> onSelected;

  const WindRose({
    super.key,
    required this.size,
    required this.selectedDeg,
    required this.onSelected,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: GestureDetector(
        onTapUp: enabled
            ? (d) {
                final c = Offset(size / 2, size / 2);
                final v = d.localPosition - c;
                if (v.distance < size * 0.15) return; // centre: ignore
                // Bearing clockwise from north (screen up).
                final bearing =
                    (math.atan2(v.dx, -v.dy) * 180 / math.pi + 360) % 360;
                onSelected(((bearing / 45).round() % 8) * 45);
              }
            : null,
        child: CustomPaint(
          size: Size.square(size),
          painter: _RosePainter(
            selectedDeg: selectedDeg,
            scheme: scheme,
            style: Theme.of(context).textTheme.labelSmall!,
          ),
        ),
      ),
    );
  }
}

class _RosePainter extends CustomPainter {
  final int? selectedDeg;
  final ColorScheme scheme;
  final TextStyle style;

  _RosePainter({
    required this.selectedDeg,
    required this.scheme,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
      c,
      r * 0.62,
      Paint()
        ..color = scheme.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // Arrow showing the wind blowing from the selected point across the
    // centre.
    final sel = selectedDeg;
    if (sel != null) {
      final a = sel * math.pi / 180;
      final from = c + Offset(math.sin(a), -math.cos(a)) * r * 0.5;
      final to = c - Offset(math.sin(a), -math.cos(a)) * r * 0.42;
      final paint = Paint()
        ..color = scheme.primary
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(from, to, paint);
      final back = (from - to) / (from - to).distance * 10;
      final side = Offset(-back.dy, back.dx) * 0.6;
      canvas.drawPath(
        Path()
          ..moveTo(to.dx, to.dy)
          ..lineTo(to.dx + back.dx + side.dx, to.dy + back.dy + side.dy)
          ..lineTo(to.dx + back.dx - side.dx, to.dy + back.dy - side.dy)
          ..close(),
        Paint()..color = scheme.primary,
      );
    }
    for (var i = 0; i < 8; i++) {
      final deg = i * 45;
      final a = deg * math.pi / 180;
      final dir = Offset(math.sin(a), -math.cos(a));
      final dot = c + dir * r * 0.62;
      final selected = deg == sel;
      canvas.drawCircle(
        dot,
        selected ? 9 : 7,
        Paint()..color = selected ? scheme.primary : scheme.surface,
      );
      canvas.drawCircle(
        dot,
        selected ? 9 : 7,
        Paint()
          ..color = selected ? scheme.primary : scheme.outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: Conditions.compass[i],
          style: style.copyWith(
            color: i == 0 ? scheme.primary : scheme.onSurfaceVariant,
            fontWeight: i == 0 || selected ? FontWeight.w800 : null,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = c + dir * r * 0.9;
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RosePainter old) =>
      old.selectedDeg != selectedDeg || old.scheme != scheme;
}
