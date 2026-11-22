import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/ui/format.dart';

void main() {
  test('formatRaceTime', () {
    expect(formatRaceTime(const Duration(seconds: 90)), '1:30.0');
    expect(formatRaceTime(const Duration(milliseconds: 18180)), '0:18.2');
    expect(formatRaceTime(const Duration(milliseconds: 59960)), '1:00.0');
  });

  test('formatDelta', () {
    expect(formatDelta(const Duration(milliseconds: 1240)), '+1.2s');
    expect(formatDelta(const Duration(milliseconds: -400)), '-0.4s');
    expect(formatDelta(const Duration(milliseconds: -40)), '0.0s');
    expect(formatDelta(const Duration(milliseconds: 49)), '0.0s');
  });

  test('parseRaceTime', () {
    expect(parseRaceTime('1:30'), const Duration(seconds: 90));
    expect(parseRaceTime(' 1:50.5 '), const Duration(milliseconds: 110500));
    expect(parseRaceTime('95'), const Duration(seconds: 95));
    expect(parseRaceTime('1:75'), isNull);
    expect(parseRaceTime('abc'), isNull);
    expect(parseRaceTime('0'), isNull);
  });
}
