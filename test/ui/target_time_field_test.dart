import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/ui/target_time_field.dart';

void main() {
  Future<List<Duration?>> pump(WidgetTester tester, Duration initial) async {
    final changes = <Duration?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TargetTimeField(value: initial, onChanged: changes.add),
        ),
      ),
    );
    return changes;
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('shows minutes and seconds', (tester) async {
    await pump(tester, const Duration(minutes: 1, seconds: 50));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
  });

  testWidgets('typing decimal seconds updates the time', (tester) async {
    final changes = await pump(tester, const Duration(minutes: 1, seconds: 50));
    await tester.enterText(field('sec'), '48.5');
    expect(changes.last, const Duration(milliseconds: 108500));
    await tester.enterText(field('min'), '0');
    expect(changes.last, const Duration(milliseconds: 48500));
  });

  testWidgets('comma works as a decimal point', (tester) async {
    final changes = await pump(tester, const Duration(seconds: 22));
    await tester.enterText(field('sec'), '21,5');
    expect(changes.last, const Duration(milliseconds: 21500));
  });

  testWidgets('plus and minus nudge by one second', (tester) async {
    final changes = await pump(tester, const Duration(seconds: 59));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(changes.last, const Duration(minutes: 1));
    expect(find.text('00'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove));
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(changes.last, const Duration(seconds: 58));
  });

  testWidgets('buttons follow the focused box', (tester) async {
    final changes = await pump(tester, const Duration(minutes: 1, seconds: 50));
    await tester.tap(field('min'));
    await tester.pump();
    expect(find.text('− / + adjust minutes'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(changes.last, const Duration(minutes: 2, seconds: 50));
    await tester.tap(field('sec'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(changes.last, const Duration(minutes: 2, seconds: 49));
  });

  testWidgets('zero is invalid', (tester) async {
    final changes = await pump(tester, const Duration(seconds: 22));
    await tester.enterText(field('min'), '0');
    await tester.enterText(field('sec'), '0');
    await tester.pump();
    expect(changes.last, isNull);
    expect(find.text('Enter a target time'), findsOneWidget);
  });
}
