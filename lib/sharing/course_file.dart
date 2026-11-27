import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/course.dart';
import '../core/geo.dart';
import '../core/saved_course.dart';

/// A course received in a file, and who sent it.
class SharedCourse {
  final SavedCourse course;
  final String? from;

  const SharedCourse(this.course, {this.from});
}

/// The file format for passing a saved course round the squad: the same
/// kind of small JSON document as a shared profile, opened with PaddlePacer.
class CourseFile {
  // Kept from the app's first name, so files already sent still open.
  static const type = 'pacemaker-course';
  static const version = 1;

  /// More points than any real simplified course has (5 km is ~50–150).
  static const maxPoints = 5000;

  static Map<String, Object?> encode(SavedCourse c, {String? from}) => {
    'type': type,
    'version': version,
    ...c.toJson(),
    'from': ?_clean(from),
  };

  /// Reads a shared course, or returns null if [text] is not one.
  static SharedCourse? decode(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map<String, dynamic> || j['type'] != type) return null;
      final event = (j['eventM'] as num?)?.toDouble();
      if (event == null || !isPathCourse(event)) return null;
      final pts = j['points'];
      if (pts is! List || pts.length < 3 || pts.length > maxPoints) {
        return null;
      }
      final name = _clean(j['name']) ?? '${(event / 1000).round()} km course';
      final c = SavedCourse.fromJson({
        ...j,
        'name': name.length > 60 ? name.substring(0, 60) : name,
        'created': j['created'] ?? DateTime.now().toUtc().toIso8601String(),
      });
      for (final p in c.points) {
        if (!p.lat.isFinite ||
            !p.lon.isFinite ||
            p.lat.abs() > 90 ||
            p.lon.abs() > 180) {
          return null;
        }
      }
      // A start/finish course must come back to its mark.
      if (haversineM(c.points.first, c.points.last) > 1 || c.lengthM < 500) {
        return null;
      }
      return SharedCourse(c, from: _clean(j['from']));
    } catch (_) {
      return null;
    }
  }

  static String? _clean(Object? v) {
    if (v is! String) return null;
    final s = v.trim();
    if (s.isEmpty) return null;
    return s.length > 100 ? s.substring(0, 100) : s;
  }

  /// The message that goes with the file in a chat.
  static String caption(SavedCourse c, {String? from}) => [
    '🗺️ Course${from != null ? ' from $from' : ''}: ${c.name} '
        '(${(c.eventM / 1000).round()} km, starts and finishes at the '
        'same mark)',
    'Open the attached file with the PaddlePacer app.',
  ].join('\n');

  /// Shares [c] as a file through the system share sheet.
  static Future<void> share(SavedCourse c, {String? from}) async {
    final dir = await getTemporaryDirectory();
    final safe = c.name
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .trim()
        .replaceAll(' ', '_');
    final file = File(
      '${dir.path}/${safe.isEmpty ? 'course' : safe}.paddlepacer.json',
    );
    await file.writeAsString(jsonEncode(encode(c, from: from)));
    await SharePlus.instance.share(
      ShareParams(
        text: caption(c, from: from),
        subject: 'PaddlePacer course: ${c.name}',
        files: [XFile(file.path, mimeType: 'application/json')],
      ),
    );
  }
}
