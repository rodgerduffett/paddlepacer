import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../audio/sound_set.dart';
import '../core/conditions.dart';

/// Small app-wide settings kept in settings.json.
class AppSettings {
  final Future<Directory> Function() _docs;

  AppSettings({Future<Directory> Function()? documents})
    : _docs = documents ?? getApplicationDocumentsDirectory;

  Future<File> _file() async => File('${(await _docs()).path}/settings.json');

  Future<Map<String, dynamic>> _read() async {
    final f = await _file();
    if (!await f.exists()) return {};
    try {
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> _set(String key, Object? value) async {
    final all = await _read()
      ..[key] = value;
    final f = await _file();
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(all));
  }

  /// The athlete's or coach's name, shown on profiles they share.
  Future<String?> yourName() async {
    final n = (await _read())['name'] as String?;
    return n == null || n.trim().isEmpty ? null : n.trim();
  }

  Future<void> setYourName(String name) => _set('name', name.trim());

  /// Whether the first-run guide has been shown.
  Future<bool> seenHelp() async => (await _read())['seenHelp'] == true;

  Future<void> setSeenHelp() => _set('seenHelp', true);

  /// Last wind/water conditions entered, to start from next time.
  Future<Conditions> conditions() async =>
      Conditions.fromJson((await _read())['conditions']) ?? const Conditions();

  Future<void> setConditions(Conditions c) => _set('conditions', c.toJson());

  /// Chosen sound set.
  Future<SoundSet> soundSet() async =>
      SoundSet.byName((await _read())['soundSet']);

  Future<void> setSoundSet(SoundSet s) => _set('soundSet', s.name);

  /// Name of the saved course last chosen for an event of [eventM].
  Future<String?> courseFor(double eventM) async =>
      (await _read())['course:${eventM.round()}'] as String?;

  Future<void> setCourseFor(double eventM, String? name) =>
      _set('course:${eventM.round()}', name);
}
