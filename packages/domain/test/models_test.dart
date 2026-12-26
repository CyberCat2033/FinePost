import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const tg = PlatformKind.telegram;
  const pin = PlatformKind.pinterest;
  const exif = ExifSummary(cameraModel: 'Camera', iso: 100, hasGps: true);

  test('Instagram accounts retain their own login mode across edits', () {
    const account = PlatformAccount(id: 'ig', platform: PlatformKind.instagram);
    const settings = AppSettings();
    const suat = InstagramAuthMode.facebookBusinessSystemUser;
    final business = account.copyWith(instagramAuthMode: suat);
    expect(account.instagramAuthMode, InstagramAuthMode.instagramLogin);
    expect(settings.instagramAuthMode, account.instagramAuthMode);
    expect(business, isNot(account));
    expect(business.copyWith(label: 'Studio').instagramAuthMode, suat);
    expect(business.copyWith().hashCode, business.hashCode);
    expect(
      settings.copyWith(instagramAuthMode: suat, activePresetId: 'p'),
      const AppSettings(instagramAuthMode: suat, activePresetId: 'p'),
    );
  });

  test(
    'account names prefer trimmed labels, handles, external IDs, then IDs',
    () {
      const account = PlatformAccount(id: ' local ', platform: pin);
      final external = account.copyWith(externalId: ' 123 ');
      final verified = external.copyWith(handle: ' @pins ', label: ' ');
      final named = verified.copyWith(
        label: ' Travel ',
        appId: 'app',
        standardAccess: true,
        sessionExpiresAt: '2026-12-26T00:00:00Z',
        isDefault: true,
        sortOrder: 1,
      );
      expect(account.displayName, 'local');
      expect(external.displayName, '123');
      expect(verified.displayName, '@pins');
      expect(named.displayName, 'Travel');
      expect(named.copyWith(), named);
      expect(named.copyWith().hashCode, named.hashCode);
      expect(named.copyWith(standardAccess: false), isNot(named));
      expect(named.copyWith(isDefault: false), isNot(named));
      expect(named.copyWith(sessionExpiresAt: ''), isNot(named));
      expect(named.copyWith(appId: ''), isNot(named));
      expect(named.copyWith(sortOrder: 0), isNot(named));
    },
  );

  test('channel names and discussion groups ignore whitespace', () {
    const channel = TelegramChannel(
      id: ' local ',
      accountId: 'bot',
      channelId: ' @photos ',
      discussionGroupId: ' ',
    );
    expect(channel.displayName, '@photos');
    expect(channel.copyWith(channelId: ' ').displayName, 'local');
    expect(channel.hasDiscussionGroup, isFalse);
    final linked = channel.copyWith(
      label: ' Photos ',
      discussionGroupId: '-100123',
      isDefault: true,
      sortOrder: 1,
    );
    expect(linked.displayName, 'Photos');
    expect(linked.hasDiscussionGroup, isTrue);
    expect(linked.copyWith(), linked);
    expect(linked.copyWith().hashCode, linked.hashCode);
    expect(linked.copyWith(accountId: 'other'), isNot(linked));
    expect(linked.copyWith(channelId: '@other'), isNot(linked));
    expect(linked.copyWith(discussionGroupId: ''), isNot(linked));
  });

  test('preset target IDs can each be cleared independently', () {
    const empty = AccountPreset(id: 'p', name: 'Travel', sortOrder: 2);
    final preset = empty.copyWith(
      telegramChannelId: 'channel',
      instagramAccountId: 'ig',
      pinterestAccountId: 'pin',
    );
    expect(preset.copyWith(), preset);
    expect(preset.copyWith().hashCode, preset.hashCode);
    final withoutTg = preset.copyWith(telegramChannelId: null);
    expect(withoutTg, isNot(preset));
    expect(withoutTg.telegramChannelId, isNull);
    expect(withoutTg.instagramAccountId, 'ig');
    final onlyPin = withoutTg.copyWith(instagramAccountId: null);
    expect(onlyPin, isNot(withoutTg));
    expect(onlyPin.pinterestAccountId, 'pin');
    expect(onlyPin, isNot(empty));
    expect(onlyPin.copyWith(pinterestAccountId: null), empty);
  });

  test('drafts, boards and settings retain or explicitly clear bindings', () {
    final draft = PlatformDraft(platform: tg);
    final bound = draft.copyWith(accountId: 'bot', telegramChannelId: 'ch');
    expect(bound.copyWith(), bound);
    expect(bound.copyWith(accountId: null), isNot(bound));
    expect(bound.copyWith(telegramChannelId: null), isNot(bound));
    expect(bound.copyWith(accountId: null, telegramChannelId: null), draft);

    const board = PinterestBoard(id: 'b', name: 'Travel');
    final scoped = board.copyWith(accountId: 'pin');
    expect(scoped, isNot(board));
    expect(scoped.copyWith(), scoped);
    expect(scoped.copyWith(accountId: null), board);

    const legacy = AppSettings(telegramChannelId: '@travel');
    final settings = legacy.copyWith(activePresetId: 'p');
    expect(settings, isNot(legacy));
    expect(settings.copyWith(), settings);
    expect(settings.copyWith(activePresetId: null), legacy);
  });

  test('each nullable target binding participates in value equality', () {
    final target = PublishTargetState(
      platform: tg,
      updatedAt: DateTime.utc(2026),
    );
    final bound = target.copyWith(
      accountId: 'bot',
      destinationId: 'ch',
      destinationLabel: 'Travel',
    );
    expect(bound.copyWith(), bound);
    expect(bound.copyWith(accountId: null), isNot(bound));
    expect(bound.copyWith(destinationId: null), isNot(bound));
    expect(bound.copyWith(destinationLabel: null), isNot(bound));
    expect(
      bound.copyWith(
        accountId: null,
        destinationId: null,
        destinationLabel: null,
      ),
      target,
    );
  });

  test('media snapshots embeddings and allows clearing optional fields', () {
    final vector = [1.0, 0.0];
    final item = MediaItem(
      id: 'a',
      sourcePath: '/a.jpg',
      fileName: 'a.jpg',
      embedding: vector,
      exif: exif,
      isDuplicate: true,
      duplicateNote: 'Seen',
      artAssetPath: 'mock',
    );
    vector.clear();
    expect(item.embedding, [1, 0]);
    expect(() => item.embedding!.add(2), throwsUnsupportedError);
    expect(item.copyWith(), item);
    expect(item.copyWith().hashCode, item.hashCode);
    final edited = item.copyWith(
      isDuplicate: false,
      duplicateNote: null,
      embedding: null,
    );
    expect(edited.isDuplicate, isFalse);
    expect(edited.duplicateNote, isNull);
    expect(edited.embedding, isNull);
    expect(edited.artAssetPath, 'mock');
    expect(item.duplicateNote, 'Seen');
    expect(
      edited.exif.copyWith(iso: null),
      const ExifSummary(cameraModel: 'Camera', hasGps: true),
    );
  });

  test('group and draft snapshots are deeply immutable', () {
    final tags = ['#test'];
    final draft = PlatformDraft(platform: pin, boardId: 'b', hashtags: tags);
    final drafts = {pin: draft};
    final ids = ['a', 'b'];
    final group = PostGroup(
      id: 'g',
      mediaIds: ids,
      coverMediaId: 'b',
      drafts: drafts,
    );
    tags.clear();
    drafts.clear();
    ids.clear();
    expect(group.mediaIds, ['a', 'b']);
    expect(group.drafts[pin]!.hashtags, ['#test']);
    expect(() => group.mediaIds.removeLast(), throwsUnsupportedError);
    expect(() => group.drafts.clear(), throwsUnsupportedError);
    expect(() => draft.hashtags.clear(), throwsUnsupportedError);
    expect(group.copyWith(coverMediaId: null).coverMediaId, isNull);
    expect(draft.copyWith(boardId: null).boardId, isNull);
    expect(group.coverMediaId, 'b');
    expect(group.copyWith(mediaIds: ['b', 'a']), isNot(group));
  });

  test('draft map equality and hash ignore insertion order', () {
    final telegram = PlatformDraft(platform: tg);
    final pinterest = PlatformDraft(platform: pin);
    final group = PostGroup(id: 'g', drafts: {tg: telegram, pin: pinterest});
    final copy = group.copyWith(
      drafts: {pin: pinterest.copyWith(), tg: telegram.copyWith()},
    );
    expect(copy, group);
    expect({group, copy}, hasLength(1));
  });

  test('published content owns collections and compares by value', () {
    final time = DateTime.utc(2026);
    const photo = PublishedMediaSnapshot(
      mediaId: 'm',
      fileName: 'm.jpg',
      sourcePath: '/m.jpg',
    );
    final media = [photo];
    final tags = ['#dusk'];
    final targets = {
      pin: PublishedTargetSnapshot(platform: pin, hashtags: tags),
      tg: PublishedTargetSnapshot(platform: tg),
    };
    final snapshot = PublishedPostSnapshot(
      runId: 'r',
      capturedAt: time,
      media: media,
      targets: targets,
    );
    media.clear();
    tags.clear();
    targets.clear();
    final sameContent = PublishedPostSnapshot(
      runId: 'r',
      capturedAt: time,
      media: [photo],
      targets: {
        tg: PublishedTargetSnapshot(platform: tg),
        pin: PublishedTargetSnapshot(platform: pin, hashtags: ['#dusk']),
      },
    );
    expect(snapshot, sameContent);
    expect(snapshot.hashCode, sameContent.hashCode);
    expect(snapshot.media.single.position, 0);
    expect(snapshot.targets[pin]!.igCropMode, InstagramCropMode.original);
    expect(snapshot.media.clear, throwsUnsupportedError);
    expect(snapshot.targets.clear, throwsUnsupportedError);
    expect(snapshot.targets[pin]!.hashtags.clear, throwsUnsupportedError);
  });

  test('analytics can use the account captured in the published target', () {
    final time = DateTime.utc(2026);
    final target = PublishTargetState(platform: tg, updatedAt: time);
    final run = PublishRun(
      id: 'r',
      groupId: 'g',
      targets: {tg: target},
      createdAt: time,
    );
    expect(AnalyticsFetchRequest(run: run, target: target).accountId, isNull);
    final published = PublishedTargetSnapshot(
      platform: tg,
      accountId: 'bot',
      destinationId: 'channel',
      destinationLabel: 'News',
      destinationAddress: '@news',
    );
    final snapshot = PublishedPostSnapshot(
      runId: run.id,
      capturedAt: time,
      targets: {tg: published},
    );
    final request = AnalyticsFetchRequest(
      run: run,
      target: target,
      snapshot: snapshot,
      accountId: published.accountId,
    );
    final saved = request.snapshot!.targets[tg]!;
    expect(request.accountId, 'bot');
    expect(saved.destinationId, 'channel');
    expect(saved.destinationLabel, 'News');
    expect(saved.destinationAddress, '@news');
    for (final field in [
      PublishedTargetSnapshot(platform: tg, accountId: 'bot'),
      PublishedTargetSnapshot(platform: tg, destinationId: 'channel'),
      PublishedTargetSnapshot(platform: tg, destinationLabel: 'News'),
      PublishedTargetSnapshot(platform: tg, destinationAddress: '@news'),
    ]) {
      expect(field, isNot(PublishedTargetSnapshot(platform: tg)));
    }
  });

  test('structured remote IDs take precedence over trimmed legacy IDs', () {
    final legacy = PublishTargetState(
      platform: pin,
      remotePostId: ' a, ,b, ',
      updatedAt: DateTime.utc(2026),
    );
    expect(legacy.remotePostIds, isEmpty);
    expect(legacy.effectiveRemotePostIds, ['a', 'b']);
    expect(legacy.effectiveRemotePostIds.clear, throwsUnsupportedError);
    expect(legacy.copyWith(remotePostId: null).effectiveRemotePostIds, isEmpty);
    final ids = ['c', 'd'];
    final target = legacy.copyWith(remotePostIds: ids, destinationId: 'board');
    ids.clear();
    expect(target.effectiveRemotePostIds, ['c', 'd']);
    expect(target.remotePostIds.clear, throwsUnsupportedError);
    expect(target.copyWith(), target);
    expect(target.copyWith(destinationId: null), isNot(target));
    expect(target.copyWith(remotePostIds: []), isNot(target));
    expect(target.copyWith(destinationId: null).destinationId, isNull);
  });

  test('explicit tier overrides legacy detail and can be cleared', () {
    final legacy = PublishTargetState(
      platform: pin,
      detail: 'pin_published_trial',
      updatedAt: DateTime.utc(2026),
    );
    expect(legacy.isSandboxTier, isTrue);
    final standard = legacy.copyWith(isSandbox: false);
    expect(standard, isNot(legacy));
    expect(standard.copyWith().isSandboxTier, isFalse);
    expect(standard.copyWith(isSandbox: null), legacy);
    expect(standard.standardAccess, isTrue);
    expect(standard.copyWith(standardAccess: null), legacy);
    final trial = standard.copyWith(standardAccess: false);
    expect(trial.isSandbox, isTrue);
    expect(trial.copyWith(isSandbox: false), standard);
    expect(legacy.copyWith(standardAccess: true), standard);
  });

  test('no measurement is distinct from a measured zero', () {
    final time = DateTime.utc(2026);
    final absent = PlatformMetricsSnapshot(
      platform: tg,
      availability: MetricAvailability.notSynced,
      capturedAt: time,
    );
    expect(
      absent,
      isNot(
        PlatformMetricsSnapshot(
          platform: tg,
          availability: MetricAvailability.notSynced,
          capturedAt: time,
          batchId: 'refresh-1',
        ),
      ),
    );
    expect(absent.hasAnyMetric, isFalse);
    expect(absent.primaryExposure, isNull);
    final subscribersOnly = PlatformMetricsSnapshot(
      platform: tg,
      availability: MetricAvailability.unsupported,
      capturedAt: time,
      subscribers: 0,
    );
    expect(subscribersOnly.hasAnyMetric, isTrue);
    expect(subscribersOnly.primaryExposure, isNull);
    final measured = PlatformMetricsSnapshot(
      platform: pin,
      availability: MetricAvailability.available,
      capturedAt: time,
      views: 0,
      reach: 17,
    );
    expect(measured.hasAnyMetric, isTrue);
    expect(measured.primaryExposure, 0);
    final reachOnly = PlatformMetricsSnapshot(
      platform: pin,
      availability: MetricAvailability.available,
      capturedAt: time,
      reach: 17,
    );
    expect(reachOnly.primaryExposure, 17);
    expect(reachOnly, isNot(measured));
  });

  test('settings and post defaults protect GPS and exclude EXIF from AI', () {
    const settings = AppSettings();
    final group = PostGroup(id: 'g');
    expect(settings.defaultStripGps && group.stripGps, isTrue);
    expect(settings.defaultIncludeExifInAi || group.includeExifInAi, isFalse);
    expect(settings.stagingProvider, StagingProviderKind.cloudflareR2);
    expect(
      settings.copyWith(localeCode: 'ru'),
      const AppSettings(localeCode: 'ru'),
    );
    expect(settings.localeCode, 'en');
  });

  test('run and job own their target and media snapshots', () {
    final now = DateTime.utc(2026);
    final targets = {
      tg: PublishTargetState(
        platform: tg,
        status: PublishTargetStatus.queued,
        updatedAt: now,
      ),
    };
    final run = PublishRun(
      id: 'r',
      groupId: 'g',
      targets: targets,
      createdAt: now,
    );
    final items = <MediaItem>[];
    final job = PublishJob(
      runId: 'r',
      group: PostGroup(id: 'g'),
      targets: targets,
      mediaItems: items,
    );
    targets.clear();
    items.add(MediaItem(id: 'a', sourcePath: '/a', fileName: 'a'));
    expect(job.mediaItems, isEmpty);
    expect(job.targets, run.targets);
    expect(run.targets.keys, [tg]);
    expect(run.copyWith(), run);
    expect(() => run.targets.clear(), throwsUnsupportedError);
    expect(() => job.targets.clear(), throwsUnsupportedError);
    expect(() => job.mediaItems.clear(), throwsUnsupportedError);
  });

  test('VLM requests copy image bytes and include EXIF only by opt-in', () {
    final bytes = [1, 2, 3];
    final group = PostGroup(id: 'g');
    final request = VlmGenerationRequest(
      group: group,
      images: [bytes],
      exif: [exif],
    );
    bytes.clear();
    expect(request.images.single, [1, 2, 3]);
    expect(() => request.images.single.clear(), throwsUnsupportedError);
    expect(request.exif, isEmpty);
    final optedIn = VlmGenerationRequest(
      group: group.copyWith(includeExifInAi: true),
      images: [],
      exif: [exif],
      target: VlmGenerationTarget.singlePlatform,
      targetPlatform: PlatformKind.instagram,
      totalMediaCount: 6,
    );
    expect(optedIn.exif, [exif]);
    expect(optedIn.target, VlmGenerationTarget.singlePlatform);
    expect(optedIn.targetPlatform, PlatformKind.instagram);
    expect(optedIn.totalMediaCount, 6);
    expect(
      () => VlmGenerationRequest(
        group: group,
        images: [],
        target: VlmGenerationTarget.singlePlatform,
      ),
      throwsA(isA<AssertionError>()),
    );
    expect(
      () => VlmGenerationRequest(
        group: group,
        images: [],
        target: VlmGenerationTarget.hashtagsOnly,
        targetPlatform: PlatformKind.telegram,
      ),
      throwsA(isA<AssertionError>()),
    );
    const err = VlmException(VlmErrorCode.cancelled, 'Cancelled');
    expect(err.isCancelled, isTrue);
  });

  test(
    'VlmFrameSelector puts cover first and samples evenly up to maxFrames',
    () {
      List<MediaItem> makeItems(int count) => [
        for (var i = 0; i < count; i++)
          MediaItem(id: 'm$i', sourcePath: '/p/$i.jpg', fileName: '$i.jpg'),
      ];
      final six = makeItems(6);
      final coverMiddle = PostGroup(
        id: 'g',
        mediaIds: [for (final m in six) m.id],
        coverMediaId: 'm2',
      );
      expect(VlmFrameSelector.select(coverMiddle, six).map((m) => m.id), [
        'm2',
        'm0',
        'm3',
        'm5',
      ]);
      final three = makeItems(3);
      expect(
        VlmFrameSelector.select(
          PostGroup(id: 'g', mediaIds: ['m0', 'm1', 'm2'], coverMediaId: 'm1'),
          three,
        ).map((m) => m.id),
        ['m1', 'm0', 'm2'],
      );
      expect(VlmFrameSelector.select(coverMiddle, const []), isEmpty);
      expect(
        VlmFrameSelector.select(
          coverMiddle,
          six,
          maxFrames: 1,
        ).map((m) => m.id),
        ['m2'],
      );
      expect(
        VlmFrameSelector.select(
          coverMiddle,
          six,
          maxFrames: 2,
        ).map((m) => m.id),
        ['m2', 'm3'],
      );
    },
  );

  test('cancellation is idempotent and observable by late listeners', () async {
    final token = CancelToken();
    expect(token.isCancelled, isFalse);
    final event = token.onCancel;
    token.cancel();
    token.cancel();
    expect(token.isCancelled, isTrue);
    await event;
    await token.onCancel;
  });

  test('platform settings are optional and survive copies', () {
    const defaults = AppSettings();
    final settings = defaults.copyWith(
      telegramChannelId: 'channel',
      telegramDiscussionGroupId: 'discussion',
      instagramUserId: 'user',
      instagramAppId: 'ig',
      r2AccountId: 'account',
      r2BucketName: 'bucket',
      r2PublicBaseUrl: 'https://example.org',
      cloudflaredBinaryPath: '/bin/cloudflared',
      pinterestAppId: 'pin',
      pinterestStandardAccess: true,
    );
    expect(settings.copyWith(), settings);
    expect(settings.telegramChannelId, 'channel');
    expect(settings.telegramDiscussionGroupId, 'discussion');
    expect(settings.instagramUserId, 'user');
    expect(settings.instagramAppId, 'ig');
    expect(settings.r2AccountId, 'account');
    expect(settings.r2BucketName, 'bucket');
    expect(settings.r2PublicBaseUrl, 'https://example.org');
    expect(settings.cloudflaredBinaryPath, '/bin/cloudflared');
    expect(settings.pinterestAppId, 'pin');
    expect(settings.pinterestStandardAccess, isTrue);
    expect(settings.copyWith(pinterestStandardAccess: false), isNot(settings));
    expect(
      settings.copyWith(
        telegramChannelId: '',
        telegramDiscussionGroupId: '',
        instagramUserId: '',
        instagramAppId: '',
        r2AccountId: '',
        r2BucketName: '',
        r2PublicBaseUrl: '',
        cloudflaredBinaryPath: '',
        pinterestAppId: '',
        pinterestStandardAccess: false,
      ),
      defaults,
    );
  });

  test('initial runs snapshot title, count and applicable originals', () {
    final now = DateTime.utc(2026);
    final group = PostGroup(
      id: 'g',
      title: 'Trip',
      mediaIds: ['a', 'b'],
      tgAttachOriginals: true,
    );
    PublishRun plan(PostGroup source) =>
        PublishStateMachine.planInitialRun(source, runId: 'r', now: now);
    final run = plan(group);
    final empty = PublishRun(
      id: 'r',
      groupId: 'g',
      targets: {},
      createdAt: now,
    );
    expect(
      run,
      empty.copyWith(
        groupTitle: 'Trip',
        photoCount: 2,
        tgAttachOriginals: true,
      ),
    );
    expect(run.copyWith(), run);
    expect(run.copyWith(groupTitle: ''), isNot(run));
    expect(run.copyWith(photoCount: 0), isNot(run));
    expect(run.copyWith(tgAttachOriginals: false), isNot(run));
    expect(plan(group.copyWith(mediaIds: [], title: '')), empty);
  });

  test('published hash records include publication details in equality', () {
    const legacy = PublishedHashRecord(label: 'photo');
    expect(legacy.platform, isNull);
    expect(legacy.publishedAt, isNull);
    expect(legacy.remoteUrl, isNull);
    PublishedHashRecord record(PlatformKind platform) => PublishedHashRecord(
      label: 'photo',
      platform: platform,
      publishedAt: DateTime.utc(2026),
      remoteUrl: 'https://example.org/post',
    );
    expect({record(tg), record(tg), record(pin)}, hasLength(2));
    expect(record(tg).publishedAt, DateTime.utc(2026));
    expect(record(tg).remoteUrl, 'https://example.org/post');
  });

  test('connection checks own immutable model and metadata snapshots', () {
    final models = ['local'];
    final metadata = {'tier': 'standard'};
    final result = ConnectionCheckResult(
      ok: true,
      messageSafe: 'OK',
      discoveredModels: models,
      metadata: metadata,
    );
    models.clear();
    metadata.clear();
    expect(result.discoveredModels, ['local']);
    expect(result.metadata, {'tier': 'standard'});
    expect(result.discoveredModels.clear, throwsUnsupportedError);
    expect(result.metadata.clear, throwsUnsupportedError);
  });
}
