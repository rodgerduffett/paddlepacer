import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/race/run_history.dart';
import 'package:pacemaker/ui/day_runs_page.dart';

void main() {
  testWidgets('groups runs into sets with a line and dots per run', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('pacemaker_day');
    addTearDown(() => dir.deleteSync(recursive: true));
    final runs = Directory('${dir.path}/runs')..createSync();
    final now = DateTime.now();
    var n = 0;
    void write(
      String setId,
      double distance,
      List<bool> onPace, {
      bool done = true,
    }) {
      final t = now.subtract(Duration(minutes: 30 - n));
      File('${runs.path}/r${n++}.json').writeAsStringSync(
        jsonEncode({
          'format': 1,
          'startTime': t.toUtc().toIso8601String(),
          'setId': setId,
          'simulated': false,
          'completed': done,
          'plan': {
            'distanceM': distance,
            'targetMs': 50000,
            'profile': {'name': 'Generic sprint'},
          },
          'checkpointsM': [for (var i = 1; i <= 4; i++) distance / 4 * i],
          'startPoint': null,
          'results': [
            for (var i = 0; i < onPace.length; i++)
              {
                'distanceM': distance / 4 * (i + 1),
                'actualMs': 12000 * (i + 1),
                'expectedMs': 12500 * (i + 1),
                'onPace': onPace[i],
              },
          ],
          'fixes': [],
        }),
      );
    }

    write('set1', 100, [true, true, false, false]);
    write('set1', 100, [true, true, true, true]);
    write('set2', 200, [true, false], done: false);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: DayRunsPage(
            history: RunHistory(documents: () async => dir),
            currentSetId: 'set2',
            onStartNewSet: () async => 'set3',
          ),
        ),
      );
      // Let the file reads finish.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });

    expect(find.textContaining('100 m  ·  target 0:50.0'), findsOneWidget);
    expect(find.textContaining('200 m  ·  target 0:50.0'), findsOneWidget);
    expect(find.textContaining('2 runs'), findsOneWidget);
    expect(find.text('stopped at 100 m'), findsOneWidget);
    expect(find.text('current'), findsOneWidget);
    // Newest set (200 m) is listed first.
    final y200 = tester.getTopLeft(find.textContaining('200 m  ·')).dy;
    final y100 = tester.getTopLeft(find.textContaining('100 m  ·')).dy;
    expect(y200, lessThan(y100));
    expect(find.text('New set'), findsOneWidget);
  });
}
