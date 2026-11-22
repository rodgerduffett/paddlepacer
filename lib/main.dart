import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/setup_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _hideSystemBars();
  runApp(const PacemakerApp());
}

/// Auto-hides the status and navigation bars: they come back briefly with
/// a swipe in from the screen edge, then hide again.
void _hideSystemBars() =>
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

class PacemakerApp extends StatefulWidget {
  const PacemakerApp({super.key});

  @override
  State<PacemakerApp> createState() => _PacemakerAppState();
}

class _PacemakerAppState extends State<PacemakerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      title: 'Pacemaker',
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
