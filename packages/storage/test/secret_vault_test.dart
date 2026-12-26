import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:finepost_storage/finepost_storage.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final class _FakeKeyring implements KeyringBackend {
  _FakeKeyring({required this.available});

  final bool available;
  int probes = 0;
  bool fail = false;
  final entries = <String, String>{};

  @override
  String get backendName => 'Fake keyring';

  @override
  Future<bool> isAvailable() async {
    probes++;
    return available;
  }

  @override
  Future<String?> read(String key) async {
    if (fail) throw StateError('${entries[key]}');
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (fail) throw StateError(value);
    entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    entries.remove(key);
  }
}

void main() {
  late Directory dir;
  late File vaultFile;
  late File keyFile;
  late String value;
  const key = SecretKeys.aiApiKey;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('finepost_vault_');
    keyFile = File(p.join(dir.path, 'private', 'vault.key'));
    vaultFile = File(p.join(dir.path, 'private', 'vault.enc'));
    value = '${Random.secure().nextInt(1 << 32)} "тест"\n🔒';
  });
  tearDown(() => dir.delete(recursive: true));

  EncryptedFileSecretVault open() => EncryptedFileSecretVault(
    vaultPath: vaultFile.path,
    keyPath: keyFile.path,
  );

  Future<CompositeSecretVault> composite(KeyringBackend backend) =>
      CompositeSecretVault.open(
        vaultPath: vaultFile.path,
        keyPath: keyFile.path,
        keyringOverride: backend,
      );

  Matcher safeFailure() => throwsA(
    isA<VaultStorageException>().having(
      (e) => e.toString(),
      'message',
      isNot(contains(value)),
    ),
  );

  test(
    'file vault persists exact values, including empty, and deletes',
    () async {
      final vault = open();
      expect(vault.backendName, 'Encrypted File Vault (AES-256-GCM · 0600)');
      expect(await vault.containsKey(key), isFalse);
      await vault.write(key, value);
      await vault.write('empty', '');
      final reopened = open();
      expect(await reopened.read(key), value);
      expect(await reopened.read('empty'), '');
      expect(await reopened.containsKey('empty'), isTrue);
      await reopened.delete(key);
      await reopened.delete(key);
      expect(await open().read(key), isNull);
      expect(await open().containsKey(key), isFalse);
      expect(await open().read('empty'), '');
    },
  );

  test('permissions and key length survive replacement', () async {
    await open().write(key, value);
    final rawKey = await keyFile.readAsBytes();
    expect(rawKey.length, 32);
    await open().write(key, 'new');
    expect(await keyFile.readAsBytes(), rawKey);
    expect(await keyFile.parent.list().length, 2);
    if (!Platform.isWindows) {
      expect((await keyFile.stat()).mode & 0x1ff, 0x180);
      expect((await vaultFile.stat()).mode & 0x1ff, 0x180);
      expect((await keyFile.parent.stat()).mode & 0x1ff, 0x1c0);
    }
  });

  test(
    'parallel writes and deletes through two handles keep all updates',
    () async {
      final a = open();
      final b = open();
      await Future.wait([
        for (var i = 0; i < 20; i++) (i.isOdd ? a : b).write('$i', 'v$i'),
        for (var i = 0; i < 20; i += 2) a.delete('$i'),
      ]);
      for (var i = 0; i < 20; i++) {
        expect(await b.read('$i'), i.isEven ? isNull : 'v$i');
      }
    },
  );

  Future<Map<String, dynamic>> envelope() async =>
      jsonDecode(await vaultFile.readAsString()) as Map<String, dynamic>;

  test('identical writes use fresh 96-bit nonces and ciphertext', () async {
    final vault = open();
    await vault.write(key, value);
    final a = await envelope();
    expect(a['v'], 1);
    expect(a['alg'], 'aes-256-gcm');
    expect(base64Decode(a['nonce'] as String).length, 12);
    expect(base64Decode(a['mac'] as String).length, 16);
    await vault.write(key, value);
    final b = await envelope();
    expect(b['nonce'], isNot(a['nonce']));
    expect(b['ct'], isNot(a['ct']));
  });

  test(
    'rejects tampering and malformed envelopes without overwriting',
    () async {
      final vault = open();
      await vault.write(key, value);
      final original = await vaultFile.readAsString();
      final data = await envelope();
      final ct = base64Decode(data['ct'] as String);
      ct[0] ^= 1;
      data['ct'] = base64Encode(ct);
      for (final damaged in [jsonEncode(data), value, '{}']) {
        await vaultFile.writeAsString(damaged);
        await expectLater(vault.read(key), safeFailure());
        await expectLater(vault.write(key, 'new'), safeFailure());
        expect(await vaultFile.readAsString(), damaged);
      }
      await vaultFile.writeAsString(original);
      expect(await vault.read(key), value);
    },
  );

  test(
    'never regenerates missing or damaged keys for existing ciphertext',
    () async {
      await open().write(key, value);
      await keyFile.delete();
      await expectLater(open().write(key, 'new'), safeFailure());
      expect(await keyFile.exists(), isFalse);
      await keyFile.writeAsBytes([1, 2]);
      await expectLater(open().read(key), safeFailure());
      expect(await keyFile.length(), 2);
    },
  );

  test('healthy keyring is probed once and no files are created', () async {
    final backend = _FakeKeyring(available: true);
    final vault = await composite(backend);
    expect(vault.backendName, backend.backendName);
    await vault.write(key, value);
    expect(backend.entries[key], value);
    expect(await vault.read(key), value);
    expect(await vault.containsKey(key), isTrue);
    await vault.delete(key);
    expect(await vault.containsKey(key), isFalse);
    expect(backend.probes, 1);
    expect(await dir.list().isEmpty, isTrue);
  });

  test('unavailable keyring selects persistent encrypted storage', () async {
    final backend = _FakeKeyring(available: false);
    final vault = await composite(backend);
    expect(vault.backendName, open().backendName);
    await vault.write(key, value);
    expect(await open().read(key), value);
    expect(backend.entries, isEmpty);
    expect(backend.probes, 1);
  });

  test('runtime transport errors are safe and never split the store', () async {
    final backend = _FakeKeyring(available: true);
    final vault = await composite(backend);
    await vault.write(key, value);
    backend.fail = true;
    await expectLater(vault.read(key), safeFailure());
    await expectLater(vault.write(key, value), safeFailure());
    expect(await dir.list().isEmpty, isTrue);
  });

  test('test vault keeps values per instance', () async {
    final vault = InMemorySecretVault();
    expect(vault.backendName, 'In-Memory Vault (Test)');
    await vault.write(key, '');
    expect(await vault.containsKey(key), isTrue);
    expect(await InMemorySecretVault().read(key), isNull);
    await vault.delete(key);
    expect(await vault.containsKey(key), isFalse);
  });
}
