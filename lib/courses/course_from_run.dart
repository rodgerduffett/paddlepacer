import '../core/geo.dart';
import '../core/saved_course.dart';

/// A course draft from a saved run file's JSON (see RunRecord.toJson).
CourseDraft courseDraftFromRunJson(Map<String, dynamic> j) {
  final sp = j['startPoint'] as List<dynamic>?;
  if (sp == null) {
    return CourseDraft.fromRun(
      mark: const LatLng(0, 0),
      track: const [],
      eventM: 0,
    );
  }
  final plan = j['plan'] as Map<String, dynamic>;
  return CourseDraft.fromRun(
    mark: LatLng((sp[0] as num).toDouble(), (sp[1] as num).toDouble()),
    track: [
      for (final f in j['fixes'] as List<dynamic>? ?? const [])
        if ((f['t'] as num) >= 0)
          (
            Duration(milliseconds: (f['t'] as num).round()),
            LatLng((f['lat'] as num).toDouble(), (f['lon'] as num).toDouble()),
          ),
    ],
    eventM: (plan['distanceM'] as num).toDouble(),
    startWasMoving: j['falseStart'] as bool? ?? false,
  );
}
