import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';

Future<void> retryFailed(
  BuildContext context,
  StudioViewModel vm, {
  PublishRun? historyRun,
}) async {
  final run = historyRun ?? vm.publishRunFor(vm.activeGroup.id);
  if (run == null) return;
  final uncertain = run.targets.values.where((t) => t.isOutcomeUnknown);
  if (uncertain.isNotEmpty) {
    final l = context.l10n;
    final duration = AppMotion.duration(context, AppMotion.medium);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AnimationStyle(
        duration: duration,
        reverseDuration: duration,
        curve: AppMotion.standard,
      ),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l.unknownOutcomeTitle),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(l.unknownOutcomeWarning),
            for (final target in uncertain)
              Text(
                historyDestination(l, target, null) ??
                    platformLabel(l, target.platform),
              ),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.retryAnyway),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    // Confirmation applies only to the attempts shown in this dialog.
    if (historyRun == null
        ? vm.publishRunFor(vm.activeGroup.id) != run
        : vm.historyController.runById(run.id) != run) {
      return;
    }
  }
  if (historyRun != null) {
    await vm.retryHistoryRun(
      run.id,
      confirmUnknownOutcomes: uncertain.isNotEmpty,
    );
  } else {
    await vm.publishActiveGroup(
      retryFailedOnly: true,
      confirmUnknownOutcomes: uncertain.isNotEmpty,
    );
  }
}
