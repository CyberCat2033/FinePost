import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Leave pre-existing directories alone: callers can supply arbitrary paths.
void ensurePrivateParent(File file) {
  final parent = file.parent;
  if (parent.existsSync()) return;
  parent.createSync(recursive: true);
  _chmod(parent.path, 0x1c0); // 0700
}

void restrictFile(File file) => _chmod(file.path, 0x180); // 0600

void _chmod(String path, int mode) {
  if (Platform.isWindows) return;
  final chmod = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Uint32),
        int Function(Pointer<Utf8>, int)
      >('chmod');
  using((arena) {
    if (chmod(path.toNativeUtf8(allocator: arena), mode) != 0) {
      throw const FileSystemException('Cannot restrict storage permissions.');
    }
  });
}
