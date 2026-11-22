import 'profile.dart';
import 'section_profile.dart';

/// Pace profiles from published mean pacing curves.
///
/// Source: "Mean Pacing Profile" figures (Fig 1 Women's K1 500m, Fig 2
/// Men's K1 1000m) of the sprint kayak pacing study at
/// https://pmc.ncbi.nlm.nih.gov/articles/PMC12221036/ — domestic and
/// international races 2010–2023, 10 Hz GPS, velocity per 50m split,
/// normalised by each race's average velocity.
///
/// Values were read off the figures by eye (±0.01–0.02). The study's first
/// 50m value (~0.38) would mean ~30 s for the first 50m, so it is not used;
/// the curve starts at its peak and the standing start uses the app's
/// generic shape instead.
class ResearchProfiles {
  static const womensK1_500Name = "Women's K1 500 (study mean)";
  static const mensK1_1000Name = "Men's K1 1000 (study mean)";

  static const _womensK1_500 = [
    (83.0, 1.14),
    (125.0, 1.13),
    (167.0, 1.065),
    (208.0, 1.03),
    (250.0, 1.00),
    (292.0, 0.98),
    (333.0, 0.975),
    (375.0, 0.965),
    (417.0, 0.955),
    (458.0, 0.94),
    (500.0, 0.935),
  ];

  static const _mensK1_1000 = [
    (90.0, 1.175),
    (135.0, 1.165),
    (180.0, 1.10),
    (225.0, 1.065),
    (270.0, 1.035),
    (315.0, 1.02),
    (360.0, 1.00),
    (405.0, 0.985),
    (450.0, 0.98),
    (500.0, 0.97),
    (545.0, 0.978),
    (590.0, 0.97),
    (635.0, 0.968),
    (680.0, 0.966),
    (725.0, 0.965),
    (770.0, 0.968),
    (815.0, 0.98),
    (860.0, 0.98),
    (905.0, 0.978),
    (950.0, 0.96),
    (1000.0, 0.955),
  ];

  static const names = {womensK1_500Name, mensK1_1000Name};

  /// Research profiles for an event of [distanceM] (empty if none).
  static List<PaceProfile> forDistance(double distanceM) => [
    if (distanceM == 500)
      SectionProfile.fromVelocityCurve(
        500,
        _womensK1_500,
      ).toPaceProfile(womensK1_500Name, distanceM: 500),
    if (distanceM == 1000)
      SectionProfile.fromVelocityCurve(
        1000,
        _mensK1_1000,
      ).toPaceProfile(mensK1_1000Name, distanceM: 1000),
  ];
}
