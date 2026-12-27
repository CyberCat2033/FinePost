import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../ui/l10n_helpers.dart';
import 'app_update_controller.dart';

String appUpdateError(AppLocalizations l, String code) => switch (code) {
  AppUpdateCode.network || AppUpdateCode.http => l.appUpdateNetworkError,
  AppUpdateCode.replay => l.appUpdateReplayError,
  AppUpdateCode.redirect ||
  AppUpdateCode.signature ||
  AppUpdateCode.unknownKey ||
  AppUpdateCode.manifestInvalid ||
  AppUpdateCode.appMismatch ||
  AppUpdateCode.channelMismatch ||
  AppUpdateCode.size ||
  AppUpdateCode.checksum ||
  AppUpdateCode.packageMismatch ||
  AppUpdateCode.archiveUnsafe => l.appUpdateVerificationError,
  AppUpdateCode.activeWorkBusy || AppUpdateCode.busy => l.appUpdateBusyError,
  AppUpdateCode.storage ||
  AppUpdateCode.installPermission => l.appUpdateStorageError,
  AppUpdateCode.startFailed => l.appUpdateStartupError,
  AppUpdateCode.unavailable ||
  AppUpdateCode.installUnsupported => l.appUpdateUnavailable,
  AppUpdateCode.openFailed => l.appUpdateOpenError,
  _ => l.appUpdateInstallError,
};

String _kind(AppLocalizations l, AppUpdateKind? kind) => switch (kind) {
  AppUpdateKind.linuxTarball => l.appUpdateLinux,
  AppUpdateKind.windowsInstaller => l.appUpdateInstaller,
  AppUpdateKind.windowsPortable => l.appUpdatePortable,
  AppUpdateKind.macosTarball => l.appUpdateMac,
  null => l.appUpdateManual,
};

String _date(AppLocalizations l, String date) =>
    DateFormat.yMMMd(l.localeName).format(DateTime.parse(date));

