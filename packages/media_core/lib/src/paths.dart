import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

String _cacheDir(String name) {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'] ?? Directory.systemTemp.path;
  final root = Platform.isWindows
      ? env['LOCALAPPDATA'] ?? p.join(home, 'AppData', 'Local')
      : Platform.isMacOS
      ? p.join(home, 'Library', 'Caches')
      : env['XDG_CACHE_HOME'] ?? p.join(home, '.cache');
  return p.join(root, 'finepost', name);
}

String defaultThumbnailCacheDir() => _cacheDir('thumbnails');
String defaultModelCacheDir() => _cacheDir('models');

bool _hidden(String path) => p
    .split(path)
    .any((part) => part.startsWith('.') && part != '.' && part != '..');

bool _supported(String path) {
  final ext = p.extension(path);
  return ext.isNotEmpty &&
      supportedImageExtensions.contains(ext.substring(1).toLowerCase());
}

/// Returns canonical paths, visiting each directory at most once.
Future<List<String>> scanSupportedImagePaths(
  Iterable<String> inputPaths,
) async {
  final pending = inputPaths.toList();
  final visited = <String>{};
  final images = <String>{};
  while (pending.isNotEmpty) {
    final path = pending.removeLast();
    if (path.isEmpty || _hidden(path)) continue;
    try {
      final resolved = await File(path).resolveSymbolicLinks();
      if (_hidden(resolved)) continue;
      final type = await FileSystemEntity.type(resolved);
      if (type == FileSystemEntityType.directory && visited.add(resolved)) {
        await for (final entry in Directory(
          resolved,
        ).list(followLinks: false)) {
          pending.add(entry.path);
        }
      } else if (type == FileSystemEntityType.file &&
          _supported(path) &&
          _supported(resolved)) {
        images.add(resolved);
      }
    } on FileSystemException {
      // Broken links, unreadable directories and files removed during the scan.
      continue;
    }
  }
  return images.toList()..sort();
}
