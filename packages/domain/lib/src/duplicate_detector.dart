import 'models.dart';

enum DuplicateReason { exactSha256, perceptualHash }

enum DuplicateScope { sameDestination, otherDestination, workspace }

final class TargetDestinationRef {
  const TargetDestinationRef({
    required this.platform,
    this.accountId,
    this.destinationId,
  });

  final PlatformKind platform;
  final String? accountId;
  final String? destinationId;

  bool _matches(PublishedHashRecord record) {
    if (record.platform != null && record.platform != platform) return false;
    final hasDestination = record.destinationId?.isNotEmpty == true;
    final hasAccount = record.accountId?.isNotEmpty == true;
    if (hasDestination && destinationId?.isNotEmpty == true) {
      return record.destinationId == destinationId;
    }
    if (hasAccount && accountId?.isNotEmpty == true) {
      return record.accountId == accountId;
    }
    return !hasDestination && !hasAccount;
  }

  @override
  bool operator ==(Object other) =>
      other is TargetDestinationRef &&
      platform == other.platform &&
      accountId == other.accountId &&
      destinationId == other.destinationId;

  @override
  int get hashCode => Object.hash(platform, accountId, destinationId);
}

final class PublishedHashRecord {
  const PublishedHashRecord({
    this.sha256,
    this.pHash,
    required this.label,
    this.platform,
    this.accountId,
    this.destinationId,
    this.destinationLabel,
    this.publishedAt,
    this.remoteUrl,
  });

  final String? sha256;
  final String? pHash;
  final String label;
  final PlatformKind? platform;
  final String? accountId;
  final String? destinationId;
  final String? destinationLabel;
  final DateTime? publishedAt;
  final String? remoteUrl;

  @override
  bool operator ==(Object other) =>
      other is PublishedHashRecord &&
      sha256 == other.sha256 &&
      pHash == other.pHash &&
      label == other.label &&
      platform == other.platform &&
      accountId == other.accountId &&
      destinationId == other.destinationId &&
      destinationLabel == other.destinationLabel &&
      publishedAt == other.publishedAt &&
      remoteUrl == other.remoteUrl;

  @override
  int get hashCode => Object.hash(
    sha256,
    pHash,
    label,
    platform,
    accountId,
    destinationId,
    destinationLabel,
    publishedAt,
    remoteUrl,
  );
}

final class DuplicateMatch {
  const DuplicateMatch({
    required this.reason,
    required this.matchedLabel,
    this.hammingDistance = 0,
    this.scope = DuplicateScope.sameDestination,
    this.matchedPlatform,
    this.matchedDestinationLabel,
  });

  final DuplicateReason reason;
  final String matchedLabel;
  final int hammingDistance;
  final DuplicateScope scope;
  final PlatformKind? matchedPlatform;
  final String? matchedDestinationLabel;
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
    Iterable<TargetDestinationRef> activeTargets =
        const <TargetDestinationRef>[],
    int maxHammingDistance = defaultMaxHammingDistance,
  }) {
    final itemSha = item.sha256?.trim().toLowerCase();
    final itemPhash = item.pHash?.trim().toLowerCase();

    final hasTargets = activeTargets.isNotEmpty;
    DuplicateMatch? sameDestination;
    DuplicateMatch? otherDestination;
    for (final record in published) {
      final exact =
          itemSha != null &&
          itemSha.isNotEmpty &&
          record.sha256?.trim().toLowerCase() == itemSha;
      final dist = exact ? 0 : hammingDistanceHex64(itemPhash, record.pHash);
      if (dist == null || (!exact && dist > maxHammingDistance)) continue;

      final same =
          !hasTargets || activeTargets.any((target) => target._matches(record));
      final match = DuplicateMatch(
        reason: exact
            ? DuplicateReason.exactSha256
            : DuplicateReason.perceptualHash,
        matchedLabel: record.label,
        hammingDistance: dist,
        scope: same
            ? DuplicateScope.sameDestination
            : DuplicateScope.otherDestination,
        matchedPlatform: record.platform,
        matchedDestinationLabel: record.destinationLabel,
      );
      // Without a target selection, keep the original first-match order.
      if (!hasTargets || (same && exact)) return match;
      if (same) {
        sameDestination ??= match;
      } else {
        otherDestination ??= match;
      }
    }
    if (sameDestination != null) return sameDestination;

    for (final other in workspaceItems) {
      if (other.id == item.id) continue;
      final otherSha = other.sha256?.trim().toLowerCase();
      if (itemSha != null && itemSha.isNotEmpty && otherSha == itemSha) {
        return DuplicateMatch(
          reason: DuplicateReason.exactSha256,
          matchedLabel: other.fileName,
          scope: DuplicateScope.workspace,
        );
      }
      final dist = hammingDistanceHex64(itemPhash, other.pHash);
      if (dist != null && dist <= maxHammingDistance) {
        return DuplicateMatch(
          reason: DuplicateReason.perceptualHash,
          matchedLabel: other.fileName,
          scope: DuplicateScope.workspace,
          hammingDistance: dist,
        );
      }
    }

    return otherDestination;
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
