import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Windows, Linux ou macOS (o app de computador, com interface própria).
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

bool get isAndroidPlatform => !kIsWeb && Platform.isAndroid;
