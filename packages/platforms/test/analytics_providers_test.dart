import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2026, 12, 26, 6);
final _access = randomHexToken(16);
final _newAccess = randomHexToken(16);
final _refresh = randomHexToken(16);
final _secret = randomHexToken(16);
final _bot = 'mock:${randomHexToken(16)}';
final _echo = '$_access $_newAccess $_refresh $_secret $_bot';

AnalyticsFetchRequest _request(
  PlatformKind kind, {
  String? accountId,
  String? address,
  String? destination,
  bool? isSandbox,
  String? detail,
  List<String> ids = const ['42'],
  String? legacy,
  String? url,
  DateTime? created,
}) {
  final target = PublishTargetState(
    platform: kind,
    status: PublishTargetStatus.published,
    destinationId: destination,
    destinationAddress: address,
    isSandbox: isSandbox,
    detail: detail,
    remotePostId: legacy,
    remotePostIds: ids,
    remoteUrl: url,
    updatedAt: _now,
  );
  return AnalyticsFetchRequest(
    accountId: accountId,
    run: PublishRun(
      id: 'run',
      groupId: 'group',
      targets: {kind: target},
      createdAt: created ?? _now,
    ),
    target: target,
  );
}

void _safe(PlatformMetricsSnapshot result) {
  final text = '${result.noteSafe} ${result.errorCode}';
  for (final secret in _echo.split(' ')) {
    expect(
      text.contains(secret) || text.contains(Uri.encodeComponent(secret)),
      isFalse,
    );
  }
}

