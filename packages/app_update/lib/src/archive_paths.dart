import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'update_directory.dart';

/// Count implicit directories too. Only descend into real directories we
/// created in this private staging tree, never links or Windows junctions.
final class ArchivePaths {
  ArchivePaths(this.root, this.limit);

  final String root;
  final int limit;
  final _paths = <String>{};

  Future<void> prepare(String relative, {required bool directory}) async {
    const unsafe = AppUpdateFailure(AppUpdateCode.archiveUnsafe);
    final parts = relative.split('/');
    if (parts.length > 128) throw unsafe;
    var path = root;
    for (var i = 0; i < parts.length; i++) {
      path = '$path/${parts[i]}';
      final first = _paths.add(path);
      if (_paths.length > limit) throw unsafe;
      if (!directory && i == parts.length - 1) {
        if (!first) throw unsafe;
        break;
      }
      if (first) {
        if (await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw unsafe;
        }
        await Directory(path).create();
      }
      if (await FileSystemEntity.type(path, followLinks: false) !=
              FileSystemEntityType.directory ||
          windowsReparsePoint(path)) {
        throw unsafe;
      }
    }
  }
}
