import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/sharing/profile_file.dart';

void main() {
  final plan = PaceProfile(
    'Week 3 plan',
    const [ProfilePoint(0.2, 0.21), ProfilePoint(0.6, 0.6)],
    distanceM: 500,
    targetTime: const Duration(minutes: 1, seconds: 45),
    author: 'Coach Sam',
    note: 'Focus on the last 200 m',
    kind: PaceProfile.kindPlan,
  );

  test('round-trips through the file format', () {
    final back = ProfileFile.decode(jsonEncode(ProfileFile.encode(plan)))!;
    expect(back.name, 'Week 3 plan');
    expect(back.distanceM, 500);
    expect(back.targetTime, const Duration(minutes: 1, seconds: 45));
    expect(back.author, 'Coach Sam');
    expect(back.note, 'Focus on the last 200 m');
    expect(back.kind, PaceProfile.kindPlan);
    expect(back.timeFractionAt(0.6), closeTo(0.6, 1e-12));
  });

  test('rejects things that are not shared profiles', () {
    expect(ProfileFile.decode('not json'), isNull);
    expect(ProfileFile.decode('{"format": 1, "plan": {}}'), isNull); // a run
    expect(ProfileFile.decode('[]'), isNull);
    // Right type but broken pacing (time going backwards).
    final bad = ProfileFile.encode(plan)
      ..['keyPoints'] = [
        [0.2, 0.5],
        [0.6, 0.3],
      ];
    expect(ProfileFile.decode(jsonEncode(bad)), isNull);
  });

  test('ignores unknown kinds and trims long messages', () {
    final j = ProfileFile.encode(plan)
      ..['kind'] = 'nonsense'
      ..['note'] = 'x' * 2000;
    final back = ProfileFile.decode(jsonEncode(j))!;
    expect(back.kind, isNull);
    expect(back.note!.length, 500);
  });

  test('captions', () {
    expect(
      ProfileFile.caption(plan),
      '📋 Pace plan from Coach Sam: 500 m in 1:45.0\n'
      '“Focus on the last 200 m”\n'
      'Open the attached file with the Pacemaker app.',
    );
    final challenge = plan.copyWith(
      kind: PaceProfile.kindChallenge,
      targetTime: const Duration(milliseconds: 112300),
      author: 'Rodger',
    );
    expect(
      ProfileFile.caption(challenge).split('\n').first,
      '🎯 Challenge from Rodger: beat 1:52.3 over 500 m!',
    );
  });
}
