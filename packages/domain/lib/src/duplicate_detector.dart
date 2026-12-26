import 'models.dart';

enum DuplicateReason { exactSha256, perceptualHash }

final class PublishedHashRecord {
  const PublishedHashRecord({
    this.sha256,
    this.pHash,
    required this.label,
    this.platform,
    this.publishedAt,
    this.remoteUrl,
  });

  final String? sha256;
  final String? pHash;
  final String label;
  final PlatformKind? platform;
  final DateTime? publishedAt;
  final String? remoteUrl;

  @override
  bool operator ==(Object other) =>
      other is PublishedHashRecord &&
      sha256 == other.sha256 &&
      pHash == other.pHash &&
      label == other.label &&
      platform == other.platform &&
      publishedAt == other.publishedAt &&
      remoteUrl == other.remoteUrl;

  @override
  int get hashCode =>
      Object.hash(sha256, pHash, label, platform, publishedAt, remoteUrl);
}

final class DuplicateMatch {
  const DuplicateMatch({
    required this.reason,
    required this.matchedLabel,
    this.hammingDistance = 0,
  });

  final DuplicateReason reason;
  final String matchedLabel;
  final int hammingDistance;
}

abstract final class DuplicateDetector {
  /// Default Hamming threshold for 64-bit dHash/pHash near-duplicate detection.
  static const int defaultMaxHammingDistance = 6;

  /// Computes bit-level Hamming distance between two 16-hex-char 64-bit hashes.
  /// Returns `null` if either hash is missing or malformed.
  static int? hammingDistanceHex64(String? a, String? b) {
    if (a == null || b == null) return null;
    final cleanA = a.trim().toLowerCase();
    final cleanB = b.trim().toLowerCase();
    if (cleanA.length != 16 || cleanB.length != 16) return null;

    final hiA = int.tryParse(cleanA.substring(0, 8), radix: 16);
    final loA = int.tryParse(cleanA.substring(8, 16), radix: 16);
    final hiB = int.tryParse(cleanB.substring(0, 8), radix: 16);
    final loB = int.tryParse(cleanB.substring(8, 16), radix: 16);
    if (hiA == null || loA == null || hiB == null || loB == null) return null;

    return _popcount32(hiA ^ hiB) + _popcount32(loA ^ loB);
  }

  /// Checks [item] against previously published hashes and other workspace items.
  static DuplicateMatch? checkItem(
    MediaItem item, {
    Iterable<PublishedHashRecord> published = const <PublishedHashRecord>[],
    Iterable<MediaItem> workspaceItems = const <MediaItem>[],
    int maxHammingDistance = defaultMaxHammingDistance,
  }) {
    final itemSha = item.sha256?.trim().toLowerCase();
    final itemPhash = item.pHash?.trim().toLowerCase();

    for (final record in published) {
      final recSha = record.sha256?.trim().toLowerCase();
      if (itemSha != null && itemSha.isNotEmpty && recSha == itemSha) {
        return DuplicateMatch(
          reason: DuplicateReason.exactSha256,
          matchedLabel: record.label,
        );
      }
      final dist = hammingDistanceHex64(itemPhash, record.pHash);
      if (dist != null && dist <= maxHammingDistance) {
        return DuplicateMatch(
          reason: DuplicateReason.perceptualHash,
          matchedLabel: record.label,
          hammingDistance: dist,
        );
      }
    }

    for (final other in workspaceItems) {
      if (other.id == item.id) continue;
      final otherSha = other.sha256?.trim().toLowerCase();
      if (itemSha != null && itemSha.isNotEmpty && otherSha == itemSha) {
        return DuplicateMatch(
          reason: DuplicateReason.exactSha256,
          matchedLabel: other.fileName,
        );
      }
      final dist = hammingDistanceHex64(itemPhash, other.pHash);
      if (dist != null && dist <= maxHammingDistance) {
        return DuplicateMatch(
          reason: DuplicateReason.perceptualHash,
          matchedLabel: other.fileName,
          hammingDistance: dist,
        );
      }
    }

    return null;
  }

  static int _popcount32(int value) {
    var x = value & 0xFFFFFFFF;
    var count = 0;
    while (x != 0) {
      x &= x - 1;
      count++;
    }
    return count;
  }
}
