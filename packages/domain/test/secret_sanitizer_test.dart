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

  test('masks standalone, embedded, and overlapping BYOK credentials', () {
    final router = 'sk-or-v1-${'aB_-' * 4}';
    final custom = 'sk-${'aB_-' * 5}';
    expect(redact('[$router], "$custom"'), '[$mask], "$mask"');
    expect(redact('Authorization: Bearer $router'), 'Authorization: $mask');
    expect(redact('key=$custom/end', knownSecrets: ['aB_-']), 'key=$mask/end');
    expect(redact('sk-${'x' * 19}'), 'sk-${'x' * 19}');
    expect(
      redact('a task-description-with-hyphens'),
      'a task-description-with-hyphens',
    );
  });

  test('covers Telegram tokens and bot paths', () {
    final token = '12345678:AA${'x_-' * 7}';
    // Opaque paths have no token syntax and need an explicit secret.
    expect(
      redact(
        '$token /bot$token/send /botopaque/get',
        knownSecrets: ['/botopaque'],
      ),
      '$mask $mask/send $mask/get',
    );
  });

  test('keeps botanical paths and Basic captions but masks credentials', () {
    const path = '/home/user/botanical/shot.jpg';
    const caption = 'Basic photography guide';
    expect(redact('$path $caption'), '$path $caption');
    final token = '12345:${'aB_-' * 6}';
    expect(redact('/bot$token/getMe'), '$mask/getMe');
    expect(redact('Authorization: Basic dTpw'), 'Authorization: $mask');
    expect(redact('Basic dXNlcjpwYXNzd29yZA=='), mask);
    expect(redact('Bearer token_value'), mask);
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
