import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';

import 'github_http.dart';
import 'tar_extract.dart';
import 'update_directory.dart';
import 'zip_extract.dart';

final _unsafeWindowsPath = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u2018-\u201b\u2028\u2029]',
);
const _timeout = Duration(seconds: 10);
const _unsafe = AppUpdateFailure(AppUpdateCode.archiveUnsafe);
const _unsupported = AppUpdateFailure(AppUpdateCode.installUnsupported);

Future<FileSystemEntityType> _type(String path) =>
    FileSystemEntity.type(path, followLinks: false);

class DesktopSystem {
  const DesktopSystem();

  String get os => Platform.operatingSystem;
  int get processId => pid;
  void exitApp() => exit(0);

  Future<void> startDetached(
    String command,
    List<String> args, {
    String? workingDirectory,
  }) async {
    // Resolve platform helpers independently of the app, cache and CWD.
    if (Platform.isWindows) {
      final windows = Platform.environment['SystemRoot'];
      if (windows == null || !RegExp(r'^[A-Za-z]:\\').hasMatch(windows)) {
        throw _unsupported;
      }
      command = switch (command) {
        'powershell.exe' =>
          '$windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
        'explorer.exe' => '$windows\\explorer.exe',
        _ => command,
      };
    }
    if (Platform.isMacOS && command == 'open') {
      // LaunchServices can reject a bundle after /usr/bin/open starts.
      final result = await Process.run('/usr/bin/open', args).timeout(_timeout);
      if (result.exitCode != 0) {
        throw const AppUpdateFailure(AppUpdateCode.installFailed);
      }
      return;
    }
    await Process.start(
      command,
      args,
      workingDirectory: workingDirectory,
      mode: ProcessStartMode.detached,
    ).timeout(_timeout);
  }

  Future<void> move(String from, String to) async {
    if (await _type(to) != FileSystemEntityType.notFound) throw _unsupported;
    await Directory(from).rename(to);
  }

  Future<int?> currentUid() async {
    final status = await File('/proc/self/status').readAsLines();
    final ids = status
        .firstWhere((l) => l.startsWith('Uid:'))
        .split(RegExp(r'\s+'));
    return ids[1] == ids[2] ? int.tryParse(ids[1]) : null;
  }

  Future<int?> ownerUid(String path) async {
    final result = await Process.run('/usr/bin/stat', [
      '-c',
      '%u',
      '--',
      path,
    ]).timeout(_timeout);
    return result.exitCode == 0
        ? int.tryParse('${result.stdout}'.trim())
        : null;
  }

  bool isReparsePoint(String path) => windowsReparsePoint(path);

