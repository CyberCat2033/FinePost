import 'dart:async';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:finepost_storage/finepost_storage.dart'
    show CompositeSecretVault, SqliteWorkspaceRepository, defaultDataDir;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../l10n/app_localizations.dart';
import 'services/service_connection_tester.dart';
import 'state/studio_view_model.dart';
import 'ui/l10n_helpers.dart';
import 'ui/shell/desktop_shell.dart';
import 'update/app_update_controller.dart';
import 'update/app_update_settings_store.dart';

({String channelId, String discussionGroupId}) telegramDestination(
  PublishTargetState? target,
  TelegramChannel? channel,
  AppSettings settings,
) {
  final address =
      target?.destinationAddress?.trim() ?? target?.legacyTelegramAddress ?? '';
  if (address.isNotEmpty) {
    return (
      channelId: address,
      discussionGroupId: channel?.channelId.trim() == address
          ? channel!.discussionGroupId
          : '',
    );
  }
  return (
    channelId: channel?.channelId ?? settings.telegramChannelId,
    discussionGroupId:
        channel?.discussionGroupId ?? settings.telegramDiscussionGroupId,
  );
}

Future<TelegramPublisherConfig> telegramJobConfig(
  StudioViewModel vm,
  PublishJob job,
) async {
  const platform = PlatformKind.telegram;
  final target = job.targets[platform];
  final draft = job.group.drafts[platform];
  final address = target?.destinationAddress ?? target?.legacyTelegramAddress;
  final raw =
      target?.legacyTelegramAddress != null ||
      (target?.destinationId == null && address != null);
  final id = target?.destinationId ?? draft?.telegramChannelId;
  final botId =
      target?.accountId ??
      (raw ? vm.legacyAccountFor(platform)?.id : draft?.accountId);
  final channel = raw
      ? vm
            .telegramChannelsForBot(botId ?? '')
            .where((c) => c.channelId.trim() == address?.trim())
            .singleOrNull
      : id == null
      ? vm.defaultTelegramChannel
      : vm.telegramChannelById(id);
  if ((raw && botId == null) ||
      (!raw && id != null && channel == null) ||
      (botId != null && channel != null && channel.accountId != botId)) {
    throw StateError('Publishing channel unavailable');
  }
  final bot = vm.accountById(botId ?? channel?.accountId);
  if (bot == null || bot.platform != platform) {
    throw StateError('Publishing account unavailable');
  }
  final destination = telegramDestination(target, channel, vm.settings);
  return TelegramPublisherConfig(
    accountId: bot.id,
    destinationId: channel?.id ?? '',
    botToken: await vm.readAccountSecret(bot, SecretKeys.telegramBotToken),
    channelId: destination.channelId,
    discussionGroupId: destination.discussionGroupId,
  );
}

Future<VlmEndpointConfig> aiEndpointConfig(
  StudioViewModel vm,
  Future<String> Function(String) readSecret,
) async {
  final settings = vm.settings;
  final route = vm.activeAiRoute;
  final generation = vm.secretGeneration(ConnectionServiceKind.ai);
  final preset = settings.aiProviderPreset;
  final key = SecretKeys.aiApiKeyFor(preset);
  final apiKey = key == null
      ? ''
      : await readAiCredential(settings, key, readSecret);
  final mayUseHybrid =
      preset != AiProviderPreset.local &&
      !route.supportsVision &&
      settings.aiHybridEnabled;
  final localKey = mayUseHybrid
      ? await readAiCredential(settings, SecretKeys.aiApiKey, readSecret)
      : '';

  // Never combine a new destination with credentials read for an old one.
  final current = vm.settings;
  final active = vm.activeAiRoute;
  if (vm.aiUrlInvalid ||
      vm.aiModelInvalid ||
      vm.secretGeneration(ConnectionServiceKind.ai) != generation ||
      current.aiProviderPreset != preset ||
      active.activeBaseUrl != route.activeBaseUrl ||
      active.activeModel != route.activeModel ||
      active.supportsVision != route.supportsVision ||
      current.aiHybridEnabled != settings.aiHybridEnabled ||
      current.aiBaseUrl != settings.aiBaseUrl ||
      current.aiLocalVisionModel != settings.aiLocalVisionModel ||
      current.aiCloudImagePrivacyAccepted !=
          settings.aiCloudImagePrivacyAccepted) {
    throw const VlmException(VlmErrorCode.cancelled, 'AI endpoint changed');
  }
  return VlmEndpointConfig(
    preset: preset,
    baseUrl: route.activeBaseUrl,
    model: route.activeModel,
    apiKey: apiKey.isEmpty ? null : apiKey,
    supportsVision: route.supportsVision,
    allowExternalImages: settings.aiCloudImagePrivacyAccepted,
    hybridEnabled: settings.aiHybridEnabled,
    localBaseUrl: settings.aiBaseUrl,
    localVisionModel: settings.aiLocalVisionModel,
    localApiKey: localKey.isEmpty ? null : localKey,
    onHybridStep: vm.reportAiHybridStep,
  );
}

