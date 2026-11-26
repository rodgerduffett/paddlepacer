import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path_provider/path_provider.dart';

import '../core/course.dart';
import '../core/conditions.dart';
import '../core/geo.dart';

/// One checkpoint result as read back from a saved run.
class SavedCheckpoint {
  final double distanceM;
  final Duration actual;
  final Duration expected;
  final bool onPace;

  const SavedCheckpoint(
    this.distanceM,
    this.actual,
    this.expected,
    this.onPace,
  );

  Duration get delta => actual - expected;
}

/// The parts of a saved run needed for the day overview.
class RunSummary {
  final String fileName;

  /// Full path of the saved run file (for sharing), if known.
  final String? filePath;
  final DateTime startTime;
  final String? setId;
  final bool simulated;
  final bool completed;
  final double distanceM;
  final Duration target;
  final String profileName;
  final List<double> checkpointsM;
  final List<SavedCheckpoint> results;

  /// How far behind plan still counted as on pace.
  final Duration margin;

  /// This run set a new personal best.
  final bool personalBest;

  /// The boat was moving at the start (a DQ in a real race).
  final bool falseStart;

  /// Wind and water conditions recorded with the run, if any.
  final Conditions? conditions;

  /// Checkpoint tones were switched off for this run.
  final bool muted;

  /// Saved course the run was measured along, if any.
  final String? courseName;

  /// Direction of travel (degrees clockwise from north), from the start
  /// point to the furthest point reached; null if unknown.
  final double? headingDeg;

  const RunSummary({
    required this.fileName,
    this.filePath,
    required this.startTime,
    required this.setId,
    required this.simulated,
    required this.completed,
    required this.distanceM,
    required this.target,
    required this.profileName,
    required this.checkpointsM,
    required this.results,
    required this.headingDeg,
    this.margin = Duration.zero,
    this.personalBest = false,
    this.falseStart = false,
    this.conditions,
    this.muted = false,
    this.courseName,
  });

  SavedCheckpoint? get finish =>
      completed && results.isNotEmpty ? results.last : null;

  static RunSummary fromJson(
    String fileName,
    Map<String, dynamic> j, {
    String? filePath,
  }) {
    final plan = j['plan'] as Map<String, dynamic>;
    final start = DateTime.parse(j['startTime'] as String).toLocal();
    final results = [
      for (final r in (j['results'] as List<dynamic>? ?? const []))
        SavedCheckpoint(
          (r['distanceM'] as num).toDouble(),
          Duration(milliseconds: r['actualMs'] as int),
          Duration(milliseconds: r['expectedMs'] as int),
          r['onPace'] as bool,
        ),
    ];
    return RunSummary(
      fileName: fileName,
      filePath: filePath,
      startTime: start,
      setId: j['setId'] as String?,
      simulated: j['simulated'] as bool? ?? false,
      completed: j['completed'] as bool? ?? false,
      distanceM: (plan['distanceM'] as num).toDouble(),
      target: Duration(milliseconds: plan['targetMs'] as int),
      profileName:
          (plan['profile'] as Map<String, dynamic>?)?['name'] as String? ?? '',
      checkpointsM: [
        for (final c in (j['checkpointsM'] as List<dynamic>? ?? const []))
          (c as num).toDouble(),
      ],
      results: results,
      headingDeg: _heading(j),
      margin: Duration(milliseconds: plan['marginMs'] as int? ?? 0),
      personalBest: j['personalBest'] as bool? ?? false,
      falseStart: j['falseStart'] as bool? ?? false,
      conditions: Conditions.fromJson(j['conditions']),
      muted: j['muted'] as bool? ?? false,
      courseName: j['courseName'] as String?,
    );
  }

  static double? _heading(Map<String, dynamic> j) {
    // Along a winding long-distance path there is no one direction.
    final plan = j['plan'] as Map<String, dynamic>;
    if (isPathCourse((plan['distanceM'] as num).toDouble())) return null;
    final sp = j['startPoint'] as List<dynamic>?;
    final fixes = j['fixes'] as List<dynamic>? ?? const [];
    if (sp == null || fixes.isEmpty) return null;
    final start = LatLng((sp[0] as num).toDouble(), (sp[1] as num).toDouble());
    LatLng? far;
    var farD = 0.0;
    for (final f in fixes) {
      if ((f['t'] as int) <= 0) continue;
      final p = LatLng(
        (f['lat'] as num).toDouble(),
        (f['lon'] as num).toDouble(),
      );
      final d = haversineM(start, p);
      if (d > farD) {
        farD = d;
        far = p;
      }
    }
    if (far == null || farD < 10) return null;
    final la1 = start.lat * math.pi / 180, la2 = far.lat * math.pi / 180;
    final dLon = (far.lon - start.lon) * math.pi / 180;
    final y = math.sin(dLon) * math.cos(la2);
    final x =
        math.cos(la1) * math.sin(la2) -
        math.sin(la1) * math.cos(la2) * math.cos(dLon);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }
}

