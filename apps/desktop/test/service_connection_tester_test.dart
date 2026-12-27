import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/src/services/service_connection_tester.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter_test/flutter_test.dart';

const _token = 'mock-credential+only=';
const _bot = '42:mock-bot';
const _keyId = 'mock-id';
const _secret = 'mock-secret';

void _expectSafeFailure(
  ConnectionCheckResult result,
  List<String> secrets, {
  String? code,
  Map<String, String>? diagnostics,
}) {
  expect(result.ok, isFalse);
  expect(result.messageSafe, isNotEmpty);
  expect(
    result.metadata,
    diagnostics ?? (code == null ? isEmpty : {'code': code}),
  );
  for (final secret in secrets) {
    expect(result.messageSafe, isNot(contains(secret)));
    expect(result.messageSafe, isNot(contains(Uri.encodeComponent(secret))));
  }
}

void main() {
  late Uri base;
  late bool stallResponse;
  late LiveServiceConnectionTester tester;
  late List<HttpRequest> requests;
  late void Function(HttpRequest request) respond;

  group('read-only diagnostics', () {
    setUp(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      base = Uri.parse('http://127.0.0.1:${server.port}');
      tester = LiveServiceConnectionTester(
        telegramApiBase: base,
        instagramApiBase: base.resolve('/v22.0'),
        pinterestApiBase: base.resolve('/live/v5'),
        pinterestSandboxApiBase: base.resolve('/sandbox/v5'),
        r2EndpointBuilder: (account, bucket) =>
            base.resolve('/$account/$bucket'),
      );
      requests = [];
      stallResponse = false;
      respond = (_) => fail('Unexpected HTTP request');
      server.listen((request) async {
        requests.add(request);
        expect(request.method, anyOf('GET', 'HEAD'));
        expect(await request.isEmpty, isTrue);
        respond(request);
        if (!stallResponse) await request.response.close();
      });
    });

    test(
      'AI merges and sorts both model lists, preserving the base path',
      () async {
        respond = (request) {
          expect(request.method, 'GET');
          expect(request.headers.value('authorization'), 'Bearer $_token');
          expect(request.uri.hasQuery, isFalse);
          request.response.write(
            request.uri.path == '/custom/v1/models'
                ? '{"data":[{"id":"z"},{"id":"a"}]}'
                : '{"models":[{"name":"b"},{"name":"a"}]}',
          );
        };
        final result = await tester.testAi(
          baseUrl: '$base/custom/v1/',
          apiKey: _token,
        );
        expect(requests.map((r) => r.uri.path), [
          '/custom/v1/models',
          '/api/tags',
        ]);
        expect(result.ok, isTrue);
        expect(result.discoveredModels, ['a', 'b', 'z']);
        expect(result.messageSafe, 'Connected · 3 models available');
      },
    );

    test(
      'OpenRouter probe uses its headers and skips Ollama discovery',
      () async {
        respond = (request) {
          expect(request.headers.value('HTTP-Referer'), isNotEmpty);
          expect(request.headers.value('X-Title'), isNotEmpty);
          request.response.write('{"data":[{"id":"vision"}]}');
        };
        final result = await tester.testAi(
          preset: AiProviderPreset.openRouter,
          baseUrl: '$base/v1',
          apiKey: _token,
        );
        expect(result.discoveredModels, ['vision']);
        expect(requests.map((r) => r.uri.path), ['/v1/models']);
      },
    );

    for (final native in [true, false]) {
      test(
        'AI works with only ${native ? 'Ollama' : 'OpenAI'} available',
        () async {
          respond = (request) {
            expect(request.headers.value('authorization'), isNull);
            if ((request.uri.path == '/api/tags') == native) {
              request.response.write(
                native
                    ? '{"models":[{"name":"local"}]}'
                    : '{"data":[{"id":"local"}]}',
              );
            } else {
              request.response.statusCode = 404;
            }
          };
          final result = await tester.testAi(baseUrl: '$base/v1');
          expect(result.ok, isTrue);
          expect(result.discoveredModels, ['local']);
        },
      );
    }

    test(
      'AI distinguishes an empty catalog from an invalid response',
      () async {
        respond = (r) => r.response.write('{"data":[]}');
        final empty = await tester.testAi(baseUrl: '$base');
        expect(empty.ok, isTrue);
        expect(empty.discoveredModels, isEmpty);
        respond = (r) => r.response.write('invalid $_token');
        _expectSafeFailure(
          await tester.testAi(baseUrl: '$base', apiKey: _token),
          [_token],
          diagnostics: const {'errorCode': 'invalidResponse'},
        );
      },
    );

    test('AI drops upstream error details and the API key', () async {
      respond = (r) => r.response
        ..statusCode = 500
        ..write('Bearer $_token');
      final result = await tester.testAi(baseUrl: '$base/v1', apiKey: _token);
      _expectSafeFailure(
        result,
        [_token],
        diagnostics: const {'errorCode': 'httpError', 'statusCode': '500'},
      );
      expect(result.messageSafe, contains('500'));
    });

    test('invalid input fails before any network calls', () async {
      for (final url in [
        'not a URL',
        'file:///v1',
        'https://',
        '$base/?token=$_token',
      ]) {
        _expectSafeFailure(
          await tester.testAi(baseUrl: url, apiKey: _token),
          [_token],
          diagnostics: const {'errorCode': 'invalidUrl'},
        );
      }
      expect((await tester.testTelegram(botToken: ' ')).ok, isFalse);
      _expectSafeFailure(
        await tester.testInstagram(accessToken: ''),
        [],
        code: 'ig_token_required',
      );
      expect(requests, isEmpty);
    });

    test('Telegram looks up the bot and linked discussion group', () async {
      const channel = '@photo+test&x';
      respond = (request) {
        expect(request.method, 'GET');
        if (request.uri.path.endsWith('/getMe')) {
          request.response.write('{"ok":true,"result":{"username":"camera"}}');
        } else {
          expect(request.uri.queryParameters, {'chat_id': channel});
          request.response.write(
            '{"ok":true,"result":{"title":"Photo","linked_chat_id":-100123}}',
          );
        }
      };
      final result = await tester.testTelegram(
        botToken: _bot,
        channelId: ' $channel ',
      );
      expect(requests.map((r) => r.uri.path), [
        '/bot$_bot/getMe',
        '/bot$_bot/getChat',
      ]);
      expect(result.ok, isTrue);
      expect(result.metadata, {
        'botUsername': 'camera',
        'channelTitle': 'Photo',
        'discussionGroupId': '-100123',
      });
      expect(result.messageSafe, contains('discussion linked'));
    });

    test(
      'Telegram distinguishes an unlinked channel from a failed lookup',
      () async {
        var chat = '{"ok":true,"result":{"title":"Gallery"}}';
        respond = (r) => r.response.write(
          r.uri.path.endsWith('/getMe')
              ? '{"ok":true,"result":{"username":"camera"}}'
              : chat,
        );
        final result = await tester.testTelegram(
          botToken: _bot,
          channelId: '-1234',
        );
        expect(result.ok, isTrue);
        expect(result.metadata, {
          'botUsername': 'camera',
          'channelTitle': 'Gallery',
        });
        expect(result.messageSafe, isNot(contains('discussion linked')));

        chat = '{"ok":false,"description":"/bot$_bot/getChat"}';
        final failed = await tester.testTelegram(
          botToken: _bot,
          channelId: '-1234',
        );
        _expectSafeFailure(failed, [_bot, '/bot']);
        expect(failed.messageSafe, contains('getChat'));
      },
    );

    test(
      'Telegram skips blank channel and redacts echoed credentials',
      () async {
        respond = (r) =>
            r.response.write('{"ok":true,"result":{"username":"$_bot"}}');
        final result = await tester.testTelegram(
          botToken: _bot,
          channelId: ' ',
        );
        expect(requests.single.uri.path, '/bot$_bot/getMe');
        expect(result.ok, isTrue);
        expect(result.messageSafe, isNot(contains(_bot)));
        expect(result.metadata['botUsername'], isNot(contains(_bot)));
      },
    );

    test(
      'Telegram rejects ok=false and HTTP errors without revealing bot paths',
      () async {
        respond = (r) =>
            r.response.write('{"ok":false,"description":"/bot$_bot/getMe"}');
        _expectSafeFailure(await tester.testTelegram(botToken: _bot), [
          _bot,
          '/bot',
        ]);
        respond = (r) => r.response
          ..statusCode = 401
          ..write('/bot$_bot/getMe');
        _expectSafeFailure(await tester.testTelegram(botToken: _bot), [
          _bot,
          '/bot',
        ]);
      },
    );

    test(
      'Instagram reads the authenticated user with header-only auth',
      () async {
        respond = (r) => r.response.write('{"id":"1234","username":"photo"}');
        final result = await tester.testInstagram(accessToken: _token);
        final request = requests.single;
        expect(request.method, 'GET');
        expect(request.uri.path, '/v22.0/me');
        expect(request.uri.queryParameters, {'fields': 'id,username'});
        expect(request.headers.value('authorization'), 'Bearer $_token');
        expect(result.ok, isTrue);
        expect(result.metadata, {
          'instagramUserId': '1234',
          'username': 'photo',
        });
      },
    );

    test('Instagram Login rejects a token for another saved ID', () async {
      respond = (r) => r.response.write('{"id":"5678","username":"other"}');
      final result = await tester.testInstagram(
        accessToken: _token,
        userId: '1234',
      );
      _expectSafeFailure(result, [
        _token,
        'other',
        '5678',
      ], code: 'ig_account_mismatch');
      expect(requests.single.uri.path, '/v22.0/me');
    });

    test(
      'Instagram ignores error bodies and never follows redirects',
      () async {
        for (final status in [401, 302]) {
          respond = (r) => r.response
            ..statusCode = status
            ..headers.set(
              'location',
              '/redirect?access_token=${Uri.encodeComponent(_token)}',
            )
            ..write(_token);
          _expectSafeFailure(
            await tester.testInstagram(accessToken: _token),
            [_token],
            code: 'ig_http_$status',
          );
        }
        expect(requests, hasLength(2));
      },
    );

    group('Instagram Unified Login', () {
      const accountPath = '/v22.0/1234';
      Future<ConnectionCheckResult> check({String userId = '1234'}) =>
          tester.testInstagram(
            accessToken: _token,
            userId: userId,
            authMode: InstagramAuthMode.facebookBusinessSystemUser,
          );

      setUp(() {
        tester = LiveServiceConnectionTester(
          instagramApiBase: base.resolve('/legacy/v22.0'),
          facebookApiBase: base.resolve('/v22.0'),
        );
      });

      test('checks the explicit account with header-only auth', () async {
        respond = (r) => r.response.write('{"id":"1234","username":"photo"}');
        final result = await check();
        final request = requests.single;
        expect(request.method, 'GET');
        expect(request.uri.path, accountPath);
        expect(request.uri.queryParameters, {'fields': 'id,username'});
        expect(request.headers.value('authorization'), 'Bearer $_token');
        expect(result.ok, isTrue);
        expect(result.metadata, {
          'instagramUserId': '1234',
          'username': 'photo',
          'authMode': 'facebookBusinessSystemUser',
        });
      });

      test(
        'rejects missing IDs before sending and rejects mismatches',
        () async {
          for (final id in ['', '  ', 'me']) {
            _expectSafeFailure(await check(userId: id), [
              _token,
            ], code: 'ig_account_id_required');
          }
          expect(requests, isEmpty);
          respond = (r) => r.response.write('{"id":"5678","username":"photo"}');
          _expectSafeFailure(await check(), [
            _token,
          ], code: 'ig_account_mismatch');
          expect(requests.single.uri.path, accountPath);
        },
      );

      test(
        'maps string Graph error codes and subcodes to safe diagnostics',
        () async {
          for (final (error, code) in [
            ({'code': '190'}, 'ig_token_revoked'),
            (
              {'code': '100', 'error_subcode': '33'},
              'ig_account_not_accessible',
            ),
            ({'code': '10'}, 'ig_permission_denied'),
            ({'code': '4'}, 'ig_rate_limited'),
          ]) {
            respond = (r) => r.response
              ..statusCode = 400
              ..write(
                jsonEncode({
                  'error': {...error, 'message': _token},
                }),
              );
            _expectSafeFailure(await check(), [_token], code: code);
          }
        },
      );

      test('redacts echoed credentials in success metadata', () async {
        respond = (r) => r.response.write('{"id":"1234","username":"$_token"}');
        final result = await check();
        expect(result.ok, isTrue);
        for (final value in [result.messageSafe, ...result.metadata.values]) {
          expect(value, isNot(contains(_token)));
        }
      });

      for (final status in [401, 400, 302]) {
        test(
          'HTTP $status cannot leak credentials, redirect or refresh',
          () async {
            respond = (r) => r.response
              ..statusCode = status
              ..headers.set(
                'location',
                '/redirect?access_token=${Uri.encodeComponent(_token)}',
              )
              ..write(
                jsonEncode({
                  'error': {
                    'code': status == 400 ? 190 : 10,
                    'message': _token,
                  },
                }),
              );
            // Block any second client, including one for the live refresh endpoint.
            final client = HttpClient();
            addTearDown(() => client.close(force: true));
            var clients = 0;
            final result = await HttpOverrides.runZoned(
              () => check(),
              createHttpClient: (_) {
                if (++clients > 1) throw StateError('Unexpected HTTP retry');
                return client;
              },
            );
            _expectSafeFailure(
              result,
              [_token],
              code: status == 302 ? 'ig_permission_denied' : 'ig_token_revoked',
            );
            expect(clients, 1);
            expect(requests.single.uri.path, accountPath);
          },
        );
      }
    });

    test('Pinterest verifies the account on the selected tier', () async {
      respond = (request) {
        expect(request.method, 'GET');
        expect(request.headers.value('authorization'), 'Bearer $_token');
        expect(request.uri.hasQuery, isFalse);
        request.response.write(
          '{"username":"studio","account_type":"BUSINESS"}',
        );
      };
      for (final standard in [false, true]) {
        final result = await tester.testPinterest(
          accessToken: _token,
          standardAccess: standard,
        );
        expect(result.ok, isTrue);
        expect(result.accessTier, standard ? 'standard' : 'trial');
        expect(result.metadata, {
          'username': 'studio',
          'account_type': 'BUSINESS',
        });
      }
      expect(requests.map((r) => r.uri.path), [
        '/sandbox/v5/user_account',
        '/live/v5/user_account',
      ]);
    });

    test(
      'Pinterest requires complete app credentials for offline mode',
      () async {
        final result = await tester.testPinterest(
          appId: 'app',
          appSecret: _secret,
        );
        expect(result.ok, isTrue);
        expect(result.accessTier, 'trial');
        expect(result.metadata['mode'], 'app_only');
        expect(result.messageSafe, contains('OAuth'));
        expect((await tester.testPinterest(appId: 'app')).ok, isFalse);
        expect((await tester.testPinterest(appSecret: _secret)).ok, isFalse);
        expect(requests, isEmpty);
      },
    );

    test('Pinterest does not fall back to app-only mode after a 401', () async {
      respond = (r) => r.response
        ..statusCode = 401
        ..write('$_token $_secret');
      final result = await tester.testPinterest(
        accessToken: _token,
        appId: 'app',
        appSecret: _secret,
        standardAccess: true,
      );
      _expectSafeFailure(result, [_token, _secret]);
      expect(result.accessTier, 'standard');
      expect(result.messageSafe, contains('401'));
    });

    Future<ConnectionCheckResult> checkBucket({
      String publicUrl = 'https://photos.invalid',
      String secret = _secret,
    }) => tester.testR2(
      accountId: 'account',
      bucketName: 'staging',
      publicBaseUrl: publicUrl,
      accessKeyId: _keyId,
      secretAccessKey: secret,
    );

    test('R2 sends only a signed HeadBucket request', () async {
      respond = (r) => r.response.statusCode = 200;
      final result = await checkBucket();
      expect(result.ok, isTrue);
      final request = requests.single;
      expect(request.method, 'HEAD');
      expect(request.uri.toString(), '/account/staging');
      final headers = request.headers;
      final timestamp = headers.value('x-amz-date')!;
      expect(timestamp, matches(r'^\d{8}T\d{6}Z$'));
      final payload = sha256.convert(const <int>[]).toString();
      expect(headers.value('x-amz-content-sha256'), payload);
      // Reconstruct the signed data from the actual wire headers, including port.
      const names = ['host', 'x-amz-content-sha256', 'x-amz-date'];
      final fields = names
          .map((name) => '$name:${headers.value(name)}\n')
          .join();
      final signed = names.join(';');
      final canonical =
          'HEAD\n${request.uri.path}\n\n$fields\n$signed\n$payload';
      final hash = sha256.convert(utf8.encode(canonical));
      final date = timestamp.substring(0, 8);
      final scope = '$date/auto/s3/aws4_request';
      Digest sign(List<int> key, String data) =>
          Hmac(sha256, key).convert(utf8.encode(data));
      final dateKey = sign(utf8.encode('AWS4$_secret'), date);
      final regionKey = sign(dateKey.bytes, 'auto');
      final serviceKey = sign(regionKey.bytes, 's3');
      final key = sign(serviceKey.bytes, 'aws4_request');
      final signature = sign(
        key.bytes,
        'AWS4-HMAC-SHA256\n$timestamp\n$scope\n$hash',
      );
      expect(
        headers.value('authorization'),
        'AWS4-HMAC-SHA256 Credential=$_keyId/$scope, SignedHeaders=$signed, Signature=$signature',
      );
    });

    test('R2 requires complete credentials and a public HTTPS base', () async {
      for (final url in ['http://127.0.0.1', 'https://', 'invalid']) {
        expect((await checkBucket(publicUrl: url)).ok, isFalse);
      }
      expect((await checkBucket(secret: ' ')).ok, isFalse);
      expect(requests, isEmpty);
    });

    test('R2 discards exceptions containing signed URLs', () async {
      tester = LiveServiceConnectionTester(
        r2EndpointBuilder: (_, _) => throw HttpException(
          _secret,
          uri: base.resolve(
            '/?X-Amz-Credential=$_keyId&X-Amz-Signature=example',
          ),
        ),
      );
      _expectSafeFailure(await checkBucket(), [
        _keyId,
        _secret,
        'X-Amz',
        base.toString(),
      ]);
      expect(requests, isEmpty);
    });

    test(
      'R2 never exposes credentials, signatures or HTTP reason phrases',
      () async {
        for (final code in [403, 404, 500]) {
          respond = (r) => r.response
            ..statusCode = code
            ..reasonPhrase = '$_keyId $_secret Signature=example';
          final result = await checkBucket();
          _expectSafeFailure(result, [_keyId, _secret, 'Signature']);
          expect(result.messageSafe, contains('$code'));
        }
      },
    );

    test('HTTP timeout covers stalled response bodies', () async {
      respond = (r) {
        r.response.write('{"username":');
        unawaited(r.response.flush());
      };
      stallResponse = true;
      tester = LiveServiceConnectionTester(
        instagramApiBase: base,
        timeout: const Duration(milliseconds: 100),
      );
      final result = await tester
          .testInstagram(accessToken: _token)
          .timeout(const Duration(seconds: 2));
      expect(requests.single.uri.path, '/me');
      _expectSafeFailure(result, [_token], code: 'timeout');
    });
  });

  group('cloudflared', () {
    test(
      'runs only --version and reads the first nonempty line from either stream',
      () async {
        for (final custom in [false, true]) {
          const version = 'cloudflared version 1.2.3';
          tester = LiveServiceConnectionTester(
            processRunner: (executable, args) async {
              expect(executable, custom ? '/custom path/tool' : 'cloudflared');
              expect(args, ['--version']);
              return ProcessResult(
                1,
                0,
                custom ? '  ' : '\n $version\nnext',
                '\n$version\nmore',
              );
            },
          );
          final result = await tester.testCloudflared(
            binaryPath: custom ? ' /custom path/tool ' : ' ',
          );
          expect(result.ok, isTrue);
          expect(result.metadata['version'], version);
          expect(result.messageSafe, version);
        }
      },
    );

    test(
      'missing binary and process failure do not echo private details',
      () async {
        for (final missing in [true, false]) {
          tester = LiveServiceConnectionTester(
            processRunner: (executable, args) async {
              if (missing) throw ProcessException(executable, args, _secret);
              return ProcessResult(1, 1, _secret, _token);
            },
          );
          _expectSafeFailure(
            await tester.testCloudflared(binaryPath: '/private/tool'),
            [_secret, _token, '/private'],
          );
        }
      },
    );

    test('times out when the process runner stalls', () async {
      tester = LiveServiceConnectionTester(
        timeout: const Duration(milliseconds: 10),
        processRunner: (_, _) => Completer<ProcessResult>().future,
      );
      final result = await tester.testCloudflared();
      expect(result.ok, isFalse);
      expect(result.messageSafe, contains('timed out'));
    });
  });
}