class _ReleaseDetails extends StatelessWidget {
  const _ReleaseDetails(this.controller, {this.dialog = false});
  final AppUpdateController controller;
  final bool dialog;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final release = controller.offer!.payload;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      runSpacing: 6,
      children: [
        Text(
          l.appUpdateVersions(controller.installed.version, release.version),
          style: context.textTheme.titleMedium,
        ),
        Text(
          l.appUpdateReleased(_date(l, release.releasedAt)),
          style: context.textTheme.bodyMedium,
        ),
        FpStatusBadge(
          label: dialog ? l.appUpdateVerified : l.appUpdateSigned,
          icon: Icons.verified_outlined,
          tone: FpStatusTone.ok,
        ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.controller, {this.banner = false});
  final AppUpdateController controller;
  final bool banner;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final state = controller.state;
    final code = controller.errorCode;
    final last = controller.lastCheckedAt;
    final number = NumberFormat.decimalPattern(l.localeName);
    final text = switch (state) {
      AppUpdateChecking() => l.appUpdateChecking,
      AppUpdateUpToDate() => l.appUpdateCurrent,
      AppUpdateDownloading() => l.appUpdateDownloading(
        state.offer.payload.version,
        (state.progress * 100).floor(),
      ),
      AppUpdateVerifying() => l.appUpdateVerifying,
      AppUpdateReadyToInstall()
          when state.offer.mode == AppUpdateInstallMode.revealFile =>
        l.appUpdateReady,
      AppUpdateInstalling() || AppUpdateReadyToInstall() =>
        controller.installed.installKind == AppUpdateKind.windowsInstaller
            ? l.appUpdateInstalling
            : l.appUpdateRestarting,
      _ =>
        banner && controller.offer != null
            ? l.appUpdateAvailable(l.appName, controller.offer!.payload.version)
            : null,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (code != null)
            Material(
              color: context.colorScheme.errorContainer,
              borderRadius: AppRadii.smBorder,
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  appUpdateError(l, code),
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ),
          if (text != null && (code == null || state is AppUpdateDownloading))
            Text(text, style: context.textTheme.titleSmall),
          if (state is AppUpdateDownloading) ...[
            FpLinearProgress(value: state.progress, semanticsLabel: text),
            Text(
              l.appUpdateBytes(
                number.format(state.received),
                number.format(state.total),
              ),
              style: context.textTheme.bodySmall,
            ),
          ],
          if (!banner &&
              last != null &&
              controller.offer == null &&
              state is! AppUpdateChecking)
            Text(
              l.appUpdateLastCheck(
                DateFormat.yMMMd(l.localeName).add_Hm().format(last.toLocal()),
              ),
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

enum _Location { banner, settings, dialog }

class _Actions extends StatelessWidget {
  const _Actions(this.controller, this.location);
  final AppUpdateController controller;
  final _Location location;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final offer = controller.offer!;
    final downloading = controller.state is AppUpdateDownloading;
    final ready = controller.state is AppUpdateReadyToInstall;
    final releaseOnly = offer.mode == AppUpdateInstallMode.notifyOnly;
    final banner = location == _Location.banner;
    final dialog = location == _Location.dialog;
    final label = switch (offer.mode) {
      AppUpdateInstallMode.automatic =>
        offer.artifact?.kind == AppUpdateKind.windowsInstaller
            ? l.appUpdateInstall
            : l.appUpdateRestart,
      AppUpdateInstallMode.revealFile =>
        ready ? l.appUpdateReveal : l.appUpdateArchive,
      AppUpdateInstallMode.notifyOnly => l.appUpdateRelease,
    };
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        if (!dialog)
          TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              animationStyle: MediaQuery.disableAnimationsOf(context)
                  ? AnimationStyle.noAnimation
                  : AnimationStyle(
                      duration: AppMotion.duration(context, AppMotion.fast),
                      curve: AppMotion.standard,
                    ),
              builder: (_) => AppUpdateChangelogDialog(controller: controller),
            ),
            child: Text(l.appUpdateChanges),
          ),
        if (!banner && !releaseOnly)
          TextButton(
            onPressed: controller.openReleasePage,
            child: Text(l.appUpdateRelease),
          ),
        if (dialog)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.actionClose),
          ),
        if (downloading)
          FilledButton.tonal(
            onPressed: controller.cancelDownload,
            child: Text(l.actionCancel),
          )
        else if (!controller.busy)
          FilledButton(
            onPressed: !controller.canSave
                ? null
                : releaseOnly
                ? controller.openReleasePage
                : ready
                ? controller.revealDownloadedArchive
                : controller.downloadAndInstall,
            child: Text(label),
          ),
        if (banner && !controller.busy)
          IconButton(
            tooltip: l.appUpdateLater,
            onPressed: controller.canSave ? controller.dismissBanner : null,
            icon: const Icon(Icons.close),
          ),
      ],
    );
  }
}

class AppUpdateBanner extends StatelessWidget {
  const AppUpdateBanner({super.key, required this.controller});
  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final child = !controller.shouldShowBanner
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: FpSurfaceCard(
                key: const Key('app_update_banner'),
                tone: FpSurfaceCardTone.elevated,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final summary = Row(
                      spacing: 12,
                      children: [
                        Icon(
                          Icons.system_update_alt,
                          color: context.colorScheme.primary,
                        ),
                        Expanded(child: _Status(controller, banner: true)),
                      ],
                    );
                    final actions = _Actions(controller, _Location.banner);
                    if (constraints.maxWidth <
                        MediaQuery.textScalerOf(context).scale(14) * 56) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [summary, actions],
                      );
                    }
                    return Row(
                      spacing: 8,
                      children: [
                        Expanded(child: summary),
                        Expanded(child: actions),
                      ],
                    );
                  },
                ),
              ),
            );
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return AnimatedSize(
        duration: AppMotion.duration(context, AppMotion.medium),
        alignment: Alignment.topCenter,
        curve: AppMotion.standard,
        child: child,
      );
    },
  );
}

