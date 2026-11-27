import 'package:flutter/material.dart';

import '../core/saved_course.dart';
import '../courses/course_store.dart';
import '../sharing/course_file.dart';
import 'save_course_page.dart';

/// What the athlete chose to do with a received course.
class ImportCourseResult {
  final SavedCourse saved;

  /// Go straight to setup with this course's event and course selected.
  final bool useNow;

  const ImportCourseResult(this.saved, {required this.useNow});
}

/// Shown when a shared course is opened with PaddlePacer: a sketch, its
/// length and who sent it, with Save / Save and use.
class ImportCoursePage extends StatefulWidget {
  final SharedCourse shared;
  final CourseStore store;

  const ImportCoursePage({
    super.key,
    required this.shared,
    required this.store,
  });

  @override
  State<ImportCoursePage> createState() => _ImportCoursePageState();
}

class _ImportCoursePageState extends State<ImportCoursePage> {
  late final _name = TextEditingController(text: c.name);
  Set<String> _existing = {};
  bool _busy = false;

  SavedCourse get c => widget.shared.course;

  @override
  void initState() {
    super.initState();
    widget.store.forEvent(c.eventM).then((all) {
      if (mounted) setState(() => _existing = {for (final e in all) e.name});
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save({required bool useNow}) async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final saved = SavedCourse(
      name: name,
      eventM: c.eventM,
      points: c.points,
      created: c.created,
    );
    await widget.store.save(saved);
    nav.pop(ImportCourseResult(saved, useNow: useNow));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final from = widget.shared.from;
    final replaces = _existing.contains(_name.text.trim());
    final km = (c.eventM / 1000).round();
    return Scaffold(
      appBar: AppBar(title: const Text('Course received')),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            MediaQuery.paddingOf(context).copyWith(top: 0),
        children: [
          Text(
            from != null ? 'From $from' : 'A shared course',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 1,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CustomPaint(
                  painter: CourseSketch(
                    c.points,
                    line: theme.colorScheme.primary,
                    mark: Colors.green.shade700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'For $km km · line measures '
            '${(c.lengthM / 1000).toStringAsFixed(2)} km',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Green dot: the start/finish mark. Sit still on it for the '
            'countdown; runs on this course finish back there and count '
            'progress along this line.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: 'Course name',
              border: const OutlineInputBorder(),
              helperText: replaces
                  ? 'Replaces your $km km course with this name'
                  : null,
              helperStyle: TextStyle(color: Colors.amber.shade800),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || _name.text.trim().isEmpty
                ? null
                : () => _save(useNow: true),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Save and use'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy || _name.text.trim().isEmpty
                ? null
                : () => _save(useNow: false),
            icon: const Icon(Icons.save),
            label: const Text('Save'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}
