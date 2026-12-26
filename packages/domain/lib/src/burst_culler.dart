import 'models.dart';

enum CullReason {
  blurry('blurry'),
  burstDuplicate('burst_duplicate'),
  manual('manual');

  const CullReason(this.wireName);
  final String wireName;

  static CullReason? fromWireName(String? value) =>
      values.where((reason) => reason.wireName == value).firstOrNull;
}

final class BurstCullingConfig {
  const BurstCullingConfig({
    this.blurThreshold = 35.0,
    this.burstHammingThreshold = 8,
    this.burstMaxGapSeconds = 8,
  });

  final double blurThreshold;
  final int burstHammingThreshold;
  final int burstMaxGapSeconds;
}

final class BurstCluster {
  BurstCluster({
    required this.id,
    required this.bestMediaId,
    required List<String> mediaIds,
  }) : mediaIds = List.unmodifiable(mediaIds);

  final String id;
  final String bestMediaId;
  final List<String> mediaIds;
}

final class CullRecommendation {
  const CullRecommendation({
    required this.mediaId,
    required this.reason,
    this.bestAlternativeMediaId,
    this.hammingDistance,
  });

  final String mediaId;
  final CullReason reason;
  final String? bestAlternativeMediaId;
  final int? hammingDistance;
}

final class BurstCullAnalysis {
  BurstCullAnalysis({
    required Set<String> blurryIds,
    required List<BurstCluster> clusters,
    required List<CullRecommendation> recommendations,
  }) : blurryIds = Set.unmodifiable(blurryIds),
       clusters = List.unmodifiable(clusters),
       recommendations = List.unmodifiable(recommendations),
       recommendedCullIds = Set.unmodifiable(
         recommendations.map((r) => r.mediaId),
       );

  /// Includes protected keepers and frames also identified as burst duplicates.
  final Set<String> blurryIds;
  final List<BurstCluster> clusters;
  final List<CullRecommendation> recommendations;
  final Set<String> recommendedCullIds;
}

List<MediaItem> activeMediaItems(List<MediaItem> items) =>
    items.where((item) => !item.isCulled).toList();

List<MediaItem> restoreCulledItems(List<MediaItem> items, {Set<String>? ids}) =>
    [
      for (final item in items)
        if (item.isCulled && (ids == null || ids.contains(item.id)))
          item.copyWith(isCulled: false, cullReason: null, burstGroupId: null)
        else
          item,
    ];

abstract final class BurstCuller {
  /// Analyze one group in display order. Already excluded frames stay excluded.
  static BurstCullAnalysis analyze(
    List<MediaItem> items, {
    BurstCullingConfig config = const BurstCullingConfig(),
  }) {
    final active = items
        .where((item) => item.isPhoto && !item.isCulled)
        .toList();
    final blurryIds = {
      for (final item in active)
        if (item.sharpnessScore case final score?
            when score < config.blurThreshold)
          item.id,
    };
    final ranked = active.indexed.toList()
      ..sort((a, b) {
        final score = (b.$2.sharpnessScore ?? double.negativeInfinity)
            .compareTo(a.$2.sharpnessScore ?? double.negativeInfinity);
        if (score != 0) return score;
        final area = (b.$2.width * b.$2.height).compareTo(
          a.$2.width * a.$2.height,
        );
        return area != 0 ? area : a.$1.compareTo(b.$1);
      });
    final pending = {
      for (final item in active) item.id: _parseHash(item.pHash),
    };
    final maxGap = Duration(seconds: config.burstMaxGapSeconds);
    final clusters = <BurstCluster>[];
    final recommendations = <CullRecommendation>[];

    // Compare directly to each keeper. Transitive matches can otherwise
    // recommend a replacement outside the requested distance or time gap.
    for (final (rank, (_, best)) in ranked.indexed) {
      if (!pending.containsKey(best.id)) continue;
      final hash = pending.remove(best.id);
      final members = [best.id];
      if (hash != null) {
        for (final candidate in active) {
          final other = pending[candidate.id];
          if (other == null) continue;
          if (best.capturedAt != null &&
              candidate.capturedAt != null &&
              best.capturedAt!.difference(candidate.capturedAt!).abs() >
                  maxGap) {
            continue;
          }
          final distance =
              _popcount(hash.$1 ^ other.$1) + _popcount(hash.$2 ^ other.$2);
          if (distance > config.burstHammingThreshold) continue;
          pending.remove(candidate.id);
          members.add(candidate.id);
          recommendations.add(
            CullRecommendation(
              mediaId: candidate.id,
              reason: CullReason.burstDuplicate,
              bestAlternativeMediaId: best.id,
              hammingDistance: distance,
            ),
          );
        }
      }
      if (members.length > 1) {
        clusters.add(
          BurstCluster(
            id: 'burst:${best.id}',
            bestMediaId: best.id,
            mediaIds: members,
          ),
        );
      } else if (rank != 0 && blurryIds.contains(best.id)) {
        recommendations.add(
          CullRecommendation(mediaId: best.id, reason: CullReason.blurry),
        );
      }
    }
    return BurstCullAnalysis(
      blurryIds: blurryIds,
      clusters: clusters,
      recommendations: recommendations,
    );
  }

  static List<MediaItem> applyRecommendations(
    List<MediaItem> items,
    BurstCullAnalysis analysis,
  ) {
    final groups = {
      for (final cluster in analysis.clusters)
        for (final id in cluster.mediaIds) id: cluster.id,
    };
    final reasons = {
      for (final r in analysis.recommendations) r.mediaId: r.reason,
    };
    // A previous analysis may have gone stale after a manual exclusion.
    if (!items.any(
      (item) => item.isPhoto && !item.isCulled && !reasons.containsKey(item.id),
    )) {
      return List.of(items);
    }
    return [
      for (final item in items)
        if (item.isCulled || item.isVideo)
          item
        else
          item.copyWith(
            isCulled: reasons.containsKey(item.id),
            cullReason: reasons[item.id],
            burstGroupId: groups[item.id],
          ),
    ];
  }

  static final _hex64 = RegExp(r'^[0-9a-fA-F]{16}$');

  static (int, int)? _parseHash(String? value) {
    final hex = value?.trim();
    if (hex == null || !_hex64.hasMatch(hex)) return null;
    return (
      int.parse(hex.substring(0, 8), radix: 16),
      int.parse(hex.substring(8), radix: 16),
    );
  }

  static int _popcount(int bits) {
    var count = 0;
    while (bits != 0) {
      bits &= bits - 1;
      count++;
    }
    return count;
  }
}