  Future<bool> writable(String directory) async {
    try {
      final probe = await Directory(directory).createTemp('.finepost-probe-');
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> makeExecutable(List<String> paths) async {
    for (var i = 0; i < paths.length; i += 32) {
      final result = await Process.run('/bin/chmod', [
        '755',
        ...paths.skip(i).take(32),
      ]).timeout(_timeout);
      if (result.exitCode != 0) {
        throw const AppUpdateFailure(AppUpdateCode.installPermission);
      }
    }
  }
}

String? _bundle(String executable) {
  final dir = File(executable).parent;
  final parts = dir.uri.pathSegments.where((p) => p.isNotEmpty).toList();
  if (parts.length >= 3 &&
      parts.last == 'MacOS' &&
      parts[parts.length - 2] == 'Contents' &&
      parts[parts.length - 3] == 'finepost_desktop.app') {
    return dir.parent.parent.path;
  }
  return null;
}

Future<AppUpdateKind?> _marker(String directory) async {
  final file = File('$directory/$appUpdateInstallKindFile');
  if (await _type(file.path) != FileSystemEntityType.file ||
      await file.length() > 64) {
    return null;
  }
  return AppUpdateKind.parse((await file.readAsString()).trim());
}

Future<AppUpdateKind?> readInstallKind(String executable) async {
  try {
    final bundle = _bundle(executable);
    final kind = await _marker(File(executable).parent.path);
    if (kind != null || bundle == null) return kind;
    return await _marker('$bundle/Contents/Resources');
  } catch (_) {
    return null;
  }
}

Future<void> revealDownloadedFile(
  String path, {
  DesktopSystem system = const DesktopSystem(),
}) async {
  try {
    switch (system.os) {
      case 'windows':
        await system.startDetached('explorer.exe', ['/select,$path']);
      case 'macos':
        await system.startDetached('open', ['-R', path]);
      case 'linux':
        await system.startDetached('xdg-open', [File(path).parent.path]);
      default:
        throw _unsupported;
    }
  } catch (_) {
    throw const AppUpdateFailure(AppUpdateCode.installFailed);
  }
}

final class DesktopAppUpdateInstaller implements AppUpdateInstaller {
  DesktopAppUpdateInstaller({
    required this.executable,
    required this.beforeApply,
    this.system = const DesktopSystem(),
    this.protectedDataDirs = const [],
  });

  final String executable;
  final DesktopSystem system;
  final List<String> protectedDataDirs;

  /// Block new publishes and AI jobs, drain active jobs and flush state.
  /// False, failure or a timeout aborts the handoff without replacing files.
  final Future<bool> Function() beforeApply;

  String get _root => _bundle(executable) ?? File(executable).parent.path;
  String get _fresh => '$_root.new';
  String get _old => '$_root.old';
  File get _journal => File('$_root.update-journal.json');

  bool _matches(AppUpdateKind kind) => switch (kind) {
    AppUpdateKind.windowsInstaller ||
    AppUpdateKind.windowsPortable => system.os == 'windows',
    AppUpdateKind.linuxTarball => system.os == 'linux',
    AppUpdateKind.macosTarball =>
      system.os == 'macos' && _bundle(executable) != null,
  };

  Future<bool> _owned(String path) async {
    if (system.os != 'linux') return true;
    final uid = await system.currentUid();
    return uid != null && uid > 0 && uid == await system.ownerUid(path);
  }

  Future<bool> _safeRoot() async {
    if (await _type(_root) != FileSystemEntityType.directory ||
        await _type(executable) != FileSystemEntityType.file ||
        system.isReparsePoint(executable) ||
        !await _owned(_root)) {
      return false;
    }
    final parentDir = Directory(_root).parent;
    if (parentDir.path == _root) return false;
    if (system.os == 'windows' && _unsafeWindowsPath.hasMatch(_root)) {
      return false;
    }
    if (!Platform.isWindows &&
        system.os == 'linux' &&
        ((await parentDir.stat()).mode & 0x12 != 0 ||
            (await Directory(_root).stat()).mode & 0x12 != 0)) {
      return false;
    }

    // Check each component, including Contents/MacOS and Windows junctions.
    var component = File(executable).parent;
    while (true) {
      if (await _type(component.path) != FileSystemEntityType.directory ||
          system.isReparsePoint(component.path)) {
        return false;
      }
      if (component.parent.path == component.path) break;
      component = component.parent;
      // /var and /tmp are system aliases on macOS.
      if ((Platform.isMacOS || system.os == 'macos') &&
          component.path == parentDir.path) {
        break;
      }
    }
    String normalized(String path) =>
        Directory(path).absolute.uri.normalizePath().toString().toLowerCase();
    final reserved = <String>{};
    for (final path in [_root, _old, _fresh]) {
      reserved.add(normalized(path));
      if (await _type(path) == FileSystemEntityType.directory) {
        if (system.isReparsePoint(path)) return false;
        reserved.add(normalized(await Directory(path).resolveSymbolicLinks()));
      }
    }
    for (final data in protectedDataDirs) {
      if (reserved.any(normalized(data).startsWith)) return false;
      var parent = Directory(data).absolute;
      while (await _type(parent.path) == FileSystemEntityType.notFound) {
        if (parent.parent.path == parent.path) return false;
        parent = parent.parent;
      }
      final resolved = normalized(await parent.resolveSymbolicLinks());
      if (reserved.any(resolved.startsWith)) return false;
    }
    return true;
  }

  // The marker alone does not make a directory disposable. The archive
  // includes its file list, so an unpacked copy mixed with personal files
  // stays download-only. Recheck before deleting the previous installation.
  Future<bool> _onlyPackageFiles(String root) async {
    const name = 'install-files.json';
    final inventory = File('$root/$name');
    if (await _type(inventory.path) != FileSystemEntityType.file ||
        system.isReparsePoint(inventory.path) ||
        await inventory.length() > 4 * 1024 * 1024) {
      return false;
    }
    final Object? files;
    try {
      files = jsonDecode(await inventory.readAsString());
    } on FormatException {
      return false;
    }
    if (files is! List ||
        files.length > 20000 ||
        !files.every((item) => item is String)) {
      return false;
    }
    final expected = files.toSet()..add(name);
    final base = Directory(root);
    await for (final entity in base.list(recursive: true, followLinks: false)) {
      if (entity is Link || system.isReparsePoint(entity.path)) return false;
      if (entity is Directory) continue;
      final relative = entity.path
          .substring(base.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (!expected.remove(relative)) return false;
    }
    return expected.isEmpty;
  }

  Future<bool> _bundleMatches(String root, AppUpdateKind kind) async {
    if (await _type(root) != FileSystemEntityType.directory ||
        system.isReparsePoint(root) ||
        !await _owned(root)) {
      return false;
    }
    final mac = kind == AppUpdateKind.macosTarball;
    if (mac) {
      for (final sub in ['Contents', 'Contents/MacOS', 'Contents/Resources']) {
        if (await _type('$root/$sub') != FileSystemEntityType.directory) {
          return false;
        }
      }
    }
    if (!mac && !await _onlyPackageFiles(root)) return false;
    final exe = mac
        ? 'Contents/MacOS/finepost_desktop'
        : kind == AppUpdateKind.windowsPortable
        ? 'finepost_desktop.exe'
        : 'finepost_desktop';
    return await _type('$root/$exe') == FileSystemEntityType.file &&
        !system.isReparsePoint('$root/$exe') &&
        await _marker(mac ? '$root/Contents/Resources' : root) == kind;
  }

  @override
  Future<AppUpdateInstallMode> mode(AppUpdateArtifact artifact) async {
    final kind = artifact.kind;
    if (!_matches(kind) ||
        await readInstallKind(executable) != kind ||
        !appUpdateKindArches[kind]!.contains(artifact.arch)) {
      return AppUpdateInstallMode.notifyOnly;
    }
    final fallback = kind == AppUpdateKind.linuxTarball
        ? AppUpdateInstallMode.notifyOnly
        : AppUpdateInstallMode.revealFile;
    try {
      if (!await _safeRoot()) return fallback;
      if (kind == AppUpdateKind.windowsInstaller) {
        return await system.writable(_root)
            ? AppUpdateInstallMode.automatic
            : fallback;
      }
      if (!await _bundleMatches(_root, kind)) {
        return AppUpdateInstallMode.revealFile;
      }
      if (!await system.writable(Directory(_root).parent.path)) {
        return AppUpdateInstallMode.revealFile;
      }
      for (final path in [_old, _fresh, _journal.path]) {
        if (await _type(path) != FileSystemEntityType.notFound) return fallback;
      }
      return AppUpdateInstallMode.automatic;
    } catch (_) {
      return fallback;
    }
  }

  @override
  Future<void> verify(String path, AppUpdateArtifact artifact) async {
    try {
      if (await _type(path) != FileSystemEntityType.file ||
          system.isReparsePoint(path) ||
          await File(path).length() != artifact.size) {
        throw const AppUpdateFailure(AppUpdateCode.size);
      }
      if (await sha256OfFile(path) != artifact.sha256) {
        throw const AppUpdateFailure(AppUpdateCode.checksum);
      }
    } on FileSystemException {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }

  Future<void> _prepare() async {
    try {
      if (await beforeApply().timeout(_timeout)) return;
    } on AppUpdateFailure {
      rethrow;
    } catch (_) {
      // Failure to obtain exclusive access is a hard stop.
    }
    throw const AppUpdateFailure(AppUpdateCode.activeWorkBusy);
  }

  @override
  Future<void> install(
    String path,
    AppUpdateArtifact artifact,
    AppUpdatePayload payload,
  ) async {
    if (await mode(artifact) != AppUpdateInstallMode.automatic) {
      throw _unsupported;
    }
    try {
      if (!payload.artifacts.any(
        (a) =>
            a.kind == artifact.kind &&
            a.arch == artifact.arch &&
            a.fileName == artifact.fileName &&
            a.size == artifact.size &&
            a.sha256 == artifact.sha256 &&
            a.url == artifact.url,
      )) {
        throw const AppUpdateFailure(AppUpdateCode.packageMismatch);
      }
      if (artifact.kind == AppUpdateKind.windowsInstaller) {
        await verify(path, artifact);
        await _prepare();
        await verify(path, artifact);
        await system.startDetached(path, const [
          '/VERYSILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
          '/relaunch=1',
        ]);
      } else {
        await _replace(path, artifact, payload);
      }
    } on AppUpdateFailure {
      rethrow;
    } on FileSystemException {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    } catch (_) {
      throw const AppUpdateFailure(AppUpdateCode.installFailed);
    }
    system.exitApp();
  }

  Future<void> _stage(
    String path,
    AppUpdateArtifact artifact,
    String version,
  ) async {
    final kind = artifact.kind;
    final portable = kind == AppUpdateKind.windowsPortable;
    final mac = kind == AppUpdateKind.macosTarball;
    final temp = await Directory(_root).parent.createTemp('.finepost-stage-');
    try {
      // Extract from the same private snapshot that was hashed. The shared
      // download cache can be replaced by another running instance.
      if (await _type(path) != FileSystemEntityType.file ||
          system.isReparsePoint(path) ||
          await File(path).length() != artifact.size) {
        throw const AppUpdateFailure(AppUpdateCode.size);
      }
      final snapshot = await File(path).copy('${temp.path}/package');
      await verify(snapshot.path, artifact);
      final out = '${temp.path}/archive';
      final name = appUpdateFileName(kind, version);
      final extension = portable ? '.zip' : '.tar.gz';
      final top = name.substring(0, name.length - extension.length);
      final relative = mac ? '$top/finepost_desktop.app' : top;
      final bundle = '$out/$relative';
      final exe = mac
          ? 'Contents/MacOS/finepost_desktop'
          : portable
          ? 'finepost_desktop.exe'
          : 'finepost_desktop';
      if (portable) {
        await extractZip(snapshot.path, out);
      } else {
        final executablePaths = await extractTarGz(
          snapshot.path,
          out,
          allowIntraRootRelativeSymlinks: mac,
        );
        if (!executablePaths.contains('$relative/$exe')) throw _unsafe;
        await system.makeExecutable([
          for (final p in executablePaths) '$out/$p',
        ]);
      }
      final entries = await Directory(out).list(followLinks: false).toList();
      if (entries.length != 1 ||
          entries.single is! Directory ||
          entries.single.uri.pathSegments.where((p) => p.isNotEmpty).last !=
              top ||
          !await _bundleMatches(bundle, kind)) {
        throw _unsafe;
      }
      await system.move(bundle, _fresh);
    } finally {
      await temp.delete(recursive: true);
    }
  }

  Future<void> _replace(
    String path,
    AppUpdateArtifact artifact,
    AppUpdatePayload payload,
  ) async {
    final kind = artifact.kind;
    final portable = kind == AppUpdateKind.windowsPortable;
    final journal = _journal;
    var recorded = false;
    await _stage(path, artifact, payload.version);
    try {
      await _prepare();
      if (!await _safeRoot() ||
          !await _bundleMatches(_root, kind) ||
          !await _bundleMatches(_fresh, kind)) {
        throw _unsupported;
      }
      await journal.create(exclusive: true);
      recorded = true;
      await journal.writeAsString(
        jsonEncode({'version': 1, 'kind': kind.wire, 'build': payload.build}),
        flush: true,
      );
      if (portable) {
        await _launchPortable(payload.build);
        return;
      }
      await system.move(_root, _old);
      var swapped = false;
      try {
        await system.move(_fresh, _root);
        swapped = true;
        if (kind == AppUpdateKind.macosTarball) {
          await system.startDetached('open', ['-n', _root]);
        } else {
          await system.startDetached(
            '$_root/finepost_desktop',
            const [],
            workingDirectory: _root,
          );
        }
      } catch (_) {
        if (swapped) {
          await system.move(_root, _fresh);
        }
        await system.move(_old, _root);
        rethrow;
      }
    } catch (_) {
      // Keep both copies and the journal if rollback itself failed.
      if (await _type(_old) == FileSystemEntityType.notFound) {
        if (recorded) await journal.delete();
        if (await _bundleMatches(_fresh, kind)) {
          await Directory(_fresh).delete(recursive: true);
        }
      }
      rethrow;
    }
  }

  Future<void> _launchPortable(int build) async {
    final temp = await updateDirectory();
    final script = File(
      '${temp.path}/apply-portable-$build-${system.processId}.ps1',
    );
    await script.create(exclusive: true);
    try {
      // Windows PowerShell 5 needs a UTF-8 BOM for non-ASCII paths.
      await script.writeAsString(
        '\ufeff${_portableScript(_root, system.processId)}',
        flush: true,
      );
      await system.startDetached('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
      ], workingDirectory: temp.path);
    } catch (_) {
      await script.delete();
      rethrow;
    }
  }

  @override
  Future<void> reveal(String path) =>
      revealDownloadedFile(path, system: system);

  @override
  Future<void> finishStartup({required int runningBuild}) async {
    final kind = await readInstallKind(executable);
    if (kind == null ||
        kind == AppUpdateKind.windowsInstaller ||
        !_matches(kind)) {
      return;
    }
    try {
      if (await _type(_journal.path) != FileSystemEntityType.file ||
          system.isReparsePoint(_journal.path) ||
          await _journal.length() > 512 ||
          !await _owned(_journal.path) ||
          !await _safeRoot() ||
          !await _bundleMatches(_root, kind)) {
        return;
      }
      final data = jsonDecode(await _journal.readAsString());
      if (data is! Map<String, Object?> ||
          data['version'] != 1 ||
          data['kind'] != kind.wire ||
          data['build'] is! int ||
          data['build'] != runningBuild) {
        return;
      }
      if (await _type(_old) != FileSystemEntityType.notFound) {
        if (!await _bundleMatches(_old, kind)) return;
        await Directory(_old).delete(recursive: true);
      }
      await _journal.delete();
    } catch (_) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }
}

String _portableScript(String root, int oldPid) {
  if (_unsafeWindowsPath.hasMatch(root)) throw _unsupported;
  final literal = root.replaceAll("'", "''");
  return "\$current = '$literal'\n\$oldPid = $oldPid\n"
      r'''
$ErrorActionPreference = 'Stop'
try {
  $process = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
  if ($process -and -not $process.WaitForExit(20000)) { exit 1 }
  $old = $current + '.old'
  $fresh = $current + '.new'
  foreach ($dir in @($current, $fresh)) {
    if ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { exit 1 }
  }
  $moved = $false
  $swapped = $false
  try {
    [IO.Directory]::Move($current, $old)
    $moved = $true
    [IO.Directory]::Move($fresh, $current)
    $swapped = $true
    Start-Process -FilePath ([IO.Path]::Combine($current, 'finepost_desktop.exe')) -WorkingDirectory $current
  } catch {
    # Never discard either copy if rollback itself fails.
    if ($swapped) { [IO.Directory]::Move($current, $fresh) }
    if ($moved) { [IO.Directory]::Move($old, $current) }
    if ([IO.Directory]::Exists($current) -and -not [IO.Directory]::Exists($old)) {
      [IO.Directory]::Delete($fresh, $true)
      [IO.File]::Delete($current + '.update-journal.json')
      Start-Process -FilePath ([IO.Path]::Combine($current, 'finepost_desktop.exe')) -WorkingDirectory $current
    }
    throw
  }
} finally {
  Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
}
''';
}
