import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../core/geo.dart';
import 'fix_source.dart';

/// Location settings for racing: raw GNSS at 1 Hz with no distance filter.
///
/// On Android this runs as a foreground service with a wake lock, so fixes
/// (and the Dart code that plays the tones) keep going with the screen off
/// and the phone in a dry bag. It uses the platform LocationManager GPS
/// provider rather than the fused provider, which smooths and delays fixes.
LocationSettings raceLocationSettings({bool foreground = true}) {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
      forceLocationManager: true,
      foregroundNotificationConfig: foreground
          ? const ForegroundNotificationConfig(
              notificationTitle: 'PaddlePacer race in progress',
              notificationText: 'Tracking your pace with GPS',
              notificationChannelName: 'Race tracking',
              // Small white status-bar icon (res/drawable-*/ic_stat_pacemaker).
              notificationIcon: AndroidResource(
                name: 'ic_stat_pacemaker',
                defType: 'drawable',
              ),
              enableWakeLock: true,
              setOngoing: true,
            )
          : null,
    );
  }
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return AppleSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      activityType: ActivityType.fitness,
      pauseLocationUpdatesAutomatically: false,
      showBackgroundLocationIndicator: true,
      allowBackgroundLocationUpdates: foreground,
    );
  }
  return const LocationSettings(
    accuracy: LocationAccuracy.best,
    distanceFilter: 0,
  );
}

/// Converts a platform position to a [GpsFix].
///
/// Speed is only used when the platform also reports its accuracy: some
/// devices report 0 when they have no speed at all, which would look like
/// the boat had stopped.
GpsFix fixFromPosition(Position p, {Duration clockCorrection = Duration.zero}) {
  final hasSpeed = p.speedAccuracy > 0 && p.speed >= 0;
  return GpsFix(
    p.timestamp.add(clockCorrection),
    LatLng(p.latitude, p.longitude),
    accuracyM: p.accuracy > 0 ? p.accuracy : null,
    speedMps: hasSpeed ? p.speed : null,
    speedAccuracyMps: hasSpeed ? p.speedAccuracy : null,
  );
}

/// The phone's GPS.
///
/// Fix times come from the satellites, but the race clock (countdown and
/// start beep) is the phone's own clock. Normally these agree to well under
/// a second; if the phone's clock is noticeably off, the first few fixes
/// are used to measure the difference and correct for it.
class DeviceFixSource extends FixSource {
  static const _skewThreshold = Duration(milliseconds: 1500);
  static const _skewSamples = 5;

  StreamController<GpsFix>? _controller;
  StreamSubscription<Position>? _sub;
  final List<Duration> _offsets = [];
  Duration _correction = Duration.zero;

  /// Difference between phone and satellite clocks applied to fix times.
  Duration get clockCorrection => _correction;

  @override
  Stream<GpsFix> start() {
    final controller = StreamController<GpsFix>();
    _controller = controller;
    _sub =
        Geolocator.getPositionStream(
          locationSettings: raceLocationSettings(),
        ).listen((p) {
          _measureSkew(p);
          controller.add(fixFromPosition(p, clockCorrection: _correction));
        }, onError: controller.addError);
    return controller.stream;
  }

  void _measureSkew(Position p) {
    if (_offsets.length >= _skewSamples) return;
    _offsets.add(DateTime.now().difference(p.timestamp));
    if (_offsets.length == _skewSamples) {
      final sorted = [..._offsets]..sort();
      final median = sorted[_skewSamples ~/ 2];
      if (median.abs() > _skewThreshold) _correction = median;
    }
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    await _controller?.close();
    _controller = null;
  }
}
