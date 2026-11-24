import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/profile.dart';
import 'package:pacemaker/profiles/profile_store.dart';
import 'package:pacemaker/ui/profile_picker.dart';

void main() {
  testWidgets('picker sheet shows groups and returns the tapped profile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final profiles = [
      ...ProfileStore.builtInsFor(500),
      PaceProfile(
        'Week 3 build',
        const [ProfilePoint(0.5, 0.5)],
        distanceM: 500,
        kind: PaceProfile.kindPlan,
        author: 'Coach',
        targetTime: const Duration(minutes: 2, seconds: 5),
      ),
    ];
    PaceProfile? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ProfilePickerField(
              profiles: profiles,
              selected: profiles.first,
              onChanged: (p) => chosen = p,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Generic sprint'));
    await tester.pumpAndSettle();

    expect(find.text('GENERIC'), findsOneWidget);
    expect(find.text('RACE TARGETS'), findsOneWidget);
    expect(find.text('MY PROFILES'), findsNothing);
    expect(find.text('1:40.0'), findsOneWidget);

    final name = 'SA Champs U16 Girls · VLC 23';
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(chosen?.name, name);
    expect(tester.takeException(), isNull);
  });
}
