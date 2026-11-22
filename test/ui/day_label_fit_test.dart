import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/race/run_history.dart';
import 'package:pacemaker/ui/day_runs_page.dart';
import 'package:pacemaker/ui/race_page.dart';
import 'package:pacemaker/ui/ready_page.dart';

void main() {
  testWidgets('every day label fits the Ready screen button', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('pacemaker_fit');
    addTearDown(() => dir.deleteSync(recursive: true));
    final plan = RacePlan(
      profile: PaceProfile.even(),
      distanceM: 500,
      targetTime: const Duration(seconds: 110),
    );
    // Opening the page repeatedly shows random labels; render enough times
    // that every label is very likely covered, checking for overflow each time.
    final seen = <String>{};
    for (var i = 0; i < 200 && seen.length < dayLabels.length; i++) {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: ReadyPage(
            plan: plan,
            checkpoints: plan.checkpointsEvery(100),
            countdown: const Duration(seconds: 15),
            simulation: const SimulationSettings(paceFactor: 1, speed: 4),
            setSignature: 's',
            sets: RunSets(documents: () async => dir),
            history: RunHistory(documents: () async => dir),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final label = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .firstWhere(dayLabels.contains);
      seen.add(label!);
    }
    expect(seen, containsAll(dayLabels));
  });
}
