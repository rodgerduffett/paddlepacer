import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/championship_profiles.dart';
import '../core/profile.dart';
import '../core/research_profiles.dart';
import '../core/section_profile.dart';

/// Stores the athlete's named pace profiles as JSON on the phone, alongside
/// the built-in ones (which cannot be overwritten or deleted).
class ProfileStore {
  /// Directory to store in; defaults to the app documents directory.
  final Future<Directory> Function() _dir;

  ProfileStore({Future<Directory> Function()? directory})
    : _dir = directory ?? getApplicationDocumentsDirectory;

  static const genericSprintName = 'Generic sprint';
  static const evenPaceName = 'Even pace';

  /// Built-in profiles for an event of [distanceM]. The generic sprint is
  /// built for the distance, since the start shape is in metres.
  static List<PaceProfile> builtInsFor(double distanceM) => [
    SectionProfile.genericSprint(
      distanceM,
    ).toPaceProfile(genericSprintName, distanceM: distanceM),
    ...ResearchProfiles.forDistance(distanceM),
    PaceProfile.even(),
    ...ChampionshipProfiles.forDistance(distanceM),
  ];

  static bool isBuiltIn(String name) =>
      name == genericSprintName ||
      name == evenPaceName ||
      ResearchProfiles.names.contains(name) ||
      ChampionshipProfiles.names.contains(name);

  Future<File> _file() async => File('${(await _dir()).path}/profiles.json');

  /// Profiles usable for an event of [distanceM]: built-ins first, then
  /// saved profiles made for that distance (or for any distance), by name.
  Future<List<PaceProfile>> loadFor(double distanceM) async => [
    ...builtInsFor(distanceM),
    for (final p in await _loadSaved())
      if (p.distanceM == null || p.distanceM == distanceM) p,
  ];

  Future<List<PaceProfile>> _loadSaved() async {
    final f = await _file();
    if (!await f.exists()) return [];
    try {
      final list = jsonDecode(await f.readAsString()) as List<dynamic>;
      final profiles = <PaceProfile>[];
      for (final e in list) {
        try {
          profiles.add(_fromJson(e as Map<String, dynamic>));
        } catch (_) {
          // Skip a corrupt entry rather than losing all profiles.
        }
      }
      profiles.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return profiles;
    } on FormatException {
      return [];
    }
  }

  /// Saves [profile], replacing any saved profile with the same name and
  /// distance.
  Future<void> save(PaceProfile profile) async {
    if (isBuiltIn(profile.name)) {
      throw ArgumentError('"${profile.name}" is a built-in profile');
    }
    final saved = await _loadSaved()
      ..removeWhere(
        (p) => p.name == profile.name && p.distanceM == profile.distanceM,
      )
      ..add(profile);
    await _write(saved);
  }

  /// A name not yet used by a built-in or saved profile at [distanceM]:
  /// [wanted], or [wanted] (2), (3)…
  Future<String> freeName(String wanted, double distanceM) async {
    final taken = {for (final p in await loadFor(distanceM)) p.name};
    if (!taken.contains(wanted)) return wanted;
    for (var i = 2; ; i++) {
      final n = '$wanted ($i)';
      if (!taken.contains(n)) return n;
    }
  }

  Future<void> delete(String name, {double? distanceM}) async {
    final saved = await _loadSaved()
      ..removeWhere((p) => p.name == name && p.distanceM == distanceM);
    await _write(saved);
  }

  Future<void> _write(List<PaceProfile> profiles) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    // Write then rename, so a crash mid-write cannot corrupt the file.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent(
        ' ',
      ).convert([for (final p in profiles) _toJson(p)]),
    );
    await tmp.rename(f.path);
  }

  static Map<String, Object?> _toJson(PaceProfile p) => {
    'name': p.name,
    'distanceM': p.distanceM,
    'targetMs': p.targetTime?.inMilliseconds,
    'author': p.author,
    'note': p.note,
    'kind': p.kind,
    if (p.category != null) 'category': p.category,
    'keyPoints': [
      for (final k in p.keyPoints) [k.distance, k.time],
    ],
  };

  static PaceProfile _fromJson(Map<String, dynamic> j) => PaceProfile(
    j['name'] as String,
    [
      for (final k in j['keyPoints'] as List<dynamic>)
        ProfilePoint(
          ((k as List<dynamic>)[0] as num).toDouble(),
          (k[1] as num).toDouble(),
        ),
    ],
    distanceM: (j['distanceM'] as num?)?.toDouble(),
    targetTime: j['targetMs'] == null
        ? null
        : Duration(milliseconds: j['targetMs'] as int),
    author: j['author'] as String?,
    note: j['note'] as String?,
    kind: j['kind'] as String?,
    category: j['category'] as String?,
  );
}
