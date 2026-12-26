import 'dart:convert';
import 'dart:io';

import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

import 'archives.dart';
import 'support.dart';

final class FakeSystem extends DesktopSystem {
  @override
  String os = 'linux';
  bool allowWrite = true, reparse = false, failMove = false, failStart = false;
  int owner = 1000;
  final events = <String>[];
  List<String> args = [];
  @override
  int get processId => 1234;
  @override
  Future<int?> currentUid() async => 1000;
  @override
  Future<int?> ownerUid(String path) async => owner;
  @override
  Future<bool> writable(String directory) async => allowWrite;
  @override
  bool isReparsePoint(String path) => reparse;
  @override
  Future<void> makeExecutable(List<String> paths) async {
    if (!Platform.isWindows) await super.makeExecutable(paths);
  }

  @override
  Future<void> move(String from, String to) async {
    if (failMove && from.endsWith('.new')) throw const FileSystemException();
    await super.move(from, to);
  }

  @override
  Future<void> startDetached(
    String command,
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    if (failStart) throw const ProcessException('failed', []);
    events.add(command);
    args = arguments;
  }

  @override
  void exitApp() => events.add('exit');
}

void main() {
  late Directory temp;
  late FakeSystem system;
  late DesktopAppUpdateInstaller installer;
  late AppUpdateArtifact asset;
  late String root, exe, marker;
  late File archive;
  var busy = false;
  setUp(() async {
    busy = false;
    system = FakeSystem();
    temp = await Directory.systemTemp.createTemp(r"FinePost's tests $folder ");
    IOOverrides.global = TempOverride(temp);
  });
  tearDown(() async {
    IOOverrides.global = null;
    await temp.delete(recursive: true);
  });

  Future<void> setup(
    AppUpdateKind kind, {
    bool dataInside = false,
    bool invalid = false,
  }) async {
    final mac = kind == AppUpdateKind.macosTarball;
    final portable = kind == AppUpdateKind.windowsPortable;
    final setup = kind == AppUpdateKind.windowsInstaller;
    system.os = mac
        ? 'macos'
        : (portable || setup)
        ? 'windows'
        : 'linux';
    root = '${temp.path}/${mac ? 'finepost_desktop.app' : 'FinePost'}';
    exe = mac
        ? 'Contents/MacOS/finepost_desktop'
        : (portable || setup)
        ? 'finepost_desktop.exe'
        : 'finepost_desktop';
    marker = mac ? 'Contents/Resources/install-kind' : 'install-kind';
    File('$root/$exe')
      ..createSync(recursive: true)
      ..writeAsStringSync('old');
    File('$root/$marker')
      ..createSync(recursive: true)
      ..writeAsStringSync('${kind.wire}\n');
    installer = DesktopAppUpdateInstaller(
      executable: '$root/$exe',
      system: system,
      protectedDataDirs: [
        if (dataInside) '$root/user/vault.enc' else '${temp.path}/db',
      ],
      beforeApply: () async {
        system.events.add('flush');
        return !busy;
      },
    );
    final name = appUpdateFileName(kind, '1.2.3');
    archive = File('${temp.path}/$name');
    final prefix = invalid
        ? 'bad'
        : mac
        ? 'finepost-1.2.3-macos-arm64/finepost_desktop.app'
        : portable
        ? 'finepost-1.2.3-windows-x64'
        : 'finepost-1.2.3-linux-x64';
    final files = {'$prefix/$exe': 'new', '$prefix/$marker': '${kind.wire}\n'};
    if (!mac && !setup) {
      final inventory = jsonEncode([exe, marker]);
      File('$root/install-files.json').writeAsStringSync(inventory);
      files['$prefix/install-files.json'] = inventory;
    }
    archive.writeAsBytesSync(
      setup
          ? [1, 2]
          : portable
          ? zip(files, deflate: true)
          : tarGz([
              for (final f in files.entries)
                entry(
                  f.key,
                  data: utf8.encode(f.value),
                  mode: f.key.endsWith(exe) ? 493 : 420,
                ),
            ]),
    );
    asset = artifact(
      kind,
      mac ? 'arm64' : 'x64',
      size: archive.lengthSync(),
      sha256: await sha256OfFile(archive.path),
    );
  }

  Future<void> apply() =>
      installer.install(archive.path, asset, payload(artifacts: [asset]));
  Future<void> confirm() async {
    final journal = File('$root.update-journal.json');
    expect(File('$root/$exe').readAsStringSync(), 'new');
    expect(File('$root.old/$exe').readAsStringSync(), 'old');
    await installer.finishStartup(runningBuild: 10202);
    expect(journal.existsSync(), isTrue);
    expect(Directory('$root.old').existsSync(), isTrue);
    await installer.finishStartup(runningBuild: 10203);
    expect(journal.existsSync(), isFalse);
    expect(Directory('$root.old').existsSync(), isFalse);
  }

  test('Linux staged replacement, relaunch and confirmation', () async {
    await setup(AppUpdateKind.linuxTarball);
    expect(await installer.mode(asset), AppUpdateInstallMode.automatic);
    await apply();
    expect(system.events.first, 'flush');
    expect(system.events[1], endsWith('finepost_desktop'));
    expect(system.events.last, 'exit');
    await confirm();
  });
  test('macOS swaps only the .app, then open -n and confirm', () async {
    await setup(AppUpdateKind.macosTarball);
    expect(await readInstallKind('$root/$exe'), AppUpdateKind.macosTarball);
    await apply();
    expect(system.events, ['flush', 'open', 'exit']);
    expect(system.args, ['-n', File('$root/$exe').parent.parent.parent.path]);
    await confirm();
  });
  for (final failure in ['busy', 'move', 'start', 'layout', 'tamper']) {
    test('Linux preserves original on $failure', () async {
      await setup(AppUpdateKind.linuxTarball, invalid: failure == 'layout');
      system.failMove = failure == 'move';
      system.failStart = failure == 'start';
      busy = failure == 'busy';
      if (failure == 'tamper') archive.writeAsStringSync('bad');
      await expectLater(
        apply(),
        throwsA(
          busy
              ? isA<AppUpdateFailure>().having(
                  (e) => e.code,
                  'code',
                  AppUpdateCode.activeWorkBusy,
                )
              : isA<AppUpdateFailure>(),
        ),
      );
      expect(File('$root/$exe').readAsStringSync(), 'old');
      expect(Directory('$root.new').existsSync(), isFalse);
      expect(Directory('$root.old').existsSync(), isFalse);
      expect(File('$root.update-journal.json').existsSync(), isFalse);
      expect(system.events, isNot(contains('exit')));
    });
  }
  test(
    'read-only Linux can reveal but cannot replace the installation',
    () async {
      await setup(AppUpdateKind.linuxTarball);
      system.allowWrite = false;
      expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
      await expectLater(apply(), throwsA(isA<AppUpdateFailure>()));
      expect(system.events, isEmpty);
    },
  );
  test('Linux requires matching non-root owner and a live marker', () async {
    await setup(AppUpdateKind.linuxTarball);
    for (final owner in [0, 1001]) {
      system.owner = owner;
      expect(await installer.mode(asset), AppUpdateInstallMode.notifyOnly);
    }
    system.owner = 1000;
    File('$root/$marker').deleteSync();
    expect(await installer.mode(asset), AppUpdateInstallMode.notifyOnly);
  });
  test(
    'a real symlinked install directory cannot be replaced',
    () async {
      await setup(AppUpdateKind.linuxTarball);
      final link = Link('$root-link')..createSync(root);
      final linked = DesktopAppUpdateInstaller(
        executable: '${link.path}/$exe',
        system: system,
        beforeApply: () async => true,
      );
      expect(await linked.mode(asset), AppUpdateInstallMode.notifyOnly);
    },
    skip: Platform.isWindows,
  );

  for (final kind in [
    AppUpdateKind.windowsPortable,
    AppUpdateKind.linuxTarball,
  ]) {
    test('$kind keeps mixed directories and unexpected backup files', () async {
      await setup(kind);
      final userFile = File('$root/personal.txt')..writeAsStringSync('keep');
      expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
      userFile.deleteSync();
      await apply();
      if (kind == AppUpdateKind.windowsPortable) {
        await system.move(root, '$root.old');
        await system.move('$root.new', root);
      }
      final late = File('$root.old/data/personal.txt')
        ..createSync(recursive: true);
      await installer.finishStartup(runningBuild: 10203);
      expect(late.existsSync(), isTrue);
    });
  }

  test('macOS launcher rejection rolls the app back', () async {
    await setup(AppUpdateKind.macosTarball);
    system.failStart = true;
    await expectLater(apply(), throwsA(isA<AppUpdateFailure>()));
    expect(File('$root/$exe').readAsStringSync(), 'old');
    expect(Directory('$root.old').existsSync(), isFalse);
    expect(Directory('$root.new').existsSync(), isFalse);
  });

  test('startup never removes a protected or foreign backup', () async {
    await setup(AppUpdateKind.linuxTarball);
    await apply();
    final backup = File('$root.old/$exe');
    final protected = DesktopAppUpdateInstaller(
      executable: '$root/$exe',
      system: system,
      protectedDataDirs: ['$root.old/private/db'],
      beforeApply: () async => true,
    );
    await protected.finishStartup(runningBuild: 10203);
    expect(backup.existsSync(), isTrue);
    system.owner = 0;
    await installer.finishStartup(runningBuild: 10203);
    expect(backup.existsSync(), isTrue);
    system.owner = 1000;
    backup.deleteSync();
    await installer.finishStartup(runningBuild: 10203);
    expect(Directory('$root.old').existsSync(), isTrue);
    expect(File('$root.update-journal.json').existsSync(), isTrue);
  });

  test(
    'a substituted stage is never executed or recursively removed',
    () async {
      await setup(AppUpdateKind.linuxTarball);
      installer = DesktopAppUpdateInstaller(
        executable: '$root/$exe',
        system: system,
        beforeApply: () async {
          Directory('$root.new').renameSync('$root.saved');
          Link('$root.new').createSync('$root.saved');
          return true;
        },
      );
      await expectLater(apply(), throwsA(isA<AppUpdateFailure>()));
      expect(File('$root/$exe').readAsStringSync(), 'old');
      expect(File('$root.saved/$exe').existsSync(), isTrue);
      expect(system.events, isEmpty);
    },
    skip: Platform.isWindows,
  );

  test('Inno Setup also refuses protected and reparse roots', () async {
    await setup(AppUpdateKind.windowsInstaller, dataInside: true);
    expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
    await setup(AppUpdateKind.windowsInstaller);
    system.reparse = true;
    expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
  });

  test(
    'portable roots containing control characters never reach PowerShell',
    () async {
      await setup(AppUpdateKind.windowsPortable);
      for (final suffix in ['\n', '\u007f', '\u2019', '\u2028']) {
        final moved = Directory(root).renameSync('$root$suffix');
        final unsafe = DesktopAppUpdateInstaller(
          executable: '${moved.path}/$exe',
          system: system,
          beforeApply: () async => true,
        );
        expect(await unsafe.mode(asset), AppUpdateInstallMode.revealFile);
        moved.renameSync(root);
      }
    },
    skip: Platform.isWindows,
  );

  test('Inno Setup is detached after flush', () async {
    await setup(AppUpdateKind.windowsInstaller);
    await apply();
    expect(system.events, ['flush', archive.path, 'exit']);
    expect(system.args, [
      '/VERYSILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
      '/relaunch=1',
    ]);
  });
  test(
    'portable helper quotes paths, waits, rolls back and self deletes',
    () async {
      await setup(AppUpdateKind.windowsPortable);
      await apply();
      expect(system.events, ['flush', 'powershell.exe', 'exit']);
      expect(system.args.take(7), [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
      ]);
      final script = File(system.args.last);
      expect(
        script.path,
        endsWith('finepost-update/apply-portable-10203-1234.ps1'),
      );
      final text = script.readAsStringSync();
      for (final literal in [
        r"FinePost''s tests $folder",
        r'$oldPid = 1234',
        'WaitForExit(20000)',
        r'Move($current, $old)',
        r'Move($fresh, $current)',
        r'Move($old, $current)',
        r'if ($swapped) { [IO.Directory]::Move($current, $fresh) }',
        r'[IO.Directory]::Delete($fresh, $true)',
        r"[IO.File]::Delete($current + '.update-journal.json')",
        'Start-Process',
        r'Remove-Item -LiteralPath $PSCommandPath',
      ]) {
        expect(text, contains(literal));
      }
      expect(
        text,
        isNot(
          matches(
            RegExp(
              r'Invoke-Expression|EncodedCommand|https?://|WebClient',
              caseSensitive: false,
            ),
          ),
        ),
      );
      // Simulate the detached helper after the process has exited.
      await system.move(root, '$root.old');
      await system.move('$root.new', root);
      await confirm();
    },
  );
  test(
    'protected data inside a portable install prevents replacement',
    () async {
      await setup(AppUpdateKind.windowsPortable, dataInside: true);
      expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
      await expectLater(apply(), throwsA(isA<AppUpdateFailure>()));
      expect(system.events, isEmpty);
    },
  );
  for (final kind in [
    AppUpdateKind.windowsPortable,
    AppUpdateKind.macosTarball,
  ]) {
    test(
      '$kind read-only or reparse fallback, missing marker notify only',
      () async {
        await setup(kind);
        system.allowWrite = false;
        expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
        await installer.reveal(archive.path);
        expect(
          system.events.single,
          kind == AppUpdateKind.windowsPortable ? 'explorer.exe' : 'open',
        );
        system.allowWrite = true;
        system.reparse = true;
        expect(await installer.mode(asset), AppUpdateInstallMode.revealFile);
        File('$root/$marker').deleteSync();
        expect(await installer.mode(asset), AppUpdateInstallMode.notifyOnly);
      },
    );
  }
}
