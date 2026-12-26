import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';

import '../state/studio_view_model.dart';
import 'app_update_settings_store.dart';

const desktopAppVersion = '0.1.0';

/// The final check happens after archive staging, just before the OS handoff.
final class AppUpdateGuard {
  AppUpdateGuard(this.vm, this.repository, {required this.reopen});

  final StudioViewModel vm;
  final WorkspaceRepository repository;
  final VoidCallback reopen;

  bool get busy => vm.activeWorkBusy;

  Future<bool> beforeApply() async {
    if (busy) throw const AppUpdateFailure(AppUpdateCode.activeWorkBusy);
    try {
      const deadline = Duration(seconds: 10);
      final elapsed = Stopwatch()..start();
      await vm.prepareForUpdate().timeout(deadline);
      final remaining = deadline - elapsed.elapsed;
      if (remaining <= Duration.zero || !vm.applyingUpdate) {
        throw const AppUpdateFailure(AppUpdateCode.storage);
      }
      await repository.close().timeout(remaining);
      if (elapsed.elapsed > deadline) {
        throw const AppUpdateFailure(AppUpdateCode.storage);
      }
      return true;
    } on AppUpdateFailure {
      rethrow;
    } catch (_) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }

  Future<void> recover() async {
    if (!vm.applyingUpdate) return;
    try {
      reopen();
      await vm.resumeAfterUpdateFailure();
    } catch (_) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }
}

Uri? trustedReleaseUri(String url) {
  const prefix = 'https://github.com${appUpdateRepositoryPath}tag/v';
  if (!url.startsWith(prefix) ||
      !appUpdateVersionPattern.hasMatch(url.substring(prefix.length))) {
    return null;
  }
  return Uri.parse(url);
}

Future<void> _launch(Uri uri) async {
  final system = const DesktopSystem();
  final command = switch (system.os) {
    'linux' => 'xdg-open',
    'macos' => 'open',
    'windows' => 'explorer.exe',
    _ => throw const AppUpdateFailure(AppUpdateCode.installUnsupported),
  };
  await system.startDetached(command, [uri.toString()]);
}