/// Reads saved runs back from the phone.
class RunHistory {
  final Future<Directory> Function() _docs;

  RunHistory({Future<Directory> Function()? documents})
    : _docs = documents ?? getApplicationDocumentsDirectory;

  /// Days (local midnight) that have at least one run, newest first.
  /// Read from the file names, so it is quick even with many runs.
  Future<List<DateTime>> daysWithRuns() async {
    final dir = Directory('${(await _docs()).path}/runs');
    if (!await dir.exists()) return [];
    final days = <DateTime>{};
    final stamp = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})');
    await for (final e in dir.list()) {
      final m = stamp.firstMatch(e.uri.pathSegments.last);
      if (m == null) continue;
      // File names hold the UTC start time; group by local day.
      final t = DateTime.utc(
        int.parse(m[1]!),
        int.parse(m[2]!),
        int.parse(m[3]!),
        int.parse(m[4]!),
        int.parse(m[5]!),
        int.parse(m[6]!),
      ).toLocal();
      days.add(DateTime(t.year, t.month, t.day));
    }
    return days.toList()..sort((a, b) => b.compareTo(a));
  }

  /// All runs started on [day] (local time), oldest first.
  Future<List<RunSummary>> loadDay(DateTime day) async {
    final dir = Directory('${(await _docs()).path}/runs');
    if (!await dir.exists()) return [];
    final runs = <RunSummary>[];
    await for (final e in dir.list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      try {
        final j = jsonDecode(await e.readAsString()) as Map<String, dynamic>;
        final r = RunSummary.fromJson(
          e.uri.pathSegments.last,
          j,
          filePath: e.path,
        );
        final t = r.startTime;
        if (t.year == day.year && t.month == day.month && t.day == day.day) {
          runs.add(r);
        }
      } catch (_) {
        // Ignore unreadable files rather than hiding the whole day.
      }
    }
    runs.sort((a, b) => a.startTime.compareTo(b.startTime));
    return runs;
  }
}

/// Decides which set a run belongs to. Runs with the same settings on the
/// same day share a set until the athlete starts a new one; changing any
/// setting starts a new set automatically. Persisted, so restarting the
/// app mid-session carries on the same set.
class RunSets {
  final Future<Directory> Function() _docs;

  RunSets({Future<Directory> Function()? documents})
    : _docs = documents ?? getApplicationDocumentsDirectory;

  /// Identifies the settings that define a set.
  static String signature({
    required double distanceM,
    required Duration target,
    required String profileName,
    required double intervalM,
    required bool simulated,
    Duration margin = Duration.zero,
    int reps = 1,
    Duration rest = Duration.zero,
    Conditions conditions = const Conditions(),
    String? courseName,
  }) =>
      '${courseName == null ? '' : 'course:$courseName|'}'
      '${distanceM.round()}|${target.inMilliseconds}|$profileName|'
      '${intervalM.round()}|${simulated ? 'sim' : 'gps'}|'
      '${margin.inMilliseconds}|$reps|${reps > 1 ? rest.inSeconds : 0}|'
      '${conditions.signature}';

  Future<File> _file() async =>
      File('${(await _docs()).path}/current_set.json');

  /// The set id to use for runs with [signature], starting a new set if the
  /// settings or the day have changed.
  Future<String> currentFor(String signature, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final f = await _file();
    if (await f.exists()) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        if (j['signature'] == signature && j['day'] == _day(t)) {
          return j['setId'] as String;
        }
      } catch (_) {}
    }
    return startNew(signature, now: t);
  }

  /// Starts a new set for [signature] and returns its id.
  Future<String> startNew(String signature, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    // Timestamp for readability, random suffix so ids never collide.
    final suffix = math.Random().nextInt(1 << 32).toRadixString(16);
    final id = '${t.toUtc().toIso8601String()}-$suffix';
    final f = await _file();
    await f.parent.create(recursive: true);
    await f.writeAsString(
      jsonEncode({'setId': id, 'signature': signature, 'day': _day(t)}),
    );
    return id;
  }

  static String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';
}
