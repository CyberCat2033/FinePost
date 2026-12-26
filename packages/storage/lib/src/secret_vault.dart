import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:ffi/ffi.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:path/path.dart' as p;

import 'private_files.dart';
import 'storage_paths.dart';

part 'keyring.dart';
part 'windows_credentials.dart';

final class VaultStorageException implements Exception {
  const VaultStorageException();

  @override
  String toString() =>
      'VaultStorageException: Could not access the secret vault.';
}

Future<T> _safe<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (_) {
    // Crypto, JSON and subprocess exceptions can include their inputs.
    throw const VaultStorageException();
  }
}

mixin _ContainsKey implements SecretVault {
  @override
  Future<bool> containsKey(String key) async => await read(key) != null;
}

final class InMemorySecretVault with _ContainsKey implements SecretVault {
  final _values = <String, String>{};

  @override
  String get backendName => 'In-Memory Vault (Test)';

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

final class EncryptedFileSecretVault
    with _ContainsKey
    implements SecretVault, _Store {
  EncryptedFileSecretVault({String? vaultPath, String? keyPath})
    : _vault = File(vaultPath ?? defaultVaultPath()),
      _key = File(keyPath ?? defaultVaultKeyPath()) {
    if (p.equals(_vault.absolute.path, _key.absolute.path)) {
      throw const VaultStorageException();
    }
  }

  final File _vault;
  final File _key;
  final _cipher = AesGcm.with256bits();
  final _random = Random.secure();

  @override
  String get backendName => 'Encrypted File Vault (AES-256-GCM · 0600)';

  // Serialize read-modify-write cycles, including across instances in this isolate.
  static Future<void> _tail = Future.value();

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _tail.then((_) => _safe(action));
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<String?> read(String key) =>
      _locked(() async => (await _load()).entries[key]);

  @override
  Future<void> write(String key, String value) => _locked(() async {
    final (:entries, :secretKey) = await _load();
    entries[key] = value;
    await _save(entries, secretKey);
  });

  @override
  Future<void> delete(String key) => _locked(() async {
    final (:entries, :secretKey) = await _load();
    if (entries.remove(key) != null) await _save(entries, secretKey);
  });

  List<int> _bytes(int length) =>
      List.generate(length, (_) => _random.nextInt(256));

  Future<SecretKey> _loadKey({required bool create}) async {
    if (create && !await _key.exists()) {
      final bytes = _bytes(32);
      await _atomicWrite(_key, bytes);
      return SecretKey(bytes);
    }
    final bytes = await _key.readAsBytes();
    if (bytes.length != 32) throw const VaultStorageException();
    return SecretKey(bytes);
  }

  Future<({Map<String, String> entries, SecretKey? secretKey})> _load() async {
    if (!await _vault.exists()) {
      return (entries: <String, String>{}, secretKey: null);
    }
    final envelope =
        jsonDecode(await _vault.readAsString()) as Map<String, dynamic>;
    if (envelope['v'] != 1 || envelope['alg'] != 'aes-256-gcm') {
      throw const VaultStorageException();
    }
    final nonce = base64Decode(envelope['nonce'] as String);
    final mac = base64Decode(envelope['mac'] as String);
    if (nonce.length != 12 || mac.length != 16) {
      throw const VaultStorageException();
    }
    final box = SecretBox(
      base64Decode(envelope['ct'] as String),
      nonce: nonce,
      mac: Mac(mac),
    );
    final secretKey = await _loadKey(create: false);
    final plaintext = await _cipher.decrypt(box, secretKey: secretKey);
    final entries = Map<String, String>.from(
      jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>,
    );
    return (entries: entries, secretKey: secretKey);
  }

  Future<void> _save(Map<String, String> entries, SecretKey? secretKey) async {
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(entries)),
      secretKey: secretKey ?? await _loadKey(create: true),
      nonce: _bytes(12),
    );
    await _atomicWrite(
      _vault,
      utf8.encode(
        jsonEncode({
          'v': 1,
          'alg': 'aes-256-gcm',
          'nonce': base64Encode(box.nonce),
          'ct': base64Encode(box.cipherText),
          'mac': base64Encode(box.mac.bytes),
        }),
      ),
    );
  }

  Future<void> _atomicWrite(File file, List<int> bytes) async {
    ensurePrivateParent(file);
    final temp = File('${file.path}.${base64UrlEncode(_bytes(16))}.tmp');
    await temp.create(exclusive: true);
    try {
      restrictFile(temp); // Restrict access before writing any key material.
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

final class CompositeSecretVault with _ContainsKey implements SecretVault {
  CompositeSecretVault._(this._backend);

  final _Store _backend;

  static Future<CompositeSecretVault> open({
    String? vaultPath,
    String? keyPath,
    KeyringBackend? keyringOverride,
  }) async {
    final backend =
        keyringOverride ??
        (Platform.isWindows
            ? WindowsCredentialBackend()
            : Platform.isMacOS
            ? MacOsKeychainBackend()
            : LinuxLibsecretBackend());
    try {
      if (await backend.isAvailable()) return CompositeSecretVault._(backend);
    } catch (_) {
      // Treat a failed probe as unavailable. Never switch stores mid-session.
    }
    return CompositeSecretVault._(
      EncryptedFileSecretVault(vaultPath: vaultPath, keyPath: keyPath),
    );
  }

  @override
  String get backendName => _backend.backendName;

  @override
  Future<String?> read(String key) => _safe(() => _backend.read(key));

  @override
  Future<void> write(String key, String value) =>
      _safe(() => _backend.write(key, value));

  @override
  Future<void> delete(String key) => _safe(() => _backend.delete(key));
}
