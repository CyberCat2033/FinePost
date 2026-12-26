import 'package:finepost_domain/finepost_domain.dart';

/// The updater owns three keys independently of Studio's queued snapshots.
final class AppUpdateSettingsStore implements AppUpdateStateStore {
  const AppUpdateSettingsStore(this.repository);

  final AppUpdateRepository repository;

  Future<T> _safe<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppUpdateFailure {
      rethrow;
    } catch (_) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }

  Future<AppUpdatePreferences> preferences() =>
      _safe(repository.loadUpdatePreferences);

  Future<void> setPreferences({bool? autoCheckUpdates, bool? notifyUpdates}) =>
      _safe(
        () => repository.saveUpdatePreferences(
          autoCheckUpdates: autoCheckUpdates,
          notifyUpdates: notifyUpdates,
        ),
      );

  @override
  Future<AppUpdateRecord> read() => _safe(repository.loadUpdateRecord);

  @override
  Future<void> write(AppUpdateRecord record) =>
      _safe(() => repository.saveUpdateRecord(record));
}
