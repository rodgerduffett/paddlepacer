import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'courses/course_store.dart';
import 'profiles/profile_store.dart';
import 'sharing/course_file.dart';
import 'sharing/incoming_files.dart';
import 'sharing/profile_file.dart';
import 'ui/import_course_page.dart';
import 'ui/import_profile_page.dart';
import 'ui/setup_page.dart';

final _navigatorKey = GlobalKey<NavigatorState>();
final _messengerKey = GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _hideSystemBars();
  runApp(const PaddlePacerApp());
}

/// Auto-hides the status and navigation bars: they come back briefly with
/// a swipe in from the screen edge, then hide again.
void _hideSystemBars() =>
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

class PaddlePacerApp extends StatefulWidget {
  const PaddlePacerApp({super.key});

  @override
  State<PaddlePacerApp> createState() => _PaddlePacerAppState();
}

class _PaddlePacerAppState extends State<PaddlePacerApp>
    with WidgetsBindingObserver {
  final _incoming = IncomingFiles();
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = _incoming.files.listen(_openShared);
    _incoming.takeInitial().then((text) {
      if (text != null) _openShared(text);
    });
  }

  /// A file was opened with PaddlePacer: if it is a shared profile or
  /// course, show it.
  Future<void> _openShared(String text) async {
    final course = CourseFile.decode(text);
    if (course != null) return _openCourse(course);
    final profile = ProfileFile.decode(text);
    if (profile == null) {
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text(
            'That file is not a PaddlePacer pace plan, challenge or course',
          ),
        ),
      );
      return;
    }
    // Wait for the first frame if the app is only just starting.
    await WidgetsBinding.instance.endOfFrame;
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    final result = await nav.push<ImportResult>(
      MaterialPageRoute(
        builder: (_) =>
            ImportProfilePage(profile: profile, store: ProfileStore()),
      ),
    );
    if (result == null) return;
    if (result.useNow) {
      nav.popUntil((r) => r.isFirst);
      profileToUse.value = result.saved;
    } else {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Saved "${result.saved.name}"')),
      );
    }
  }

  Future<void> _openCourse(SharedCourse course) async {
    await WidgetsBinding.instance.endOfFrame;
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    final result = await nav.push<ImportCourseResult>(
      MaterialPageRoute(
        builder: (_) => ImportCoursePage(shared: course, store: CourseStore()),
      ),
    );
    if (result == null) return;
    if (result.useNow) {
      nav.popUntil((r) => r.isFirst);
      courseToUse.value = result.saved;
    } else {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Saved course "${result.saved.name}"')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  // Android can restore the bars after the app is backgrounded (e.g. a
  // permission dialog or settings screen), so hide them again on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _hideSystemBars();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'PaddlePacer',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: const SetupPage(),
    );
  }
}
