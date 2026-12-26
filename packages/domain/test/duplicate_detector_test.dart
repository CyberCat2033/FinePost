import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const zero = '0000000000000000';
  final sha = 'ab' * 32;
  final item = MediaItem(
    id: 'a',
    sourcePath: '/a.jpg',
    fileName: 'a.jpg',
    sha256: sha,
    pHash: zero,
  );
  final copy = item.copyWith(id: 'b', fileName: 'b.jpg');

  test('counts every Hamming distance across both 32-bit halves', () {
    for (var bits = 0; bits <= 64; bits++) {
      final hash = ((BigInt.one << bits) - BigInt.one)
          .toRadixString(16)
          .padLeft(16, '0');
      expect(DuplicateDetector.hammingDistanceHex64(zero, hash), bits);
      expect(DuplicateDetector.hammingDistanceHex64(hash, zero), bits);
    }
    expect(
      DuplicateDetector.hammingDistanceHex64(
        ' FFFFFFFFFFFFFFFF ',
        'ffffffffffffffff',
      ),
      0,
    );
  });

  test('missing, short, long and non-hex hashes never match', () {
    for (final hash in [null, '', 'abc', '${zero}0', 'z000000000000000']) {
      expect(DuplicateDetector.hammingDistanceHex64(hash, zero), isNull);
      expect(DuplicateDetector.hammingDistanceHex64(zero, hash), isNull);
      expect(
        DuplicateDetector.checkItem(
          item.copyWith(sha256: ' ', pHash: hash),
          workspaceItems: [copy.copyWith(sha256: '', pHash: hash)],
        ),
        isNull,
      );
    }
  });

  test('exact SHA-256 takes precedence for a published copy', () {
    final match = DuplicateDetector.checkItem(
      item,
      published: [
        PublishedHashRecord(
          sha256: ' ${sha.toUpperCase()} ',
          pHash: zero,
          label: 'History',
        ),
      ],
      workspaceItems: [copy],
    );
    expect(match?.reason, DuplicateReason.exactSha256);
    expect(match?.matchedLabel, 'History');
  });

  test('workspace uses filenames and excludes the same item by ID', () {
    expect(
      DuplicateDetector.checkItem(item, workspaceItems: [item.copyWith()]),
      isNull,
    );
    final match = DuplicateDetector.checkItem(
      item,
      workspaceItems: [item, copy],
    );
    expect(match?.reason, DuplicateReason.exactSha256);
    expect(match?.matchedLabel, 'b.jpg');
  });

  test('near duplicates honor inclusive and custom thresholds', () {
    final near = copy.copyWith(sha256: null, pHash: '800000000000001f');
    final match = DuplicateDetector.checkItem(item, workspaceItems: [near]);
    expect(match?.reason, DuplicateReason.perceptualHash);
    expect(match?.matchedLabel, 'b.jpg');
    expect(match?.hammingDistance, 6);
    expect(
      DuplicateDetector.checkItem(
        item,
        workspaceItems: [near],
        maxHammingDistance: 5,
      ),
      isNull,
    );
    const history = [
      PublishedHashRecord(pHash: '800000000000003f', label: 'Published'),
    ];
    expect(DuplicateDetector.checkItem(item, published: history), isNull);
    final published = DuplicateDetector.checkItem(
      item,
      published: history,
      maxHammingDistance: 7,
    );
    expect(published?.matchedLabel, 'Published');
    expect(published?.hammingDistance, 7);
  });
}
