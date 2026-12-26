import 'dart:io';

import 'package:path/path.dart' as p;

String defaultDataDir() {
  String? env(String name) {
    final value = Platform.environment[name];
    return value == null || value.isEmpty ? null : value;
  }

  String home() =>
      env(Platform.isWindows ? 'USERPROFILE' : 'HOME') ??
      (throw StateError('No user data directory available.'));
  final root = Platform.isWindows
      ? env('APPDATA') ?? p.join(home(), 'AppData', 'Roaming')
      : Platform.isMacOS
      ? p.join(home(), 'Library', 'Application Support')
      : env('XDG_DATA_HOME') ?? p.join(home(), '.local', 'share');
  return p.join(root, 'finepost');
}

String defaultDatabasePath() => p.join(defaultDataDir(), 'finepost.sqlite');
String defaultVaultPath() => p.join(defaultDataDir(), 'vault.enc');
String defaultVaultKeyPath() => p.join(defaultDataDir(), 'vault.key');
