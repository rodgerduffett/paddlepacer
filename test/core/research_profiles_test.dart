import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/research_profiles.dart';
import 'package:pacemaker/core/section_profile.dart';

void main() {
  for (final d in [500.0, 1000.0]) {
    test('${d.round()}m study profile: standing start, early peak, fade', () {
      final p = ResearchProfiles.forDistance(d).single;
      expect(p.distanceM, d);
      final s = SectionProfile.fromPaceProfile(
        p,
        SectionProfile.boundariesFor(d),
      );
      final v = s.speeds;
      expect(v.first, lessThan(0.7)); // standing start
      final peak = v.indexOf(v.reduce((a, b) => a > b ? a : b));
      expect(peak, 3); // the 50-100m section
      expect(v[peak], greaterThan(1.1));
      expect(v.last, lessThan(1)); // fades below average
      // Monotone in time.
      var prev = 0.0;
      for (var k = 1; k <= 1000; k++) {
        final t = p.timeFractionAt(k / 1000);
        expect(t, greaterThan(prev));
        prev = t;
      }
    });
  }

  test('1000m study profile shows the kick in the last quarter', () {
    final p = ResearchProfiles.forDistance(1000).single;
    final v = SectionProfile.fromPaceProfile(
      p,
      SectionProfile.boundariesFor(1000),
    ).speeds;
    // Sections: ... 500-750, 750-875 (kick), 875-1000.
    expect(v[7], greaterThan(v[6]));
    expect(v[7], greaterThan(v[8]));
  });

  test('no study profile for other events', () {
    expect(ResearchProfiles.forDistance(100), isEmpty);
    expect(ResearchProfiles.forDistance(200), isEmpty);
  });
}
