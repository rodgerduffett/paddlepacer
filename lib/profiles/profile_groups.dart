import '../core/championship_profiles.dart';
import '../core/profile.dart';
import '../core/research_profiles.dart';
import 'profile_store.dart';

/// Groups for the profile picker, in the order they are shown.
enum ProfileGroup {
  mine('My profiles'),
  generic('Generic'),
  raceTargets('Race targets'),
  coachPlans('Coach plans'),
  challenges('Challenges');

  final String label;
  const ProfileGroup(this.label);

  /// Where [p] belongs. Worked out from what is already known about it;
  /// only a stored category (e.g. a profile made from race splits) needs
  /// saving. Anything else the athlete saved is theirs.
  static ProfileGroup of(PaceProfile p) {
    final n = p.name;
    if (n == ProfileStore.genericSprintName ||
        n == ProfileStore.evenPaceName ||
        ResearchProfiles.names.contains(n)) {
      return generic;
    }
    if (ChampionshipProfiles.names.contains(n)) return raceTargets;
    if (p.kind == PaceProfile.kindPlan) return coachPlans;
    if (p.kind == PaceProfile.kindChallenge) return challenges;
    if (p.category == PaceProfile.categoryRaceTarget) return raceTargets;
    return mine;
  }

  /// The category to write when [p] leaves this phone in a shared file,
  /// where a built-in's derived group would otherwise be lost (the copy is
  /// renamed). Null if there's nothing to say.
  static String? categoryToShare(PaceProfile p) =>
      p.category ??
      (ChampionshipProfiles.names.contains(p.name)
          ? PaceProfile.categoryRaceTarget
          : null);

  /// [profiles] grouped, in group order, keeping their order within each
  /// group. Empty groups are left out.
  static List<(ProfileGroup, List<PaceProfile>)> group(
    List<PaceProfile> profiles,
  ) => [
    for (final g in values)
      if (profiles.where((p) => of(p) == g).toList() case final ps
          when ps.isNotEmpty)
        (g, ps),
  ];
}
