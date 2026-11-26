import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'dart:io';

import 'package:pacemaker/location/gps_monitor.dart';
import 'package:pacemaker/race/run_history.dart';
import 'package:pacemaker/ui/day_runs_page.dart';
import 'package:pacemaker/ui/race_page.dart';
import 'package:pacemaker/ui/ready_page.dart';

void main() {
  final plan = RacePlan(
    profile: PaceProfile.even(),
    distanceM: 500,
    targetTime: const Duration(seconds: 110),
  );

  final dir = Directory.systemTemp.createTempSync('pacemaker_ready');
  tearDownAll(() => dir.deleteSync(recursive: true));
  final sets = RunSets(documents: () async => dir);
  final history = RunHistory(documents: () async => dir);

  Widget app(Widget page) => MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
        child: const Text('open'),
      ),
    ),
  );

  testWidgets('simulation: big START is ready, Back returns', (tester) async {
    // Galaxy A16-sized screen: the bottom buttons must fit on one line.
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        ReadyPage(
          plan: plan,
          checkpoints: plan.checkpointsEvery(100),
          countdown: const Duration(seconds: 15),
          simulation: const SimulationSettings(paceFactor: 1, speed: 4),
          setSignature: 'sig',
          sets: sets,
          history: history,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('START'), findsOneWidget);
    expect(find.text('15 s countdown'), findsOneWidget);
    expect(find.textContaining('500 m'), findsOneWidget);
    final start = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('START'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(start.onPressed, isNotNull);

    final dayLabel = find.byWidgetPredicate(
      (w) => w is Text && dayLabels.contains(w.data),
    );
    expect(dayLabel, findsOneWidget);
    expect(tester.takeException(), isNull); // no overflow

    // Mute and unmute the pacing tones.
    expect(find.text('Pacing tones on · tap to mute'), findsOneWidget);
    await tester.tap(find.text('Pacing tones on · tap to mute'));
    await tester.pump();
    expect(find.text('Pacing tones OFF · tap for on'), findsOneWidget);
    await tester.tap(find.text('Pacing tones OFF · tap for on'));
    await tester.pump();
    expect(find.text('Pacing tones on · tap to mute'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('real GPS without a fix: START waits', (tester) async {
    final gps = GpsMonitor(); // no GPS in the test environment
    addTearDown(gps.dispose);
    await tester.pumpWidget(
      app(
        ReadyPage(
          plan: plan,
          checkpoints: plan.checkpointsEvery(100),
          countdown: const Duration(seconds: 15),
          gps: gps,
          setSignature: 'sig',
          sets: sets,
          history: history,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('WAITING\nFOR GPS'), findsOneWidget);
    final start = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('WAITING\nFOR GPS'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(start.onPressed, isNull);
  });
}
