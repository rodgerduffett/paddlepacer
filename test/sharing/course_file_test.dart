import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/geo.dart';
import 'package:pacemaker/core/saved_course.dart';
import 'package:pacemaker/profiles/profile_store.dart';
import 'package:pacemaker/sharing/course_file.dart';
import 'package:pacemaker/sharing/profile_file.dart';

void main() {
  const mark = LatLng(-34.4363, 19.4462);
  final frame = LocalFrame(mark);
  final course = SavedCourse(
    name: 'River 5 km',
    eventM: 5000,
    created: DateTime.utc(2026, 11, 20),
    points: [
      mark,
      frame.toLatLng(const LocalPoint(0, 2500)),
      frame.toLatLng(const LocalPoint(6, 2500)),
      mark,
    ],
  );

  test('round-trips through the file format', () {
    final text = jsonEncode(CourseFile.encode(course, from: 'Coach Sam'));
    final back = CourseFile.decode(text)!;
    expect(back.from, 'Coach Sam');
    expect(back.course.name, 'River 5 km');
    expect(back.course.eventM, 5000);
    expect(back.course.points, hasLength(4));
    expect(back.course.lengthM, closeTo(course.lengthM, 0.01));
    expect(haversineM(back.course.points[1], course.points[1]), lessThan(0.01));
  });

  test('sender is optional', () {
    final back = CourseFile.decode(jsonEncode(CourseFile.encode(course)))!;
    expect(back.from, isNull);
  });

  test('is not mistaken for a profile, nor a profile for it', () {
    final text = jsonEncode(CourseFile.encode(course));
    expect(ProfileFile.decode(text), isNull);
    final profile = jsonEncode(
      ProfileFile.encode(ProfileStore.builtInsFor(500).first),
    );
    expect(CourseFile.decode(profile), isNull);
  });

  test('rejects broken or unusable courses', () {
    Map<String, Object?> j() => CourseFile.encode(course);
    String withValue(String k, Object? v) => jsonEncode(j()..[k] = v);
    expect(CourseFile.decode('not json'), isNull);
    expect(CourseFile.decode(withValue('eventM', 500)), isNull); // sprint
    expect(
      CourseFile.decode(
        withValue('points', [
          [0, 0],
          [0, 0],
        ]),
      ),
      isNull,
    );
    expect(
      CourseFile.decode(
        withValue('points', [
          [mark.lat, mark.lon],
          [95.0, 0.0],
          [mark.lat, mark.lon],
        ]),
      ),
      isNull,
    );
    // Doesn't return to its mark.
    final open = [
      for (final p in course.points.take(3)) [p.lat, p.lon],
    ];
    expect(CourseFile.decode(withValue('points', open)), isNull);
  });

  test('missing name gets a default', () {
    final back = CourseFile.decode(without(CourseFile.encode(course), 'name'))!;
    expect(back.course.name, '5 km course');
  });

  test('caption says what it is', () {
    expect(
      CourseFile.caption(course, from: 'Coach Sam'),
      contains('Course from Coach Sam: River 5 km (5 km'),
    );
  });
}

String without(Map<String, Object?> j, String remove) =>
    jsonEncode(Map.of(j)..remove(remove));
