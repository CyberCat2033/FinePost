import 'dart:async';
import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final class _FakeMediaCoreClient implements MediaCoreClient {
  _FakeMediaCoreClient({
    this.probeByPath = const <String, MediaProbeResult>{},
    this.embeddingByPath = const <String, List<double>>{},
    this.importGate,
  });

  @override
  bool get isNativeAvailable => true;

  @override
  String get engineVersion => 'test-0.1.0';

  final Map<String, MediaProbeResult> probeByPath;
  final Map<String, List<double>> embeddingByPath;
  SiglipModelStatus siglipStatus = const SiglipModelStatus(
    state: SiglipModelState.notDownloaded,
    modelId: 'siglip-base-patch16-224-int8',
  );
  final Completer<void>? importGate;
  final importStarted = Completer<void>();
  List<String>? lastImportedPaths;

  @override
  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async {
    lastImportedPaths = List<String>.of(request.sourcePaths);
    if (!importStarted.isCompleted) importStarted.complete();
    final results = <MediaProbeResult>[];
    for (var i = 0; i < request.sourcePaths.length; i++) {
      if (importGate != null && i == 0) {
        await importGate!.future;
      }
      if (cancelToken?.isCancelled ?? false) break;
      final path = request.sourcePaths[i];
      results.add(
        probeByPath[path] ??
            MediaProbeResult(
              sourcePath: path,
              fileName: p.basename(path),
              width: 1200,
              height: 800,
            ),
      );
      onProgress?.call(i + 1, request.sourcePaths.length);
    }
    return results;
  }

  @override
  Future<List<double>?> computeEmbedding(
    String sourcePath, {
    String? siglipModelPath,
  }) async => embeddingByPath[sourcePath];

  @override
  Future<MediaExportResult> exportForPlatform(MediaExportRequest request) {
    throw UnimplementedError();
  }

  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<SiglipModelStatus> getSiglipStatus() async => siglipStatus;

  @override
  Future<SiglipModelStatus> downloadSiglipModel({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  }) async {
    onProgress?.call(50 * 1024 * 1024, 100 * 1024 * 1024);
    if (cancelToken?.isCancelled ?? false) {
      return siglipStatus;
    }
    siglipStatus = const SiglipModelStatus(
      state: SiglipModelState.ready,
      modelId: 'siglip-base-patch16-224-int8',
      modelPath: '/tmp/siglip.onnx',
      bytesDownloaded: 100 * 1024 * 1024,
      totalBytes: 100 * 1024 * 1024,
    );
    return siglipStatus;
  }

  @override
  void dispose() {}
}

