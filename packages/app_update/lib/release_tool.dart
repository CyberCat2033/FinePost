/// Release-side manifest building and signing, used by
/// `tool/app_update_manifest.dart`. Not part of the app.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';

import 'src/ed25519.dart';
import 'src/github_http.dart';

export 'src/ed25519.dart' show signAppUpdatePayload, appUpdatePublicKeyOf;

/// Environment variable with the base64url 32-byte Ed25519 seed.
const appUpdateSigningKeyVariable = 'FINEPOST_UPDATE_SIGNING_KEY';

final class ReleaseToolFailure implements Exception {
  const ReleaseToolFailure(this.code);
  final String code;
  @override
  String toString() => code;
}

/// `(kind, arch)` of a release file name, null for unrelated files.
(AppUpdateKind, String)? appUpdateArtifactOf(String fileName, String tag) {
  if (!tag.startsWith('v') || fileName.endsWith('.sha256')) return null;
  final version = tag.substring(1);
  if (!appUpdateVersionPattern.hasMatch(version)) return null;
  for (final kind in AppUpdateKind.values) {
    if (fileName == appUpdateFileName(kind, version)) {
      return (kind, appUpdateKindArches[kind]!.single);
    }
  }
  if (fileName.startsWith('finepost-')) {
    throw const ReleaseToolFailure('artifact_name_unknown');
  }
  return null;
}

/// Build the signed description from the two changelogs and release files.
Future<AppUpdatePayload> buildAppUpdatePayload({
  required String channel,
  required String tag,
  required String commit,
  required String notesUrl,
  required String artifactsDirectory,
  required String baseUrl,
  required String changelogDirectory,
  int minSupportedBuild = 0,
  DateTime? releasedAt,
}) async {
  final version = tag.startsWith('v') ? tag.substring(1) : '';
  if (baseUrl.replaceAll(RegExp(r'/+$'), '') !=
      '$appUpdateArtifactUrlPrefix$tag') {
    throw const ReleaseToolFailure('base_url_invalid');
  }
  final changelog = appUpdateChangelogForRelease(
    version: version,
    files: {
      'en': await File('$changelogDirectory/CHANGELOG.md').readAsString(),
      'ru': await File('$changelogDirectory/CHANGELOG.ru.md').readAsString(),
    },
  );
  final artifacts = <AppUpdateArtifact>[];
  final entries = await Directory(
    artifactsDirectory,
  ).list(followLinks: false).where((e) => e is File).toList();
  entries.sort((a, b) => a.path.compareTo(b.path));
  for (final entry in entries) {
    final name = entry.uri.pathSegments.last;
    final parsed = appUpdateArtifactOf(name, tag);
    if (parsed == null) continue;
    final (kind, arch) = parsed;
    artifacts.add(
      AppUpdateArtifact(
        kind: kind,
        arch: arch,
        fileName: name,
        url: '$appUpdateArtifactUrlPrefix$tag/$name',
        size: await (entry as File).length(),
        sha256: await sha256OfFile(entry.path),
      ),
    );
  }
  if (artifacts.isEmpty) throw const ReleaseToolFailure('artifacts_missing');
  final at = (releasedAt ?? DateTime.now()).toUtc();
  final payload = AppUpdatePayload(
    schemaVersion: appUpdateSchemaVersion,
    appId: appUpdateAppId,
    channel: channel,
    version: version,
    build: appUpdateBuildOf(version),
    tag: tag,
    commit: commit,
    releasedAt: DateTime.utc(
      at.year,
      at.month,
      at.day,
      at.hour,
      at.minute,
      at.second,
    ).toIso8601String().replaceAll('.000', ''),
    minSupportedBuild: minSupportedBuild,
    notesUrl: notesUrl,
    changelog: changelog,
    artifacts: artifacts,
  );
  // The same strict parser the app uses: a payload the app would refuse is
  // never written.
  return parseAppUpdatePayload(encodeAppUpdatePayload(payload));
}

Uint8List encodeAppUpdatePayload(AppUpdatePayload payload) =>
    utf8.encode(jsonEncode(payload.toJson()));

/// Reads the seed from [environment] only; never from arguments or files
/// passed on the command line.
Uint8List readSigningSeed(Map<String, String> environment) {
  final value = environment[appUpdateSigningKeyVariable]?.trim();
  if (value == null || value.isEmpty) {
    throw const ReleaseToolFailure('signing_key_missing');
  }
  try {
    final seed = appUpdateBase64Decode(value);
    if (seed.length != 32) {
      seed.fillRange(0, seed.length, 0);
      throw const FormatException();
    }
    return seed;
  } catch (_) {
    throw const ReleaseToolFailure('signing_key_invalid');
  }
}

/// Signs [payload] bytes as they are; with [existing], adds the signature
/// to an envelope over the same bytes (a second key during rotation).
Future<AppUpdateEnvelope> signAppUpdateEnvelope(
  Uint8List payload, {
  required String keyId,
  required Uint8List seed,
  AppUpdateEnvelope? existing,
}) async {
  parseAppUpdatePayload(payload);
  if (!appUpdateKeyId.hasMatch(keyId)) {
    throw const ReleaseToolFailure('key_id_invalid');
  }
  if (existing != null &&
      (!_same(existing.payloadBytes, payload) ||
          existing.signatures.any((s) => s.keyId == keyId))) {
    throw const ReleaseToolFailure('envelope_mismatch');
  }
  final signature = await signAppUpdatePayload(payload, seed);
  final result = AppUpdateEnvelope(payload, [
    ...?existing?.signatures,
    AppUpdateSignature(keyId, signature),
  ]);
  AppUpdateEnvelope.decode(result.encode());
  return result;
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Uint8List newSigningSeed() {
  final random = Random.secure();
  final seed = Uint8List(32);
  for (var i = 0; i < seed.length; i++) {
    seed[i] = random.nextInt(256);
  }
  return seed;
}
