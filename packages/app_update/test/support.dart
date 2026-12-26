import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_app_update/release_tool.dart';
import 'package:finepost_domain/finepost_domain.dart';

final testSeed = newSigningSeed();
final otherSeed = newSigningSeed();

AppUpdateArtifact artifact(
  AppUpdateKind kind,
  String arch, {
  String tag = 'v1.2.3',
  int size = 4,
  String sha256 =
      '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
}) {
  final name = appUpdateFileName(kind, tag.substring(1));
  return AppUpdateArtifact(
    kind: kind,
    arch: arch,
    fileName: name,
    url: '$appUpdateArtifactUrlPrefix$tag/$name',
    size: size,
    sha256: sha256,
  );
}

AppUpdatePayload payload({
  String version = '1.2.3',
  String channel = 'stable',
  String appId = appUpdateAppId,
  int minSupportedBuild = 0,
  List<AppUpdateArtifact>? artifacts,
}) {
  final tag = 'v$version';
  AppUpdateChangelogEntry entry(String text) => AppUpdateChangelogEntry(
    version: version,
    date: '2026-11-27',
    markdown: text,
  );
  return AppUpdatePayload(
    schemaVersion: 1,
    appId: appId,
    channel: channel,
    version: version,
    build: appUpdateBuildOf(version),
    tag: tag,
    commit: 'a' * 40,
    releasedAt: '2026-11-27T10:00:00Z',
    minSupportedBuild: minSupportedBuild,
    notesUrl: 'https://github.com/CyberCat2033/FinePost/releases/tag/$tag',
    changelog: {
      'en': [entry('### Fixed\n\n- English')],
      'ru': [entry('### Исправлено\n\n- Русский')],
    },
    artifacts:
        artifacts ??
        [
          for (final kind in AppUpdateKind.values)
            artifact(kind, appUpdateKindArches[kind]!.single, tag: tag),
        ],
  );
}

Future<Uint8List> signed(
  AppUpdatePayload value, {
  Uint8List? seed,
  String keyId = 'k1',
}) async {
  final envelope = await signAppUpdateEnvelope(
    encodeAppUpdatePayload(value),
    keyId: keyId,
    seed: seed ?? testSeed,
  );
  return envelope.encode();
}

Future<List<AppUpdateTrustedKey>> trusted({
  Uint8List? seed,
  String keyId = 'k1',
}) async => [
  AppUpdateTrustedKey(keyId, await appUpdatePublicKeyOf(seed ?? testSeed)),
];

final class TempOverride extends IOOverrides {
  TempOverride(this.root);
  final Directory root;
  @override
  Directory getSystemTempDirectory() => root;
  // Delegate to the real filesystem, including native path encoding.
  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) {
    IOOverrides.global = null;
    try {
      return FileSystemEntity.type(path, followLinks: followLinks);
    } finally {
      IOOverrides.global = this;
    }
  }
}
