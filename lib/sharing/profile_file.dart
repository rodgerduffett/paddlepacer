import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/profile.dart';
import '../profiles/profile_groups.dart';
import '../ui/format.dart';

/// The file format for profiles passed between athletes and coaches: a
/// small JSON document, sent through any chat or email app and opened with
/// PaddlePacer.
class ProfileFile {
  // Kept from the app's first name, so files already sent still open.
  static const type = 'pacemaker-profile';
  static const version = 1;

  static Map<String, Object?> encode(PaceProfile p) => {
    'type': type,
    'version': version,
    'name': p.name,
    'distanceM': p.distanceM,
    'targetMs': p.targetTime?.inMilliseconds,
    'kind': p.kind,
    'from': p.author,
    'note': p.note,
    'category': ?ProfileGroup.categoryToShare(p),
    'created': DateTime.now().toUtc().toIso8601String(),
    'keyPoints': [
      for (final k in p.keyPoints) [k.distance, k.time],
    ],
  };

  /// Reads a shared profile, or returns null if [text] is not one (e.g. a
  /// run file or something else entirely).
  static PaceProfile? decode(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map<String, dynamic> || j['type'] != type) return null;
      final distance = (j['distanceM'] as num?)?.toDouble();
      if (distance == null || distance <= 0) return null;
      final kind = j['kind'] as String?;
      return PaceProfile(
        (j['name'] as String?)?.trim().isNotEmpty == true
            ? (j['name'] as String).trim()
            : 'Shared profile',
        [
          for (final k in j['keyPoints'] as List<dynamic>)
            ProfilePoint(
              ((k as List<dynamic>)[0] as num).toDouble(),
              (k[1] as num).toDouble(),
            ),
        ],
        distanceM: distance,
        targetTime: j['targetMs'] == null
            ? null
            : Duration(milliseconds: j['targetMs'] as int),
        author: _clean(j['from']),
        note: _clean(j['note']),
        kind: kind == PaceProfile.kindPlan || kind == PaceProfile.kindChallenge
            ? kind
            : null,
        // Only categories this version knows; anything else is ignored.
        category: j['category'] == PaceProfile.categoryRaceTarget
            ? PaceProfile.categoryRaceTarget
            : null,
      );
    } catch (_) {
      return null; // includes invalid (e.g. non-monotone) key points
    }
  }

  static String? _clean(Object? v) {
    if (v is! String) return null;
    final s = v.trim();
    if (s.isEmpty) return null;
    return s.length > 500 ? s.substring(0, 500) : s;
  }

  /// The message that goes with the file in a chat.
  static String caption(PaceProfile p) {
    final from = p.author != null ? ' from ${p.author}' : '';
    final dist = '${p.distanceM?.round() ?? '?'} m';
    final time = p.targetTime != null ? formatRaceTime(p.targetTime!) : null;
    final head = switch (p.kind) {
      PaceProfile.kindChallenge =>
        '🎯 Challenge$from: beat ${time ?? 'this'} over $dist!',
      _ => '📋 Pace plan$from: $dist${time != null ? ' in $time' : ''}',
    };
    return [
      head,
      if (p.note != null) '“${p.note}”',
      'Open the attached file with the PaddlePacer app.',
    ].join('\n');
  }

  /// Shares [p] as a file through the system share sheet.
  static Future<void> share(PaceProfile p) async {
    final dir = await getTemporaryDirectory();
    final safe = p.name
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .trim()
        .replaceAll(' ', '_');
    final file = File(
      '${dir.path}/${safe.isEmpty ? 'profile' : safe}.paddlepacer.json',
    );
    await file.writeAsString(jsonEncode(encode(p)));
    await SharePlus.instance.share(
      ShareParams(
        text: caption(p),
        subject: 'PaddlePacer: ${p.name}',
        files: [XFile(file.path, mimeType: 'application/json')],
      ),
    );
  }
}
