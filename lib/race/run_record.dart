import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/course.dart';
import '../core/geo.dart';
import '../core/profile.dart';
import '../core/race_tracker.dart';

/// Everything about one run, saved as JSON for later analysis and (later)
/// upload. Includes every raw GPS fix, from the countdown on, so the
/// distance filter can be re-tuned against real on-water data.
class RunRecord {
  static const formatVersion = 1;

  final RacePlan plan;
  final List<double> checkpoints;
  final DateTime startTime;
  final LatLng? startPoint;
  final bool simulated;
  final bool completed;

  /// Groups runs done with the same settings in one session.
  final String? setId;

  /// How far behind plan still counted as on pace.
  final Duration margin;

  /// This run set a new personal best for its distance.
  final bool personalBest;

  /// The boat was moving at the start: a DQ in a real race.
  final bool falseStart;

  /// Wind and water conditions for the set (see Conditions).
  final Map<String, Object?>? conditions;

  /// Checkpoint tones were switched off for this run.
  final bool muted;

  /// Saved course the run was measured along, if any.
  final String? courseName;
  final List<CheckpointResult> results;
  final List<GpsFix> fixes;
  final List<TrackSample> samples;

  RunRecord({
    required this.plan,
    required this.checkpoints,
    required this.startTime,
    required this.startPoint,
    required this.simulated,
    required this.completed,
    required this.results,
    required this.fixes,
    required this.samples,
    this.setId,
    this.margin = Duration.zero,
    this.personalBest = false,
    this.falseStart = false,
    this.conditions,
    this.muted = false,
    this.courseName,
  });

  int _ms(DateTime t) => t.difference(startTime).inMilliseconds;

  Map<String, Object?> toJson() => {
    'format': formatVersion,
    'startTime': startTime.toUtc().toIso8601String(),
    'simulated': simulated,
    'setId': setId,
    'personalBest': personalBest,
    'falseStart': falseStart,
    'conditions': conditions,
    'muted': muted,
    // How distance was measured: straight from the start, or along the
    // path paddled (long events).
    'course': courseName != null
        ? 'saved'
        : isPathCourse(plan.distanceM)
        ? 'path'
        : 'straight',
    'courseName': courseName,
    'completed': completed,
    'plan': {
      'distanceM': plan.distanceM,
      'targetMs': plan.targetTime.inMilliseconds,
      'marginMs': margin.inMilliseconds,
      'profile': {
        'name': plan.profile.name,
        'distanceM': plan.profile.distanceM,
        'keyPoints': [
          for (final k in plan.profile.keyPoints) [k.distance, k.time],
        ],
      },
    },
    'checkpointsM': checkpoints,
    'startPoint': startPoint == null
        ? null
        : [startPoint!.lat, startPoint!.lon],
    'results': [
      for (final r in results)
        {
          'distanceM': r.distanceM,
          'actualMs': r.actual.inMilliseconds,
          'expectedMs': r.expected.inMilliseconds,
          'onPace': r.onPace,
        },
    ],
    // Times are milliseconds relative to the start beep (negative
    // during the countdown).
    'fixes': [
      for (final f in fixes)
        {
          't': _ms(f.time),
          'lat': f.position.lat,
          'lon': f.position.lon,
          'acc': f.accuracyM,
          'spd': f.speedMps,
          'spdAcc': f.speedAccuracyMps,
        },
    ],
    'samples': [
      for (final s in samples)
        {
          't': s.elapsed.inMilliseconds,
          'raw': _round(s.rawDistanceM),
          'dist': _round(s.distanceM),
        },
    ],
  };

  static double _round(double v) => (v * 100).round() / 100;

  /// Writes the record to the app's documents directory under `runs/` and
  /// returns the file.
  Future<File> save() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/runs');
    await dir.create(recursive: true);
    final stamp = startTime
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '')
        .split('.')
        .first;
    final name =
        '${stamp}_${plan.distanceM.round()}m${simulated ? '_sim' : ''}.json';
    final file = File('${dir.path}/$name');
    await file.writeAsString(
      const JsonEncoder.withIndent(' ').convert(toJson()),
    );
    return file;
  }
}
