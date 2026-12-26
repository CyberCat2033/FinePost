import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

import 'archives.dart';

void main() {
  late Directory root;
  setUp(
    () async =>
        root = await Directory.systemTemp.createTemp('finepost-desktop-'),
  );
  tearDown(() => root.delete(recursive: true));

  group('archive extraction', () {
    Future<String> extract(List<Uint8List> entries) async {
      final archive = File('${root.path}/a.tar.gz')
        ..writeAsBytesSync(tarGz(entries));
      try {
        await extractTarGz(archive.path, '${root.path}/out');
        return 'ok';
      } on AppUpdateFailure catch (error) {
        return error.code;
      }
    }

    test(
      'regular files and directories extract with exec bits reported',
      () async {
        final archive = File('${root.path}/a.tar.gz')
          ..writeAsBytesSync(
            tarGz([
              entry('./', type: '5'),
              entry('./top/', type: '5'),
              entry('./top/app', data: [1, 2], mode: 493),
              entry('./top/data/x.txt', data: utf8.encode('x')),
            ]),
          );
        final executables = await extractTarGz(
          archive.path,
          '${root.path}/out',
        );
        expect(executables, ['top/app']);
        expect(File('${root.path}/out/top/data/x.txt').readAsStringSync(), 'x');
      },
    );

    test('a real GNU tar archive extracts', () async {
      final source = Directory('${root.path}/src/finepost-1.2.3-linux-x64/lib')
        ..createSync(recursive: true);
      File('${source.path}/${'long' * 40}.so').writeAsStringSync('so');
      final result = await Process.run('tar', [
        '-czf',
        '${root.path}/real.tar.gz',
        '-C',
        '${root.path}/src',
        '.',
      ]).timeout(const Duration(seconds: 10));
      expect(result.exitCode, 0);
      await extractTarGz('${root.path}/real.tar.gz', '${root.path}/out');
      expect(
        File(
          '${root.path}/out/finepost-1.2.3-linux-x64/lib/${'long' * 40}.so',
        ).existsSync(),
        isTrue,
      );
    });

    test(
      'framework symlinks are opt-in and limited to their own bundle',
      () async {
        const fw = 'top/Demo.app/Contents/Frameworks/A.framework';
        final links = [
          entry('$fw/Versions/A/A', data: [1]),
          entry('$fw/Versions/Current', type: '2', link: 'A'),
          entry('$fw/A', type: '2', link: 'Versions/Current/A'),
        ];
        expect(await extract(links), AppUpdateCode.archiveUnsafe);
        var i = 0;
        Future<String> mac(List<Uint8List> entries, {int limit = 99}) async {
          final archive = File('${root.path}/mac.tgz')
            ..writeAsBytesSync(tarGz(entries));
          final dir = '${root.path}/mac${i++}';
          await extractTarGz(
            archive.path,
            dir,
            allowIntraRootRelativeSymlinks: true,
            maxEntries: limit,
          );
          return dir;
        }

        final path = await mac(links);
        expect(File('$path/$fw/A').readAsBytesSync(), [1]);
        for (final extra in [
          entry('$fw/Versions/Current/unsafe'),
          entry('$fw/bad', type: '2', link: '../../../../outside'),
          entry('$fw/bad', type: '2', link: '/tmp'),
          entry('$fw/bad', type: '1', link: 'A'),
          entry('$fw/bad', type: '2', link: 'bad'),
          entry('$fw/bad', type: '2', link: 'Versions/Current/../A/A'),
        ]) {
          await expectLater(
            mac([...links, extra]),
            throwsA(isA<AppUpdateFailure>()),
          );
        }
        await expectLater(
          mac(links, limit: 2),
          throwsA(isA<AppUpdateFailure>()),
        );
      },
      skip: Platform.isWindows,
    );

    test('unsafe entries are refused', () async {
      final cases = [
        [
          entry('../escape', data: [1]),
        ],
        [
          entry('/etc/passwd', data: [1]),
        ],
        [
          entry('a/../../escape', data: [1]),
        ],
        [entry('link', type: '2', link: '/etc')],
        [entry('hard', type: '1', link: 'a')],
        [entry('fifo', type: '6')],
        [entry('device', type: '3')],
        [entry('a\u0000b')],
        [
          entry('dup', data: [1]),
          entry('dup', data: [2]),
        ],
        [
          entry(r'a\b', data: [1]),
        ],
      ];
      for (final entries in cases) {
        if (Directory('${root.path}/out').existsSync()) {
          Directory('${root.path}/out').deleteSync(recursive: true);
        }
        expect(await extract(entries), AppUpdateCode.archiveUnsafe);
      }
      expect(File('${root.path}/escape').existsSync(), isFalse);
    });

    test('a corrupted header checksum and size caps are refused', () async {
      final bad = entry('a', data: [1]);
      bad[0] = 0x62;
      expect(await extract([bad]), AppUpdateCode.archiveUnsafe);
      final archive = File('${root.path}/big.tar.gz')
        ..writeAsBytesSync(tarGz([entry('a', data: List.filled(2000, 1))]));
      expect(
        () => extractTarGz(archive.path, '${root.path}/big', maxBytes: 1000),
        throwsA(isA<AppUpdateFailure>()),
      );
    });

    test('implicit directories count against the extraction budget', () async {
      final archive = File('${root.path}/deep.tgz')
        ..writeAsBytesSync(tarGz([entry('a/b/c')]));
      await expectLater(
        extractTarGz(archive.path, '${root.path}/out', maxEntries: 2),
        throwsA(isA<AppUpdateFailure>()),
      );
    });

    test('the destination must not exist yet', () async {
      Directory('${root.path}/out').createSync();
      expect(
        await extract([
          entry('a', data: [1]),
        ]),
        AppUpdateCode.archiveUnsafe,
      );
    });

    List<int> paxRecord(String key, List<int> value) {
      final body = [...utf8.encode('$key='), ...value, 0x0a];
      var total = body.length + 2;
      while ('$total '.length + body.length != total) {
        total = '$total '.length + body.length;
      }
      return [...ascii.encode('$total '), ...body];
    }

    test('PAX extended header extracts non-ASCII UTF-8 paths', () async {
      const targetPath = 'dir/файл-🚀.txt';
      final paxBytes = <int>[
        // Non-UTF-8 vendor record before path: must be skipped by byte length.
        ...paxRecord('VENDOR.bin', [0xff, 0xfe, 0x80]),
        ...paxRecord('path', utf8.encode(targetPath)),
        ...paxRecord('mtime', ascii.encode('1700000000')),
      ];
      final archive = File('${root.path}/pax-utf8.tar.gz')
        ..writeAsBytesSync(
          tarGz([
            entry('PaxHeader/x', type: 'x', data: paxBytes),
            entry('placeholder', data: utf8.encode('hello')),
          ]),
        );
      await extractTarGz(archive.path, '${root.path}/out');
      expect(File('${root.path}/out/$targetPath').readAsStringSync(), 'hello');
    });

    test('malformed PAX extended headers are refused cleanly', () async {
      final badPax = <List<int>>[
        ascii.encode('1 '),
        ascii.encode('2 x\n'),
        ascii.encode('0 \n'),
        ascii.encode('+10 path=a\n'),
        ascii.encode('999 path=a\n'),
        // Missing trailing newline: 10 bytes total, ends in 'b' instead of '\n'.
        ascii.encode('10 path=ab'),
        // Missing '=' separator.
        ascii.encode('7 nope\n'),
        // Disallowed linkpath.
        paxRecord('linkpath', ascii.encode('/etc/passwd')),
        paxRecord('size', ascii.encode('4294967296')),
        paxRecord('GNU.sparse.size', ascii.encode('4294967296')),
      ];
      for (final data in badPax) {
        if (Directory('${root.path}/out').existsSync()) {
          Directory('${root.path}/out').deleteSync(recursive: true);
        }
        expect(
          await extract([
            entry('PaxHeader/x', type: 'x', data: data),
            entry('placeholder', data: [1]),
          ]),
          AppUpdateCode.archiveUnsafe,
        );
      }
    });
  });
}