class AppUpdateSettingsCard extends StatelessWidget {
  const AppUpdateSettingsCard({super.key, required this.controller});
  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final l = context.l10n;
      final checking = controller.state is AppUpdateChecking;
      Widget preference(String label, bool value, ValueChanged<bool> changed) =>
          Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.antiAlias,
            borderRadius: AppRadii.smBorder,
            child: SwitchListTile(
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.smBorder,
              ),
              title: Text(label),
              value: value,
              onChanged: controller.canSave ? changed : null,
            ),
          );
      return FpSurfaceCard(
        padding: const EdgeInsets.all(18),
        child: FocusTraversalGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.system_update_alt,
                        color: context.colorScheme.primary,
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l.appUpdateTitle,
                              style: context.textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            l.appUpdateVersion(controller.installed.version),
                            style: context.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      FpStatusBadge(
                        label: _kind(l, controller.installed.installKind),
                        showDot: false,
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: controller.busy || !controller.canSave
                        ? null
                        : () => controller.checkForUpdates(manual: true),
                    icon: checking
                        ? const SizedBox.square(
                            dimension: 16,
                            child: FpCircularProgress(),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(l.appUpdateCheck),
                  ),
                ],
              ),
              if (controller.offer != null) _ReleaseDetails(controller),
              if (controller.state is! AppUpdateAvailable ||
                  controller.errorCode != null)
                _Status(controller),
              if (controller.offer != null)
                _Actions(controller, _Location.settings),
              const Divider(height: 1),
              preference(
                l.appUpdateAutomatic,
                controller.autoCheckUpdates,
                controller.setAutoCheck,
              ),
              preference(
                l.appUpdateNotify,
                controller.notifyUpdates,
                controller.setNotifyUpdates,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class AppUpdateChangelogDialog extends StatelessWidget {
  const AppUpdateChangelogDialog({super.key, required this.controller});
  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final l = context.l10n;
      final release = controller.offer?.payload;
      final entries = release == null
          ? const <AppUpdateChangelogEntry>[]
          : appUpdateChangesSince(
              release.changelog,
              installedVersion: controller.installed.version,
              languageCode: Localizations.localeOf(context).languageCode,
            );
      return AlertDialog(
        clipBehavior: Clip.antiAlias,
        scrollable: true,
        title: Text(l.appUpdateChanges),
        content: SizedBox(
          width: 580,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (release != null) _ReleaseDetails(controller, dialog: true),
              if (controller.state is! AppUpdateAvailable ||
                  controller.errorCode != null)
                _Status(controller),
              for (final entry in entries) ...[
                const Divider(),
                if (entries.length > 1)
                  Text(
                    l.appUpdateVersion(entry.version),
                    style: context.textTheme.titleMedium,
                  ),
                for (final line
                    in entry.markdown
                        .split('\n')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty))
                  _ChangeLine(line),
              ],
            ],
          ),
        ),
        actions: [
          if (release != null)
            _Actions(controller, _Location.dialog)
          else
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.actionClose),
            ),
        ],
      );
    },
  );
}

class _ChangeLine extends StatelessWidget {
  const _ChangeLine(this.line);
  final String line;

  @override
  Widget build(BuildContext context) {
    final heading = RegExp(r'^#{1,6}\s+').firstMatch(line);
    if (heading != null) {
      return Semantics(
        header: true,
        child: Text(
          line.substring(heading.end),
          style: context.textTheme.titleSmall,
        ),
      );
    }
    if (line.startsWith('- ') || line.startsWith('* ')) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Icon(
              Icons.circle,
              size: 6,
              color: context.colorScheme.primary,
            ),
          ),
          Expanded(
            child: Text(line.substring(2), style: context.textTheme.bodyMedium),
          ),
        ],
      );
    }
    return Text(line, style: context.textTheme.bodyMedium);
  }
}
