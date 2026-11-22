import 'dart:math' as math;

import 'profile.dart';

/// A pace profile described as relative speeds over sections of the race:
/// the form the profile editor works in.
///
/// Each section's speed is relative to the race average (1.0 = average,
/// 1.1 = 10% faster). Changing one section and converting back to a
/// [PaceProfile] keeps the total at the target time, so the other sections
/// slow down or speed up slightly to compensate.
class SectionProfile {
  /// Default section boundaries as fractions of the race distance: start,
  /// pick-up, three middle sections, finish.
  static const defaultBoundaries = [0.0, 0.1, 0.2, 0.4, 0.6, 0.8, 1.0];

  /// Fine start sections at these distances (metres): acceleration off a
  /// standing start happens over roughly the same distance whatever the
  /// race length.
  static const startBoundariesM = [10.0, 25.0, 50.0, 100.0];

  /// Section boundaries (as fractions) for a race of [distanceM]: fine at
  /// the start, then two or three long sections to the finish, where speed
  /// changes slowly. E.g. 500m → 0 | 10 | 25 | 50 | 100 | 225 | 375 | 500.
  ///
  /// From 1000m up, the rest is split at 25/50/75/87.5% instead, to show
  /// the fade from the early peak and the small kick in the last quarter
  /// (1000m → … 100 | 250 | 500 | 750 | 875 | 1000).
  static List<double> boundariesFor(double distanceM) {
    final start = [
      for (final b in startBoundariesM)
        if (b < 0.6 * distanceM) b,
    ];
    if (distanceM >= 1000) {
      final metres = [
        0.0,
        ...start,
        for (final f in const [0.25, 0.5, 0.75, 0.875]) f * distanceM,
        distanceM,
      ];
      return [for (final m in metres) m / distanceM];
    }
    final from = start.isEmpty ? 0.0 : start.last;
    final rest = distanceM <= 200 ? 2 : 3;
    final metres = [0.0, ...start];
    for (var k = 1; k < rest; k++) {
      // Round to a tidy 25m where that keeps sections in order.
      final raw = from + (distanceM - from) * k / rest;
      final tidy = (raw / 25).round() * 25.0;
      metres.add(tidy > metres.last && tidy < distanceM ? tidy : raw);
    }
    metres.add(distanceM);
    return [for (final m in metres) m / distanceM];
  }

  /// A generic standing-start sprint shape for [distanceM]: about half
  /// speed over the first 10m, peaking around 50–100m, then a gentle
  /// decline to the finish. Placeholder until real club split data exists.
  factory SectionProfile.genericSprint(double distanceM) {
    final b = boundariesFor(distanceM);
    final speeds = <double>[];
    for (var i = 0; i < b.length - 1; i++) {
      final mid = (b[i] + b[i + 1]) / 2 * distanceM;
      speeds.add(switch (mid) {
        < 10 => 0.55,
        < 25 => 0.88,
        < 50 => 1.03,
        _ => 1.06 - 0.10 * (mid - 50) / math.max(1, distanceM - 50),
      });
    }
    return SectionProfile(b, speeds);
  }

  /// Section boundaries, 0 to 1, strictly increasing.
  final List<double> boundaries;

  /// Relative speed of each section (normalised so the race average is 1).
  final List<double> speeds;

  SectionProfile._(this.boundaries, this.speeds);

  factory SectionProfile(List<double> boundaries, List<double> speeds) {
    if (boundaries.length < 2 ||
        boundaries.first != 0 ||
        boundaries.last != 1) {
      throw ArgumentError('Boundaries must run from 0 to 1');
    }
    for (var i = 1; i < boundaries.length; i++) {
      if (boundaries[i] <= boundaries[i - 1]) {
        throw ArgumentError('Boundaries must strictly increase');
      }
    }
    if (speeds.length != boundaries.length - 1) {
      throw ArgumentError('Need one speed per section');
    }
    if (speeds.any((s) => !(s > 0))) {
      throw ArgumentError('Speeds must be positive');
    }
    // Normalise: total time fraction sum(width / speed) must be 1.
    var total = 0.0;
    for (var i = 0; i < speeds.length; i++) {
      total += (boundaries[i + 1] - boundaries[i]) / speeds[i];
    }
    return SectionProfile._(
      List.unmodifiable(boundaries),
      List.unmodifiable([for (final s in speeds) s * total]),
    );
  }

