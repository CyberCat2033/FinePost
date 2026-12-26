import 'dart:math';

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

  test('Studio demo keeps p1 and p2 and splits p3 at 85 percent', () {
    final photos = [
      photo('p1', vector: [1, 0, 0, 0]),
      photo('p2', minute: 6, vector: [0.998, 0.06321392, 0, 0]),
      photo('p3', minute: 16, vector: [0.962, -0.06, 0.26637567, 0]),
    ];
    for (final sensitivity in [0.84, 0.8499]) {
      expect(
        PhotoClusterer.cluster(
          photos,
          sensitivity: sensitivity,
        ).single.mediaIds,
        ['p1', 'p2', 'p3'],
      );
    }
    for (final sensitivity in [0.85, 0.95]) {
      expect(
        PhotoClusterer.cluster(
          photos,
          sensitivity: sensitivity,
        ).map((group) => group.mediaIds),
        [
          ['p1', 'p2'],
          ['p3'],
        ],
      );
    }
  });

  List<double> vector(int size, double cosine) => List.filled(size, 0.0)
    ..[0] = cosine
    ..[1] = sqrt(1 - cosine * cosine);

  test(
    'SigLIP uses sensitivity, a gentle time bonus and a three-hour cutoff',
    () {
      for (final size in [256, 512, 768]) {
        bool matches(double cosine, int? minute, {double sensitivity = 0.72}) =>
            PhotoClusterer.cluster([
              photo('a', vector: vector(size, 1)),
              photo('b', minute: minute, vector: vector(size, cosine)),
            ], sensitivity: sensitivity).length ==
            1;
        expect(matches(0.5, 1), isFalse);
        expect(matches(0.7, 10), isTrue);
        expect(matches(0.7, null), isFalse);
        expect(matches(0.7, 10, sensitivity: 1), isFalse);
        expect(matches(0.75, 120), isFalse);
        expect(matches(0.92, 179), isTrue);
        expect(matches(1, 180), isFalse);
      }
    },
  );

  test(
    'named SigLIP uses the new scale and visual_hist_v1 keeps its scale',
    () {
      for (final model in ['SigLIP-q8', 'visual_hist_v1']) {
        final photos = [
          photo('a', vector: x).copyWith(embeddingModel: model),
          photo('b', vector: vector(2, 0.7)).copyWith(embeddingModel: model),
        ];
        expect(
          PhotoClusterer.cluster(photos, sensitivity: 0.72),
          hasLength(model == 'visual_hist_v1' ? 2 : 1),
        );
      }
    },
  );

  test('legacy SigLIP imports match only the same re-embedding model', () {
    final imported = photo(
      'a',
      minute: null,
      vector: x,
    ).copyWith(embeddingModel: 'siglip-onnx');
    final reembedded = photo(
      'b',
      minute: null,
      vector: x,
    ).copyWith(embeddingModel: 'siglip-base-patch16-224-q8');
    final other = photo(
      'c',
      minute: null,
      vector: x,
    ).copyWith(embeddingModel: 'siglip-other');
    final groups = PhotoClusterer.cluster([
      imported,
      reembedded,
      other,
    ], sensitivity: 1);
    expect(groups.map((group) => group.mediaIds), [
      ['a', 'b'],
      ['c'],
    ]);
  });

  test('incompatible models use time alone, even at equal dimensions', () {
    final a = photo('a', vector: x).copyWith(embeddingModel: 'siglip');
    for (final minute in [1, 20, null]) {
      final b = photo(
        'b',
        minute: minute,
        vector: minute == 1 ? y : x,
      ).copyWith(embeddingModel: 'visual_hist_v1');
      expect(
        PhotoClusterer.cluster([a, b], sensitivity: 1),
        hasLength(minute == 1 ? 1 : 2),
      );
    }
  });

  test('regroups 200 in-memory 768-dimensional photos in under 25 ms', () {
    final photos = List.generate(
      200,
      (i) =>
          photo('$i', minute: i, vector: List.filled(768, 0.0)..[i ~/ 10] = 1),
    );
    PhotoClusterer.cluster(photos, sensitivity: 0.5);
    // Median slider update after warm-up avoids isolated JIT/GC pauses.
    final times = <int>[];
    for (var i = 0; i < 5; i++) {
      final timer = Stopwatch()..start();
      final groups = PhotoClusterer.cluster(photos, sensitivity: 0.72);
      timer.stop();
      expect(groups, hasLength(20));
      times.add(timer.elapsedMicroseconds);
    }
    times.sort();
    expect(times[2], lessThan(25000), reason: 'Timings (µs): $times');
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
