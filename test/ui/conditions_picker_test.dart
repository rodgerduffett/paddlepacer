import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/conditions.dart';
import 'package:pacemaker/ui/conditions_picker.dart';

void main() {
  testWidgets('fits a phone and picks wind, strength and depth', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 400); // setup list width
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var value = const Conditions();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ConditionsPicker(
              value: value,
              onChanged: (c) => setState(() => value = c),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Medium'));
    await tester.pump();
    await tester.tap(find.text('Deep'));
    await tester.pump();
    // Tap the rose's NW point: up-left of centre.
    final rose = tester.getRect(find.byType(WindRose));
    await tester.tapAt(
      rose.center + Offset(-rose.width * 0.22, -rose.width * 0.22),
    );
    await tester.pump();
    expect(value.wind, WindStrength.medium);
    expect(value.depth, WaterDepth.deep);
    expect(value.windFromDeg, 315);
    // Tapping it again clears it.
    await tester.tapAt(
      rose.center + Offset(-rose.width * 0.22, -rose.width * 0.22),
    );
    await tester.pump();
    expect(value.windFromDeg, isNull);
  });
}
