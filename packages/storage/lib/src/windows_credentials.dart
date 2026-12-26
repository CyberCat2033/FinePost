part of 'secret_vault.dart';

// CREDENTIALW. FILETIME is two DWORDs, including its 4-byte alignment.
final class _Credential extends Struct {
  @Uint32()
  external int flags;
  @Uint32()
  external int type;
  external Pointer<Utf16> target;
  external Pointer<Utf16> comment;
  @Uint32()
  external int writtenLow;
  @Uint32()
  external int writtenHigh;
  @Uint32()
  external int blobSize;
  external Pointer<Uint8> blob;
  @Uint32()
  external int persist;
  @Uint32()
  external int attributeCount;
  external Pointer<Void> attributes;
  external Pointer<Utf16> alias;
  external Pointer<Utf16> user;
}

typedef _ReadNative =
    Int32 Function(
      Pointer<Utf16>,
      Uint32,
      Uint32,
      Pointer<Pointer<_Credential>>,
    );
typedef _Read =
    int Function(Pointer<Utf16>, int, int, Pointer<Pointer<_Credential>>);
typedef _WriteNative = Int32 Function(Pointer<_Credential>, Uint32);
typedef _DeleteNative = Int32 Function(Pointer<Utf16>, Uint32, Uint32);

final class WindowsCredentialBackend implements KeyringBackend {
  static const _generic = 1;
  static const _localMachine = 2;
  static const _notFound = 1168;

  // Lazy bindings: importing this library must work on Linux and macOS.
  static final _api = DynamicLibrary.open('advapi32.dll');
  static final _read = _api.lookupFunction<_ReadNative, _Read>('CredReadW');
  static final _write = _api
      .lookupFunction<_WriteNative, int Function(Pointer<_Credential>, int)>(
        'CredWriteW',
      );
  static final _delete = _api
      .lookupFunction<_DeleteNative, int Function(Pointer<Utf16>, int, int)>(
        'CredDeleteW',
      );
  static final _free = _api
      .lookupFunction<
        Void Function(Pointer<_Credential>),
        void Function(Pointer<_Credential>)
      >('CredFree');
  static final _lastError = DynamicLibrary.open(
    'kernel32.dll',
  ).lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  @override
  String get backendName => 'Windows Credential Manager';

  @override
  Future<bool> isAvailable() async {
    if (!Platform.isWindows) return false;
    try {
      await read('__probe__');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<T> _withTarget<T>(
    String key,
    T Function(Arena, Pointer<Utf16>) action,
  ) => _safe(() async {
    if (!Platform.isWindows || key.contains('\x00')) {
      throw const VaultStorageException();
    }
    return using(
      (arena) => action(arena, 'FinePost:$key'.toNativeUtf16(allocator: arena)),
    );
  });

  @override
  Future<String?> read(String key) => _withTarget(key, (arena, target) {
    final result = arena<Pointer<_Credential>>();
    final lastError = _lastError;
    if (_read(target, _generic, 0, result) == 0) {
      if (lastError() == _notFound) return null;
      throw const VaultStorageException();
    }
    final credential = result.value;
    try {
      final size = credential.ref.blobSize;
      if (size == 0) return '';
      if (size.isOdd) throw const VaultStorageException();
      return credential.ref.blob.cast<Utf16>().toDartString(length: size ~/ 2);
    } finally {
      _free(credential);
    }
  });

  @override
  Future<void> write(String key, String value) =>
      _withTarget<void>(key, (arena, target) {
        final credential = arena<_Credential>();
        final bytes = value.toNativeUtf16(allocator: arena).cast<Uint8>();
        credential.ref
          ..type = _generic
          ..target = target
          ..user = 'FinePost'.toNativeUtf16(allocator: arena)
          ..blobSize = value.length * 2
          ..blob = bytes
          ..persist = _localMachine;
        try {
          if (_write(credential, 0) == 0) throw const VaultStorageException();
        } finally {
          bytes.asTypedList(value.length * 2).fillRange(0, value.length * 2, 0);
        }
      });

  @override
  Future<void> delete(String key) => _withTarget<void>(key, (arena, target) {
    final lastError = _lastError;
    if (_delete(target, _generic, 0) == 0 && lastError() != _notFound) {
      throw const VaultStorageException();
    }
  });
}
