import 'package:flutter/material.dart';

import 'ui/setup_page.dart';

void main() {
  runApp(const PacemakerApp());
}

class PacemakerApp extends StatelessWidget {
  const PacemakerApp({super.key});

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
