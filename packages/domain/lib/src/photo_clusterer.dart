import 'dart:typed_data';

import 'models.dart';

abstract final class PhotoClusterer {
  /// Connected components in import order. Locked photos never bridge groups.
  static List<PostGroup> cluster(
    List<MediaItem> items, {
    required double sensitivity,
    Iterable<PostGroup> existingGroups = const [],
  }) {
    if (!(sensitivity >= 0 && sensitivity <= 1)) {
      throw RangeError.value(sensitivity, 'sensitivity', 'Expected 0 to 1');
    }
    final locked = existingGroups.where((g) => g.isManualLocked).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final seen = {for (final group in locked) ...group.mediaIds};
    final groupIds = {for (final group in locked) group.id};
    final photos = items.where((item) => seen.add(item.id)).toList();
    // Pack long vectors once for pairwise SIMD dot products.
    final packed = [
      for (final item in photos)
        if (item.embedding case final vector?
            when vector.length >= 256 && vector.length % 4 == 0)
          Float32List.fromList(vector).buffer.asFloat32x4List()
        else
          null,
    ];
    final assigned = List.filled(photos.length, false);
    final groups = <PostGroup>[];
    var nextLocked = 0;
    for (var i = 0; i < photos.length; i++) {
      if (assigned[i]) continue;
      assigned[i] = true;
      final component = [i];
      for (var j = 0; j < component.length; j++) {
        final index = component[j];
        for (var k = i + 1; k < photos.length; k++) {
          if (!assigned[k] &&
              _matches(
                photos[index],
                photos[k],
                sensitivity,
                packed[index],
                packed[k],
              )) {
            assigned[k] = true;
            component.add(k);
          }
        }
      }
      component.sort();
      while (nextLocked < locked.length &&
          locked[nextLocked].sortOrder <= groups.length) {
        groups.add(locked[nextLocked++]);
      }
      final first = photos[i];
      var id = 'auto-${first.id}';
      while (!groupIds.add(id)) {
        id = 'auto-$id';
      }
      groups.add(
        PostGroup(
          id: id,
          mediaIds: [for (final index in component) photos[index].id],
          coverMediaId: first.id,
          capturedAt: first.capturedAt,
          sortOrder: groups.length,
        ),
      );
    }
    return groups..addAll(locked.skip(nextLocked));
  }

  // Older imports stored the backend name instead of the model ID.
  static String? _canonicalModel(String? id) =>
      id == 'siglip-onnx' ? 'siglip-base-patch16-224-q8' : id;

  static bool _matches(
    MediaItem a,
    MediaItem b,
    double sensitivity,
    Float32x4List? packedX,
    Float32x4List? packedY,
  ) {
    final timeA = a.capturedAt;
    final timeB = b.capturedAt;
    final minutes = timeA == null || timeB == null
        ? null
        : (timeA.millisecondsSinceEpoch - timeB.millisecondsSinceEpoch).abs() /
              Duration.millisecondsPerMinute;

    final x = a.embedding;
    final y = b.embedding;
    final modelA = _canonicalModel(a.embeddingModel);
    final modelB = _canonicalModel(b.embeddingModel);
    if (x == null ||
        y == null ||
        x.isEmpty ||
        x.length != y.length ||
        (modelA != null && modelB != null && modelA != modelB)) {
      // Without visual evidence, narrow the burst window from 30 to 1 minute.
      return minutes != null && minutes <= 30 - 29 * sensitivity;
    }

    final siglip =
        x.length >= 256 ||
        (modelA ?? modelB ?? '').toLowerCase().contains('siglip');
    if (minutes != null && minutes >= (siglip ? 180 : 120)) return false;

    // For normalized vectors the dot product is cosine similarity.
    var similarity = 0.0;
    if (packedX != null && packedY != null) {
      var sum = Float32x4.zero();
      for (var i = 0; i < packedX.length; i++) {
        sum += packedX[i] * packedY[i];
      }
      similarity = sum.x + sum.y + sum.z + sum.w;
    } else {
      for (var i = 0; i < x.length; i++) {
        similarity += x[i] * y[i];
      }
    }
    if (siglip) {
      // SigLIP has a wider spread than the demo and histogram vectors.
      final adjustment = minutes == null
          ? 0.0
          : 0.06 - 0.14 * ((minutes - 10) / 110).clamp(0.0, 1.0);
      return similarity + adjustment >= 0.42 + 0.44 * sensitivity;
    }
    final adjustment = minutes == null ? 0.0 : 0.05 - minutes / 120;
    // The unlabeled 4D demo changes groups at whole slider percentages.
    final level = x.length == 4 && modelA == null && modelB == null
        ? (sensitivity * 100).floor() / 100
        : sensitivity;
    return similarity + adjustment >= 0.5 + 0.5 * level;
  }
}
