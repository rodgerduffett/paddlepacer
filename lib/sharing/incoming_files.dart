import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/profile.dart';
import '../core/saved_course.dart';

/// Files opened with or shared to PaddlePacer (see MainActivity.kt), as text.
class IncomingFiles {
  static const _channel = MethodChannel('pacemaker/incoming');
  final _files = StreamController<String>.broadcast();

  IncomingFiles() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'file' && call.arguments is String) {
        _files.add(call.arguments as String);
      }
    });
  }

  /// Files arriving while the app is running.
  Stream<String> get files => _files.stream;

  /// The file the app was launched to open, if any.
  Future<String?> takeInitial() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<String>('takeInitial');
    } on MissingPluginException {
      return null;
    }
  }
}

/// A profile the athlete chose to "use now" from the import screen; the
/// setup screen picks it up and selects it.
final profileToUse = ValueNotifier<PaceProfile?>(null);

/// A course the athlete chose to "use now" from the import screen; the
/// setup screen switches to its event and selects it.
final courseToUse = ValueNotifier<SavedCourse?>(null);
