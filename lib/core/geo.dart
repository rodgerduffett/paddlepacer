import 'dart:math' as math;

/// Mean Earth radius in metres (IUGG).
const double earthRadiusM = 6371008.8;

/// A geographic position in decimal degrees.
class LatLng {
  final double lat;
  final double lon;

  const LatLng(this.lat, this.lon);

  @override
  String toString() => 'LatLng($lat, $lon)';

  @override
  bool operator ==(Object other) =>
      other is LatLng && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);
}

/// A single position report from the GPS.
class GpsFix {
  final DateTime time;
  final LatLng position;

  /// Horizontal accuracy (1-sigma radius) in metres, if reported.
  final double? accuracyM;

  /// Ground speed in m/s measured by the GPS chip (from the Doppler shift
  /// of the satellite signals), if reported. Much more accurate than
  /// differencing positions.
  final double? speedMps;

  /// 1-sigma accuracy of [speedMps], if reported.
  final double? speedAccuracyMps;

  const GpsFix(
    this.time,
    this.position, {
    this.accuracyM,
    this.speedMps,
    this.speedAccuracyMps,
  });
}

/// Great-circle distance between two positions in metres.
double haversineM(LatLng a, LatLng b) {
  final lat1 = _rad(a.lat);
  final lat2 = _rad(b.lat);
  final dLat = lat2 - lat1;
  final dLon = _rad(b.lon - a.lon);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadiusM * math.asin(math.min(1.0, math.sqrt(h)));
}

/// A point in a local flat (east, north) frame, in metres.
class LocalPoint {
  final double x; // east
  final double y; // north

  const LocalPoint(this.x, this.y);

  LocalPoint operator -(LocalPoint o) => LocalPoint(x - o.x, y - o.y);
  LocalPoint operator +(LocalPoint o) => LocalPoint(x + o.x, y + o.y);
  LocalPoint operator *(double k) => LocalPoint(x * k, y * k);

  double dot(LocalPoint o) => x * o.x + y * o.y;
  double get length => math.sqrt(x * x + y * y);

  @override
  String toString() => 'LocalPoint($x, $y)';
}

/// Equirectangular projection around [origin]. Accurate to well under a
/// metre over the few kilometres a paddling course spans.
class LocalFrame {
  final LatLng origin;
  final double _cosLat;

  LocalFrame(this.origin) : _cosLat = math.cos(_rad(origin.lat));

  LocalPoint toLocal(LatLng p) => LocalPoint(
    _rad(p.lon - origin.lon) * _cosLat * earthRadiusM,
    _rad(p.lat - origin.lat) * earthRadiusM,
  );

  LatLng toLatLng(LocalPoint p) => LatLng(
    origin.lat + _deg(p.y / earthRadiusM),
    origin.lon + _deg(p.x / (earthRadiusM * _cosLat)),
  );
}

/// Mean of a set of positions, e.g. fixes taken while sitting on the start
/// line during the countdown, to reduce start-point error.
LatLng meanPosition(Iterable<LatLng> points) {
  var n = 0;
  var lat = 0.0;
  var lon = 0.0;
  for (final p in points) {
    lat += p.lat;
    lon += p.lon;
    n++;
  }
  if (n == 0) throw ArgumentError('meanPosition needs at least one point');
  return LatLng(lat / n, lon / n);
}

double _rad(double deg) => deg * math.pi / 180.0;
double _deg(double rad) => rad * 180.0 / math.pi;
