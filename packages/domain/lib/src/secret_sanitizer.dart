abstract final class SecretSanitizer {
  static final _patterns = [
    RegExp(r'(?:/bot|\b)\d{5,}:[A-Za-z0-9_-]{20,}'),
    RegExp(r'Bearer\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
    RegExp(
      r'\b(?<=\bAuthorization\s*:\s*)Basic\s+[A-Za-z0-9+/]+=*'
      r'|\bBasic\s+(?:[A-Za-z0-9+/]{16,}={0,2}|[A-Za-z0-9+/]{6,}={1,2})',
      caseSensitive: false,
    ),
    RegExp(r'AKIA[A-Z0-9]{16}'),
    RegExp(r'\bsk-(?:or-v1-[A-Za-z0-9_-]{16,}|[A-Za-z0-9_-]{20,})'),
    RegExp(r'-----BEGIN ([A-Z0-9 -]*PRIVATE KEY)-----[\s\S]*?-----END \1-----'),
  ];
  static final _query = RegExp(
    r'\b(?:access_token|refresh_token|api_key|token|secret|client_secret|x-amz-credential|x-amz-signature)=([^&#\s]+)',
    caseSensitive: false,
  );

  static String redact(
    String input, {
    Iterable<String> knownSecrets = const <String>[],
  }) {
    final variants = <String>{};
    for (final value in knownSecrets) {
      final secret = value.trim();
      if (secret.isEmpty) continue;
      variants.addAll([
        secret,
        Uri.encodeComponent(secret),
        Uri.encodeQueryComponent(secret),
      ]);
    }
    final secrets = variants.toList()
      ..sort((a, b) => b.length.compareTo(a.length));

    // Match the original text so a known substring cannot hide a larger token.
    final ranges = <(int, int)>[
      for (final pattern in <Pattern>[...secrets, ..._patterns])
        for (final match in pattern.allMatches(input)) (match.start, match.end),
      for (final match in _query.allMatches(input))
        (match.end - match[1]!.length, match.end),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (ranges.isEmpty) return input;

    final output = StringBuffer();
    var cursor = 0;
    for (final (start, end) in ranges) {
      if (start >= cursor) {
        output.write(input.substring(cursor, start));
        output.write('[REDACTED]');
      }
      if (end > cursor) cursor = end;
    }
    return (output..write(input.substring(cursor))).toString();
  }
}