  /// Even pace throughout.
  factory SectionProfile.even([List<double> boundaries = defaultBoundaries]) =>
      SectionProfile(boundaries, List.filled(boundaries.length - 1, 1.0));

  /// Samples any [PaceProfile] at [boundaries]: each section's speed is its
  /// distance fraction over its time fraction.
  factory SectionProfile.fromPaceProfile(
    PaceProfile profile, [
    List<double> boundaries = defaultBoundaries,
  ]) {
    final speeds = <double>[];
    for (var i = 0; i < boundaries.length - 1; i++) {
      final dd = boundaries[i + 1] - boundaries[i];
      final dt =
          profile.timeFractionAt(boundaries[i + 1]) -
          profile.timeFractionAt(boundaries[i]);
      speeds.add(dd / dt);
    }
    return SectionProfile(boundaries, speeds);
  }

  /// Builds a profile from a published velocity curve: [points] are
  /// (distance m, relative speed) pairs, joined by straight lines and held
  /// flat beyond their ends. The first 50m use the standing-start shape of
  /// [genericSprint] (studies' first 50m figures are not usable: see
  /// research_profiles.dart). Each section's speed is its time-weighted
  /// (harmonic) mean over the curve, so section times match the curve.
  factory SectionProfile.fromVelocityCurve(
    double distanceM,
    List<(double, double)> points,
  ) {
    final b = boundariesFor(distanceM);
    final generic = SectionProfile.genericSprint(distanceM);
    double v(double d) {
      if (d <= points.first.$1) return points.first.$2;
      for (var i = 1; i < points.length; i++) {
        final (d1, v1) = points[i];
        if (d <= d1) {
          final (d0, v0) = points[i - 1];
          return v0 + (v1 - v0) * (d - d0) / (d1 - d0);
        }
      }
      return points.last.$2;
    }

    // Start sections keep the generic shape, rescaled so that the 25-50m
    // section joins the curve's peak region smoothly.
    final peak = v(points.first.$1);
    final speeds = <double>[];
    for (var i = 0; i < b.length - 1; i++) {
      final a = b[i] * distanceM, c = b[i + 1] * distanceM;
      if (c <= 50) {
        speeds.add(generic.speeds[i] / generic.speeds[2] * peak * 0.95);
        continue;
      }
      const steps = 400;
      var time = 0.0;
      for (var k = 0; k < steps; k++) {
        time += (c - a) / steps / v(a + (c - a) * (k + 0.5) / steps);
      }
      speeds.add((c - a) / time);
    }
    return SectionProfile(b, speeds);
  }

  int get length => speeds.length;

  /// Copy with section [index] set to relative speed [speed] (before
  /// re-normalisation, so the result's value will differ slightly).
  SectionProfile withSpeed(int index, double speed) {
    final s = [...speeds];
    s[index] = speed;
    return SectionProfile(boundaries, s);
  }

  /// Fraction of total time spent in each section.
  List<double> get timeFractions => [
    for (var i = 0; i < length; i++)
      (boundaries[i + 1] - boundaries[i]) / speeds[i],
  ];

  /// Converts to a [PaceProfile] whose key points are the interior section
  /// boundaries.
  PaceProfile toPaceProfile(String name, {double? distanceM}) {
    final points = <ProfilePoint>[];
    var t = 0.0;
    final tf = timeFractions;
    for (var i = 0; i < length - 1; i++) {
      t += tf[i];
      points.add(ProfilePoint(boundaries[i + 1], t));
    }
    return PaceProfile(name, points, distanceM: distanceM);
  }
}
