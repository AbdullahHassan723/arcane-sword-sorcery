import 'dart:io';

import 'package:flutter/services.dart';

void quitApplication() {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    exit(0);
  }
  SystemNavigator.pop();
}
