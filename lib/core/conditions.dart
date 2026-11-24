/// Rough on-the-water conditions for a set, to help judge performance
/// afterwards (a headwind leg is slower than a tailwind one; shallow water
/// under about 1.5 m slows the boat). Deliberately coarse: it's subjective.
enum WindStrength {
  still('Still'),
  gentle('Gentle'),
  medium('Medium'),
  strong('Strong');

  final String label;
  const WindStrength(this.label);
}

enum WaterDepth {
  shallow('Shallow'),
  deep('Deep');

  final String label;
  const WaterDepth(this.label);
}

/// Where the wind is relative to the boat's direction of travel.
enum WindEffect {
  headwind('headwind'),
  tailwind('tailwind'),
  crosswind('crosswind');

  final String label;
  const WindEffect(this.label);
}

class Conditions {
  /// Direction the wind blows FROM, degrees clockwise from north, in steps
  /// of 45 (0 = from the north). Null if not set or still.
  final int? windFromDeg;
  final WindStrength? wind;
  final WaterDepth? depth;

  const Conditions({this.windFromDeg, this.wind, this.depth});

  static const compass = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  bool get isEmpty => windFromDeg == null && wind == null && depth == null;

  /// E.g. "NW", or null.
  String? get windFromName =>
      windFromDeg == null ? null : compass[(windFromDeg! ~/ 45) % 8];

  /// The wind matters only when set and not still.
  bool get hasWind =>
      windFromDeg != null && wind != null && wind != WindStrength.still;

  /// Head/tail/crosswind for a boat travelling on [headingDeg].
  WindEffect? effectFor(double? headingDeg) {
    if (!hasWind || headingDeg == null) return null;
    // Angle between where the wind comes from and where the boat points:
    // 0 = straight into it (headwind), 180 = straight behind (tailwind).
    var diff = (windFromDeg! - headingDeg).abs() % 360;
    if (diff > 180) diff = 360 - diff;
    if (diff <= 60) return WindEffect.headwind;
    if (diff >= 120) return WindEffect.tailwind;
    return WindEffect.crosswind;
  }

  /// Short description, e.g. "Medium wind from NW · deep water".
  String describe() {
    final parts = <String>[
      if (wind == WindStrength.still)
        'Still'
      else if (wind != null)
        '${wind!.label} wind${windFromName != null ? ' from $windFromName' : ''}',
      if (depth != null) '${depth!.label.toLowerCase()} water',
    ];
    return parts.join(' · ');
  }

  Map<String, Object?> toJson() => {
    'windFromDeg': windFromDeg,
    'wind': wind?.name,
    'depth': depth?.name,
  };

  static Conditions? fromJson(Object? j) {
    if (j is! Map) return null;
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    final c = Conditions(
      windFromDeg: (j['windFromDeg'] as num?)?.toInt(),
      wind: byName(WindStrength.values, j['wind']),
      depth: byName(WaterDepth.values, j['depth']),
    );
    return c.isEmpty ? null : c;
  }

  /// Part of the set signature: different conditions, different set.
  String get signature =>
      '${windFromDeg ?? '-'}/${wind?.name ?? '-'}/${depth?.name ?? '-'}';

  Conditions copyWith({
    int? windFromDeg,
    bool clearWindFrom = false,
    WindStrength? wind,
    WaterDepth? depth,
  }) => Conditions(
    windFromDeg: clearWindFrom ? null : windFromDeg ?? this.windFromDeg,
    wind: wind ?? this.wind,
    depth: depth ?? this.depth,
  );
}
