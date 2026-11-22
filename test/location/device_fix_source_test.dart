import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pacemaker/location/device_fix_source.dart';

Position pos(
        {double speed = 4.2,
        double speedAccuracy = 0.3,
        double accuracy = 3.5}) =>
    Position(
      latitude: 49.25,
      longitude: -123.1,
      timestamp: DateTime.utc(2026, 11, 22, 10),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: speed,
      speedAccuracy: speedAccuracy,
    );

void main() {
  test('converts position with speed', () {
    final f = fixFromPosition(pos());
    expect(f.position.lat, 49.25);
    expect(f.accuracyM, 3.5);
    expect(f.speedMps, 4.2);
    expect(f.speedAccuracyMps, 0.3);
  });

  test('ignores speed without a reported accuracy', () {
    final f = fixFromPosition(pos(speed: 0, speedAccuracy: 0));
    expect(f.speedMps, isNull);
    expect(f.speedAccuracyMps, isNull);
  });

  test('applies clock correction', () {
    final f =
        fixFromPosition(pos(), clockCorrection: const Duration(seconds: 3));
    expect(f.time, DateTime.utc(2026, 11, 22, 10, 0, 3));
  });
}
