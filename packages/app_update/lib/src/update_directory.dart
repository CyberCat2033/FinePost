import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:finepost_domain/finepost_domain.dart';

bool windowsReparsePoint(String path) {
  if (!Platform.isWindows) return false;
  final attributes = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Uint32 Function(Pointer<Utf16>),
        int Function(Pointer<Utf16>)
      >('GetFileAttributesW');
  return using(
    (arena) => attributes(path.toNativeUtf16(allocator: arena)) & 0x400 != 0,
  );
}

/// Shared Unix temp directories can contain a pre-created directory owned
/// by another account. Never trust such a directory for downloads or helpers.
Future<Directory> updateDirectory() async {
  const failure = AppUpdateFailure(AppUpdateCode.storage);
  try {
    final temp = Directory.systemTemp;
    final uid = Platform.isWindows
        ? null
        : DynamicLibrary.process()
              .lookupFunction<Uint32 Function(), int Function()>('geteuid')();
    // A single shared /tmp name would permanently lock out the second user.
    final suffix = uid != null && (await temp.stat()).mode & 0x12 != 0
        ? '-$uid'
        : '';
    final dir = Directory('${temp.path}/finepost-update$suffix');
    await dir.create();
    if (await FileSystemEntity.type(dir.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        windowsReparsePoint(dir.path)) {
      throw failure;
    }
    if (uid != null) {
      final result = await Process.run('/usr/bin/stat', [
        if (Platform.isMacOS) '-f' else '-c',
        '%u',
        dir.path,
      ]).timeout(const Duration(seconds: 5));
      if (result.exitCode != 0 ||
          '${result.stdout}'.trim() != '$uid' ||
          (await dir.stat()).mode & 0x12 != 0) {
        throw failure;
      }
    }
    return dir;
  } catch (_) {
    throw failure;
  }
}
