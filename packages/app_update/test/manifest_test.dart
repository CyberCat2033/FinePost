import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:finepost_app_update/finepost_app_update.dart';
import 'package:finepost_app_update/release_tool.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

import '../../../tool/app_update_manifest.dart';
import 'support.dart';

Future<String> failure(Future<Object?> Function() run) async {
  try {
    await run();
  } on AppUpdateFailure catch (error) {
    return error.code;
  }
  return 'no failure';
}

Map<String, Object?> envelopeJson(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;

void main() {
  cliTests();
  const verifier = Ed25519UpdateVerifier();

  test('both embedded release keys are canonical Ed25519 public keys', () {
    expect(appUpdateTrustedKeys.map((k) => k.keyId), ['k1', 'k2']);
    expect(appUpdateTrustedKeys.map((k) => k.publicKey), [
      'CJWEWIYkw0C3pZAv2_KqhSxNek8jRKTV-47UH0grGAw',
      'T6XCmcps3WIP6R3434ebZhsUJRl5L7nANY6nsKdGfEA',
    ]);
    for (final key in appUpdateTrustedKeys) {
      expect(appUpdateBase64Decode(key.publicKey), hasLength(32));
    }
  });

  test('a signed manifest verifies and round-trips its payload', () async {
    final bytes = await signed(payload());
    final result = await verifyAppUpdateManifest(
      bytes,
      trustedKeys: await trusted(),
      verifier: verifier,
    );
    expect(result.toJson(), payload().toJson());
    expect(result.changelog['ru']!.single.markdown, contains('Русский'));
  });

  test('no trusted keys means updates are unavailable', () async {
    expect(
      await failure(
        () async => verifyAppUpdateManifest(
          await signed(payload()),
          trustedKeys: const [],
          verifier: verifier,
        ),
      ),
      AppUpdateCode.unavailable,
    );
  });

  test('a tampered payload fails the signature before parsing', () async {
    final json = envelopeJson(await signed(payload()));
    final raw = utf8.decode(appUpdateBase64Decode(json['payload'] as String));
    json['payload'] = appUpdateBase64(
      utf8.encode(raw.replaceFirst('"build":10203', '"build":10204')),
    );
    expect(
      await failure(
        () async => verifyAppUpdateManifest(
          utf8.encode(jsonEncode(json)),
          trustedKeys: await trusted(),
          verifier: verifier,
        ),
      ),
      AppUpdateCode.signature,
    );
  });

  test('an unknown key id and a wrong key are refused', () async {
    final bytes = await signed(payload(), keyId: 'k9');
    expect(
      await failure(
        () async => verifyAppUpdateManifest(
          bytes,
          trustedKeys: await trusted(),
          verifier: verifier,
        ),
      ),
      AppUpdateCode.unknownKey,
    );
    expect(
      await failure(
        () async => verifyAppUpdateManifest(
          await signed(payload(), seed: otherSeed),
          trustedKeys: await trusted(),
          verifier: verifier,
        ),
      ),
      AppUpdateCode.signature,
    );
  });

  test('a signature without the domain prefix is refused', () async {
    final body = encodeAppUpdatePayload(payload());
    final keyPair = await DartEd25519().newKeyPairFromSeed(testSeed);
    final raw = await DartEd25519().sign(body, keyPair: keyPair);
    final bytes = AppUpdateEnvelope(body, [
      AppUpdateSignature('k1', Uint8List.fromList(raw.bytes)),
    ]).encode();
    expect(
      await failure(
        () async => verifyAppUpdateManifest(
          bytes,
          trustedKeys: await trusted(),
          verifier: verifier,
        ),
      ),
      AppUpdateCode.signature,
    );
  });

  test('a second trusted key verifies during rotation', () async {
    final first = AppUpdateEnvelope.decode(await signed(payload()));
    final both = await signAppUpdateEnvelope(
      first.payloadBytes,
      keyId: 'k2',
      seed: otherSeed,
      existing: first,
    );
    final result = await verifyAppUpdateManifest(
      both.encode(),
      trustedKeys: await trusted(seed: otherSeed, keyId: 'k2'),
      verifier: verifier,
    );
    expect(result.build, 10203);
  });

  test('malformed envelopes are refused', () async {
    final good = envelopeJson(await signed(payload()));
    final cases = <Map<String, Object?>>[
      {...good, 'format': 'other'},
      {...good, 'extra': 1},
      {...good, 'payload': '${good['payload']}='},
      {...good, 'payload': 'a+b/'},
      {...good, 'signatures': []},
      {
        ...good,
        'signatures': [
          (good['signatures'] as List<Object?>).single,
          (good['signatures'] as List<Object?>).single,
        ],
      },
      {
        ...good,
        'signatures': [
          {'keyId': 'K1', 'sig': 'AA'},
        ],
      },
    ];
    for (final json in cases) {
      expect(
        await failure(
          () async => AppUpdateEnvelope.decode(utf8.encode(jsonEncode(json))),
        ),
        AppUpdateCode.manifestInvalid,
      );
    }
    expect(
      await failure(
        () async =>
            AppUpdateEnvelope.decode(Uint8List(appUpdateManifestMaxBytes + 1)),
      ),
      AppUpdateCode.size,
    );
  });
}

void cliTests() {
  late Directory root;
  setUp(
    () async => root = await Directory.systemTemp.createTemp('finepost-cli-'),
  );
  tearDown(() => root.delete(recursive: true));

  Future<(int, String, String)> run(
    List<String> args, [
    Map<String, String> env = const {},
  ]) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runAppUpdateManifest(
      args,
      environment: env,
      out: out,
      err: err,
    );
    return (code, '$out', '$err');
  }

  void changelogs({bool ruSection = true}) {
    File('${root.path}/CHANGELOG.md').writeAsStringSync(
      '# Changelog\n\n## [Unreleased]\n\n## [1.2.3] - 2026-11-27\n\n### Fixed\n\n- Fix\n\n## [1.2.2] - 2026-11-20\n\n- Old\n',
    );
    File('${root.path}/CHANGELOG.ru.md').writeAsStringSync(
      '# Список изменений\n\n## [Unreleased]\n\n'
      '${ruSection ? '## [1.2.3] - 2026-11-27\n\n### Исправлено\n\n- Исправление\n\n' : ''}'
      '## [1.2.2] - 2026-11-20\n\n- Старое\n',
    );
  }

  List<String> buildArgs() => [
    'build',
    '--channel',
    'stable',
    '--tag',
    'v1.2.3',
    '--commit',
    'a' * 40,
    '--notes-url',
    'https://github.com/CyberCat2033/FinePost/releases/tag/v1.2.3',
    '--artifacts-dir',
    '${root.path}/dist',
    '--base-url',
    'https://github.com/CyberCat2033/FinePost/releases/download/v1.2.3',
    '--changelog-dir',
    root.path,
    '--released-at',
    '2026-11-27T10:00:00Z',
    '--out',
    '${root.path}/payload.json',
  ];

  void artifacts() {
    final dist = Directory('${root.path}/dist')..createSync();
    for (final name in [
      'finepost-1.2.3-macos-arm64.tar.gz',
      'finepost-1.2.3-linux-x64.tar.gz',
      'finepost-1.2.3-linux-x64.tar.gz.sha256',
      'finepost-1.2.3-windows-x64-setup.exe',
      'finepost-1.2.3-windows-x64.zip',
      'SHA256SUMS',
    ]) {
      File('${dist.path}/$name').writeAsStringSync(name);
    }
  }

  test(
    'keygen, build, sign and verify round-trip with a throwaway key',
    () async {
      changelogs();
      artifacts();
      final key = '${root.path}/k1.key';
      final (keygen, printed, _) = await run(['keygen', '--private-out', key]);
      expect(keygen, 0);
      final seed = File(key).readAsStringSync();
      expect(printed.contains(seed), isFalse);
      if (!Platform.isWindows) {
        expect((await File(key).stat()).modeString(), 'rw-------');
      }
      final publicKey = RegExp(
        r'publicKey (\S+)',
      ).firstMatch(printed)!.group(1)!;

      final (build, _, buildErr) = await run(buildArgs());
      expect(build, 0, reason: buildErr);
      final payload = parseAppUpdatePayload(
        File('${root.path}/payload.json').readAsBytesSync(),
      );
      expect(
        payload.artifacts.map((a) => a.kind),
        unorderedEquals(AppUpdateKind.values),
      );
      expect(
        payload.changelog['ru']!.first.markdown,
        '### Исправлено\n\n- Исправление',
      );

      final signArgs = [
        'sign',
        '--payload',
        '${root.path}/payload.json',
        '--key-id',
        'k1',
        '--out',
        '${root.path}/app-update-stable.json',
      ];
      final (missing, _, missingErr) = await run(signArgs);
      expect(missing, 1);
      expect(missingErr.trim(), 'app_update_manifest: signing_key_missing');
      final (bad, badOut, badErr) = await run(signArgs, {
        'FINEPOST_UPDATE_SIGNING_KEY': 'malformed!',
      });
      expect(bad, 1);
      expect(badOut, isEmpty);
      expect(badErr.trim(), 'app_update_manifest: signing_key_invalid');
      final (sign, signOut, signErr) = await run(signArgs, {
        'FINEPOST_UPDATE_SIGNING_KEY': seed,
      });
      expect(sign, 0, reason: signErr);
      expect('$signOut$signErr'.contains(seed), isFalse);

      final verifyArgs = [
        'verify',
        '--manifest',
        '${root.path}/app-update-stable.json',
        '--channel',
        'stable',
      ];
      final (verified, out, _) = await run([
        ...verifyArgs,
        '--trusted-key',
        'k1:$publicKey',
      ]);
      expect(verified, 0);
      expect(out.trim(), 'ok v1.2.3 build 10203 4 artifacts');
      final (embedded, _, embeddedErr) = await run(verifyArgs);
      expect(embedded, 1, reason: 'a throwaway k1 is not the release k1');
      expect(embeddedErr.trim(), 'app_update_manifest: update_signature');
      final (wrong, _, wrongErr) = await run([
        ...verifyArgs,
        '--trusted-key',
        'k2:$publicKey',
      ]);
      expect(wrong, 1);
      expect(wrongErr.trim(), 'app_update_manifest: update_unknown_key');
    },
  );

  test('build fails without the release section in either changelog', () async {
    changelogs(ruSection: false);
    artifacts();
    final (code, _, err) = await run(buildArgs());
    expect(code, 1);
    expect(err.trim(), 'app_update_manifest: changelog_missing');
  });

  test('build refuses foreign base urls', () async {
    changelogs();
    artifacts();
    final args = buildArgs();
    args[args.indexOf('--base-url') + 1] = 'https://example.com/v1.2.3';
    expect(
      (await run(args)).$3.trim(),
      'app_update_manifest: base_url_invalid',
    );
  });

  test('release-notes writes the bilingual body', () async {
    changelogs();
    final (code, _, _) = await run([
      'release-notes',
      '--tag',
      'v1.2.3',
      '--changelog-dir',
      root.path,
      '--out',
      '${root.path}/notes.md',
    ]);
    expect(code, 0);
    expect(
      File('${root.path}/notes.md').readAsStringSync(),
      '## English\n\n### Fixed\n\n- Fix\n\n## Русский\n\n### Исправлено\n\n- Исправление\n',
    );
  });

  test('the repository changelogs carry every released version', () {
    final repo = Directory.current.parent.parent.path;
    final files = {
      'en': File('$repo/CHANGELOG.md').readAsStringSync(),
      'ru': File('$repo/CHANGELOG.ru.md').readAsStringSync(),
    };
    List<String> released(String language) =>
        parseKeepAChangelog(files[language]!).map((e) => e.version).toList();
    // Before the first release there is only [Unreleased]; both languages
    // must still list the same releases.
    expect(released('ru'), released('en'));
    for (final version in released('en')) {
      final changelog = appUpdateChangelogForRelease(
        version: version,
        files: files,
      );
      expect(changelog['en']!.first.version, version);
      expect(changelog['ru']!.first.version, version);
    }
  });
}
