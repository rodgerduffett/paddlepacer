import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/saved_course.dart';

/// Saved long-event courses, kept as JSON on the phone.
class CourseStore {
  final Future<Directory> Function() _dir;

  CourseStore({Future<Directory> Function()? directory})
    : _dir = directory ?? getApplicationDocumentsDirectory;

  Future<File> _file() async => File('${(await _dir()).path}/courses.json');

  Future<List<SavedCourse>> _all() async {
    final f = await _file();
    if (!await f.exists()) return [];
    try {
      final list = jsonDecode(await f.readAsString()) as List<dynamic>;
      final out = <SavedCourse>[];
      for (final e in list) {
        try {
          out.add(SavedCourse.fromJson(e as Map<String, dynamic>));
        } catch (_) {
          // Skip a corrupt entry rather than losing every course.
        }
      }
      return out;
    } on FormatException {
      return [];
    }
  }

  /// Courses for an event of [eventM], by name.
  Future<List<SavedCourse>> forEvent(double eventM) async => [
    for (final c in await _all())
      if (c.eventM == eventM) c,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Saves [course], replacing one with the same name and event.
  Future<void> save(SavedCourse course) async {
    final all = await _all()
      ..removeWhere((c) => c.name == course.name && c.eventM == course.eventM)
      ..add(course);
    await _write(all);
  }

  Future<void> delete(String name, double eventM) async {
    final all = await _all()
      ..removeWhere((c) => c.name == name && c.eventM == eventM);
    await _write(all);
  }

  Future<void> _write(List<SavedCourse> courses) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final c in courses) c.toJson()]));
    await tmp.rename(f.path);
  }
}
