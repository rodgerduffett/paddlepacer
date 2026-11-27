import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/saved_course.dart';
import 'package:pacemaker/courses/course_store.dart';
import 'package:pacemaker/sharing/course_file.dart';
import 'package:pacemaker/ui/import_course_page.dart';

void main() {
  const mark = LatLng(-34.4363, 19.4462);
  final frame = LocalFrame(mark);
  late Directory dir;
  late CourseStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('courses');
    store = CourseStore(directory: () async => dir);
  });
  tearDown(() => dir.delete(recursive: true));

  SavedCourse course(String name) => SavedCourse(
    name: name,
    eventM: 5000,
    created: DateTime.utc(2026, 11, 20),
    points: [
      mark,
      frame.toLatLng(const LocalPoint(0, 2500)),
      frame.toLatLng(const LocalPoint(6, 2500)),
      mark,
    ],
  );

  Future<ImportCourseResult?> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ImportCourseResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ImportCoursePage(
                    shared: SharedCourse(course('River 5 km'), from: 'Sam'),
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
    return result;
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 50 && !done(); i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  testWidgets('shows the sender and saves the course to use now', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('From Sam'), findsOneWidget);
    expect(find.textContaining('For 5 km'), findsOneWidget);
    await tester.tap(find.text('Save and use'));
    await waitFor(tester, () => find.text('open').evaluate().isNotEmpty);
    final saved = (await tester.runAsync(() => store.forEvent(5000)))!;
    expect(saved.single.name, 'River 5 km');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('warns when it would replace a course of the same name', (
    tester,
  ) async {
    await tester.runAsync(() => store.save(course('River 5 km')));
    await show(tester);
    await waitFor(
      tester,
      () => find.textContaining('Replaces').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Replaces your 5 km course'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sam\'s river');
    await tester.pump();
    expect(find.textContaining('Replaces'), findsNothing);
  });
}
