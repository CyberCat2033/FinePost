import 'package:finepost_domain/finepost_domain.dart';

/// One HTTP request per credential key, with independent caller cancellation.
final class SharedRefresh<K, T> {
  final _pending = <K, _Refresh<T>>{};

  Future<T> run(
    K key,
    CancelToken? caller,
    Exception cancelled,
    Future<T> Function(CancelToken) refresh,
  ) async {
    if (caller?.isCancelled ?? false) throw cancelled;
    final request = _pending.putIfAbsent(key, () {
      final request = _Refresh<T>();
      request.result = refresh(request.token).whenComplete(() {
        // A cancelled request may finish after a replacement has started.
        if (identical(_pending[key], request)) _pending.remove(key);
      });
      return request;
    });
    request.waiters++;
    try {
      if (caller == null) return await request.result;
      return await Future.any([
        request.result,
        caller.onCancel.then<T>((_) => throw cancelled),
      ]);
    } finally {
      request.waiters--;
      if (request.waiters == 0 && identical(_pending[key], request)) {
        _pending.remove(key);
        request.token.cancel();
      }
    }
  }
}

final class _Refresh<T> {
  final token = CancelToken();
  late final Future<T> result;
  int waiters = 0;
}
