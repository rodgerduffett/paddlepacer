import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/research_profiles.dart';
import 'package:pacemaker/profiles/profile_store.dart';
import 'package:pacemaker/ui/profile_editor_page.dart';

void main() {
  testWidgets('1000m editor (9 sections) fits a phone screen', (tester) async {
    tester.view.physicalSize = const Size(412, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('pacemaker_1000');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileEditorPage(
          initial: ResearchProfiles.forDistance(1000).single,
          distanceM: 1000,
          targetTime: const Duration(minutes: 3, seconds: 30),
          store: ProfileStore(directory: () async => dir),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(Slider), findsNWidgets(9));
    expect(find.textContaining('750–875 m'), findsOneWidget);
  });
}
