part of 'studio_view_model.dart';

String _fingerprint(String value) =>
    sha256.convert(utf8.encode(value)).toString();

String _keyOrigin(AppSettings settings, String key) {
  final url = key == SecretKeys.aiApiKey
      ? settings.aiBaseUrl
      : settings.customAiBaseUrl;
  if (!validateAiBaseUrl(url) ||
      (key == SecretKeys.aiApiKey && !isLoopbackAiUrl(url))) {
    return '';
  }
  return normalizeAiOrigin(url);
}

// The marker is written first. A torn write or concurrent read can only
// produce a mismatched fingerprint, never authorize the previous key elsewhere.
String _binding(String origin, String value) =>
    '$origin ${_fingerprint(value)}';

String? _boundOrigin(String key, String value, String marker) {
  if (marker.isEmpty && key == SecretKeys.aiApiKey) {
    return normalizeAiOrigin(defaultLocalOllamaBaseUrl);
  }
  final origin = marker.split(' ').first;
  return marker == _binding(origin, value) ? origin : null;
}

Future<String> readAiCredential(
  AppSettings settings,
  String key,
  Future<String> Function(String) read,
) async {
  final marker = SecretKeys.aiOriginKey(key);
  if (marker == null) {
    return key == SecretKeys.openRouterApiKey ? read(key) : '';
  }
  final origin = _keyOrigin(settings, key);
  if (origin.isEmpty) return '';
  final value = await read(key);
  if (value.isEmpty) return '';
  return _boundOrigin(key, value, await read(marker)) == origin ? value : '';
}

// Keep synchronous field validation without retaining plaintext Vault values.
final class _SecretFingerprints {
  final _byLength = <int, Set<String>>{};

  void remember(String secret) {
    if (secret.isEmpty) return;
    (_byLength[secret.length] ??= {}).add(_fingerprint(secret));
  }

  bool containsSecret(String value) {
    if (_byLength.isEmpty || value.isEmpty) return false;
    for (final entry in _byLength.entries) {
      final length = entry.key;
      for (var i = 0; i + length <= value.length; i++) {
        // Short development placeholders such as "local" may be part of an ID.
        if (length < 8 &&
            ((i > 0 && value[i - 1] != '/') ||
                (i + length < value.length && value[i + length] != '/'))) {
          continue;
        }
        if (entry.value.contains(
          _fingerprint(value.substring(i, i + length)),
        )) {
          return true;
        }
      }
    }
    return false;
  }
}
