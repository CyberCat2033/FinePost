import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StudioViewModel vm;
  setUp(() => vm = StudioViewModel());
  tearDown(() => vm.dispose());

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
}
