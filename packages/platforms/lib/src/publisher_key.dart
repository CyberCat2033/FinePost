import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:finepost_domain/finepost_domain.dart';

String credentialFingerprint(Iterable<String> parts) =>
    sha256.convert(utf8.encode(jsonEncode(parts.toList()))).toString();

// Legacy configurations have no account ID. Never retain credentials as keys.
String publisherKey(String accountId, List<String> credentials) {
  final id = accountId.trim();
  if (id.isNotEmpty &&
      SecretSanitizer.redact(id, knownSecrets: credentials) == id) {
    return 'acc:$id:tok:${credentialFingerprint(credentials)}';
  }
  return 'tok:${credentialFingerprint([id, ...credentials])}';
}

// A resolver may omit the local ID, but must never redirect a bound request.
String publisherAccountId(String configured, String? requested) {
  final id = configured.trim();
  final target = requested?.trim() ?? '';
  if (id.isEmpty) return target;
  if (target.isNotEmpty && target != id) {
    throw StateError('Publishing account mismatch');
  }
  return id;
}
