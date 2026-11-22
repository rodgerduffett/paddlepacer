import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/profiles/profile_store.dart';
import 'package:pacemaker/ui/import_profile_page.dart';

void main() {
  testWidgets('shows a received challenge and saves it to use now', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('pacemaker_import');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = ProfileStore(directory: () async => dir);
    ImportResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<ImportResult>(
                MaterialPageRoute(
                  builder: (_) => ImportProfilePage(
                    profile: PaceProfile(
                      'PB 500 m',
                      const [ProfilePoint(0.5, 0.48)],
                      distanceM: 500,
                      targetTime: const Duration(milliseconds: 112300),
                      author: 'Rodger',
                      note: 'Think you can beat it?',
                      kind: PaceProfile.kindChallenge,
                    ),
                    store: store,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Challenge received'), findsOneWidget);
    expect(find.text('Beat 1:52.3 over 500 m'), findsOneWidget);
    expect(find.text('From Rodger'), findsOneWidget);
    expect(find.text('“Think you can beat it?”'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Take the challenge'));
    for (var i = 0; i < 50 && result == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(result!.useNow, isTrue);
    expect(result!.saved.name, 'PB 500 m (Rodger)');
    expect(result!.saved.targetTime, const Duration(milliseconds: 112300));
    final saved = await tester.runAsync(() => store.loadFor(500));
    expect(saved!.map((p) => p.name), contains('PB 500 m (Rodger)'));
  });
}
