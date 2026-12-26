import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  test('only Telegram accepts text-only posts', () {
    for (final platform in PlatformKind.values) {
      expect(
        PlatformRules.isPlatformEligible(platform, hasMedia: false),
        platform == PlatformKind.telegram,
      );
      expect(
        PlatformRules.isPlatformEligible(platform, hasMedia: true),
        isTrue,
      );
    }
  });

  test('50 MiB is allowed per file, one byte over is flagged', () {
    const limit = 50 * 1024 * 1024;
    expect(PlatformRules.telegramMaxFileSizeBytes, limit);
    final files = [limit + 1, limit - 1, limit, limit * 2].map(
      (size) => MediaItem(
        id: '$size',
        sourcePath: '/$size.jpg',
        fileName: '$size.jpg',
        fileSizeBytes: size,
      ),
    );
    expect(
      PlatformRules.findOversizedTelegramOriginals(
        files,
      ).map((f) => f.fileSizeBytes),
      [limit + 1, limit * 2],
    );
  });
}
