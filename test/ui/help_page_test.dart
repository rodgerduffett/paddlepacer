import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/settings/app_settings.dart';
import 'package:pacemaker/ui/help_page.dart';

void main() {
  Future<void> open(WidgetTester tester, {required bool firstRun}) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => HelpPage(firstRun: firstRun)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('first run: step through every card to Get started', (
    tester,
  ) async {
    await open(tester, firstRun: true);
    expect(find.text('Welcome'), findsOneWidget);
    final titles = [
      'PaddlePacer',
      'The sounds',
      'Setting up',
      'On the water',
      'Afterwards',
      'Good to know',
    ];
    for (final t in titles) {
      expect(find.text(t), findsOneWidget, reason: t);
      expect(tester.takeException(), isNull, reason: t);
      if (t != titles.last) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Skip'), findsNothing); // gone on the last card
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('first run can be skipped', (tester) async {
    await open(tester, firstRun: true);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('later, from the help button', (tester) async {
    await open(tester, firstRun: false);
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  test('remembers that the guide was seen', () async {
    final dir = Directory.systemTemp.createTempSync('pacemaker_help');
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = AppSettings(documents: () async => dir);
    expect(await s.seenHelp(), isFalse);
    await s.setSeenHelp();
    expect(await AppSettings(documents: () async => dir).seenHelp(), isTrue);
  });
}
