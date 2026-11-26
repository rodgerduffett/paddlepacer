import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../core/geo.dart';
import 'device_fix_source.dart';

enum GpsStatus {
  checking,
  unsupported,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  searching,
  ready,
}

/// Watches the GPS on the setup screen so the athlete can see it has a good
/// fix before starting. Also takes care of asking for location permission.
class GpsMonitor extends ChangeNotifier {
  /// Accuracy (metres) at or below which the GPS counts as ready to race.
  final double readyAccuracyM;

  GpsMonitor({this.readyAccuracyM = 10});

  GpsStatus _status = GpsStatus.checking;
  double? _accuracyM;
  StreamSubscription<Position>? _sub;
  bool _disposed = false;

  GpsStatus get status => _status;
  double? get accuracyM => _accuracyM;
  bool get hasFix => _accuracyM != null;

  /// Latest position (null until the first fix).
  LatLng? get position => _position;
  LatLng? _position;

  static bool get platformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Checks services and permission (asking if needed) and starts watching.
  Future<void> start() async {
    if (!platformSupported) return _set(GpsStatus.unsupported);
    _set(GpsStatus.checking);

    if (!await Geolocator.isLocationServiceEnabled()) {
      return _set(GpsStatus.serviceDisabled);
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      return _set(GpsStatus.permissionDeniedForever);
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.unableToDetermine) {
      return _set(GpsStatus.permissionDenied);
    }

    await _askNotificationsOnce();

    _set(GpsStatus.searching);
    await _sub?.cancel();
    _sub =
        Geolocator.getPositionStream(
          locationSettings: raceLocationSettings(foreground: false),
        ).listen((p) {
          _accuracyM = p.accuracy;
          _position = LatLng(p.latitude, p.longitude);
          _set(
            p.accuracy <= readyAccuracyM
                ? GpsStatus.ready
                : GpsStatus.searching,
          );
        }, onError: (Object _) => _set(GpsStatus.serviceDisabled));
  }

  static bool _askedNotifications = false;

  /// On Android 13+ the "race in progress" notification is hidden unless the
  /// app may post notifications. Tracking works either way, so ask once per
  /// app run, right after location, and never insist.
  Future<void> _askNotificationsOnce() async {
    if (_askedNotifications ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _askedNotifications = true;
    try {
      final status = await ph.Permission.notification.status;
      if (status.isDenied) await ph.Permission.notification.request();
    } catch (_) {
      // Not fatal: the race runs without the notification showing.
    }
  }

  /// Stops watching (e.g. before the race takes over the GPS).
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  /// Opens the system settings relevant to the current problem.
  Future<void> openSettings() async {
    if (_status == GpsStatus.serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  void _set(GpsStatus s) {
    if (_disposed) return;
    _status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
