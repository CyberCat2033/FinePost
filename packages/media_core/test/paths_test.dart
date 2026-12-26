import 'dart:io';

import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('finepost-scan-');
  });
  tearDown(() => root.delete(recursive: true));

  test('cache locations are absolute and separate', () {
    expect(p.isAbsolute(defaultThumbnailCacheDir()), isTrue);
    expect(p.isAbsolute(defaultModelCacheDir()), isTrue);
    expect(defaultThumbnailCacheDir(), isNot(defaultModelCacheDir()));
  });

  test(
    'recursive sorted canonical paths strictly follow MVP extensions',
    () async {
      final base = await root.resolveSymbolicLinks();
      for (final name in [
        'z.jpg',
        'b.JPEG',
        'c.png',
        'nested/a.WebP',
        'x.jxl',
        'x.HEIC',
        'y.txt',
        'x.jpg.txt',
        'no_extension',
        '.private.png',
        '.hidden/y.jpg',
      ]) {
        await File(p.join(base, name)).create(recursive: true);
      }
      final input = [
        p.join(base, 'z.jpg'),
        base,
        p.join(base, 'nested'),
        p.join(base, '.hidden/y.jpg'),
        p.join(base, 'missing.png'),
      ];
      final expected = [
        'b.JPEG',
        'c.png',
        'nested/a.WebP',
        'z.jpg',
      ].map((name) => p.normalize(p.join(base, name))).toList()..sort();
      expect(await scanSupportedImagePaths(input), expected);
      expect(await scanSupportedImagePaths(input.reversed), expected);
      expect(await scanSupportedImagePaths([]), isEmpty);
    },
  );

  test(
    'link aliases, cycles, hidden targets and broken links are safe',
    () async {
      final base = await root.resolveSymbolicLinks();
      final photo = await File(p.join(base, 'a.jpg')).create();
      await Link(p.join(base, 'alias.jpg')).create(photo.path);
      await Link(p.join(base, 'loop')).create(base);
      await Link(p.join(base, 'bad.png')).create(p.join(base, 'missing.png'));
      for (final name in ['.hidden.jpg', 'other.jxl']) {
        final file = await File(p.join(base, name)).create();
        await Link(p.join(base, 'alias-$name.jpg')).create(file.path);
      }
      expect(await scanSupportedImagePaths([base]), [photo.path]);
    },
    skip: Platform.isWindows
        ? 'Creating symlinks requires Windows privileges.'
        : false,
  );
}
