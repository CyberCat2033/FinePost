import 'package:flutter/material.dart';

import 'src/app.dart';

export 'src/app.dart' show FinePostApp;

void main() {
  runApp(const FinePostApp(enableStartupUpdateCheck: true));
}
