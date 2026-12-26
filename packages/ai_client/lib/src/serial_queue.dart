import 'dart:async';

import 'package:finepost_domain/finepost_domain.dart';

/// Enforces strict concurrency = 1 across heavy local VLM requests while
/// allowing queued waiters to cancel or dispose immediately without breaking
/// serialization of earlier jobs.
final class SerialGenerationQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(
    CancelToken cancelToken,
    Future<T> Function() action, {
    Future<void>? onDispose,
    bool Function()? isDisposed,
  }) async {
    bool cancelled() =>
        cancelToken.isCancelled || (isDisposed?.call() ?? false);
    if (cancelled()) {
      throw const VlmException(VlmErrorCode.cancelled, 'Generation cancelled');
    }

    final previous = _tail;
    final gate = Completer<void>();
    _tail = gate.future;

    var deferredRelease = false;
    try {
      await Future.any<void>(<Future<void>>[
        previous,
        cancelToken.onCancel,
        ?onDispose,
      ]);
      if (cancelled()) {
        // Keep downstream tasks serialized behind `previous` instead of
        // releasing the lock while `previous` is still running.
        deferredRelease = true;
        unawaited(
          previous.whenComplete(() {
            if (!gate.isCompleted) gate.complete();
          }),
        );
        throw const VlmException(
          VlmErrorCode.cancelled,
          'Generation cancelled',
        );
      }
      return await action();
    } finally {
      if (!deferredRelease && !gate.isCompleted) {
        gate.complete();
      }
    }
  }
}
