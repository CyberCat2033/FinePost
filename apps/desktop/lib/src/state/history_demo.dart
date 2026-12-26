part of 'history_controller.dart';

void _seedDemo(HistoryController c) {
  const posts = [
    (
      'Autumn Misty Morning',
      'autumn',
      4,
      0,
      'Autumn landscapes',
      'The fog lifted just long enough for the sun to catch the larches across the water.',
      '#autumn #morningmist #landscape',
      4820,
      [6370, 4852, 824, 54, 213, 81],
      [3250, 169, 221, 94],
    ),
    (
      'Old Town Rain Reflections',
      'neon',
      3,
      2,
      'City after dark',
      'A second city appeared in the puddles on the walk back from the station.',
      '#oldtown #rain #bluehour',
      3180,
      [5102, 4027, 531, 32, 144, 36],
      [430, 23, 41, 12],
    ),
    (
      'Monochrome Street Study',
      'neon',
      6,
      5,
      'Street in black and white',
      'Six frames from one corner. I waited for a lone umbrella to cross the light.',
      '#monochrome #streetphotography',
      2410,
      <int>[],
      [2082, 118, 92, 37],
    ),
    (
      'Gear Notes — 50mm f/1.4 Field Test',
      'alpine',
      0,
      10,
      '',
      'One lens for a week. At f/1.4 the corners soften and point lights turn into little crescents. By f/2.8 the edges are crisp enough for architecture. I’ll keep it in the bag for evening walks.',
      '#gearnotes #50mm',
      1820,
      <int>[],
      <int>[],
    ),
    (
      'Golden Hour Ridge',
      'autumn',
      2,
      18,
      'Peaks at sunset',
      'The last ten minutes before the ridge fell into shadow. Two frames, facing west.',
      '#goldenhour #mountains #alpenglow',
      5720,
      [9130, 7843, 1140, 68, 295, 142],
      [13930, 1794, 932, 370],
    ),
    (
      'Still Water, North Shore',
      'alpine',
      3,
      39,
      'Alpine lakes',
      'No wind until breakfast. The first ripple came from a trout just outside the frame.',
      '#alpine #mountainlake #reflections',
      2215,
      [3644, 2816, 427, 12, 105, 24],
      [5460, 350, 240, 143],
    ),
  ];
  final now = DateTime.now();
  for (final (i, post) in posts.indexed) {
    final (title, seed, count, age, board, caption, tags, tg, ig, pin) = post;
    final id = 'hist_${i + 1}';
    final start = now.subtract(Duration(days: age, hours: 12));
    final originals = i.isEven;
    final media = List.generate(count, (j) {
      final frame =
          (j + (i == 2 || i == 4 ? 1 : 0)) % (seed == 'autumn' ? 3 : 2) + 1;
      return PublishedMediaSnapshot(
        mediaId: '${id}_$j',
        fileName: '${seed}_${j + 1}.jpg',
        sourcePath: '',
        artAssetPath: 'assets/demo/$seed$frame.png',
        width: 6000,
        height: 4000,
        position: j,
      );
    });
    final targets = <PlatformKind, PublishTargetState>{};
    final drafts = <PlatformKind, PublishedTargetSnapshot>{};
    for (final platform in PlatformKind.values) {
      final isTg = platform == PlatformKind.telegram;
      final isPin = platform == PlatformKind.pinterest;
      if (!isTg && count == 0) continue;
      final failed = platform == PlatformKind.instagram && ig.isEmpty;
      final remote = [
        '${634 - i}',
        '180245376214000$i',
        '816278482106320$i',
      ][platform.index];
      targets[platform] = PublishTargetState(
        platform: platform,
        updatedAt: start,
        isSandbox: isPin && i == 1,
        status: failed
            ? PublishTargetStatus.failed
            : PublishTargetStatus.published,
        commentStatus: isTg && originals
            ? CommentDeliveryStatus.delivered
            : CommentDeliveryStatus.notApplicable,
        remotePostId: failed ? null : remote,
        remoteUrl: failed
            ? null
            : switch (platform) {
                PlatformKind.telegram => 'https://t.me/finepost_demo/$remote',
                PlatformKind.instagram => 'https://instagram.com/p/FPdemo$i/',
                PlatformKind.pinterest => 'https://pinterest.com/pin/$remote/',
              },
        errorCode: failed ? 'ig_container_timeout' : null,
      );
      drafts[platform] = PublishedTargetSnapshot(
        platform: platform,
        caption: isTg
            ? caption
            : isPin
            ? '$title — $caption'
            : '$caption Shot with a 50mm prime.',
        hashtags: [
          ...tags.split(' '),
          if (platform == PlatformKind.instagram) '#photodiary',
        ],
        boardId: isPin ? 'board_$i' : null,
        boardName: isPin ? board : null,
        title: isPin ? title : '',
        tgAttachOriginals: isTg && originals,
      );
    }
    final run = PublishRun(
      id: id,
      groupId: 'archive_$i',
      groupTitle: title,
      photoCount: count,
      coverArtAssetPath: media.firstOrNull?.artAssetPath,
      paletteSeed: seed,
      tgAttachOriginals: originals,
      targets: targets,
      createdAt: start,
      completedAt: start,
    );
    c._runs[id] = run;
    c._cacheSnapshot(
      PublishedPostSnapshot(
        runId: id,
        groupTitle: title,
        paletteSeed: seed,
        capturedAt: start,
        coverMediaId: media.firstOrNull?.mediaId,
        media: media,
        targets: drafts,
      ),
    );
    final history = c._metricHistoryByRun[id] = [];
    final interval =
        now.subtract(Duration(minutes: 8 + 7 * i)).difference(start) ~/ 4;
    for (final (j, weight) in [0.04, 0.32, 0.61, 0.86, 1.0].indexed) {
      final at = start.add(interval * j);
      int scaled(int n) => (n * weight).round();
      history.add(
        PlatformMetricsSnapshot(
          platform: PlatformKind.telegram,
          availability: MetricAvailability.available,
          capturedAt: at,
          batchId: 'batch_${at.microsecondsSinceEpoch}',
          views: scaled(tg),
          subscribers: 8310,
        ),
      );
      if (ig.isNotEmpty) {
        history.add(
          PlatformMetricsSnapshot(
            platform: PlatformKind.instagram,
            availability: MetricAvailability.available,
            capturedAt: at,
            batchId: 'batch_${at.microsecondsSinceEpoch}',
            views: scaled(ig[0]),
            reach: scaled(ig[1]),
            likes: scaled(ig[2]),
            comments: scaled(ig[3]),
            saves: scaled(ig[4]),
            shares: scaled(ig[5]),
          ),
        );
      }
      if (pin.isNotEmpty) {
        history.add(
          PlatformMetricsSnapshot(
            platform: PlatformKind.pinterest,
            availability: i == 1
                ? MetricAvailability.sandbox
                : MetricAvailability.available,
            capturedAt: at,
            batchId: 'batch_${at.microsecondsSinceEpoch}',
            views: scaled(pin[0]),
            saves: scaled(pin[1]),
            clicks: scaled(pin[2]),
            outboundClicks: scaled(pin[3]),
          ),
        );
      }
    }
    c._latest[id] = c._latestFor(c.metricHistoryFor(id));
  }
  c.selectedRunId = c._runs.keys.first;
}

