import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/profiles/profile_store.dart';
import 'package:pacemaker/ui/profile_editor_page.dart';

void main() {
  testWidgets('editing a built-in saves a copy with the new speeds', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('pacemaker_editor');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = ProfileStore(directory: () async => dir);
    PaceProfile? result;
    // Tall phone-shaped screen so all six section rows are built.
    tester.view.physicalSize = const Size(412, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<PaceProfile>(
                MaterialPageRoute(
                  builder: (_) => ProfileEditorPage(
                    initial: PaceProfile.genericSprint(),
                    distanceM: 500,
                    targetTime: const Duration(seconds: 110),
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

    expect(find.text('My generic sprint'), findsOneWidget);
    expect(find.textContaining('0–10 m'), findsOneWidget);
    expect(find.byType(Slider), findsNWidgets(7)); // 500m sections

    // Drag the finish slider all the way right (faster finish).
    final finish = find.byType(Slider).last;
    await tester.ensureVisible(finish);
    await tester.drag(finish, const Offset(400, 0));
    await tester.pump();

    final save = find.text('Save profile');
    await tester.ensureVisible(save);
    await tester.tap(save);
    // File I/O needs real time; alternate real waits with frame pumps until
    // the save has finished and the editor has closed.
    for (var i = 0; i < 50 && result == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.name, 'My generic sprint');
    expect(result!.distanceM, 500);
    final finishFraction = 1 - result!.timeFractionAt(0.75);
    final genericFinish = 1 - PaceProfile.genericSprint().timeFractionAt(0.75);
    expect(finishFraction, lessThan(genericFinish));
    final saved = await tester.runAsync(() => store.loadFor(500));
    expect(saved!.map((p) => p.name), contains('My generic sprint'));
  });
}
