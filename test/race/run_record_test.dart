import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/core/race_tracker.dart';
import 'package:pacemaker/race/run_record.dart';

void main() {
  test('serialises a run with times relative to the start beep', () {
    final start = DateTime.utc(2026, 11, 22, 10);
    final plan = RacePlan(
      profile: PaceProfile.genericSprint(),
      distanceM: 500,
      targetTime: const Duration(seconds: 110),
    );
    const p = LatLng(49.25, -123.1);
    final record = RunRecord(
      plan: plan,
      checkpoints: plan.checkpointsEvery(100),
      startTime: start,
      startPoint: p,
      simulated: false,
      completed: true,
      results: [
        const CheckpointResult(
          distanceM: 100,
          actual: Duration(milliseconds: 22100),
          expected: Duration(milliseconds: 22220),
        ),
      ],
      fixes: [
        GpsFix(start.subtract(const Duration(seconds: 2)), p, accuracyM: 3),
        GpsFix(
          start.add(const Duration(seconds: 1)),
          p,
          accuracyM: 3,
          speedMps: 1.2,
          speedAccuracyMps: 0.2,
        ),
      ],
      samples: [const TrackSample(Duration(seconds: 1), 1.234, 1.111, p)],
    );
    final json =
        jsonDecode(jsonEncode(record.toJson())) as Map<String, dynamic>;
    expect(json['format'], 1);
    expect(json['plan']['targetMs'], 110000);
    expect(json['plan']['profile']['keyPoints'], hasLength(5));
    expect(json['checkpointsM'], [100, 200, 300, 400, 500]);
    expect(json['results'][0]['onPace'], isTrue);
    expect(json['fixes'][0]['t'], -2000);
    expect(json['fixes'][1]['spd'], 1.2);
    expect(json['samples'][0]['raw'], 1.23);
  });
}
