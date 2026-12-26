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
    final assigned = List.filled(photos.length, false);
    final groups = <PostGroup>[];
    var nextLocked = 0;
    for (var i = 0; i < photos.length; i++) {
      if (assigned[i]) continue;
      assigned[i] = true;
      final component = [i];
      for (var j = 0; j < component.length; j++) {
        final photo = photos[component[j]];
        for (var k = i + 1; k < photos.length; k++) {
          if (!assigned[k] && _matches(photo, photos[k], sensitivity)) {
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

  static bool _matches(MediaItem a, MediaItem b, double sensitivity) {
    final timeA = a.capturedAt;
    final timeB = b.capturedAt;
    final minutes = timeA == null || timeB == null
        ? null
        : (timeA.millisecondsSinceEpoch - timeB.millisecondsSinceEpoch).abs() /
              Duration.millisecondsPerMinute;
    if (minutes != null && minutes >= 120) return false;

    final x = a.embedding;
    final y = b.embedding;
    if (x == null || y == null || x.isEmpty || x.length != y.length) {
      // Without visual evidence, narrow the burst window from 30 to 1 minute.
      return minutes != null && minutes <= 30 - 29 * sensitivity;
    }

    // For normalized vectors the dot product is cosine similarity.
    var similarity = 0.0;
    for (var i = 0; i < x.length; i++) {
      similarity += x[i] * y[i];
    }
    final adjustment = minutes == null ? 0.0 : 0.05 - minutes / 120;
    return similarity + adjustment >= 0.5 + 0.5 * sensitivity;
  }
}
