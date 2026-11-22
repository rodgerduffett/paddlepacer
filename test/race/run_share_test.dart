import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/race/run_history.dart';
import 'package:pacemaker/race/run_share.dart';

RunSummary run(int minute, List<bool> onPace, {bool done = true}) =>
    RunSummary(
      fileName: 'r$minute.json',
      startTime: DateTime(2026, 11, 22, 14, minute),
      setId: 's',
      simulated: false,
      completed: done,
      distanceM: 500,
      target: const Duration(seconds: 110),
      profileName: 'Generic sprint',
      checkpointsM: const [100, 200, 300, 400, 500],
      results: [
        for (var i = 0; i < onPace.length; i++)
          SavedCheckpoint(
            100.0 * (i + 1),
            Duration(seconds: 22 * (i + 1) + (onPace[i] ? 0 : 1)),
            Duration(seconds: 22 * (i + 1)),
            onPace[i],
          ),
      ],
      headingDeg: null,
    );

void main() {
  test('summarises runs with times, deltas and dots', () {
    final text = shareText([
      run(37, [true, true, true, false, false]),
      run(41, [true, false], done: false),
    ]);
    expect(
      text,
      'Pacemaker · 22 Nov 2026 · 500 m, target 1:50.0\n'
      '1. 14:37  1:51.0 (+1.0s)  🟢🟢🟢🟠🟠\n'
      '2. 14:41  stopped at 200 m  🟢🟠○○○',
    );
  });

  test('empty', () => expect(shareText([]), 'Pacemaker: no runs'));
}