void main() {
  late HttpServer api;
  late Uri base;
  late CancelToken cancel;
  final calls = <HttpRequest>[];
  final bodies = <String>[];
  final replies = <(int, Object)>[];
  void reply(Object data, {int status = 200}) => replies.add((status, data));

  setUp(() async {
    cancel = CancelToken();
    calls.clear();
    bodies.clear();
    replies.clear();
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${api.port}');
    api.listen((request) async {
      calls.add(request);
      bodies.add(await utf8.decoder.bind(request).join());
      final (status, data) = replies.removeAt(0);
      if (data is Completer<void>) {
        data.complete();
        return;
      }
      request.response.statusCode = status;
      if (status == 302) {
        request.response.headers.set('location', base.resolve('/redirect'));
      }
      request.response.write(data is String ? data : jsonEncode(data));
      await request.response.close();
    });
  });
  tearDown(() async {
    await api.close(force: true);
    expect(replies, isEmpty);
  });

  test('refuses third-party credential endpoints before issuing requests', () {
    final other = Uri.parse('https://example.invalid');
    expect(
      () => TelegramAnalyticsProvider(
        config: TelegramPublisherConfig(botToken: _bot),
        apiBase: other,
      ),
      throwsArgumentError,
    );
    expect(
      () => InstagramAnalyticsProvider(
        config: InstagramPublisherConfig(accessToken: _access),
        graphBaseUri: other,
      ),
      throwsArgumentError,
    );
    expect(
      () => InstagramAnalyticsProvider(
        config: InstagramPublisherConfig(accessToken: _access),
        facebookGraphBaseUri: Uri.parse('https://graph.instagram.com/v22.0'),
      ),
      throwsArgumentError,
    );
    expect(
      () => PinterestAnalyticsProvider(
        config: PinterestPublisherConfig(accessToken: _access),
        apiBaseUri: other,
      ),
      throwsArgumentError,
    );
    expect(calls, isEmpty);
  });

  for (final kind in [PlatformKind.instagram, PlatformKind.pinterest]) {
    test(
      '$kind shares refresh only within the captured credential generation',
      () async {
        final saving = Completer<void>();
        final release = Completer<void>();
        final saved = <int>[];
        Future<void> save(int generation, String token) async {
          expect(token == (generation == 1 ? _newAccess : _access), isTrue);
          saved.add(generation);
          if (generation == 1) {
            saving.complete();
            await release.future;
          }
        }

        final PlatformAnalyticsProvider analytics;
        final Future<String> Function(int) refresh;
        if (kind == PlatformKind.instagram) {
          final coordinator = InstagramRefreshCoordinator();
          InstagramPublisherConfig config(int generation) =>
              InstagramPublisherConfig(
                accessToken: _access,
                tokenExpiresAt: _now,
                credentialGeneration: generation,
                onTokenRefreshed: (token, _) => save(generation, token),
              );
          final publisher = InstagramPublisher.dynamic(
            configProvider: () => config(1),
            stagingProviderFactory: () =>
                throw StateError('unexpected staging'),
            refreshCoordinator: coordinator,
            refreshApiBase: base,
            onTokenRefreshed: (_, _) async => fail('unexpected fallback'),
          );
          refresh = (generation) async => (await publisher.refreshAccessToken(
            config(generation),
          )).accessToken;
          analytics = InstagramAnalyticsProvider(
            config: config(1),
            refreshCoordinator: coordinator,
            graphBaseUri: base,
            clock: () => _now,
          );
        } else {
          final coordinator = PinterestRefreshCoordinator();
          PinterestPublisherConfig config(int generation) =>
              PinterestPublisherConfig(
                refreshToken: _refresh,
                appId: 'app',
                appSecret: _secret,
                standardAccess: true,
                credentialGeneration: generation,
                onTokenRefreshed:
                    ({required accessToken, refreshToken, expiresAt}) =>
                        save(generation, accessToken),
              );
          final publisher = PinterestPublisher(
            config: config(1),
            refreshCoordinator: coordinator,
            liveApiBase: base.resolve('/v5'),
            onTokenRefreshed:
                ({required accessToken, refreshToken, expiresAt}) async =>
                    fail('unexpected fallback'),
          );
          refresh = (generation) async => (await publisher.refreshAccessToken(
            config(generation),
          )).accessToken;
          analytics = PinterestAnalyticsProvider.dynamic(
            configProvider: () => config(1),
            refreshCoordinator: coordinator,
            apiBaseUri: base,
          );
        }

        reply({'access_token': _newAccess});
        reply({'access_token': _access});
        if (kind == PlatformKind.instagram) {
          reply({'like_count': 7});
          reply({'data': <Object?>[]});
        } else {
          reply({
            'all': {
              'summary_metrics': {'SAVE': 7},
            },
          });
        }
        final first = refresh(1);
        await saving.future.timeout(const Duration(seconds: 2));
        final metrics = analytics.fetchMetrics(_request(kind), cancel);
        try {
          final second = await refresh(2).timeout(const Duration(seconds: 2));
          expect(second == _access, isTrue);
          expect(saved, [1, 2]);
        } finally {
          release.complete();
        }
        expect(await first == _newAccess, isTrue);
        final result = await metrics;
        expect(result.likes ?? result.saves, 7);
        expect(saved, [1, 2]);
        for (final request in calls.skip(2)) {
          expect(
            request.headers.value('authorization') == 'Bearer $_newAccess',
            isTrue,
          );
        }
      },
    );
  }

  test('a deleted account never falls back to default credentials', () async {
    for (final provider in <PlatformAnalyticsProvider>[
      TelegramAnalyticsProvider(
        config: TelegramPublisherConfig(botToken: _bot),
        resolveConfig: (_) async => null,
        apiBase: base,
      ),
      InstagramAnalyticsProvider(
        config: InstagramPublisherConfig(accessToken: _access),
        resolveConfig: (_) => null,
        graphBaseUri: base,
      ),
      PinterestAnalyticsProvider(
        config: PinterestPublisherConfig(
          accessToken: _access,
          standardAccess: true,
        ),
        resolveConfig: (_) async => null,
        apiBaseUri: base,
      ),
    ]) {
      final result = await provider.fetchMetrics(
        _request(provider.kind, accountId: 'deleted', destination: '-1001'),
        cancel,
      );
      expect(result.errorCode, 'analytics_config_missing');
    }
    expect(calls, isEmpty);
  });

  group('Telegram', () {
    late HttpServer embed;
    late TelegramAnalyticsProvider provider;
    final embeds = <HttpRequest>[];
    late String html;
    const kind = PlatformKind.telegram;
    const count = {'ok': true, 'result': 123};
    setUp(() async {
      embeds.clear();
      html = '';
      embed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      embed.listen((request) async {
        embeds.add(request);
        final body = await utf8.decoder.bind(request).join();
        expect(body, isEmpty);
        expect(request.headers.value('authorization'), isNull);
        final wire = '${request.uri} ${request.headers}';
        expect(
          wire.contains(_bot) || wire.contains(Uri.encodeComponent(_bot)),
          isFalse,
        );
        request.response.write(html);
        await request.response.close();
      });
      provider = TelegramAnalyticsProvider.dynamic(
        configProvider: () async =>
            TelegramPublisherConfig(botToken: _bot, channelId: '@public'),
        apiBase: base,
        embedBaseUri: Uri.parse('http://127.0.0.1:${embed.port}'),
        clock: () => _now,
      );
    });
    tearDown(() => embed.close(force: true));

    test('resolves the bot and uses the saved channel address', () async {
      final bots = {'one': _bot, 'two': 'mock:${randomHexToken(16)}'};
      final adapter = TelegramAnalyticsProvider.dynamic(
        configProvider: () => fail('unexpected default bot'),
        resolveConfig: (id) async =>
            TelegramPublisherConfig(botToken: bots[id]!, channelId: '-1002'),
        apiBase: base,
      );
      for (final bot in bots.entries) {
        reply(count);
        final result = await adapter.fetchMetrics(
          _request(
            kind,
            accountId: bot.key,
            destination: 'local',
            address: '-1001',
          ),
          cancel,
        );
        expect(result.subscribers, 123);
        expect(
          calls.last.uri.path == '/bot${bot.value}/getChatMemberCount',
          isTrue,
        );
        expect(jsonDecode(bodies.last), {'chat_id': '-1001'});
      }
    });

    for (final entry in {
      '482': 482,
      '4.8K': 4800,
      '1.2M': 1200000,
      '1 230': 1230,
      '1,230': 1230,
      '0': 0,
    }.entries) {
      test(
        'public embed parses ${entry.key} without forwarding bot credentials',
        () async {
          reply(count);
          html =
              '<div class="tgme_widget_message_views_extra">999</div>'
              '<span class="icon tgme_widget_message_views small">${entry.key}</span>';
          final result = await provider.fetchMetrics(
            _request(kind, destination: '@channel', ids: ['42', '43']),
            cancel,
          );
          expect(result.availability, MetricAvailability.available);
          expect(result.views, entry.value);
          expect(result.noteSafe, 'tg_embed_and_subscribers');
          expect(result.subscribers, 123);
          expect(result.capturedAt, _now);
          expect(calls.single.method, 'POST');
          expect(
            calls.single.uri.path == '/bot$_bot/getChatMemberCount',
            isTrue,
          );
          expect(jsonDecode(bodies.single), {'chat_id': '@channel'});
          expect(embeds.single.method, 'GET');
          expect(embeds.single.uri.toString(), '/channel/42?embed=1');
        },
      );
    }

    test(
      'legacy posts without a public permalink ignore current settings',
      () async {
        for (final url in [
          null,
          '',
          'https://t.me.example.invalid/oldpub/42',
          'https://t.me/oldpub/42/extra',
          'https://t.me/oldpub/oops',
          'https://t.me/c/123/../oldpub/42',
        ]) {
          final result = await provider.fetchMetrics(
            _request(kind, url: url),
            cancel,
          );
          expect(result.availability, MetricAvailability.unsupported);
          expect(result.hasAnyMetric, isFalse);
          expect(
            result.noteSafe,
            url?.startsWith('https://t.me/c/') == true
                ? 'tg_private_views_unavailable'
                : 'tg_legacy_channel_unknown',
          );
        }
        expect(calls, isEmpty);
        expect(embeds, isEmpty);
      },
    );

    test('public permalink identifies the channel for both requests', () async {
      reply(count);
      html = '<span class="tgme_widget_message_views">12</span>';
      final result = await provider.fetchMetrics(
        _request(kind, destination: ' ', url: 'https://t.me/oldpub/42'),
        cancel,
      );
      expect(jsonDecode(bodies.single), {'chat_id': '@oldpub'});
      expect(embeds.single.uri.path, '/oldpub/42');
      expect(result.subscribers, 123);
      expect(result.views, 12);
    });

    test(
      'public URL supplies username and ID when the Bot API fails',
      () async {
        reply(_echo, status: 401);
        html = "<span class='tgme_widget_message_views'>482</span>";
        final result = await provider.fetchMetrics(
          _request(kind, ids: [], url: 'https://t.me/photos/983'),
          cancel,
        );
        expect(embeds.single.uri.path, '/photos/983');
        expect(result.views, 482);
        expect(result.subscribers, isNull);
        expect(result.errorCode, 'analytics_refresh_failed');
        _safe(result);
      },
    );

    test(
      'private destinations and invalid usernames never reach the embed server',
      () async {
        for (final (channel, url) in [
          ('-100123', null),
          ('-100123', 'https://t.me/public/42'),
          ('@channel', 'https://t.me/c/123/42'),
          ('@a/bc', 'https://t.me.example.invalid/channel/42'),
        ]) {
          reply(count);
          final result = await provider.fetchMetrics(
            _request(kind, destination: channel, url: url),
            cancel,
          );
          expect(result.availability, MetricAvailability.unsupported);
          expect(result.subscribers, 123);
          expect(result.views, isNull);
          expect(result.noteSafe, 'tg_private_views_unavailable');
          expect(jsonDecode(bodies.last), {'chat_id': channel});
        }
        expect(embeds, isEmpty);
      },
    );

    test('missing configuration produces no requests', () async {
      final missing = TelegramAnalyticsProvider(
        config: const TelegramPublisherConfig(botToken: ''),
        apiBase: base,
      );
      final result = await missing.fetchMetrics(
        _request(kind, destination: '@photos'),
        cancel,
      );
      expect(result.availability, MetricAvailability.failed);
      expect(result.errorCode, 'analytics_config_missing');
      expect(result.noteSafe, result.errorCode);
      expect(calls, isEmpty);
      expect(embeds, isEmpty);
    });

    test('missing or malformed counters remain null', () async {
      for (final markup in [
        'deleted',
        '<span class="tgme_widget_message_views">12,3</span>',
      ]) {
        reply(count);
        html = markup;
        final result = await provider.fetchMetrics(
          _request(kind, destination: '@photos'),
          cancel,
        );
        expect(result.noteSafe, 'tg_embed_views_unavailable');
        expect(result.availability, MetricAvailability.unsupported);
        expect(result.views, isNull);
        expect(result.subscribers, 123);
      }
    });

    test('rejects embeds over 512 KiB even if a counter comes first', () async {
      reply(count);
      html =
          '<span class="tgme_widget_message_views">9</span>${'x' * (512 * 1024)}';
      final result = await provider.fetchMetrics(
        _request(kind, destination: '@photos'),
        cancel,
      );
      expect(result.views, isNull);
      expect(result.errorCode, 'analytics_refresh_failed');
      expect(result.noteSafe, result.errorCode);
      _safe(result);
    });
  });

  group('Instagram', () {
    const kind = PlatformKind.instagram;
    const post = {
      'like_count': 17,
      'comments_count': 0,
      'permalink': 'https://example.invalid/',
    };
    InstagramAnalyticsProvider provider() => InstagramAnalyticsProvider(
      config: InstagramPublisherConfig(accessToken: _access),
      graphBaseUri: base,
      clock: () => _now,
    );

    test(
      'concurrent accounts keep their Graph origin and bearer token',
      () async {
        final adapter = InstagramAnalyticsProvider.dynamic(
          configProvider: () => fail('unexpected default account'),
          resolveConfig: (id) async => switch (id) {
            'login' => InstagramPublisherConfig(accessToken: _access),
            'suat' => InstagramPublisherConfig(
              accessToken: _newAccess,
              authMode: InstagramAuthMode.facebookBusinessSystemUser,
              tokenExpiresAt: _now,
            ),
            _ => null,
          },
          graphBaseUri: base.resolve('/instagram/v22.0'),
          facebookGraphBaseUri: base.resolve('/facebook/v22.0'),
          clock: () => _now,
        );
        for (var i = 0; i < 4; i++) {
          reply({...post, 'data': <Object?>[]});
        }
        final results = await Future.wait([
          for (final id in ['login', 'suat'])
            adapter.fetchMetrics(
              _request(kind, accountId: id, ids: [id]),
              cancel,
            ),
        ]);
        expect(results.map((result) => result.likes), [17, 17]);
        expect(
          calls.map((call) => call.uri.path),
          unorderedEquals([
            '/instagram/v22.0/login',
            '/instagram/v22.0/login/insights',
            '/facebook/v22.0/suat',
            '/facebook/v22.0/suat/insights',
          ]),
        );
        for (final call in calls) {
          final token = call.uri.path.startsWith('/facebook/')
              ? _newAccess
              : _access;
          expect(
            call.headers.value('authorization') == 'Bearer $token',
            isTrue,
          );
        }
      },
    );

    for (final (insights, status, code, expected) in [
      (false, 400, 190, 'ig_token_revoked'),
      (false, 400, '190', 'ig_token_revoked'),
      (false, 400, 10, 'ig_permission_denied'),
      (true, 400, 190, 'ig_token_revoked'),
      (true, 400, '190', 'ig_token_revoked'),
      (true, 401, null, 'ig_token_revoked'),
      (true, 403, null, 'ig_insights_permission_missing'),
      (true, 400, 10, 'ig_insights_permission_missing'),
      (true, 400, 200, 'ig_insights_permission_missing'),
      (true, 400, 100, 'ig_insights_unavailable'),
      (true, 400, null, 'ig_insights_unavailable'),
    ]) {
      test(
        'Unified Login ${insights ? "insights" : "post"} HTTP $status / Graph ${jsonEncode(code)}',
        () async {
          final adapter = InstagramAnalyticsProvider(
            config: InstagramPublisherConfig(
              accessToken: _access,
              authMode: InstagramAuthMode.facebookBusinessSystemUser,
              tokenExpiresAt: _now.subtract(const Duration(days: 1)),
            ),
            graphBaseUri: base,
            facebookGraphBaseUri: base.resolve('/facebook'),
            clock: () => _now,
          );
          if (insights) reply(post);
          reply({
            'error': {'code': code, 'message': _echo},
          }, status: status);
          final result = await adapter.fetchMetrics(_request(kind), cancel);
          expect(calls.map((r) => r.uri.path), [
            '/facebook/42',
            if (insights) '/facebook/42/insights',
          ]);
          _safe(result);
          expect(result.noteSafe, expected);
          if (expected.startsWith('ig_insights_')) {
            expect(result.availability, MetricAvailability.available);
            expect(result.errorCode, isNull);
            expect([result.likes, result.comments], [17, 0]);
          } else {
            expect(result.availability, MetricAvailability.permissionDenied);
            expect(result.errorCode, expected);
            expect(result.hasAnyMetric, isFalse);
          }
        },
      );
    }

    for (final (code, subcode, expected) in [
      ('100', '33', 'ig_account_not_accessible'),
      ('17', null, 'ig_rate_limited'),
    ]) {
      test(
        'Unified Login preserves $expected without Graph messages',
        () async {
          reply(post);
          reply({
            'error': {'code': code, 'error_subcode': subcode, 'message': _echo},
          }, status: 400);
          final adapter = InstagramAnalyticsProvider(
            config: InstagramPublisherConfig(
              accessToken: _access,
              authMode: InstagramAuthMode.facebookBusinessSystemUser,
            ),
            facebookGraphBaseUri: base,
          );
          final result = await adapter.fetchMetrics(_request(kind), cancel);
          expect(result.availability, MetricAvailability.failed);
          expect(result.errorCode, expected);
          expect(result.noteSafe, expected);
          _safe(result);
        },
      );
    }

    for (final subcode in [33, '33']) {
      test(
        'insights Graph 100 / ${jsonEncode(subcode)} fails the account check',
        () async {
          reply(post);
          reply({
            'error': {'code': 100, 'error_subcode': subcode, 'message': _echo},
          }, status: 400);
          final result = await provider().fetchMetrics(_request(kind), cancel);
          expect(result.availability, MetricAvailability.failed);
          expect(result.errorCode, 'analytics_refresh_failed');
          expect(result.hasAnyMetric, isFalse);
          _safe(result);
        },
      );
    }

    test('legacy insights 401 remains a credential failure', () async {
      reply(post);
      reply({'error': _echo}, status: 401);
      final result = await provider().fetchMetrics(_request(kind), cancel);
      expect(result.errorCode, 'ig_permission_denied');
      expect(result.hasAnyMetric, isFalse);
      expect(calls, hasLength(2));
    });

    test(
      'reads base fields and both insight value shapes with Bearer auth',
      () async {
        reply(post);
        reply({
          'data': [
            for (final name in ['views', 'reach', 'saved'])
              {
                'name': name,
                'values': [
                  {
                    'value': {'views': 901, 'reach': 723, 'saved': 5}[name],
                  },
                ],
              },
            {
              'name': 'shares',
              'total_value': {'value': 3},
            },
          ],
        });
        final result = await provider().fetchMetrics(_request(kind), cancel);
        expect(result.availability, MetricAvailability.available);
        expect(
          [
            result.likes,
            result.comments,
            result.views,
            result.reach,
            result.saves,
            result.shares,
          ],
          [17, 0, 901, 723, 5, 3],
        );
        expect(calls.map((r) => r.uri.path), ['/42', '/42/insights']);
        expect(calls.first.uri.queryParameters, {
          'fields': 'like_count,comments_count,permalink',
        });
        expect(calls.last.uri.queryParameters, {
          'metric': 'views,reach,saved,shares',
        });
        for (final request in calls) {
          expect(request.method, 'GET');
          expect(
            request.headers.value('authorization') == 'Bearer $_access',
            isTrue,
          );
        }
      },
    );

    test(
      'refreshes near expiry, uses new credentials and leaves missing fields null',
      () async {
        reply({'access_token': _newAccess, 'expires_in': 3600});
        reply({'comments_count': 2});
        reply({'data': <Object?>[]});
        DateTime? expiry;
        final adapter = InstagramAnalyticsProvider.dynamic(
          configProvider: () async => InstagramPublisherConfig(
            accessToken: _access,
            tokenExpiresAt: _now.add(const Duration(days: 8)),
          ),
          tokenRefreshWindow: const Duration(days: 9),
          graphBaseUri: base.resolve('/v22.0'),
          clock: () => _now,
          onTokenRefreshed: (token, until) async {
            expect(token == _newAccess, isTrue);
            expiry = until;
          },
        );
        final result = await adapter.fetchMetrics(_request(kind), cancel);
        expect(calls.first.uri.path, '/refresh_access_token');
        expect(
          calls.first.uri.queryParameters['access_token'] == _access,
          isTrue,
        );
        expect(expiry, _now.add(const Duration(hours: 1)));
        for (final request in calls.skip(1)) {
          expect(
            request.headers.value('authorization') == 'Bearer $_newAccess',
            isTrue,
          );
        }
        expect(result.comments, 2);
        expect(result.likes, isNull);
        expect(result.views, isNull);
        expect(result.reach, isNull);
      },
    );

    for (final status in [400, 403]) {
      test('insights $status preserves likes and comments only', () async {
        reply(post);
        reply({'error': _echo}, status: status);
        final result = await provider().fetchMetrics(_request(kind), cancel);
        expect(result.availability, MetricAvailability.available);
        expect([result.likes, result.comments], [17, 0]);
        expect([
          result.views,
          result.reach,
          result.saves,
          result.shares,
        ], everyElement(isNull));
        expect(
          result.noteSafe,
          status == 403
              ? 'ig_insights_permission_missing'
              : 'ig_insights_unavailable',
        );
        _safe(result);
      });
    }
    for (final status in [401, 403]) {
      test('base $status is permission denied and sanitized', () async {
        reply({
          'error': {'message': _echo},
        }, status: status);
        final result = await provider().fetchMetrics(_request(kind), cancel);
        expect(result.availability, MetricAvailability.permissionDenied);
        expect(result.errorCode, 'ig_permission_denied');
        expect(result.noteSafe, result.errorCode);
        expect(result.hasAnyMetric, isFalse);
        expect(calls, hasLength(1));
        _safe(result);
      });
    }

    test('rejects invalid IDs before sending credentials', () async {
      final result = await provider().fetchMetrics(
        _request(kind, ids: ['../other']),
        cancel,
      );
      expect(result.availability, MetricAvailability.failed);
      expect(calls, isEmpty);
    });

    test('does not follow redirects', () async {
      reply(_echo, status: 302);
      final result = await provider().fetchMetrics(_request(kind), cancel);
      expect(result.availability, MetricAvailability.failed);
      expect(calls, hasLength(1));
      _safe(result);
    });
  });

  group('Pinterest', () {
    const kind = PlatformKind.pinterest;
    const summary = {
      'all': {
        'summary_metrics': {
          'IMPRESSION': 12,
          'SAVE': 4,
          'PIN_CLICK': 3,
          'OUTBOUND_CLICK': 1,
        },
      },
    };
    PinterestAnalyticsProvider provider({
      PinterestTokenRefreshCallback? refreshed,
    }) => PinterestAnalyticsProvider(
      config: PinterestPublisherConfig(
        standardAccess: true,
        accessToken: _access,
        refreshToken: _refresh,
        appId: 'app',
        appSecret: _secret,
      ),
      apiBaseUri: base,
      clock: () => _now,
      onTokenRefreshed: refreshed,
    );

    test('resolves the Pinterest account before choosing its tier', () async {
      final adapter = PinterestAnalyticsProvider.dynamic(
        configProvider: () => fail('unexpected default account'),
        resolveConfig: (id) async => PinterestPublisherConfig(
          accountId: id!,
          accessToken: id == 'live' ? _access : _newAccess,
          standardAccess: id == 'live',
        ),
        apiBaseUri: base,
        sandboxApiBaseUri: base.resolve('/sandbox'),
      );
      final trial = await adapter.fetchMetrics(
        _request(kind, accountId: 'trial'),
        cancel,
      );
      expect(trial.availability, MetricAvailability.sandbox);
      expect(calls, isEmpty);
      reply(summary);
      final live = await adapter.fetchMetrics(
        _request(kind, accountId: 'live'),
        cancel,
      );
      expect(live.views, 12);
      expect(calls.single.uri.path, '/v5/pins/42/analytics');
      expect(
        calls.single.headers.value('authorization') == 'Bearer $_access',
        isTrue,
      );
    });

    test('trial/sandbox returns no metrics without network access', () async {
      final adapter = PinterestAnalyticsProvider.dynamic(
        configProvider: () async => const PinterestPublisherConfig(),
        apiBaseUri: base,
        sandboxApiBaseUri: base,
      );
      final result = await adapter.fetchMetrics(_request(kind), cancel);
      expect(result.availability, MetricAvailability.sandbox);
      expect(result.hasAnyMetric, isFalse);
      expect(result.noteSafe, 'pin_sandbox_no_analytics');
      expect(calls, isEmpty);
    });

    test(
      'saved sandbox tier and legacy trial detail override live settings',
      () async {
        for (final request in [
          _request(kind, isSandbox: true),
          _request(kind, detail: 'pin_published_trial'),
        ]) {
          final result = await provider().fetchMetrics(request, cancel);
          expect(result.availability, MetricAvailability.sandbox);
          expect(result.noteSafe, 'pin_sandbox_no_analytics');
          expect(result.hasAnyMetric, isFalse);
        }
        expect(calls, isEmpty);
      },
    );

    test(
      'production pins still refresh and fetch live after switching to trial',
      () async {
        reply({'access_token': _newAccess});
        reply(summary);
        final adapter = PinterestAnalyticsProvider(
          config: PinterestPublisherConfig(
            refreshToken: _refresh,
            appId: 'app',
            appSecret: _secret,
          ),
          apiBaseUri: base.resolve('/live'),
          sandboxApiBaseUri: base.resolve('/sandbox'),
        );
        final result = await adapter.fetchMetrics(
          _request(kind, isSandbox: false),
          cancel,
        );
        expect(result.availability, MetricAvailability.available);
        expect(result.views, 12);
        expect(calls.map((r) => r.uri.path), [
          '/live/v5/oauth/token',
          '/live/v5/pins/42/analytics',
        ]);
        expect(
          calls.last.headers.value('authorization') == 'Bearer $_newAccess',
          isTrue,
        );
      },
    );

    test(
      'failed OAuth refresh is safe and does not block a later retry',
      () async {
        final adapter = provider();
        reply(_echo, status: 401);
        reply(_echo, status: 400);
        final failure = await adapter.fetchMetrics(_request(kind), cancel);
        expect(failure.errorCode, 'analytics_refresh_failed');
        expect(failure.noteSafe, failure.errorCode);
        _safe(failure);
        reply(_echo, status: 401);
        reply({'access_token': _newAccess});
        reply(summary);
        final retry = await adapter.fetchMetrics(_request(kind), cancel);
        expect(retry.views, 12);
        expect(retry.noteSafe, isNull);
      },
    );

    test('single pin uses the UTC inclusive 90-day date range', () async {
      reply(summary);
      final result = await provider().fetchMetrics(
        _request(kind, created: DateTime.utc(2024)),
        cancel,
      );
      expect(result.availability, MetricAvailability.available);
      expect(
        [result.views, result.saves, result.clicks, result.outboundClicks],
        [12, 4, 3, 1],
      );
      expect(calls.single.method, 'GET');
      expect(calls.single.uri.path, '/v5/pins/42/analytics');
      expect(calls.single.uri.queryParameters, {
        'start_date': '2026-09-28',
        'end_date': '2026-12-26',
        'metric_types': 'IMPRESSION,SAVE,PIN_CLICK,OUTBOUND_CLICK',
      });
    });

    test(
      'multi-pin totals exclude incomplete saves even when the only count is zero',
      () async {
        reply({
          'all': {
            'summary_metrics': {'IMPRESSION': 7, 'SAVE': 0},
            'daily_metrics': [
              {
                'metrics': {'IMPRESSION': 7, 'PIN_CLICK': 2},
              },
            ],
          },
        });
        reply({
          'all': {
            'daily_metrics': [
              {
                'metrics': {'IMPRESSION': 5, 'PIN_CLICK': 1},
              },
              {
                'metrics': {'IMPRESSION': 6},
              },
            ],
          },
        });
        final result = await provider().fetchMetrics(
          _request(
            kind,
            ids: [],
            legacy: 'p1,p2',
            created: DateTime.parse('2026-12-20T01:00:00+03:00'),
          ),
          cancel,
        );
        expect(calls.map((r) => r.uri.path), [
          '/v5/pins/p1/analytics',
          '/v5/pins/p2/analytics',
        ]);
        expect(calls.first.uri.queryParameters['start_date'], '2026-12-19');
        expect(
          [result.views, result.saves, result.clicks, result.outboundClicks],
          [18, null, 3, null],
        );
        expect(result.noteSafe, 'pin_partial_metrics');
      },
    );

    test(
      '401 refreshes once and reuses the rotated token for subsequent pins',
      () async {
        reply(_echo, status: 401);
        reply({'access_token': _newAccess, 'expires_in': 3600});
        reply(summary);
        reply(summary);
        var refreshed = false;
        final adapter = provider(
          refreshed: ({required accessToken, refreshToken, expiresAt}) async {
            refreshed = accessToken == _newAccess;
          },
        );
        final result = await adapter.fetchMetrics(
          _request(
            kind,
            ids: ['a', 'b'],
            created: _now.add(const Duration(days: 1)),
          ),
          cancel,
        );
        expect(result.views, 24);
        expect(refreshed, isTrue);
        expect(calls.first.uri.queryParameters['start_date'], '2026-12-26');
        expect(calls.first.uri, calls[2].uri);
        expect(calls[1].uri.path, '/v5/oauth/token');
        expect(calls[1].method, 'POST');
        final form = Uri.splitQueryString(bodies[1]);
        expect(form['grant_type'], 'refresh_token');
        expect(form['refresh_token'] == _refresh, isTrue);
        final basic = base64Encode(utf8.encode('app:$_secret'));
        expect(
          calls[1].headers.value('authorization') == 'Basic $basic',
          isTrue,
        );
        for (final request in calls.skip(2)) {
          expect(
            request.headers.value('authorization') == 'Bearer $_newAccess',
            isTrue,
          );
        }
      },
    );

    for (final status in [401, 403]) {
      test(
        '$status returns permission denied with no partial totals or credential leaks',
        () async {
          reply(summary);
          if (status == 401) {
            reply(_echo, status: 401);
            reply({'access_token': _newAccess});
          }
          reply(_echo, status: status);
          final result = await provider().fetchMetrics(
            _request(kind, ids: ['1', '2']),
            cancel,
          );
          expect(result.availability, MetricAvailability.permissionDenied);
          expect(result.errorCode, 'pin_permission_denied');
          expect(result.noteSafe, result.errorCode);
          expect(result.hasAnyMetric, isFalse);
          _safe(result);
        },
      );
    }

    test(
      'CancelToken interrupts a stalled pin before the next request',
      () async {
        final pending = Completer<void>();
        reply(pending);
        final future = provider().fetchMetrics(
          _request(kind, ids: ['a', 'b']),
          cancel,
        );
        await pending.future.timeout(const Duration(seconds: 2));
        cancel.cancel();
        final result = await future.timeout(const Duration(seconds: 2));
        expect(result.availability, MetricAvailability.failed);
        expect(result.errorCode, 'analytics_cancelled');
        expect(result.noteSafe, result.errorCode);
        expect(calls, hasLength(1));
      },
    );
  });
}
