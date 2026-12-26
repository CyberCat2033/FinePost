import 'dart:async';
import 'dart:io';
import 'dart:isolate';

// The workspace already resolves the pure-Dart implementation via package:test.
// ignore: depend_on_referenced_packages
import 'package:crypto/crypto.dart' show sha256;
import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

import 'paths.dart';
import 'protocol.dart';

const _timeout = Duration(seconds: 30);

Future<String> _digest(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

final class SiglipModelManager {
  SiglipModelManager({
    String? cacheDir,
    String? modelId,
    String? downloadUrl,
    this.fileName = 'siglip_base_patch16_224_q8.onnx',
    this.expectedSha256,
  }) : cacheDir = cacheDir ?? defaultModelCacheDir(),
       modelId = modelId ?? 'siglip-base-patch16-224-q8',
       downloadUrl =
           downloadUrl ??
           'https://huggingface.co/Xenova/siglip-base-patch16-224/resolve/main/onnx/vision_model_quantized.onnx';

  final String cacheDir;
  final String modelId;
  final String fileName;
  final String downloadUrl;
  final String? expectedSha256;

  File get _target => File(p.join(cacheDir, fileName));
  SiglipModelStatus? _current;
  Future<SiglipModelStatus>? _active;
  CancelToken? _cancel;

  SiglipModelStatus _error(String message) => SiglipModelStatus(
    state: SiglipModelState.error,
    modelId: modelId,
    errorMessage: message,
  );

  SiglipModelStatus _ready(int length) => SiglipModelStatus(
    state: SiglipModelState.ready,
    modelId: modelId,
    modelPath: _target.path,
    bytesDownloaded: length,
    totalBytes: length,
  );

  Future<bool> _verified(File file) async =>
      expectedSha256 == null ||
      await _digest(file.path) == expectedSha256!.trim().toLowerCase();

  Future<SiglipModelStatus> status() async {
    if (_current case final current?) return current;
    try {
      if (!await _target.exists()) {
        return SiglipModelStatus(
          state: SiglipModelState.notDownloaded,
          modelId: modelId,
        );
      }
      final length = await _target.length();
      if (length == 0 || !await _verified(_target)) {
        return _error('Invalid SigLIP model.');
      }
      return _ready(length);
    } on FileSystemException {
      return _error('Cannot read the SigLIP model.');
    }
  }

  Future<SiglipModelStatus> download({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  }) => _active ??= _download(cancelToken, onProgress).whenComplete(() {
    _active = null;
    _cancel = null;
  });

  Future<SiglipModelStatus> _download(
    CancelToken? token,
    void Function(int, int?)? onProgress,
  ) async {
    final cancel = _cancel = CancelToken();
    if (token?.isCancelled ?? false) return status();
    unawaited(token?.onCancel.then((_) => cancel.cancel()));
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..idleTimeout = _timeout
      ..autoUncompress = false;
    unawaited(cancel.onCancel.then((_) => client.close(force: true)));
    final target = _target;
    final part = File('${target.path}.part');
    _current = SiglipModelStatus(
      state: SiglipModelState.downloading,
      modelId: modelId,
    );
    try {
      await target.parent.create(recursive: true);
      if (cancel.isCancelled) {
        _current = null;
        return status();
      }
      final request = await client
          .getUrl(Uri.parse(downloadUrl))
          .timeout(_timeout);
      request.followRedirects = true;
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw MediaCoreException(
          'Model download failed (HTTP ${response.statusCode}).',
        );
      }
      final total = response.contentLength < 0 ? null : response.contentLength;
      var received = 0;
      // Never truncate an existing model through a stale .part link.
      if (await part.exists() || await FileSystemEntity.isLink(part.path)) {
        await part.delete();
      }
      final output = await part.open(mode: FileMode.write);
      try {
        await for (final bytes in response.timeout(_timeout)) {
          if (cancel.isCancelled) break;
          await output.writeFrom(bytes);
          received += bytes.length;
          _current = SiglipModelStatus(
            state: SiglipModelState.downloading,
            modelId: modelId,
            bytesDownloaded: received,
            totalBytes: total,
          );
          onProgress?.call(received, total);
        }
      } finally {
        await output.close();
      }
      if (!cancel.isCancelled) {
        if (received == 0 || (total != null && received != total)) {
          throw const MediaCoreException('Incomplete SigLIP model.');
        }
        if (!await _verified(part)) {
          throw const MediaCoreException('SigLIP SHA-256 mismatch.');
        }
        if (!cancel.isCancelled) {
          await part.rename(target.path);
          _current = null;
          return _ready(received);
        }
      }
    } on StateError {
      if (!cancel.isCancelled) rethrow;
    } on MediaCoreException catch (error) {
      _current = _error(error.message);
    } on TimeoutException {
      _current = _error('Model download timed out.');
    } on IOException {
      _current = _error('Cannot download or save the SigLIP model.');
    } on FormatException {
      _current = _error('Invalid model URL.');
    } on ArgumentError {
      _current = _error('Invalid model URL.');
    } finally {
      client.close(force: true);
      if (await part.exists()) await part.delete();
    }
    if (cancel.isCancelled) _current = null;
    return status();
  }

  void dispose() => _cancel?.cancel();
}
