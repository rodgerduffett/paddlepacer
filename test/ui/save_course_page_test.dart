import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/saved_course.dart';
import 'package:pacemaker/courses/course_store.dart';
import 'package:pacemaker/ui/save_course_page.dart';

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

  CourseDraft outAndBack({double back = -30}) {
    final legs = [
      const LocalPoint(0, 0),
      const LocalPoint(0, 2500),
      const LocalPoint(6, 2500),
      LocalPoint(6, back),
    ];
    final track = <(Duration, LatLng)>[];
    var t = 0;
    for (var i = 1; i < legs.length; i++) {
      final a = legs[i - 1], b = legs[i];
      final len = (b - a).length;
      for (var d = 0.0; d < len; d += 4) {
        track.add((
          Duration(seconds: t++),
          frame.toLatLng(a + (b - a) * (d / len)),
        ));
      }
    }
    return CourseDraft.fromRun(mark: mark, track: track, eventM: 5000);
  }

  Future<void> show(WidgetTester tester, CourseDraft draft) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SaveCoursePage(draft: draft, eventM: 5000, store: store),
      ),
    );
  }

  testWidgets('reviews and saves a course', (tester) async {
    await show(tester, outAndBack());
    expect(find.textContaining('Measures 5.0'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'River 5 km');
    await tester.pump();
    await tester.ensureVisible(find.text('Save course'));
    await tester.tap(find.text('Save course'));
    // The save is real file I/O: let it run.
    List<SavedCourse>? saved;
    for (var i = 0; i < 50 && (saved?.isEmpty ?? true); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      saved = await tester.runAsync(() => store.forEvent(5000));
    }
    expect(tester.takeException(), isNull);

    expect(saved!.single.name, 'River 5 km');
    expect(saved.single.eventM, 5000);
    expect(await tester.runAsync(() => store.forEvent(10000)), isEmpty);
  });

  testWidgets("explains why a run can't be a course", (tester) async {
    // Stopped 300 m short of the mark.
    await show(tester, outAndBack(back: 300));
    expect(find.textContaining("didn't come back"), findsOneWidget);
    expect(find.text('Save course'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('store replaces by name and deletes', () async {
    final c = outAndBack();
    SavedCourse named(String n) => SavedCourse(
      name: n,
      eventM: 5000,
      points: c.points!,
      created: DateTime(2026, 11, 26),
    );
    await store.save(named('B'));
    await store.save(named('A'));
    await store.save(named('A'));
    expect((await store.forEvent(5000)).map((c) => c.name), ['A', 'B']);
    await store.delete('A', 5000);
    expect((await store.forEvent(5000)).map((c) => c.name), ['B']);
  });
}
