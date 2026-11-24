import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/profile.dart';
import '../core/section_profile.dart';

/// The athlete's best completed (non-practice) time at one distance, and
/// the pacing shape of that run, so it can be raced as a profile.
class PersonalBest {
  final double distanceM;
  final Duration time;
  final DateTime achieved;
  final String? runFile;

  /// Pacing shape of the PB run (see [PaceProfile.keyPoints]).
  final List<ProfilePoint> keyPoints;

  const PersonalBest({
    required this.distanceM,
    required this.time,
    required this.achieved,
    required this.keyPoints,
    this.runFile,
  });

  static const profileName = 'Personal best';

  /// The PB run as a pace profile to race against.
  PaceProfile toProfile() =>
      PaceProfile(profileName, keyPoints, distanceM: distanceM);

  Map<String, Object?> toJson() => {
    'distanceM': distanceM,
    'timeMs': time.inMilliseconds,
    'achieved': achieved.toUtc().toIso8601String(),
    'runFile': runFile,
    'keyPoints': [
      for (final k in keyPoints) [k.distance, k.time],
    ],
  };

  static PersonalBest fromJson(Map<String, dynamic> j) => PersonalBest(
    distanceM: (j['distanceM'] as num).toDouble(),
    time: Duration(milliseconds: j['timeMs'] as int),
    achieved: DateTime.parse(j['achieved'] as String).toLocal(),
    runFile: j['runFile'] as String?,
    keyPoints: [
      for (final k in j['keyPoints'] as List<dynamic>)
        ProfilePoint(
          ((k as List<dynamic>)[0] as num).toDouble(),
          (k[1] as num).toDouble(),
        ),
    ],
  );
}

/// Builds the pacing shape of a run from its (elapsed, distance) samples
/// and checkpoint crossings: the fraction of the finish time used at each
/// section boundary. Falls back to the checkpoints alone if samples are
/// sparse, and to even pace if neither is usable.
List<ProfilePoint> pacingShapeOf({
  required double distanceM,
  required Duration finish,
  required List<(Duration, double)> samples,
  required List<(double, Duration)> checkpoints,
}) {
  // (seconds, metres), starting at the start line, distance never falling.
  final pts = <(double, double)>[(0, 0)];
  final all = [
    for (final (t, d) in samples) (t.inMicroseconds / 1e6, d),
    for (final (d, t) in checkpoints) (t.inMicroseconds / 1e6, d),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  for (final (t, d) in all) {
    if (t <= pts.last.$1) continue;
    pts.add((t, d > pts.last.$2 ? d : pts.last.$2));
  }
  final total = finish.inMicroseconds / 1e6;

  double? timeAt(double metres) {
    for (var i = 1; i < pts.length; i++) {
      final (t1, d1) = pts[i];
      if (d1 >= metres) {
        final (t0, d0) = pts[i - 1];
        if (d1 == d0) return t1;
        return t0 + (t1 - t0) * (metres - d0) / (d1 - d0);
      }
    }
    return null;
  }

  final keyPoints = <ProfilePoint>[];
  final b = SectionProfile.boundariesFor(distanceM);
  var lastT = 0.0;
  for (var i = 1; i < b.length - 1; i++) {
    final t = timeAt(b[i] * distanceM);
    if (t == null) return const []; // not enough data: even pace
    final frac = (t / total).clamp(lastT + 1e-4, 1 - 1e-4);
    keyPoints.add(ProfilePoint(b[i], frac));
    lastT = frac;
  }
  return keyPoints;
}

/// Stores personal bests on the phone (one per distance). On first use it
/// builds them from all saved runs.
class PersonalBests {
  final Future<Directory> Function() _docs;

  PersonalBests({Future<Directory> Function()? documents})
    : _docs = documents ?? getApplicationDocumentsDirectory;

  Future<File> _file() async =>
      File('${(await _docs()).path}/personal_bests.json');

  Future<Map<double, PersonalBest>> loadAll() async {
    final f = await _file();
    if (await f.exists()) {
      try {
        final list = jsonDecode(await f.readAsString()) as List<dynamic>;
        return {
          for (final e in list)
            (e['distanceM'] as num).toDouble(): PersonalBest.fromJson(
              e as Map<String, dynamic>,
            ),
        };
      } catch (_) {
        // Fall through and rebuild from the run files.
      }
    }
    final rebuilt = await _rebuildFromRuns();
    await _write(rebuilt);
    return rebuilt;
  }

  Future<PersonalBest?> forDistance(double distanceM) async =>
      (await loadAll())[distanceM];

  /// Whether [time] at [distanceM] would beat the stored PB (true if there
  /// is none yet).
  Future<bool> wouldBeBest(double distanceM, Duration time) async {
    final pb = await forDistance(distanceM);
    return pb == null || time < pb.time;
  }

  /// Stores [pb] if it beats the current one for its distance.
  /// Returns true if it was stored.
  Future<bool> offer(PersonalBest pb) async {
    final all = await loadAll();
    final current = all[pb.distanceM];
    if (current != null && current.time <= pb.time) return false;
    all[pb.distanceM] = pb;
    await _write(all);
    return true;
  }

  /// Clears the PB at [distanceM]; the next finished run there sets a new
  /// one. Older runs are not reconsidered.
  Future<void> reset(double distanceM) async {
    final all = await loadAll()
      ..remove(distanceM);
    await _write(all);
  }

  /// Clears every PB (e.g. a new season).
  Future<void> resetAll() => _write({});

  Future<void> _write(Map<double, PersonalBest> all) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent(
        ' ',
      ).convert([for (final pb in all.values) pb.toJson()]),
    );
    await tmp.rename(f.path);
  }

  Future<Map<double, PersonalBest>> _rebuildFromRuns() async {
    final dir = Directory('${(await _docs()).path}/runs');
    final best = <double, PersonalBest>{};
    if (!await dir.exists()) return best;
    await for (final e in dir.list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      try {
        final pb = personalBestFromRunJson(
          e.uri.pathSegments.last,
          jsonDecode(await e.readAsString()) as Map<String, dynamic>,
        );
        if (pb == null) continue;
        final current = best[pb.distanceM];
        if (current == null || pb.time < current.time) best[pb.distanceM] = pb;
      } catch (_) {}
    }
    return best;
  }
}

/// The PB candidate a saved run represents, or null if it can't be one
/// (practice, not finished, no results).
PersonalBest? personalBestFromRunJson(String fileName, Map<String, dynamic> j) {
  if (j['simulated'] == true ||
      j['completed'] != true ||
      j['falseStart'] == true) {
    return null;
  }
  final results = j['results'] as List<dynamic>? ?? const [];
  if (results.isEmpty) return null;
  final plan = j['plan'] as Map<String, dynamic>;
  final distance = (plan['distanceM'] as num).toDouble();
  final last = results.last as Map<String, dynamic>;
  if ((last['distanceM'] as num).toDouble() < distance) return null;
  final finish = Duration(milliseconds: last['actualMs'] as int);
  return PersonalBest(
    distanceM: distance,
    time: finish,
    achieved: DateTime.parse(j['startTime'] as String).toLocal(),
    runFile: fileName,
    keyPoints: pacingShapeOf(
      distanceM: distance,
      finish: finish,
      samples: [
        for (final s in j['samples'] as List<dynamic>? ?? const [])
          (Duration(milliseconds: s['t'] as int), (s['raw'] as num).toDouble()),
      ],
      checkpoints: [
        for (final r in results)
          (
            (r['distanceM'] as num).toDouble(),
            Duration(milliseconds: r['actualMs'] as int),
          ),
      ],
    ),
  );
}
