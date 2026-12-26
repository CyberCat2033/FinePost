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
  const tg = PlatformKind.telegram;
  const target = TargetDestinationRef(
    platform: tg,
    accountId: 'bot',
    destinationId: 'ch',
  );
  PublishedHashRecord history({
    PlatformKind? platform = tg,
    String? account = 'bot',
    String? destination = 'ch',
    String label = 'Travel',
  }) => PublishedHashRecord(
    sha256: sha,
    label: 'Published',
    platform: platform,
    accountId: account,
    destinationId: destination,
    destinationLabel: label,
  );

  DuplicateMatch check(
    PublishedHashRecord record, {
    TargetDestinationRef active = target,
  }) => DuplicateDetector.checkItem(
    item,
    published: [record],
    activeTargets: [active],
  )!;

  test('destination references and history compare by value', () {
    final ref = TargetDestinationRef(
      platform: tg,
      accountId: 'bot',
      destinationId: 'ch',
    );
    expect(ref, target);
    expect(ref.hashCode, target.hashCode);
    expect(
      ref,
      isNot(const TargetDestinationRef(platform: tg, accountId: 'bot')),
    );
    expect(history(), history());
    expect(history().hashCode, history().hashCode);
    expect(history(account: 'another'), isNot(history()));
    expect(history(destination: 'another'), isNot(history()));
    expect(history(label: 'Other'), isNot(history()));
  });

  test('channel IDs take priority over bot IDs on a compatible platform', () {
    expect(check(history()).scope, DuplicateScope.sameDestination);
    expect(
      check(history(account: 'other')).scope,
      DuplicateScope.sameDestination,
    );
    final other = check(history(destination: 'other'));
    expect(other.scope, DuplicateScope.otherDestination);
    expect(other.matchedPlatform, tg);
    expect(other.matchedDestinationLabel, 'Travel');
    expect(
      check(history(platform: PlatformKind.instagram)).scope,
      DuplicateScope.otherDestination,
    );
    expect(
      check(history(platform: null)).scope,
      DuplicateScope.sameDestination,
    );
  });

  test(
    'missing destinations fall back to accounts or compatible legacy records',
    () {
      const same = DuplicateScope.sameDestination;
      const other = DuplicateScope.otherDestination;
      const bot = TargetDestinationRef(platform: tg, accountId: 'bot');
      expect(check(history(destination: '')).scope, same);
      expect(check(history(), active: bot).scope, same);
      expect(check(history(account: 'other', destination: null)).scope, other);
      expect(check(history(account: null), active: bot).scope, other);
      expect(check(history(account: null, destination: null)).scope, same);
      expect(
        check(history(platform: null, account: '', destination: '')).scope,
        same,
      );
      expect(
        check(
          history(
            platform: PlatformKind.pinterest,
            account: null,
            destination: null,
          ),
        ).scope,
        other,
      );
    },
  );

  test(
    'any selected destination outranks workspace, then other destinations',
    () {
      final other = history(destination: 'other');
      const near = PublishedHashRecord(
        label: 'Near',
        pHash: '0000000000000001',
        platform: tg,
        destinationId: 'ch',
      );
      DuplicateMatch best(List<PublishedHashRecord> records) =>
          DuplicateDetector.checkItem(
            item,
            activeTargets: const [
              TargetDestinationRef(platform: PlatformKind.instagram),
              target,
            ],
            published: records,
            workspaceItems: [copy],
          )!;
      final workspace = best([other]);
      expect(workspace.scope, DuplicateScope.workspace);
      expect(workspace.matchedLabel, copy.fileName);
      expect(workspace.matchedPlatform, isNull);
      expect(workspace.matchedDestinationLabel, isNull);
      final same = best([other, near]);
      expect(same.scope, DuplicateScope.sameDestination);
      expect(same.reason, DuplicateReason.perceptualHash);
      expect(same.hammingDistance, 1);
      final exact = best([other, near, history()]);
      expect(exact.scope, DuplicateScope.sameDestination);
      expect(exact.reason, DuplicateReason.exactSha256);
    },
  );

  test(
    'empty target selection keeps the first published match and metadata',
    () {
      final match = DuplicateDetector.checkItem(
        item,
        published: [
          const PublishedHashRecord(
            pHash: zero,
            label: 'First',
            platform: tg,
            destinationId: 'other',
            destinationLabel: 'Archive',
          ),
          history(),
        ],
        workspaceItems: [copy],
        activeTargets: const [],
      )!;
      expect(match.scope, DuplicateScope.sameDestination);
      expect(match.reason, DuplicateReason.perceptualHash);
      expect(match.matchedLabel, 'First');
      expect(match.matchedPlatform, tg);
      expect(match.matchedDestinationLabel, 'Archive');
    },
  );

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
    expect(match?.scope, DuplicateScope.workspace);
  });

  test('near duplicates honor inclusive and custom thresholds', () {
    final near = copy.copyWith(sha256: null, pHash: '800000000000001f');
    final match = DuplicateDetector.checkItem(item, workspaceItems: [near]);
    expect(match?.reason, DuplicateReason.perceptualHash);
    expect(match?.matchedLabel, 'b.jpg');
    expect(match?.scope, DuplicateScope.workspace);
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
