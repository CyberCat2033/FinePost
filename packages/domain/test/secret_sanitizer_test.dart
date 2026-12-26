import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const redact = SecretSanitizer.redact;
  const mask = '[REDACTED]';

  test('trims known secrets and covers both URL encodings and prefixes', () {
    expect(
      redact(
        'a+b c/ a%2Bb%20c%2F a%2Bb+c%2F a+b',
        knownSecrets: [' ', '', 'a+b', ' a+b c/ '],
      ),
      '$mask $mask $mask $mask',
    );
  });

  test('covers Telegram tokens and bot paths', () {
    final token = '12345678:AA${'x_-' * 7}';
    expect(
      redact('$token /bot$token/send /botopaque/get'),
      '$mask $mask/send $mask/get',
    );
  });

  test('covers authorization schemes even with overlapping known secrets', () {
    expect(
      redact('Bearer abc._~+/=- basic Zm9v+/==', knownSecrets: ['abc']),
      '$mask $mask',
    );
    expect(redact('AKIA${'X1' * 8}'), mask);
  });

  test(
    'removes complete multiline private keys without swallowing context',
    () {
      for (final kind in [
        'PRIVATE KEY',
        'RSA PRIVATE KEY',
        'ENCRYPTED PRIVATE KEY',
      ]) {
        final pem = '-----BEGIN $kind-----\nexample\n-----END $kind-----';
        expect(redact('$pem safe $pem'), '$mask safe $mask');
      }
    },
  );

  test('keeps query names, unrelated parameters and fragments', () {
    for (final name in [
      'access_token',
      'api_key',
      'token',
      'secret',
      'client_secret',
    ]) {
      expect(
        redact('?$name=a%20b=&page=1&$name=c#end'),
        '?$name=$mask&page=1&$name=$mask#end',
      );
    }
    expect(redact('safe?my_token=ok&token='), 'safe?my_token=ok&token=');
  });
}