PlatformMetricsSnapshot _nextDemoMetric(
  PlatformKind platform,
  List<PlatformMetricsSnapshot> history,
  DateTime at,
) {
  final prev = history.where((m) => m.platform == platform).lastOrNull;
  final ig = platform == PlatformKind.instagram;
  final pin = platform == PlatformKind.pinterest;
  return PlatformMetricsSnapshot(
    platform: platform,
    capturedAt: at,
    batchId: 'batch_${at.microsecondsSinceEpoch}',
    availability: prev?.availability ?? MetricAvailability.available,
    views:
        (prev?.views ?? 0) +
        (ig
            ? 59
            : pin
            ? 33
            : 37),
    subscribers: !ig && !pin ? (prev?.subscribers ?? 8310) + 1 : null,
    reach: ig ? (prev?.reach ?? 0) + 42 : null,
    likes: ig ? (prev?.likes ?? 0) + 7 : null,
    comments: ig ? (prev?.comments ?? 0) + 2 : null,
    shares: ig ? (prev?.shares ?? 0) + 1 : null,
    saves: ig || pin ? (prev?.saves ?? 0) + (ig ? 4 : 8) : null,
    clicks: pin ? (prev?.clicks ?? 0) + 7 : null,
    outboundClicks: pin ? (prev?.outboundClicks ?? 0) + 2 : null,
  );
}
