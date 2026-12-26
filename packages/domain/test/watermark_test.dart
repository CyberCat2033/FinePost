import 'dart:convert';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  const off = WatermarkConfig.off();
  const text = WatermarkConfig(mode: WatermarkMode.text, text: '© Alpine');

  test('safe defaults and Telegram originals require explicit opt-in', () {
    expect(off, const WatermarkConfig());
    expect(off.isEnabled, isFalse);
    expect(off.validate(), isNull);
    expect(off.text, isEmpty);
    expect(off.logoPath, isNull);
    expect(off.anchor, WatermarkAnchor.bottomRight);
    expect(off.opacity, 0.65);
    expect(off.scale, 0.16);
    expect(off.marginRatio, 0.04);
    expect(text.isEnabled, isTrue);
    expect(text.applyToTelegramOriginals, isFalse);
    expect(WatermarkConfig.fromJson({}), off);
    expect(
      WatermarkConfig.fromJson({
        'mode': 'text',
        'text': 'A',
      }).applyToTelegramOriginals,
      isFalse,
    );
  });

  test('all modes and anchors round-trip using stable wire values', () {
    expect(WatermarkMode.values.map((m) => m.wireName), ['off', 'text', 'png']);
    expect(WatermarkAnchor.values.map((a) => a.wireName), [
      'top_left',
      'top_center',
      'top_right',
      'center_left',
      'center',
      'center_right',
      'bottom_left',
      'bottom_center',
      'bottom_right',
    ]);
    for (final mode in WatermarkMode.values) {
      for (final anchor in WatermarkAnchor.values) {
        final mark = text.copyWith(
          mode: mode,
          anchor: anchor,
          logoPath: '/images/印.png',
          opacity: 1,
          scale: 0.6,
          marginRatio: 0.2,
          applyToTelegramOriginals: true,
        );
        final data = jsonDecode(jsonEncode(mark)) as Map<String, Object?>;
        expect(data['anchor'], anchor.wireName);
        expect(data['mode'], mode.wireName);
        final loaded = WatermarkConfig.fromJson(data);
        expect(loaded, mark);
        expect(loaded.hashCode, mark.hashCode);
        expect(mark.copyWith(logoPath: null).logoPath, isNull);
      }
    }
  });

  test('text accepts exactly the native printable glyph set', () {
    final supported = String.fromCharCodes([
      for (var c = 32; c <= 126; c++) c,
      for (var c = 0x410; c <= 0x44f; c++) c,
      ...'Ёё©'.runes,
    ]);
    expect(text.copyWith(text: supported).validate(), isNull);
    expect(WatermarkConfig.unsupportedTextCharacters('©漢🦀漢é\n'), [
      '漢',
      '🦀',
      'é',
      '\n',
    ]);
    for (final value in ['漢', '🦀', 'café', 'a\n', '\tB', 'a\u00a0b']) {
      expect(text.copyWith(text: value).validate(), contains('Unsupported'));
    }
  });

  test('validation checks payloads, finite numbers and inclusive bounds', () {
    expect(
      text.copyWith(opacity: 0.05, scale: 0.04, marginRatio: 0).validate(),
      isNull,
    );
    for (final invalid in [
      text.copyWith(text: '  '),
      text.copyWith(mode: WatermarkMode.png),
      text.copyWith(mode: WatermarkMode.png, logoPath: ' '),
      text.copyWith(opacity: 0.049),
      text.copyWith(opacity: 1.01),
      text.copyWith(scale: 0.039),
      text.copyWith(scale: 0.61),
      text.copyWith(marginRatio: -0.01),
      text.copyWith(marginRatio: 0.21),
      text.copyWith(opacity: double.nan),
      text.copyWith(scale: double.infinity),
    ]) {
      expect(invalid.validate(), isNotNull);
      expect(
        () => WatermarkConfig.fromJson(invalid.toJson()),
        throwsFormatException,
      );
    }
    expect(
      () => WatermarkConfig.fromJson({'anchor': 'unknown'}),
      throwsFormatException,
    );
  });

  test('frozen watermark digest and exact cover survive JSON and copies', () {
    final snapshot = PublishedPostSnapshot(
      runId: 'snapshot',
      capturedAt: DateTime.utc(2026),
      watermark: const WatermarkConfig(
        mode: WatermarkMode.png,
        logoPath: 'logo.png',
      ),
      watermarkLogoSha256: 'ab' * 32,
      coverMediaId: 'second',
      media: const [
        PublishedMediaSnapshot(
          mediaId: 'first',
          fileName: '1.jpg',
          sourcePath: '/1.jpg',
        ),
        PublishedMediaSnapshot(
          mediaId: 'second',
          fileName: '2.jpg',
          sourcePath: '/2.jpg',
          position: 1,
        ),
      ],
      targets: {
        PlatformKind.pinterest: PublishedTargetSnapshot(
          platform: PlatformKind.pinterest,
          title: 'Pin',
        ),
      },
    );
    final restored = PublishedPostSnapshot.fromJson(
      jsonDecode(jsonEncode(snapshot)) as Map<String, Object?>,
    );
    expect(restored, snapshot);
    expect(restored.hashCode, snapshot.hashCode);
    expect(snapshot.copyWith(), snapshot);
    expect(snapshot.copyWith(coverMediaId: null), isNot(snapshot));
    expect(snapshot.copyWith(watermarkLogoSha256: null), isNot(snapshot));
    expect(snapshot.copyWith(hasCorruptWatermark: true), isNot(snapshot));
  });

  test('legacy absence and explicit off differ from a corrupt frozen mark', () {
    final legacy = PublishedPostSnapshot(
      runId: 'snapshot',
      capturedAt: DateTime.utc(2026),
    );
    final data = legacy.toJson();
    expect(PublishedPostSnapshot.fromJson(data), legacy);
    PublishedPostSnapshot decode(Object? raw) =>
        PublishedPostSnapshot.fromJson({...data, 'watermark': raw});
    expect(decode(null), legacy);
    expect(decode(off.toJson()), legacy.copyWith(watermark: off));
    for (final raw in [
      false,
      'bad',
      <Object?>[],
      <String, Object?>{},
      {'mode': null},
      {'mode': 'unknown'},
      {'mode': 'text', 'text': <Object?>[]},
      {'mode': 'text', 'text': '漢'},
      {'mode': 'png'},
      {...text.toJson(), 'opacity': null},
    ]) {
      final damaged = decode(raw);
      expect(damaged.hasCorruptWatermark, isTrue, reason: '$raw');
      expect(damaged.copyWith(), damaged);
      expect(PublishedPostSnapshot.fromJson(damaged.toJson()), damaged);
      expect(damaged.copyWith(hasCorruptWatermark: false), legacy);
    }
  });

  test('inheritance differs from explicit off, copies can clear snapshots', () {
    final group = PostGroup(id: 'g');
    final overridden = group.copyWith(watermarkOverride: off);
    expect(overridden, isNot(group));
    expect(overridden.copyWith(watermarkOverride: null), group);
    final snapshot = PublishedPostSnapshot(
      runId: 'snapshot',
      capturedAt: DateTime.utc(2026),
    );
    expect(snapshot.watermark, isNull);
    expect(
      snapshot.copyWith(watermark: text).copyWith(watermark: null),
      snapshot,
    );
    const request = MediaExportRequest(
      sourcePath: 'source',
      outputPath: 'output',
    );
    expect(request.watermark, isNull);
    expect(
      const MediaExportRequest(
        sourcePath: 'a',
        outputPath: 'b',
        watermark: text,
      ).watermark,
      text,
    );
  });
}