class FinePostApp extends StatefulWidget {
  const FinePostApp({
    super.key,
    this.viewModel,
    this.appUpdateController,
    this.enableStartupUpdateCheck = false,
    this.analyticsProviders,
    this.locale,
    this.onPickFiles,
    this.onPickFolder,
    this.videoMediaClient,
  });

  final StudioViewModel? viewModel;
  final AppUpdateController? appUpdateController;
  final bool enableStartupUpdateCheck;
  final Map<PlatformKind, PlatformAnalyticsProvider>? analyticsProviders;
  final Locale? locale;
  final Future<List<String>> Function()? onPickFiles;
  final Future<String?> Function()? onPickFolder;
  final VideoMediaClient? videoMediaClient;

  @override
  State<FinePostApp> createState() => _FinePostAppState();
}

class _FinePostAppState extends State<FinePostApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late StudioViewModel _viewModel;
  late bool _ownsViewModel;
  MediaCoreClient? _ownedMediaCore;
  SqliteWorkspaceRepository? _ownedRepository;
  AppUpdateController? _updates;
  int _updateSession = 0;
  OpenAiCompatibleVlmClient? _ownedVlmClient;

  StudioViewModel _createOwnedViewModel() {
    final mediaCore = NativeMediaCoreClient.open();
    _ownedMediaCore = mediaCore;
    try {
      _ownedRepository = SqliteWorkspaceRepository.open();
    } catch (_) {
      _ownedRepository = null;
    }
    Future<SecretVault>? vaultFuture;
    Future<SecretVault> ensureVault() =>
        vaultFuture ??= CompositeSecretVault.open();
    Future<String> readSecret(String key) async {
      try {
        final vault = await ensureVault();
        return await vault.read(key) ?? '';
      } catch (_) {
        return '';
      }
    }

    Future<List<int>?> loadDemoAsset(String assetPath) async {
      final data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }

    late final StudioViewModel vm;
    final videoMediaClient =
        widget.videoMediaClient ??
        FfmpegVideoMediaClient(
          ffmpegPathProvider: () => vm.settings.videoExport.ffmpegPath,
          ffprobePathProvider: () => vm.settings.videoExport.ffprobePath,
        );
    final vlmClient = OpenAiCompatibleVlmClient.dynamic(
      mediaCore: mediaCore,
      configProvider: () => aiEndpointConfig(
        vm,
        (key) async => await (await ensureVault()).read(key) ?? '',
      ),
    );
    _ownedVlmClient = vlmClient;

    final mediaPreparer = PublishMediaPreparer(
      mediaCore: mediaCore,
      videoMediaClient: videoMediaClient,
      videoExportSettingsProvider: () => vm.settings.videoExport,
      demoAssetLoader: loadDemoAsset,
    );

    CloudflareR2Staging createR2Staging() => CloudflareR2Staging.dynamic(
      configProvider: () async {
        final s = vm.settings;
        return CloudflareR2Config(
          accountId: s.r2AccountId,
          bucketName: s.r2BucketName,
          publicBaseUrl: s.r2PublicBaseUrl,
          accessKeyId: await readSecret(SecretKeys.r2AccessKeyId),
          secretAccessKey: await readSecret(SecretKeys.r2SecretAccessKey),
        );
      },
    );

    MediaStagingProvider createInstagramStaging() =>
        vm.settings.stagingProvider == StagingProviderKind.cloudflaredTunnel
        ? CloudflaredTunnelStaging(
            config: CloudflaredConfig(
              binaryPath: vm.settings.cloudflaredBinaryPath,
            ),
          )
        : createR2Staging();

    PlatformAccount? targetAccount(PlatformKind platform, String? id) {
      if (id == null) return vm.defaultAccountFor(platform);
      final account = vm.accountById(id);
      // A deleted target must never redirect a retry to the new default.
      if (account == null || account.platform != platform) {
        throw StateError('Publishing account unavailable');
      }
      return account;
    }

    final telegramPublisher = TelegramPublisher.dynamic(
      configProvider: () => const TelegramPublisherConfig(botToken: ''),
      configForJob: (job) => telegramJobConfig(vm, job),
      mediaPreparer: mediaPreparer,
    );

    final igRefreshCoordinator = InstagramRefreshCoordinator();
    final pinRefreshCoordinator = PinterestRefreshCoordinator();

    Future<InstagramPublisherConfig> instagramConfig([
      String? accountId,
      PublishTargetState? target,
    ]) async {
      final account = targetAccount(PlatformKind.instagram, accountId);
      if (target != null &&
          account != null &&
          !StudioViewModel.matchesInstagramTarget(target, account)) {
        // Let the publisher report its typed mismatch before staging, without
        // ever reading a token for the replacement account.
        return InstagramPublisherConfig(
          accountId: account.id,
          userId: account.externalId,
          authMode: account.instagramAuthMode,
          accessToken: '',
        );
      }
      final s = vm.settings;
      final mode = account?.instagramAuthMode ?? s.instagramAuthMode;
      final generation = account == null
          ? vm.secretGeneration(ConnectionServiceKind.instagram)
          : vm.accountSecretGeneration(account.id);
      return InstagramPublisherConfig(
        accountId: account?.id ?? '',
        userId: account?.externalId ?? s.instagramUserId,
        authMode: mode,
        tokenExpiresAt: mode == InstagramAuthMode.instagramLogin
            ? DateTime.tryParse(
                account?.sessionExpiresAt ?? s.instagramSessionExpiresAt,
              )
            : null,
        accessToken: await vm.readAccountSecret(
          account,
          SecretKeys.instagramTokenFor(mode),
        ),
        credentialGeneration: generation,
        onTokenRefreshed: (token, expiresAt) =>
            vm.handleInstagramTokenRefreshed(
              token,
              expiresAt,
              accountId: account?.id,
              expectedGeneration: generation,
            ),
      );
    }

    final instagramPublisher = InstagramPublisher.dynamic(
      configProvider: instagramConfig,
      configForJob: (job) => instagramConfig(
        job.targets[PlatformKind.instagram]?.accountId ??
            job.group.drafts[PlatformKind.instagram]?.accountId,
        job.targets[PlatformKind.instagram],
      ),
      refreshCoordinator: igRefreshCoordinator,
      stagingProviderFactory: createInstagramStaging,
      mediaPreparer: mediaPreparer,
    );

    Future<PinterestPublisherConfig> pinterestConfig([
      String? accountId,
    ]) async {
      final account = accountId == null
          ? vm.legacyAccountFor(PlatformKind.pinterest)
          : targetAccount(PlatformKind.pinterest, accountId);
      if (account == null) throw StateError('Pinterest account unavailable');
      final generation = vm.accountSecretGeneration(account.id);
      return PinterestPublisherConfig(
        credentialGeneration: generation,
        onTokenRefreshed: ({required accessToken, refreshToken, expiresAt}) =>
            vm.handlePinterestTokenRefreshed(
              accountId: account.id,
              accessToken: accessToken,
              refreshToken: refreshToken,
              expiresAt: expiresAt,
              expectedGeneration: generation,
            ),
        accountId: account.id,
        appId: account.appId,
        standardAccess: vm.publishingPinterestTier ?? account.standardAccess,
        tokenExpiresAt: DateTime.tryParse(account.sessionExpiresAt),
        accessToken: await vm.readAccountSecret(
          account,
          SecretKeys.pinterestAccessToken,
        ),
        refreshToken: await vm.readAccountSecret(
          account,
          SecretKeys.pinterestRefreshToken,
        ),
        appSecret: await vm.readAccountSecret(
          account,
          SecretKeys.pinterestAppSecret,
        ),
      );
    }

    final pinterestPublisher = PinterestPublisher.dynamic(
      configProvider: pinterestConfig,
      configForAccount: pinterestConfig,
      refreshCoordinator: pinRefreshCoordinator,
      stagingProviderFactory: () =>
          vm.settings.stagingProvider == StagingProviderKind.cloudflareR2
          ? createR2Staging()
          : createInstagramStaging(),
      mediaPreparer: mediaPreparer,
    );

    final liveAnalyticsProviders = <PlatformKind, PlatformAnalyticsProvider>{
      PlatformKind.telegram: TelegramAnalyticsProvider.dynamic(
        configProvider: () => const TelegramPublisherConfig(botToken: ''),
        resolveConfig: (id) async {
          final bot = vm.accountById(id);
          if (bot?.platform != PlatformKind.telegram) return null;
          return TelegramPublisherConfig(
            accountId: bot?.id ?? '',
            botToken: await vm.readAccountSecret(
              bot,
              SecretKeys.telegramBotToken,
            ),
          );
        },
      ),
      PlatformKind.instagram: InstagramAnalyticsProvider.dynamic(
        configProvider: () => const InstagramPublisherConfig(accessToken: ''),
        resolveConfig: (id) =>
            vm.accountById(id)?.platform == PlatformKind.instagram
            ? instagramConfig(id)
            : null,
        refreshCoordinator: igRefreshCoordinator,
      ),
      PlatformKind.pinterest: PinterestAnalyticsProvider.dynamic(
        configProvider: () => const PinterestPublisherConfig(),
        resolveConfig: (id) =>
            vm.accountById(id)?.platform == PlatformKind.pinterest
            ? pinterestConfig(id)
            : null,
        refreshCoordinator: pinRefreshCoordinator,
      ),
    };

    final publishEngine = PublishEngine(
      publishers: <PlatformKind, PlatformPublisher>{
        PlatformKind.telegram: telegramPublisher,
        PlatformKind.instagram: instagramPublisher,
        PlatformKind.pinterest: pinterestPublisher,
      },
    );

    vm = StudioViewModel(
      repository: _ownedRepository,
      analyticsProviders: widget.analyticsProviders ?? liveAnalyticsProviders,
      secretVaultFactory: ensureVault,
      connectionTester: LiveServiceConnectionTester(),
      mediaCore: mediaCore,
      videoMediaClient: videoMediaClient,
      vlmClient: vlmClient,
      publishEngine: publishEngine,
      pinterestBoardCatalog: pinterestPublisher,
      demoAssetLoader: loadDemoAsset,
      thumbnailCacheDir: defaultThumbnailCacheDir(),
      scheduleLockPath: _ownedRepository == null
          ? null
          : p.join(defaultDataDir(), 'schedule.lock'),
      historyPreviewDir: _ownedRepository == null
          ? null
          : p.join(defaultDataDir(), 'history_previews'),
    );
    unawaited(vm.hydrate());
    unawaited(vm.refreshSiglipStatus());
    return vm;
  }

  Future<void> _startUpdates() async {
    final session = ++_updateSession;
    final injected = widget.appUpdateController;
    if (injected != null) {
      _updates = injected;
      await injected.initialize();
      return;
    }
    final repo = _ownedRepository;
    if (repo == null) return;
    final controller = await AppUpdateController.desktop(
      settings: AppUpdateSettingsStore(repo),
      guard: AppUpdateGuard(
        _viewModel,
        repo,
        reopen: repo.reopenAfterUpdateFailure,
      ),
      dataDir: defaultDataDir(),
      allowStartupNetworkCheck: widget.enableStartupUpdateCheck,
    );
    if (!mounted || session != _updateSession) {
      controller.dispose();
      return;
    }
    setState(() => _updates = controller);
    await controller.initialize();
  }

  void _stopUpdates(FinePostApp previous) {
    _updateSession++;
    if (previous.appUpdateController == null) _updates?.dispose();
    _updates = null;
  }

  void _disposeOwned() {
    if (_ownsViewModel) {
      final vm = _viewModel;
      final repo = _ownedRepository;
      _ownedRepository = null;
      vm.dispose();
      final mediaCore = _ownedMediaCore;
      _ownedMediaCore = null;
      unawaited(
        vm.flushPersistence().whenComplete(() async {
          mediaCore?.dispose();
          await repo?.close();
        }),
      );
    }
    _ownedVlmClient?.dispose();
    _ownedVlmClient = null;
  }

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel = widget.viewModel ?? _createOwnedViewModel();
    unawaited(_startUpdates());
  }

  @override
  void didUpdateWidget(covariant FinePostApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    final updateChanged =
        oldWidget.viewModel != widget.viewModel ||
        oldWidget.appUpdateController != widget.appUpdateController ||
        oldWidget.enableStartupUpdateCheck != widget.enableStartupUpdateCheck;
    if (updateChanged) _stopUpdates(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      _disposeOwned();
      _ownsViewModel = widget.viewModel == null;
      _viewModel = widget.viewModel ?? _createOwnedViewModel();
    }
    if (updateChanged) unawaited(_startUpdates());
  }

  @override
  void dispose() {
    _stopUpdates(widget);
    _disposeOwned();
    super.dispose();
  }

  bool _isPrimaryFocusEditable() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx?.widget is EditableText ||
        ctx?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _handleOverlayKey(FocusNode _, KeyEvent event) {
    final navigator = _navigatorKey.currentState;
    if (event is! KeyDownEvent || navigator == null || !navigator.canPop()) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final altLeft =
        event.logicalKey == LogicalKeyboardKey.arrowLeft &&
        keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed;
    if (event.logicalKey == LogicalKeyboardKey.browserBack ||
        (altLeft && !_isPrimaryFocusEditable())) {
      unawaited(navigator.maybePop());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Brightness _resolveBrightness(BuildContext context) {
    return switch (_viewModel.settings.brightness) {
      AppBrightnessPreference.dark => Brightness.dark,
      AppBrightnessPreference.light => Brightness.light,
      AppBrightnessPreference.system =>
        MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.dark,
    };
  }

  ThemeCanvasMode _resolveCanvasMode() {
    return switch (_viewModel.settings.canvasMode) {
      CanvasModePreference.neutral => ThemeCanvasMode.neutral,
      CanvasModePreference.dynamicMaterialYou =>
        ThemeCanvasMode.dynamicMaterialYou,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final canvasMode = _resolveCanvasMode();
        final dynamicSeed = seedColorForGroup(_viewModel.activeGroup);
        final brightness = _resolveBrightness(context);
        final activeTheme = AppTheme.create(
          brightness: brightness,
          canvasMode: canvasMode,
          dynamicSeedColor: dynamicSeed,
        );

        return MaterialApp(
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          locale: widget.locale ?? Locale(_viewModel.settings.localeCode),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          onGenerateTitle: (context) => context.l10n.appName,
          theme: activeTheme,
          darkTheme: activeTheme,
          themeMode: brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) {
            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) {
                if ((event.buttons & kBackMouseButton) != 0) {
                  unawaited(_navigatorKey.currentState?.maybePop());
                }
              },
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _handleOverlayKey,
                child: AnimatedTheme(
                  data: activeTheme,
                  duration: AppMotion.duration(context, AppMotion.medium),
                  curve: AppMotion.standard,
                  child: AbsorbPointer(
                    absorbing: _viewModel.applyingUpdate,
                    child: ExcludeFocus(
                      excluding: _viewModel.applyingUpdate,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            );
          },
          home: _ownsViewModel && !_viewModel.isHydrated
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : DesktopShell(
                  viewModel: _viewModel,
                  appUpdateController: _updates,
                  onPickFiles: widget.onPickFiles,
                  onPickFolder: widget.onPickFolder,
                ),
        );
      },
    );
  }
}
