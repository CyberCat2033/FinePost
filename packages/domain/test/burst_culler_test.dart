import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const zero = '0000000000000000';
  final start = DateTime.utc(2026);
  MediaItem shot(
    String id,
    double? score, {
    String? hash,
    int? ms,
    int width = 100,
    int height = 100,
  }) => MediaItem(
    id: id,
    fileName: '$id.jpg',
    sourcePath: '/images/$id.jpg',
    sharpnessScore: score,
    pHash: hash,
    width: width,
    height: height,
    capturedAt: ms == null ? null : start.add(Duration(milliseconds: ms)),
  );

  test('legacy defaults, wire names, probe and nullable copies', () {
    final item = shot('a', null);
    expect(item.isCulled, isFalse);
    expect(item.cullReason, isNull);
    expect(item.burstGroupId, isNull);
    expect(
      MediaProbeResult(sourcePath: 'a', fileName: 'a').sharpnessScore,
      isNull,
    );
    expect(
      MediaProbeResult(
        sourcePath: 'a',
        fileName: 'a',
        sharpnessScore: 4.5,
      ).sharpnessScore,
      4.5,
    );
    expect(CullReason.values.map((r) => r.wireName), [
      'blurry',
      'burst_duplicate',
      'manual',
    ]);
    final culled = item.copyWith(
      isCulled: true,
      cullReason: CullReason.manual,
      sharpnessScore: 22.0,
      burstGroupId: 'old',
    );
    expect(culled.copyWith(), culled);
    expect(
      culled.copyWith(
        isCulled: false,
        cullReason: null,
        sharpnessScore: null,
        burstGroupId: null,
      ),
      item,
    );
  });

  test('no recommendations for empty input or a single blurry frame', () {
    expect(BurstCuller.analyze([]).recommendedCullIds, isEmpty);
    expect(BurstCuller.analyze([shot('a', 1)]).recommendedCullIds, isEmpty);
  });

  test('blur threshold is strict and unknown scores are not blurry', () {
    final items = [shot('a', 34.9), shot('b', 35), shot('c', null)];
    final analysis = BurstCuller.analyze(items);
    expect(analysis.blurryIds, {'a'});
    expect(analysis.recommendedCullIds, {'a'});
    expect(analysis.recommendations.single.reason, CullReason.blurry);
    expect(analysis.recommendations.single.bestAlternativeMediaId, isNull);
    expect(
      BurstCuller.analyze(
        items,
        config: const BurstCullingConfig(blurThreshold: 20),
      ).recommendations,
      isEmpty,
    );
  });

  test('all blurry keeps the sharpest by score, area, then input order', () {
    final items = [
      shot('a', 4, width: 900),
      shot('b', 9, width: 200, height: 50),
      shot('c', 9, width: 120),
      shot('d', 9, width: 120),
    ];
    expect(BurstCuller.analyze(items).recommendedCullIds, {'a', 'b', 'd'});
    final burst = BurstCuller.analyze([
      for (final item in items) item.copyWith(pHash: zero),
    ]);
    expect(burst.clusters.single.bestMediaId, 'c');
    expect(burst.blurryIds, {'a', 'b', 'c', 'd'});
    expect(burst.recommendedCullIds, {'a', 'b', 'd'});
    expect(
      burst.recommendations.every((r) => r.reason == CullReason.burstDuplicate),
      isTrue,
    );
  });

  test(
    '64-bit distance and subsecond capture gap enforce inclusive bounds',
    () {
      final items = [
        shot('near', 40, hash: 'F00000000000000f', ms: 0),
        shot('best', 100, hash: zero, ms: 8000),
        shot('late', 80, hash: zero, ms: 16001),
        shot('distant', 60, hash: '00FF000000000010', ms: 1),
      ];
      final result = BurstCuller.analyze(items);
      expect(result.clusters.single.bestMediaId, 'best');
      expect(result.recommendedCullIds, {'near'});
      final match = result.recommendations.single;
      expect(match.reason, CullReason.burstDuplicate);
      expect(match.bestAlternativeMediaId, 'best');
      expect(match.hammingDistance, 8);
      expect(
        BurstCuller.analyze(
          items,
          config: const BurstCullingConfig(burstHammingThreshold: 7),
        ).clusters,
        isEmpty,
      );
      expect(
        BurstCuller.analyze(
          items,
          config: const BurstCullingConfig(burstMaxGapSeconds: 7),
        ).clusters,
        isEmpty,
      );
      expect(
        BurstCuller.analyze(
          [
            shot('one', 90, hash: zero),
            shot('two', 80, hash: 'FFFFFFFFFFFFFFFF'),
          ],
          config: const BurstCullingConfig(burstHammingThreshold: 64),
        ).recommendations.single.hammingDistance,
        64,
      );
    },
  );

  test('missing times allow matches, malformed hashes and history do not', () {
    final items = [
      shot(
        'a',
        null,
        hash: zero,
        ms: 0,
      ).copyWith(isDuplicate: true, duplicateNote: 'Published'),
      shot('b', null, hash: zero),
      for (final hash in [
        'zzzzzzzzzzzzzzzz',
        '-000000000000000',
        '00',
        'FFFFFFFFFFFFFFFFF',
      ])
        shot(hash, 40, hash: hash).copyWith(sha256: 'same'),
    ];
    final result = BurstCuller.analyze(items);
    expect(result.recommendedCullIds, {'b'});
    final applied = BurstCuller.applyRecommendations(items, result);
    expect(applied.first.isDuplicate, isTrue);
    expect(applied.first.duplicateNote, 'Published');
    expect(applied[1].isDuplicate, isFalse);
    expect(applied[1].burstGroupId, result.clusters.single.id);
    expect(applied.first.burstGroupId, applied[1].burstGroupId);
    expect(applied[1].sourcePath, items[1].sourcePath);
    expect(items[1].isCulled, isFalse);
  });

  test(
    'no transitive match outside keeper gap, independent bursts stay separate',
    () {
      final result = BurstCuller.analyze([
        shot('a', 90, hash: zero, ms: 0),
        shot('b', 80, hash: zero, ms: 7000),
        shot('c', 70, hash: zero, ms: 14000),
        shot('d', 60, hash: zero, ms: 15000),
      ]);
      expect(result.clusters.map((c) => c.bestMediaId), ['a', 'c']);
      expect(result.recommendedCullIds, {'b', 'd'});
      expect(result.recommendations.last.bestAlternativeMediaId, 'c');
    },
  );

  test(
    'manual culls survive analysis, stale recommendations and selective restore',
    () {
      final a = shot('a', 100);
      final b = shot('b', 3);
      final stale = BurstCuller.analyze([a, b]);
      final manual = a.copyWith(isCulled: true, cullReason: CullReason.manual);
      expect(BurstCuller.analyze([manual, b]).recommendedCullIds, isEmpty);
      expect(BurstCuller.applyRecommendations([manual, b], stale), [manual, b]);
      final all = [
        manual,
        b.copyWith(isCulled: true, cullReason: CullReason.manual),
      ];
      expect(activeMediaItems(all), isEmpty);
      expect(restoreCulledItems(all, ids: {'b'}), [manual, b]);
      expect(restoreCulledItems(all), [a, b]);
      final group = PostGroup(id: 'g', mediaIds: ['a', 'b'], coverMediaId: 'a');
      final job = PublishJob(
        runId: 'run',
        group: group,
        mediaItems: [manual, b],
        targets: {},
      );
      expect(job.mediaItems, [b]);
      expect(job.group.mediaIds, ['b']);
      expect(job.group.coverMediaId, 'b');
      expect(group.coverMediaId, 'a');
    },
  );
}