final class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required InstalledApp installed,
    required this.settings,
    required AppUpdateFeedClient feed,
    required AppUpdateDownloader downloader,
    required AppUpdateInstaller installer,
    required bool Function() activeWorkBusy,
    AppUpdateSignatureVerifier verifier = const Ed25519UpdateVerifier(),
    List<AppUpdateTrustedKey> trustedKeys = appUpdateTrustedKeys,
    this.allowStartupNetworkCheck = false,
    this.openUrl = _launch,
    this.now = DateTime.now,
    this.onInstallFailure,
  }) : _service = AppUpdateService(
         installed: installed,
         trustedKeys: trustedKeys,
         feed: feed,
         verifier: verifier,
         downloader: downloader,
         installer: installer,
         store: settings,
         activeWorkBusy: activeWorkBusy,
       ) {
    _subscription = _service.states.listen((_) => _notify());
  }

  static Future<AppUpdateController> desktop({
    required AppUpdateSettingsStore settings,
    required AppUpdateGuard guard,
    required String dataDir,
    required bool allowStartupNetworkCheck,
  }) async {
    final executable = Platform.resolvedExecutable;
    final arch = switch (Abi.current()) {
      Abi.linuxX64 || Abi.windowsX64 || Abi.macosX64 => 'x64',
      Abi.macosArm64 || Abi.linuxArm64 || Abi.windowsArm64 => 'arm64',
      _ => 'unsupported',
    };
    late final AppUpdateController controller;
    controller = AppUpdateController(
      installed: InstalledApp(
        version: desktopAppVersion,
        arch: arch,
        installKind: await readInstallKind(executable),
      ),
      settings: settings,
      feed: GithubUpdateFeed(),
      downloader: GithubArtifactDownloader(),
      installer: DesktopAppUpdateInstaller(
        executable: executable,
        protectedDataDirs: [dataDir],
        beforeApply: () async {
          if (controller._disposed) return false;
          return await guard.beforeApply() && !controller._disposed;
        },
      ),
      activeWorkBusy: () => guard.busy,
      onInstallFailure: guard.recover,
      allowStartupNetworkCheck: allowStartupNetworkCheck,
    );
    return controller;
  }

  final AppUpdateSettingsStore settings;
  final AppUpdateService _service;
  final bool allowStartupNetworkCheck;
  final Future<void> Function(Uri) openUrl;
  final Future<void> Function()? onInstallFailure;
  final DateTime Function() now;
  late final StreamSubscription<AppUpdateState> _subscription;
  Future<void>? _initialization;
  Future<void>? _checking;
  bool _manual = false;
  bool _disposed = false;
  int _notificationDepth = 0;
  bool _initialized = false;
  bool _working = false;
  bool _saving = false;
  String? _error;
  AppUpdateRecord _record = const AppUpdateRecord();
  AppUpdatePreferences _preferences = (
    autoCheckUpdates: true,
    notifyUpdates: true,
  );

  AppUpdateState get state => _service.state;
  InstalledApp get installed => _service.installed;
  DateTime? get lastCheckedAt => _record.lastCheckedAt;
  bool get autoCheckUpdates => _preferences.autoCheckUpdates;
  bool get notifyUpdates => _preferences.notifyUpdates;
  bool get busy =>
      !_initialized ||
      _working ||
      _checking != null ||
      _service.busy ||
      state is AppUpdateInstalling;
  bool get canSave => !_disposed && !busy && !_saving;
  String? get errorCode =>
      _error ??
      switch (state) {
        AppUpdateFailed(:final code) => code,
        AppUpdateUnavailable() => AppUpdateCode.unavailable,
        _ => null,
      };
  UpdateOffered? get offer => switch (state) {
    AppUpdateAvailable(:final offer) ||
    AppUpdateDownloading(:final offer) ||
    AppUpdateVerifying(:final offer) ||
    AppUpdateReadyToInstall(:final offer) ||
    AppUpdateInstalling(:final offer) => offer,
    AppUpdateFailed(:final offer) => offer,
    _ => null,
  };
  bool get shouldShowBanner =>
      _initialized &&
      notifyUpdates &&
      offer != null &&
      offer!.payload.build != _record.dismissedBuild;

  void _notify() {
    if (_disposed) return;
    _notificationDepth++;
    try {
      notifyListeners();
    } finally {
      if (--_notificationDepth == 0 && _disposed) super.dispose();
    }
  }

  Future<void> initialize() =>
      _disposed ? Future.value() : _initialization ??= _initialize();

  Future<void> _initialize() async {
    try {
      _preferences = await settings.preferences();
      if (_disposed) return;
      await _service.confirmStartup();
      if (_disposed) return;
      _record = await settings.read();
    } on AppUpdateFailure catch (failure) {
      _error = failure.code;
    }
    if (_disposed) return;
    _initialized = true;
    _notify();
    final last = lastCheckedAt;
    if (allowStartupNetworkCheck &&
        autoCheckUpdates &&
        errorCode == null &&
        (last == null || now().difference(last) > const Duration(hours: 24))) {
      unawaited(checkForUpdates());
    }
  }

  Future<void> checkForUpdates({bool manual = false}) async {
    await initialize();
    if (_disposed) return;
    if (_checking != null) {
      _manual |= manual;
      return _checking!;
    }
    if (busy || _saving) return;
    _manual = manual;
    try {
      await (_checking = _check());
    } finally {
      _checking = null;
      _notify();
    }
  }

  Future<void> _check() async {
    _error = null;
    try {
      await _service.check();
      if (_disposed || state is AppUpdateUnavailable) return;
      final record = await settings.read();
      if (_disposed) return;
      final updated = record.copyWith(
        maxSeenBuild: record.maxSeenBuild < installed.build
            ? installed.build
            : record.maxSeenBuild,
        lastCheckedAt: now().toUtc(),
        dismissedBuild: _manual && offer != null ? () => null : null,
      );
      await settings.write(updated);
      _record = updated;
    } on AppUpdateFailure catch (failure) {
      _error = failure.code;
    }
  }

  Future<void> downloadAndInstall() async {
    if (_disposed ||
        busy ||
        _saving ||
        offer == null ||
        offer!.mode == AppUpdateInstallMode.notifyOnly) {
      return;
    }
    _working = true;
    _error = null;
    try {
      await _service.download();
      if (!_disposed &&
          state is AppUpdateReadyToInstall &&
          offer?.mode == AppUpdateInstallMode.automatic) {
        await _service.install(onInstallFailure: onInstallFailure);
      }
    } finally {
      _working = false;
      _notify();
    }
  }

  void cancelDownload() {
    if (!_disposed &&
        (state is AppUpdateDownloading || state is AppUpdateVerifying)) {
      _service.cancel();
    }
  }

  Future<void> revealDownloadedArchive() async {
    if (_disposed ||
        busy ||
        _saving ||
        state is! AppUpdateReadyToInstall ||
        offer?.mode != AppUpdateInstallMode.revealFile) {
      return;
    }
    _error = null;
    await _service.install();
    _notify();
  }

  Future<void> openReleasePage() async {
    final url = offer?.payload.notesUrl;
    if (_disposed || url == null) return;
    final uri = trustedReleaseUri(url);
    try {
      if (uri == null) throw const AppUpdateFailure(AppUpdateCode.redirect);
      await openUrl(uri);
      _error = null;
    } catch (_) {
      _error = uri == null ? AppUpdateCode.redirect : AppUpdateCode.openFailed;
    }
    _notify();
  }

  Future<void> _save(Future<void> Function() write) async {
    if (_disposed || !canSave) return;
    _saving = true;
    _notify();
    try {
      await write();
      _error = null;
    } on AppUpdateFailure catch (failure) {
      _error = failure.code;
    } finally {
      _saving = false;
      _notify();
    }
  }

  Future<void> dismissBanner() async {
    final build = offer?.payload.build;
    if (build == null || busy) return;
    await _save(() async {
      final record = (await settings.read()).copyWith(
        dismissedBuild: () => build,
      );
      await settings.write(record);
      _record = record;
    });
  }

  Future<void> setAutoCheck(bool value) => _save(() async {
    await settings.setPreferences(autoCheckUpdates: value);
    _preferences = (autoCheckUpdates: value, notifyUpdates: notifyUpdates);
  });

  Future<void> setNotifyUpdates(bool value) => _save(() async {
    await settings.setPreferences(notifyUpdates: value);
    _preferences = (autoCheckUpdates: autoCheckUpdates, notifyUpdates: value);
  });

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription.cancel());
    unawaited(_service.dispose());
    if (_notificationDepth == 0) super.dispose();
  }
}
