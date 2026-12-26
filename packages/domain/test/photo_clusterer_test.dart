import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

MediaItem photo(String id, {int? minute = 0, List<double>? vector}) =>
    MediaItem(
      id: id,
      sourcePath: '/$id.jpg',
      fileName: '$id.jpg',
      capturedAt: minute == null ? null : DateTime.utc(2026, 1, 1, 0, minute),
      embedding: vector,
    );

void main() {
  const x = [1.0, 0.0];
  const y = [0.0, 1.0];
  const borderline = [0.8, 0.6];

  test('sensitivity splits borderline frames but keeps identical ones', () {
    final photos = [
      photo('a', vector: x),
      photo('b', vector: borderline),
      photo('c', vector: x),
    ];
    final loose = PhotoClusterer.cluster(photos, sensitivity: 0.2);
    final tight = PhotoClusterer.cluster(photos, sensitivity: 0.9);
    expect(loose.single.mediaIds, ['a', 'b', 'c']);
    expect(tight.map((g) => g.mediaIds), [
      ['a', 'c'],
      ['b'],
    ]);
    expect(tight.first.coverMediaId, 'a');
    expect(tight.first.capturedAt, photos.first.capturedAt);
    expect(tight.map((g) => g.sortOrder), [0, 1]);
    expect(PhotoClusterer.cluster(photos, sensitivity: 0.9), tight);
  });

  test('a connecting photo merges nonadjacent matches in input order', () {
    final photos = [
      photo('x', vector: x),
      photo('y', vector: y),
      photo('bridge', vector: borderline),
    ];
    expect(PhotoClusterer.cluster(photos, sensitivity: 0).single.mediaIds, [
      'x',
      'y',
      'bridge',
    ]);
  });

  test(
    'manual groups keep their identity, cover and drafts without bridging',
    () {
      final locked = PostGroup(
        id: 'album',
        isManualLocked: true,
        sortOrder: 1,
        mediaIds: ['bridge', 'locked'],
        coverMediaId: 'locked',
        drafts: {
          PlatformKind.telegram: PlatformDraft(
            platform: PlatformKind.telegram,
            caption: 'saved',
          ),
        },
      );
      final groups = PhotoClusterer.cluster(
        [
          photo('x', vector: x),
          photo('bridge', vector: borderline),
          photo('locked', vector: y),
          photo('y', vector: y),
        ],
        sensitivity: 0,
        existingGroups: [
          locked,
          PostGroup(id: 'old', mediaIds: ['x', 'y']),
        ],
      );
      expect(groups[1], same(locked));
      expect(groups.map((g) => g.mediaIds), [
        ['x'],
        ['bridge', 'locked'],
        ['y'],
      ]);
    },
  );

  test('empty imports retain locked groups including text-only posts', () {
    final text = PostGroup(id: 'text', isManualLocked: true);
    expect(PhotoClusterer.cluster([], sensitivity: 1), isEmpty);
    expect(
      PhotoClusterer.cluster([], sensitivity: 1, existingGroups: [text]).single,
      same(text),
    );
  });

  test('short bursts gain a bonus and long gaps split identical photos', () {
    final groups = PhotoClusterer.cluster([
      photo('a', vector: x),
      photo('b', minute: 1, vector: borderline),
      photo('c', minute: 40, vector: x),
      photo('d', minute: 240, vector: x),
    ], sensitivity: 0.65);
    expect(groups.map((g) => g.mediaIds), [
      ['a', 'b'],
      ['c'],
      ['d'],
    ]);
  });

  test('time alone groups nearby frames and respects sensitivity', () {
    final photos = [
      photo('a', vector: x),
      photo('b', minute: 5),
      photo('c', minute: 120),
    ];
    expect(
      PhotoClusterer.cluster(photos, sensitivity: 0).map((g) => g.mediaIds),
      [
        ['a', 'b'],
        ['c'],
      ],
    );
    expect(PhotoClusterer.cluster(photos, sensitivity: 1), hasLength(3));
  });

  test('no capture times uses visual evidence only', () {
    final groups = PhotoClusterer.cluster([
      photo('a', minute: null, vector: x),
      photo('b', minute: null, vector: x),
      photo('c', minute: null),
      photo('d', minute: null),
    ], sensitivity: 1);
    expect(groups.map((g) => g.mediaIds), [
      ['a', 'b'],
      ['c'],
      ['d'],
    ]);
  });

  test('empty and mismatched embeddings fall back to capture time', () {
    final items = [
      photo('a', vector: []),
      photo('b', vector: x),
      photo('c', vector: [1]),
    ];
    expect(PhotoClusterer.cluster(items, sensitivity: 1).single.mediaIds, [
      'a',
      'b',
      'c',
    ]);
  });

  test('invalid sensitivity is rejected even with no photos', () {
    for (final value in [-0.01, 1.01, double.nan]) {
      expect(
        () => PhotoClusterer.cluster([], sensitivity: value),
        throwsRangeError,
      );
    }
  });
}
