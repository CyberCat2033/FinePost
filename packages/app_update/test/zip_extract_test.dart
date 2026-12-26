import 'dart:io';

import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

import 'archives.dart';

void main() {
  late Directory root;
  setUp(
    () async => root = await Directory.systemTemp.createTemp('finepost-zip-'),
  );
  tearDown(() => root.delete(recursive: true));
  var i = 0;
  Future<String> extract(
    List<int> data, {
    int maxBytes = 100000,
    int maxEntries = 10,
  }) async {
    final archive = File('${root.path}/archive.zip')..writeAsBytesSync(data);
    final path = '${root.path}/out${i++}';
    await extractZip(
      archive.path,
      path,
      maxBytes: maxBytes,
      maxEntries: maxEntries,
    );
    return path;
  }

  for (final deflate in [false, true]) {
    test('ZIP stored/deflate $deflate including empty files', () async {
      final path = await extract(
        zip({'top/123': '123456789', 'top/empty': ''}, deflate: deflate),
      );
      expect(File('$path/top/123').readAsStringSync(), '123456789');
      expect(File('$path/top/empty').lengthSync(), 0);
    });
  }
  final unsafe = throwsA(
    isA<AppUpdateFailure>().having(
      (e) => e.code,
      'code',
      AppUpdateCode.archiveUnsafe,
    ),
  );
  test(
    'refuses traversal, drives, devices, duplicate aliases and links',
    () async {
      for (final name in [
        '../x',
        '/x',
        'C:bad',
        r'a\..\x',
        'a/b:stream',
        'a/NUL.txt',
        'a/NUL .txt',
        r'a/CONOUT$',
        'a/.. /x',
        'a\u0000x',
      ]) {
        await expectLater(extract(zip({name: 'x'})), unsafe);
      }
      await expectLater(extract(zip({'x': 'a', 'X': 'b'})), unsafe);
      await expectLater(extract(zip({'link': 'x'}, mode: 0xa1ff)), unsafe);
      expect(File('${root.path}/x').existsSync(), isFalse);
    },
  );
  test(
    'refuses bad CRC, truncated EOCD, encrypted and inconsistent headers',
    () async {
      const files = {'file': '123456789'};
      for (final data in [
        zip(files, corrupt: true),
        zip(files, flags: 1),
        zip(files)..removeLast(),
        zip(files)..[30] = 42,
        zip(files)..[8] = 8,
      ]) {
        await expectLater(extract(data), unsafe);
      }
    },
  );
  test(
    'ZIP32 refuses reparse flags, Zip64 local fields and missing descriptors',
    () async {
      const files = {'a': 'x'};
      // Central directory starts after a 30-byte header, name and payload.
      await expectLater(extract(zip(files)..[32 + 39] = 4), unsafe);
      await expectLater(extract(zip(files, flags: 8)), unsafe);
      await expectLater(
        extract(zip(files, flags: 8)..fillRange(18, 22, 255)),
        unsafe,
      );
      final extra = zip(files)..[28] = 4;
      extra.insertAll(31, [1, 0, 0, 0]);
      extra[extra.length - 6] = 36;
      await expectLater(extract(extra), unsafe);
      await expectLater(extract(zip({'a/b/c': ''}), maxEntries: 2), unsafe);
    },
  );

  test(
    'checks both declared and inflated sizes, aggregate and count',
    () async {
      final entries = zip({'one': '1234', 'two': '5678'});
      await expectLater(extract(entries, maxBytes: 7), unsafe);
      await expectLater(extract(entries, maxEntries: 1), unsafe);
      await expectLater(
        extract(zip({'a': 'x' * 20000}, declared: 1, deflate: true)),
        unsafe,
      );
      await expectLater(
        extract(zip({'a': 'x'}, declared: 0xffffffff, deflate: true)),
        unsafe,
      );
    },
  );
}
