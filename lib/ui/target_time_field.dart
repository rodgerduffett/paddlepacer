import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Target time entry as separate minutes and seconds boxes, each with the
/// number keypad (phone "datetime" keyboards often lack ':' and '.'), plus
/// −1s / +1s buttons for quick adjustment.
class TargetTimeField extends StatefulWidget {
  /// Current valid time, used to fill the boxes and when it changes from
  /// outside (e.g. the event changed).
  final Duration value;

  /// Called with the new time, or null while the entry is invalid.
  final ValueChanged<Duration?> onChanged;

  const TargetTimeField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  State<TargetTimeField> createState() => _TargetTimeFieldState();
}

class _TargetTimeFieldState extends State<TargetTimeField> {
  final _min = TextEditingController();
  final _sec = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _fill(widget.value);
  }

  @override
  void didUpdateWidget(TargetTimeField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && widget.value != _parse()) {
      _fill(widget.value);
    }
  }

  @override
  void dispose() {
    _min.dispose();
    _sec.dispose();
    super.dispose();
  }

  void _fill(Duration d) {
    final tenths = (d.inMilliseconds / 100).round();
    final m = tenths ~/ 600;
    final s = (tenths % 600) / 10;
    _min.text = '$m';
    _sec.text = s == s.roundToDouble()
        ? s.round().toString().padLeft(2, '0')
        : s.toStringAsFixed(1).padLeft(4, '0');
    _error = null;
  }

  Duration? _parse() {
    final m = _min.text.trim().isEmpty ? 0 : int.tryParse(_min.text.trim());
    final s = _sec.text.trim().isEmpty
        ? 0.0
        : double.tryParse(_sec.text.trim());
    if (m == null || s == null || m < 0 || s < 0 || s >= 60) return null;
    final ms = ((m * 60 + s) * 1000).round();
    return ms > 0 ? Duration(milliseconds: ms) : null;
  }

  void _changed() {
    final d = _parse();
    final secs = double.tryParse(_sec.text.trim());
    setState(() => _error = d != null
        ? null
        : (secs != null && secs >= 60)
            ? 'Seconds must be under 60'
            : 'Enter a target time');
    widget.onChanged(d);
  }

  void _nudge(int seconds) {
    final current = _parse() ?? widget.value;
    final next = current + Duration(seconds: seconds);
    if (next <= Duration.zero) return;
    setState(() => _fill(next));
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final big = theme.textTheme.headlineMedium;
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Target time', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              onPressed: () => _nudge(-1),
              icon: const Icon(Icons.remove),
              tooltip: '−1 second',
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: TextField(
                controller: _min,
                style: big,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: deco('min'),
                onChanged: (_) => _changed(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(':', style: big),
            ),
            Expanded(
              child: TextField(
                controller: _sec,
                style: big,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  // Accept a comma as the decimal point too (some locales'
                  // keypads only offer ',').
                  TextInputFormatter.withFunction(
                    (old, v) => v.copyWith(text: v.text.replaceAll(',', '.')),
                  ),
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d{0,2}(\.\d?)?'),
                  ),
                ],
                decoration: deco('sec'),
                onChanged: (_) => _changed(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: () => _nudge(1),
              icon: const Icon(Icons.add),
              tooltip: '+1 second',
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