void main() {
  late StudioViewModel vm;
  setUp(() => vm = StudioViewModel());
  tearDown(() => vm.dispose());

  test(
    'section history is bounded and only new destinations clear forward',
    () {
      var changes = 0;
      vm.addListener(() => changes++);
      expect(vm.navigateBack(), isFalse);
      expect(vm.navigateForward(), isFalse);
      for (var i = 1; i <= 65; i++) {
        vm.setNavigationPage(AppSection.values[i % AppSection.values.length]);
      }
      for (var i = 64; i > 0; i--) {
        expect(vm.navigateBack(), isTrue);
        expect(vm.section, AppSection.values[i % AppSection.values.length]);
      }
      expect(vm.canGoBack, isFalse);
      vm.setNavigationPage(vm.section);
      expect(changes, 129);
      expect(vm.navigateForward(), isTrue);
      expect(vm.section, AppSection.history);
      expect(vm.canGoForward, isTrue);
      vm.createTextPost();
      expect(vm.canGoForward, isFalse);
      expect(vm.navigateBack(), isTrue);
      expect(vm.section, AppSection.history);
      vm.simulateImportPhoto();
      expect(vm.section, AppSection.studio);
      expect(vm.navigateBack(), isTrue);
      expect(vm.section, AppSection.history);
    },
  );

  test('autumn3 splits at 85% and merges at 84% with both edits intact', () {
    const ig = PlatformKind.instagram;
    vm.updateDraftCaption(ig, 'Before split');
    vm.selectPhoto('g1', 'p3');
    vm.setSensitivity(0.85);
    expect(vm.activeGroup.id, 'g_split');
    expect(vm.activeGroup.mediaIds, ['p3']);
    vm.selectGroup('g1');
    expect(vm.activeGroup.mediaIds, ['p1', 'p2']);
    expect(vm.activeGroup.drafts[ig]!.caption, 'Before split');
    vm.updateDraftCaption(ig, 'After split');
    vm.setSensitivity(0.84);
    expect(vm.groups, hasLength(3));
    expect(vm.activeGroup.mediaIds, ['p1', 'p2', 'p3']);
    expect(vm.activeGroup.drafts[ig]!.caption, 'After split');
  });

  test(
    'a hidden split template follows default languages without losing variants',
    () {
      const ig = PlatformKind.instagram;
      final german = PlatformLanguageConfig(primaryLanguage: 'de');
      vm
        ..selectPhoto('g1', 'p3')
        ..setSensitivity(0.85)
        ..updateDraftCaption(ig, 'Sunrise')
        ..setCaptionLanguage(ig, german)
        ..updateDraftCaption(ig, 'Morgen')
        ..setCaptionLanguage(ig, null)
        ..setSensitivity(0.84);
      expect(vm.groups.any((g) => g.id == 'g_split'), isFalse);
      vm
        ..setDefaultCaptionLanguage(ig, german)
        ..setSensitivity(0.85)
        ..selectGroup('g_split');
      PlatformDraft draft() => vm.activeGroup.drafts[ig]!;
      expect(draft().languageConfig, isNull);
      expect(draft().caption, 'Morgen');
      expect(draft().languageVariants['en']!.caption, 'Sunrise');
      vm
        ..updateDraftCaption(ig, 'Sonnenaufgang')
        ..setDefaultCaptionLanguage(ig, PlatformLanguageConfig());
      expect(draft().caption, 'Sunrise');
      expect(draft().languageVariants['de']!.caption, 'Sonnenaufgang');
    },
  );

  test('moving the cover locks both groups through regrouping', () {
    final destination = vm.groups[1];
    vm.movePhotoToGroup('p1', destination.id);
    expect(vm.selectedPhotoId, 'p1');
    expect(vm.activeGroup.id, destination.id);
    vm.setSensitivity(0.9);
    final source = vm.groups.singleWhere((g) => g.id == 'g1');
    expect(source.isManualLocked, isTrue);
    expect(source.mediaIds, ['p2', 'p3']);
    expect(source.coverMediaId, 'p2');
    expect(vm.activeGroup.isManualLocked, isTrue);
    expect(vm.activeGroup.mediaIds, [...destination.mediaIds, 'p1']);
    expect(vm.activeGroup.coverMediaId, destination.coverMediaId);
  });

  test(
    'retry preserves successful deliveries and replaces the history warning',
    () async {
      const ig = PlatformKind.instagram;
      final id = vm.activeGroup.id;
      vm.setSimulateIgError(true);
      await vm.publishActiveGroup(delay: Duration.zero);
      final first = vm.publishRunFor(id)!;
      expect(first.overallStatus, PublishRunStatus.partiallyPublished);
      expect(first.targets[ig]!.status, PublishTargetStatus.failed);
      expect(first.targets[ig]!.attemptCount, 1);
      expect(vm.historyEntries.first.isWarning, isTrue);

      await vm.publishActiveGroup(retryFailedOnly: true, delay: Duration.zero);
      final retry = vm.publishRunFor(id)!;
      expect(retry.id, first.id);
      expect(retry.overallStatus, PublishRunStatus.published);
      expect(retry.targets[ig]!.status, PublishTargetStatus.published);
      expect(retry.targets[ig]!.attemptCount, 2);
      expect(retry.targets[ig]!.remotePostId, isNotEmpty);
      for (final platform in [PlatformKind.telegram, PlatformKind.pinterest]) {
        final original = first.targets[platform]!;
        expect(original.status, PublishTargetStatus.published);
        expect(original.attemptCount, 1);
        expect(original.remotePostId, isNotEmpty);
        expect(retry.targets[platform], original);
      }
      final entry = vm.historyEntries.singleWhere((e) => e.id == first.id);
      expect(entry.isWarning, isFalse);
      expect(entry.targets.values, everyElement(PublishTargetStatus.published));
    },
  );

  test(
    'importPaths scans recursively, skips .jxl, clusters, detects duplicates, and sets Dynamic seed',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('fp_vm_import_');
      addTearDown(() => tempDir.delete(recursive: true));

      final nested = await Directory(p.join(tempDir.path, 'nested')).create();
      final aPath = p.normalize(p.join(tempDir.path, 'a_sunrise.jpg'));
      final bPath = p.normalize(p.join(tempDir.path, 'b_sunrise_dup.png'));
      final cPath = p.normalize(p.join(nested.path, 'c_night.webp'));
      final jxlPath = p.normalize(p.join(nested.path, 'skip_me.jxl'));
      for (final filePath in [aPath, bPath, cPath, jxlPath]) {
        await File(filePath).writeAsBytes(const <int>[1, 2, 3]);
      }

      final fakeCore = _FakeMediaCoreClient(
        probeByPath: <String, MediaProbeResult>{
          aPath: MediaProbeResult(
            sourcePath: aPath,
            fileName: 'a_sunrise.jpg',
            fileSizeBytes: 2048,
            width: 1600,
            height: 1200,
            capturedAt: DateTime(2026, 11, 1, 7, 10),
            exif: const ExifSummary(
              cameraModel: 'Sony A7 IV',
              focalLengthMm: 35,
              aperture: 1.8,
              iso: 100,
              hasGps: true,
            ),
            sha256: 'sha_published_exact',
            pHash: '0000000000000000',
            embedding: const <double>[1.0, 0.0, 0.0, 0.0],
            dominantColorHex: '#E06020',
          ),
          bPath: MediaProbeResult(
            sourcePath: bPath,
            fileName: 'b_sunrise_dup.png',
            fileSizeBytes: 2048,
            width: 1600,
            height: 1200,
            capturedAt: DateTime(2026, 11, 1, 7, 12),
            sha256: 'sha_other_unique',
            pHash: '0000000000000003', // Hamming distance 2 from a_sunrise
            embedding: const <double>[0.99, 0.14106736, 0.0, 0.0],
            dominantColorHex: '#E06020',
          ),
          cPath: MediaProbeResult(
            sourcePath: cPath,
            fileName: 'c_night.webp',
            fileSizeBytes: 4096,
            width: 1200,
            height: 1500,
            capturedAt: DateTime(2026, 11, 1, 22, 30),
            sha256: 'sha_night_unique',
            pHash: 'ffffffffffffffff',
            embedding: const <double>[0.0, 0.0, 0.0, 1.0],
            dominantColorHex: '#2244AA',
          ),
        },
      );

      final realVm = StudioViewModel(
        mediaCore: fakeCore,
        publishedHashes: const <PublishedHashRecord>[
          PublishedHashRecord(
            sha256: 'sha_published_exact',
            label: 'Autumn Post #1',
          ),
        ],
      );
      addTearDown(realVm.dispose);

      expect(realVm.isDemoWorkspace, isTrue);
      await realVm.importPaths(<String>[tempDir.path]);

      expect(realVm.isDemoWorkspace, isFalse);
      expect(realVm.isImporting, isFalse);
      expect(realVm.importDone, 3);
      expect(realVm.importTotal, 3);
      expect(fakeCore.lastImportedPaths, <String>[aPath, bPath, cPath]);
      expect(realVm.groups, hasLength(2));

      // First cluster contains a_sunrise + b_sunrise_dup with Dynamic seed #E06020.
      final firstGroup = realVm.groups.first;
      expect(firstGroup.mediaIds, hasLength(2));
      expect(firstGroup.paletteSeed, '#E06020');
      expect(seedColorForGroup(firstGroup), FpPaletteSeeds.resolve('#E06020'));

      final photos = realVm.orderedPhotosOf(firstGroup);
      expect(photos[0].isDuplicate, isTrue);
      expect(photos[0].duplicateNote, contains('SHA-256'));
      expect(photos[0].duplicateNote, contains('Autumn Post #1'));
      expect(photos[1].isDuplicate, isTrue);
      expect(photos[1].duplicateNote, contains('pHash'));

      // Second cluster contains c_night without duplicates and blue dominant color.
      final secondGroup = realVm.groups[1];
      expect(secondGroup.mediaIds, hasLength(1));
      expect(secondGroup.paletteSeed, '#2244AA');
      expect(realVm.orderedPhotosOf(secondGroup).first.isDuplicate, isFalse);

      expect(
        realVm.latestNotice?.kind,
        StudioNoticeKind.importedBatchWithSkipped,
      );
      expect(realVm.latestNotice?.arg1, '3');
      expect(realVm.latestNotice?.arg2, '1');
    },
  );

  test('importPaths cancellation preserves workspace state', () async {
    final tempDir = await Directory.systemTemp.createTemp('fp_vm_cancel_');
    addTearDown(() => tempDir.delete(recursive: true));
    final filePath = p.normalize(p.join(tempDir.path, 'shot.jpg'));
    await File(filePath).writeAsBytes(const <int>[1, 2, 3]);

    final gate = Completer<void>();
    final fakeCore = _FakeMediaCoreClient(importGate: gate);
    final cancelVm = StudioViewModel(mediaCore: fakeCore);
    addTearDown(cancelVm.dispose);

    final future = cancelVm.importPaths(<String>[filePath]);
    await fakeCore.importStarted.future.timeout(const Duration(seconds: 10));
    expect(cancelVm.isImporting, isTrue);

    cancelVm.cancelImport();
    gate.complete();
    await future;

    expect(cancelVm.isImporting, isFalse);
    expect(cancelVm.isDemoWorkspace, isTrue);
    expect(cancelVm.latestNotice?.kind, StudioNoticeKind.importCancelled);
  });

  test('reorderPhoto and nudgeActivePhoto reorder frames and lock group', () {
    expect(vm.activeGroup.mediaIds, ['p1', 'p2', 'p3']);
    vm.nudgeActivePhoto(-1); // Already at index 0 -> no-op
    expect(vm.activeGroup.mediaIds, ['p1', 'p2', 'p3']);

    vm.nudgeActivePhoto(1);
    expect(vm.activeGroup.mediaIds, ['p2', 'p1', 'p3']);
    expect(vm.activeGroup.isManualLocked, isTrue);
    expect(vm.selectedPhotoId, 'p1');
    expect(vm.orderedPhotosOf(vm.activeGroup).map((m) => m.id).toList(), [
      'p2',
      'p1',
      'p3',
    ]);

    vm.reorderPhoto('g1', 'p3', 0);
    expect(vm.activeGroup.mediaIds, ['p3', 'p2', 'p1']);
    expect(vm.selectedPhotoId, 'p3');
  });

  test('split, merge, and unlock re-cluster preserve text-only posts', () {
    // Split g1 at index 1 (p2) -> [p1] and [p2, p3]
    vm.selectPhoto('g1', 'p2');
    vm.splitGroupAtActivePhoto();
    expect(vm.groups, hasLength(4));
    expect(vm.groups[0].mediaIds, ['p1']);
    expect(vm.groups[1].mediaIds, ['p2', 'p3']);
    expect(vm.activeGroup.id, vm.groups[1].id);
    expect(vm.groups[0].isManualLocked, isTrue);
    expect(vm.groups[1].isManualLocked, isTrue);

    // Split again at index 0 (p2) -> [p2] and [p3]
    vm.splitGroupAtActivePhoto();
    expect(vm.groups, hasLength(5));
    expect(vm.groups[1].mediaIds, ['p2']);
    expect(vm.groups[2].mediaIds, ['p3']);

    // Merge active group [p3] with g1 [p1]
    vm.mergeActiveGroupWith('g1');
    expect(vm.groups, hasLength(4));
    expect(vm.activeGroup.mediaIds, ['p3', 'p1']);
    expect(vm.activeGroup.isManualLocked, isTrue);

    // Create a text-only post, then unlock manual photo groups & re-cluster
    vm.createTextPost();
    final textPostId = vm.activeGroup.id;
    expect(vm.hasManualLockedPhotoGroups, isTrue);

    vm.unlockManualGroupsAndRecluster();
    expect(vm.hasManualLockedPhotoGroups, isFalse);
    // Text post is preserved alongside the 3 re-clustered demo photo groups.
    expect(vm.groups.any((g) => g.id == textPostId), isTrue);
    expect(vm.groups.where((g) => g.mediaIds.isNotEmpty), hasLength(3));
  });

  test(
    'SigLIP status, download, and workspace re-embedding update clusters',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('fp_vm_siglip_');
      addTearDown(() => tempDir.delete(recursive: true));
      final aPath = p.normalize(p.join(tempDir.path, 'one.jpg'));
      final bPath = p.normalize(p.join(tempDir.path, 'two.jpg'));
      await File(aPath).writeAsBytes(const <int>[1]);
      await File(bPath).writeAsBytes(const <int>[2]);

      final fakeCore = _FakeMediaCoreClient(
        probeByPath: <String, MediaProbeResult>{
          aPath: MediaProbeResult(
            sourcePath: aPath,
            fileName: 'one.jpg',
            capturedAt: DateTime(2026, 11, 2, 10, 0),
            embedding: const <double>[1.0, 0.0],
          ),
          bPath: MediaProbeResult(
            sourcePath: bPath,
            fileName: 'two.jpg',
            capturedAt: DateTime(2026, 11, 2, 10, 5),
            embedding: const <double>[0.0, 1.0],
          ),
        },
        // After SigLIP re-embedding, both vectors align and cluster together.
        embeddingByPath: <String, List<double>>{
          aPath: const <double>[1.0, 0.0],
          bPath: const <double>[0.99, 0.14106736],
        },
      );

      final siglipVm = StudioViewModel(
        mediaCore: fakeCore,
        loadDemoData: false,
      );
      addTearDown(siglipVm.dispose);

      await siglipVm.importPaths(<String>[tempDir.path]);
      expect(siglipVm.groups, hasLength(2));

      await siglipVm.refreshSiglipStatus();
      expect(siglipVm.siglipStatus?.state, SiglipModelState.notDownloaded);

      await siglipVm.downloadSiglipModel();
      expect(siglipVm.siglipStatus?.state, SiglipModelState.ready);
      expect(siglipVm.latestNotice?.kind, StudioNoticeKind.siglipReady);

      await siglipVm.recomputeEmbeddingsWithSiglip();
      expect(siglipVm.groups, hasLength(1));
      expect(siglipVm.groups.first.mediaIds, hasLength(2));
      expect(siglipVm.latestNotice?.kind, StudioNoticeKind.siglipReembedded);
    },
  );
}
