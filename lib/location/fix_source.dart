import '../core/geo.dart';

/// Supplies GPS fixes for a race: the real device GPS on the water, or a
/// simulator at a desk.
abstract class FixSource {
  /// Starts producing fixes. Called when the countdown begins, so the start
  /// position can be averaged while the boat sits on the line.
  Stream<GpsFix> start();

  /// Told the moment the start beep sounds. Real GPS ignores this; the
  /// simulator uses it to set its virtual athlete off.
  void raceStarted(DateTime time) {}

  Future<void> stop();
}
