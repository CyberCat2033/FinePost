import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'protocol.dart';

final class FpByteBuffer extends Struct {
  external Pointer<Uint8> data;
  @IntPtr()
  external int len;
  external Pointer<Utf8> error;
}

typedef _JsonCall = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _BytesCall = FpByteBuffer Function(Pointer<Utf8>);

String _readString(DynamicLibrary lib, Pointer<Utf8> Function() call) {
  final free = lib
      .lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('fp_free_string');
  final ptr = call();
  if (ptr == nullptr) {
    throw const MediaCoreException('Empty media core response.');
  }
  try {
    return ptr.toDartString();
  } finally {
    free(ptr);
  }
}

// Keep one reference loaded: Rust worker threads can outlive a Dart isolate.
final _versions = <String, String>{};

String openLibrary(String path) => _versions.putIfAbsent(path, () {
  final lib = DynamicLibrary.open(path);
  try {
    final raw = _readString(
      lib,
      lib.lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
        'fp_version',
      ),
    );
    return raw.startsWith('{') ? responseData(raw)['version'] as String : raw;
  } catch (_) {
    lib.close();
    rethrow;
  }
});

Future<T> _run<T>(
  String path,
  Json request,
  T Function(DynamicLibrary, Pointer<Utf8>) call,
) => Isolate.run(() {
  final lib = DynamicLibrary.open(path);
  try {
    final input = jsonEncode(request).toNativeUtf8();
    try {
      return call(lib, input);
    } finally {
      malloc.free(input);
    }
  } finally {
    lib.close();
  }
});

Future<Json> callJson(String path, String symbol, Json request) =>
    _run(path, request, (lib, input) {
      final call = lib.lookupFunction<_JsonCall, _JsonCall>(symbol);
      final raw = _readString(lib, () => call(input));
      try {
        return responseData(raw);
      } on FormatException {
        throw const MediaCoreException('Invalid media core JSON.');
      } on TypeError {
        throw const MediaCoreException('Invalid media core response.');
      }
    });

Future<Uint8List> prepareImage(
  String path,
  Json request,
) => _run(path, request, (lib, input) {
  final free = lib
      .lookupFunction<Void Function(FpByteBuffer), void Function(FpByteBuffer)>(
        'fp_free_bytes',
      );
  final buffer = lib.lookupFunction<_BytesCall, _BytesCall>(
    'fp_prepare_vlm_image',
  )(input);
  try {
    if (buffer.error != nullptr) {
      throw MediaCoreException(buffer.error.toDartString());
    }
    if (buffer.data == nullptr || buffer.len <= 0) {
      throw const MediaCoreException('Empty image buffer.');
    }
    return Uint8List.fromList(buffer.data.asTypedList(buffer.len));
  } finally {
    free(buffer);
  }
});
