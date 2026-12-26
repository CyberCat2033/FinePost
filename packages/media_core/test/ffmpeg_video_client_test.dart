import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:finepost_media_core/src/ffmpeg_video_client.dart';
import 'package:test/test.dart';

const ffmpeg = '/usr/bin/ffmpeg';
const ffprobe = '/usr/bin/ffprobe';
const cpu = ['-hwaccel', 'none'];
final available = File(ffmpeg).existsSync() && File(ffprobe).existsSync();

Future<String> command(String tool, List<String> args) async {
  final child = await Process.start(tool, args, runInShell: false);
  final data = child.stdout.transform(utf8.decoder).join();
  final errors = child.stderr.transform(utf8.decoder).join();
  final exit = await child.exitCode.timeout(
    const Duration(seconds: 15),
    onTimeout: () {
      child.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  expect(exit, 0, reason: SecretSanitizer.redact(await errors));
  return data;
}

void main() {
  final stream = <String, Object?>{
    'codec_type': 'video',
    'width': 1920,
    'height': 1080,
    'duration': '4.125',
    'codec_name': 'h264',
    'r_frame_rate': '30000/1001',
    'avg_frame_rate': '0/0',
    'tags': {'rotate': '90'},
  };
  final silent = parseVideoInfo({
    'streams': [stream],
  });
  test('rotation tag, fractional fps and no audio', () {
    expect(silent.video.rotationDegrees, 90);
    expect(silent.video.fps, closeTo(29.97, 0.001));
    expect(silent.video.durationMs, 4125);
    expect(silent.video.hasAudio, false);
    expect(silent.video.hasGpsMetadata, false);
  });

  test(
    'visual seeks use the shorter positive duration and stay before EOF',
    () {
      for (final (track, container, playback, visual) in [
        ('4', '10', 10000, 4000),
        ('10', '4', 4000, 4000),
        ('0', '10', 10000, 10000),
        ('N/A', '10', 10000, 10000),
        ('4', '0', 4000, 4000),
      ]) {
        final info = parseVideoInfo({
          'streams': [
            {...stream, 'duration': track, 'avg_frame_rate': '25/1'},
          ],
          'format': {'duration': container},
        });
        expect(info.video.durationMs, playback);
        expect(info.visualDurationMs, visual);
        expect(info.frameTime(playback), visual - 40);
        expect(info.frameTime(-1), 0);
      }
    },
  );

  const mp4Request = VideoTranscodeRequest(
    sourcePath: 'clip.mp4',
    outputPath: 'out.mp4',
    targetPlatform: PlatformKind.telegram,
  );
  VideoInfo mp4({String sar = '1:1', int rotation = 0}) => parseVideoInfo({
    'streams': [
      {
        ...stream,
        'width': 720,
        'height': 576,
        'sample_aspect_ratio': sar,
        'pix_fmt': 'yuv420p',
        'tags': {'rotate': rotation},
      },
    ],
    'format': {'format_name': 'mov,mp4,m4a,3gp,3g2,mj2', 'size': '120000'},
  });

  test(
    'anamorphic display dimensions precede rotation and square-pixel scaling',
    () {
      for (final (rotation, scale) in [(0, '768:576'), (90, '576:768')]) {
        final info = mp4(sar: '16:15', rotation: rotation);
        expect((info.width, info.height), (768, 576));
        expect(info.canRemux(mp4Request), isFalse);
        final args = transcodeArguments(
          mp4Request,
          info,
          'out',
          VideoHardwareEncoder.cpu,
        );
        expect(args, contains('scale=$scale,setsar=1'));
      }
      expect(mp4(sar: '0:1').width, 720);
      expect(mp4(sar: 'N/A').width, 720);
    },
  );

  test('compatible MP4 with no GPS indicator gets a private stream copy', () {
    final info = mp4();
    expect(info.video.hasGpsMetadata, isFalse);
    final args = transcodeArguments(
      mp4Request,
      info,
      'out',
      VideoHardwareEncoder.cpu,
    );
    expect(
      args,
      containsAllInOrder([
        '-map_metadata',
        '-1',
        '-map_metadata:s',
        '-1',
        '-map_chapters',
        '-1',
        '-c',
        'copy',
        '-movflags',
        '+faststart',
      ]),
    );
    expect(args, isNot(contains('-vf')));
    expect(mp4(rotation: 90).canRemux(mp4Request), isFalse);
    expect(
      info.canRemux(
        const VideoTranscodeRequest(
          sourcePath: 'clip.mp4',
          outputPath: 'out.mp4',
          targetPlatform: PlatformKind.telegram,
          targetMaxBytes: 100000,
        ),
      ),
      isFalse,
    );
  });
  test('display matrix takes precedence, GPS and audio are detected', () {
    final info = parseVideoInfo({
      'streams': [
        {
          ...stream,
          'side_data_list': [
            {'rotation': -90},
          ],
        },
        {'codec_type': 'audio', 'codec_name': 'aac'},
      ],
      'format': {
        'bit_rate': '987654',
        'tags': {'com.apple.quicktime.location.ISO6709': 'test'},
      },
    });
    expect(info.video.rotationDegrees, 270);
    expect(info.video.bitrateBps, 987654);
    expect(info.video.hasAudio, true);
    expect(info.video.audioCodec, 'aac');
    expect(info.video.hasGpsMetadata, true);
  });
  test('CPU decode, private H.264 export and no GPU input flags', () {
    const request = VideoTranscodeRequest(
      sourcePath: 'a',
      outputPath: 'b',
      targetPlatform: PlatformKind.telegram,
    );
    final export = transcodeArguments(
      request,
      silent,
      'out',
      VideoHardwareEncoder.cpu,
    );
    for (final args in [frameArguments('a', 'b', 0, 768), export]) {
      expect(
        args,
        containsAllInOrder([
          ...cpu,
          '-i',
          '-map_metadata',
          '-1',
          '-map_chapters',
          '-1',
        ]),
      );
      expect(args.join(' '), isNot(matches('nvenc|vaapi|cuda')));
    }
    expect(export, containsAllInOrder(['libx264', 'yuv420p', '+faststart']));
  });
  test(
    'detection runs versions only unless explicitly asked to verify encoders',
    () async {
      final commands = <List<String>>[];
      Future<String> run(String tool, List<String> args) async {
        commands.add([tool, ...args]);
        if (args.contains('-version')) return '$tool version test';
        if (args.contains('-encoders')) return 'h264_nvenc h264_vaapi';
        if (args.contains('h264_nvenc')) {
          throw const MediaCoreException('Unavailable');
        }
        return '';
      }

      Future<VideoToolStatus> detect(bool hardware) => detectVideoTools(
        ffmpeg: (args) => run('ffmpeg', args),
        ffprobe: (args) => run('ffprobe', args),
        probeHardware: hardware,
      );
      expect((await detect(false)).availableHardwareEncoders, isEmpty);
      expect(commands, [
        ['ffmpeg', '-version'],
        ['ffprobe', '-version'],
      ]);
      commands.clear();
      expect((await detect(true)).availableHardwareEncoders, [
        VideoHardwareEncoder.vaapi,
      ]);
      expect(commands[2], ['ffmpeg', '-hide_banner', '-encoders']);
      expect(
        commands[3],
        containsAllInOrder(['-frames:v', '1', '-c:v', 'h264_nvenc']),
      );
      expect(
        commands[4],
        containsAllInOrder(['-frames:v', '1', '-c:v', 'h264_vaapi']),
      );
    },
  );

  test('invalid paths and cancellation fail safely', () async {
    final client = FfmpegVideoMediaClient(
      ffmpegPath: 'bad --version',
      ffprobePath: 'bad',
    );
    final status = await client.detectTools();
    expect(status.ffmpegAvailable, false);
    expect(status.ffprobeAvailable, false);
    expect(status.error, isNot(contains('bad')));
    await expectLater(
      client.probeVideo(
        'x',
        thumbnailCacheDir: '.',
        cancelToken: CancelToken()..cancel(),
      ),
      throwsA(isA<MediaCoreException>()),
    );
  });
  group('local ffmpeg', () {
    late Directory dir;
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('finepost_video_test_');
      addTearDown(() => dir.delete(recursive: true));
    });
    final client = FfmpegVideoMediaClient(
      ffmpegPath: ffmpeg,
      ffprobePath: ffprobe,
    );
    test('default detection inspects versions only', () async {
      final status = await client.detectTools();
      expect(status.ffmpegVersion, startsWith('ffmpeg version'));
      expect(status.ffprobeVersion, startsWith('ffprobe version'));
      expect(status.availableHardwareEncoders, isEmpty);
    });
    test(
      'command deadline stops a process and leaves no partial output',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'finepost_video_deadline_',
        );
        addTearDown(() => dir.delete(recursive: true));
        final fast = FfmpegVideoMediaClient(
          ffmpegPath: ffmpeg,
          commandTimeout: Duration.zero,
        );
        await expectLater(
          fast.extractPosterFrame(
            'missing.mp4',
            outputPath: '${dir.path}/poster.jpg',
            timestampMs: 0,
          ),
          throwsA(
            isA<MediaCoreException>().having(
              (e) => e.message,
              'deadline',
              contains('timed out'),
            ),
          ),
        );
        expect(dir.listSync(), isEmpty);
      },
    );
    test(
      '4s video with 8s audio samples pictures and strips non-GPS tags by remux',
      () async {
        final source = '${dir.path}/long-audio.mp4';
        final output = '${dir.path}/remux.mp4';
        await command(ffmpeg, [
          '-v',
          'error',
          ...cpu,
          '-f',
          'lavfi',
          '-i',
          'testsrc2=size=160x90:rate=12:duration=4',
          ...cpu,
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:duration=8',
          '-c:v',
          'libx264',
          '-preset',
          'ultrafast',
          '-c:a',
          'aac',
          '-metadata',
          'title=Private-title',
          '-metadata:s:v:0',
          'handler_name=Private-camera',
          source,
        ]);
        final probe = await client.probeVideo(
          source,
          thumbnailCacheDir: dir.path,
          coverTimestampMs: 7600,
        );
        final meta = probe.video!;
        expect(meta.durationMs, closeTo(8000, 100));
        expect(meta.coverTimestampMs, inInclusiveRange(3800, 3999));
        expect(meta.hasGpsMetadata, isFalse);
        expect(meta.keyframePaths, hasLength(4));
        final frames = await client.extractKeyframes(
          source,
          outputDir: dir.path,
          maxEdge: 320,
        );
        expect(frames, hasLength(4));
        final poster = await client.extractPosterFrame(
          source,
          outputPath: '${dir.path}/tail.jpg',
          timestampMs: 8000,
        );
        for (final file in [
          probe.thumbnailPath!,
          poster,
          ...meta.keyframePaths,
          ...frames,
        ]) {
          expect(await File(file).length(), greaterThan(0));
        }
        final result = await client.transcodeForPlatform(
          VideoTranscodeRequest(
            sourcePath: source,
            outputPath: output,
            targetPlatform: PlatformKind.pinterest,
          ),
        );
        expect(result.metadataStripped, isTrue);
        expect(result.outputPath, isNot(source));
        Future<String> tags(String path) => command(ffprobe, [
          '-v',
          'error',
          '-show_format',
          '-show_streams',
          '-of',
          'json',
          path,
        ]);
        expect(await tags(source), contains('Private-title'));
        expect(await tags(output), isNot(contains('Private-')));
        Future<String> videoHash(String path) => command(ffmpeg, [
          '-v',
          'error',
          ...cpu,
          '-i',
          path,
          '-map',
          '0:v:0',
          '-c',
          'copy',
          '-f',
          'hash',
          '-',
        ]);
        expect(await videoHash(output), await videoHash(source));
      },
    );
    test('probe, cache, extract, encode and verify GPS removal', () async {
      final source = '${dir.path}/test clip.mp4';
      final output = '${dir.path}/out.mp4';
      await command(ffmpeg, [
        '-v',
        'error',
        ...cpu,
        '-f',
        'lavfi',
        '-i',
        'testsrc2=size=864x486:rate=12',
        ...cpu,
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440',
        '-t',
        '4',
        '-c:v',
        'libx264',
        '-preset',
        'ultrafast',
        '-c:a',
        'aac',
        '-metadata',
        'location=+00.0000+000.0000/',
        '-metadata',
        'title=Private',
        '-y',
        source,
      ]);
      final probe = await client.probeVideo(
        source,
        thumbnailCacheDir: dir.path,
        coverTimestampMs: 500,
      );
      expect(
        probe.sha256,
        (await sha256.bind(File(source).openRead()).first).toString(),
      );
      expect(probe.video!.durationMs, closeTo(4000, 100));
      expect(probe.video!.hasGpsMetadata, true);
      expect(probe.video!.audioCodec, 'aac');
      expect(probe.fileSizeBytes, await File(source).length());
      final frames = await client.extractKeyframes(
        source,
        outputDir: dir.path,
        maxEdge: 1024,
      );
      expect(frames, hasLength(4));
      expect(frames, probe.video!.keyframePaths);
      final poster = await client.extractPosterFrame(
        source,
        outputPath: '${dir.path}/poster.jpg',
        timestampMs: 1000,
        maxEdge: 320,
      );
      for (final path in [poster, probe.thumbnailPath!, ...frames]) {
        final bytes = await File(path).readAsBytes();
        expect(bytes.take(2), [255, 216]);
        final dimensions = await command(ffprobe, [
          '-v',
          'error',
          '-show_entries',
          'stream=width,height',
          '-of',
          'csv=p=0',
          path,
        ]);
        expect(
          dimensions.trim().split(',').map(int.parse),
          everyElement(lessThanOrEqualTo(path == poster ? 320 : 768)),
        );
      }
      final export = await client.transcodeForPlatform(
        VideoTranscodeRequest(
          sourcePath: source,
          outputPath: output,
          targetPlatform: PlatformKind.telegram,
          maxWidth: 401,
          maxHeight: 301,
          targetMaxBytes: 300000,
        ),
      );
      expect(export.usedEncoder, VideoHardwareEncoder.cpu);
      expect(export.width, 400);
      expect(export.height.isEven, true);
      expect(export.fileSizeBytes, lessThanOrEqualTo(300000));
      expect(export.audioCodec, 'aac');
      final json = await command(ffprobe, [
        '-v',
        'error',
        '-print_format',
        'json',
        '-show_format',
        '-show_streams',
        output,
      ]);
      expect(json, isNot(contains('Private')));
      expect(json, contains('yuv420p'));
      expect(
        parseVideoInfo(
          jsonDecode(json) as Map<String, Object?>,
        ).video.hasGpsMetadata,
        false,
      );
      await expectLater(
        client.transcodeForPlatform(
          VideoTranscodeRequest(
            sourcePath: source,
            outputPath: output,
            targetPlatform: PlatformKind.telegram,
            targetMaxBytes: 12,
          ),
        ),
        throwsA(isA<MediaCoreException>()),
      );
      expect(await File(output).length(), export.fileSizeBytes);
      expect(dir.listSync().where((f) => f.path.endsWith('.part')), isEmpty);
    });
  }, skip: !available);
}
