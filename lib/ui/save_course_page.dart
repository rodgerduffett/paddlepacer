import 'package:flutter/material.dart';

import '../core/geo.dart';
import '../core/saved_course.dart';
import '../courses/course_store.dart';

/// Review a run as a course before saving it: a sketch of the line with
/// its start/finish mark, its length, and anything worth checking.
class SaveCoursePage extends StatefulWidget {
  final CourseDraft draft;
  final double eventM;
  final CourseStore store;

  const SaveCoursePage({
    super.key,
    required this.draft,
    required this.eventM,
    required this.store,
  });

  @override
  State<SaveCoursePage> createState() => _SaveCoursePageState();
}

class _SaveCoursePageState extends State<SaveCoursePage> {
  late final _name = TextEditingController(
    text: '${(widget.eventM / 1000).round()} km course',
  );
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final course = SavedCourse(
      name: name,
      eventM: widget.eventM,
      points: widget.draft.points!,
      created: DateTime.now(),
    );
    await widget.store.save(course);
    nav.pop(course);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = widget.draft;
    return Scaffold(
      appBar: AppBar(title: const Text('Save as course')),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          if (!d.ok) ...[
            Icon(Icons.block, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              d.error!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(
              'A course starts and finishes at the same mark: sit still on '
              'it through the countdown, paddle the course, and carry on '
              'past the mark at the end.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ] else ...[
            AspectRatio(
              aspectRatio: 1,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CustomPaint(
                    painter: CourseSketch(
                      d.points!,
                      line: theme.colorScheme.primary,
                      mark: Colors.green.shade700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Measures ${(d.lengthM / 1000).toStringAsFixed(2)} km'
              ' · passed ${d.closestReturnM!.round()} m from the mark at '
              'the end',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Green dot: the start/finish mark, from sitting still at the '
              'start. Runs on this course finish back there and count '
              'progress along this line.',
              style: theme.textTheme.bodySmall,
            ),
            for (final w in d.warnings)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber, color: Colors.amber.shade800),
                    const SizedBox(width: 8),
                    Expanded(child: Text(w)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Course name',
                hintText: 'e.g. River 5 km loop',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || _name.text.trim().isEmpty ? null : _save,
              icon: const Icon(Icons.save),
              label: const Text('Save course'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The course line, north up, fitted to the box, with the mark as a dot.
class CourseSketch extends CustomPainter {
  final List<LatLng> points;
  final Color line;
  final Color mark;

  CourseSketch(this.points, {required this.line, required this.mark});

  @override
  void paint(Canvas canvas, Size size) {
    final frame = LocalFrame(points.first);
    final local = [for (final p in points) frame.toLocal(p)];
    var minX = 0.0, maxX = 0.0, minY = 0.0, maxY = 0.0;
    for (final p in local) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final span = [
      maxX - minX,
      maxY - minY,
      1.0,
    ].reduce((a, b) => a > b ? a : b);
    final k = size.shortestSide / span;
    final dx = (size.width - (maxX - minX) * k) / 2;
    final dy = (size.height - (maxY - minY) * k) / 2;
    Offset at(LocalPoint p) =>
        Offset(dx + (p.x - minX) * k, size.height - dy - (p.y - minY) * k);

    final path = Path()..moveTo(at(local.first).dx, at(local.first).dy);
    for (final p in local.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(local.first), 8, Paint()..color = mark);
  }

  @override
  bool shouldRepaint(CourseSketch old) => old.points != points;
}
