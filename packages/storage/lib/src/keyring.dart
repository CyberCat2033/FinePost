part of 'secret_vault.dart';

abstract interface class _Store {
  String get backendName;
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

abstract interface class KeyringBackend implements _Store {
  Future<bool> isAvailable();
}

typedef _Result = ({int code, String output, bool hasError});

Future<_Result> _run(
  String executable,
  List<String> args, {
  String? input,
  Duration timeout = const Duration(seconds: 10),
}) => _safe(() async {
  final start = Process.start(executable, args);
  Process? process;
  Future<_Result> execute() async {
    final child = process = await start;
    final (code, output, errors, _) = await (
      child.exitCode,
      child.stdout.transform(utf8.decoder).join(),
      child.stderr.fold<bool>(false, (any, bytes) => any || bytes.isNotEmpty),
      () async {
        if (input != null) child.stdin.add(utf8.encode(input));
        await child.stdin.close();
      }(),
    ).wait;
    return (code: code, output: output, hasError: errors);
  }

  return execute().timeout(
    timeout,
    onTimeout: () {
      if (process != null) {
        process!.kill(ProcessSignal.sigkill);
      } else {
        unawaited(
          start.then<void>((p) {
            p.kill(ProcessSignal.sigkill);
          }, onError: (Object _) {}),
        );
      }
      throw const VaultStorageException();
    },
  );
});

const _probeTimeout = Duration(seconds: 2);

final class LinuxLibsecretBackend implements KeyringBackend {
  @override
  String get backendName => 'Linux Secret Service (libsecret)';

  Future<_Result> _tool(
    String operation,
    String key, {
    String? value,
    bool probe = false,
  }) => _run(
    'secret-tool',
    [
      operation,
      if (operation == 'store') '--label=FinePost',
      'application',
      'finepost',
      'key',
      key,
    ],
    input: value,
    timeout: probe ? _probeTimeout : const Duration(seconds: 10),
  );

  bool _missing(_Result r) => r.code == 1 && !r.hasError && r.output.isEmpty;

  @override
  Future<bool> isAvailable() async {
    if (!Platform.isLinux) return false;
    try {
      final result = await _tool('lookup', '__probe__', probe: true);
      return result.code == 0 && !result.hasError || _missing(result);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> read(String key) async {
    final result = await _tool('lookup', key);
    if (_missing(result)) return null;
    if (result.code != 0) throw const VaultStorageException();
    return result.output;
  }

  @override
  Future<void> write(String key, String value) async {
    if ((await _tool('store', key, value: value)).code != 0) {
      throw const VaultStorageException();
    }
  }

  @override
  Future<void> delete(String key) async {
    final result = await _tool('clear', key);
    if (result.code != 0 && !_missing(result)) {
      throw const VaultStorageException();
    }
  }
}

final class MacOsKeychainBackend implements KeyringBackend {
  @override
  String get backendName => 'macOS Keychain';

  // Only identifiers enter the interactive command. Encode the value so even
  // newlines and quotes cannot introduce a second security command.
  String _account(String key) {
    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(key)) {
      throw const VaultStorageException();
    }
    return key;
  }

  Future<_Result> _find(String key, {bool probe = false}) => _run(
    '/usr/bin/security',
    ['find-generic-password', '-s', 'FinePost', '-a', _account(key), '-w'],
    timeout: probe ? _probeTimeout : const Duration(seconds: 10),
  );

  @override
  Future<bool> isAvailable() async {
    if (!Platform.isMacOS) return false;
    try {
      final result = await _find('__probe__', probe: true);
      return result.code == 0 || result.code == 44; // errSecItemNotFound
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> read(String key) async {
    final result = await _find(key);
    if (result.code == 44) return null;
    if (result.code != 0) throw const VaultStorageException();
    final value = result.output.trimRight();
    if (!value.startsWith('v1:')) return value;
    return _safe(() async => utf8.decode(base64Decode(value.substring(3))));
  }

  @override
  Future<void> write(String key, String value) async {
    final encoded = base64Encode(utf8.encode(value));
    final result = await _run(
      '/usr/bin/security',
      ['-i'],
      input:
          'add-generic-password -U -s FinePost -a ${_account(key)} -w v1:$encoded\n',
    );
    // Interactive security can return success even when a command failed.
    if (result.code != 0 || await read(key) != value) {
      throw const VaultStorageException();
    }
  }

  @override
  Future<void> delete(String key) async {
    final result = await _run('/usr/bin/security', [
      'delete-generic-password',
      '-s',
      'FinePost',
      '-a',
      _account(key),
    ]);
    if (result.code != 0 && result.code != 44) {
      throw const VaultStorageException();
    }
  }
}
