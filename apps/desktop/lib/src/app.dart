import 'dart:async';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:finepost_storage/finepost_storage.dart'
    show CompositeSecretVault, SqliteWorkspaceRepository;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import 'services/service_connection_tester.dart';
import 'state/studio_view_model.dart';
import 'ui/l10n_helpers.dart';
import 'ui/shell/desktop_shell.dart';

class FinePostApp extends StatefulWidget {
  const FinePostApp({
    super.key,
    this.viewModel,
    this.locale,
    this.onPickFiles,
    this.onPickFolder,
  });

  final StudioViewModel? viewModel;
  final Locale? locale;
  final Future<List<String>> Function()? onPickFiles;
  final Future<String?> Function()? onPickFolder;

  @override
  State<FinePostApp> createState() => _FinePostAppState();
}

class _FinePostAppState extends State<FinePostApp> {
  late StudioViewModel _viewModel;
  late bool _ownsViewModel;
  MediaCoreClient? _ownedMediaCore;
  WorkspaceRepository? _ownedRepository;
  OpenAiCompatibleVlmClient? _ownedVlmClient;

  StudioViewModel _createOwnedViewModel() {
    final mediaCore = NativeMediaCoreClient.open();
    _ownedMediaCore = mediaCore;
    try {
      _ownedRepository = SqliteWorkspaceRepository.open();
    } catch (_) {
      _ownedRepository = null;
    }
    SecretVault? openedVault;
    late final StudioViewModel vm;
    final vlmClient = OpenAiCompatibleVlmClient.dynamic(
      configProvider: () async {
        final snappedBaseUrl = vm.settings.aiBaseUrl;
        final snappedModel = vm.settings.aiModel;
        String? apiKey;
        try {
          apiKey = await openedVault?.read(SecretKeys.aiApiKey);
        } catch (_) {
          apiKey = null;
        }
        // Abort if the user changed the AI endpoint while reading the vault so
        // credentials cannot be sent to a different origin.
        if (vm.settings.aiBaseUrl != snappedBaseUrl) {
          throw const VlmException(
            VlmErrorCode.cancelled,
            'AI endpoint changed',
          );
        }
        return VlmEndpointConfig(
          baseUrl: snappedBaseUrl,
          model: snappedModel,
          apiKey: apiKey,
        );
      },
    );
    _ownedVlmClient = vlmClient;
    vm = StudioViewModel(
      repository: _ownedRepository,
      secretVaultFactory: () async =>
          openedVault ??= await CompositeSecretVault.open(),
      connectionTester: LiveServiceConnectionTester(),
      mediaCore: mediaCore,
      vlmClient: vlmClient,
      demoAssetLoader: (assetPath) async {
        final data = await rootBundle.load(assetPath);
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      },
      thumbnailCacheDir: defaultThumbnailCacheDir(),
    );
    unawaited(vm.hydrate());
    unawaited(vm.refreshSiglipStatus());
    return vm;
  }

  void _disposeOwned() {
    if (_ownsViewModel) {
      final vm = _viewModel;
      final repo = _ownedRepository;
      _ownedRepository = null;
      vm.dispose();
      if (repo != null) {
        unawaited(vm.flushPersistence().whenComplete(repo.close));
      }
    }
    _ownedVlmClient?.dispose();
    _ownedVlmClient = null;
    _ownedMediaCore?.dispose();
    _ownedMediaCore = null;
  }

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel = widget.viewModel ?? _createOwnedViewModel();
  }

  @override
  void didUpdateWidget(covariant FinePostApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      _disposeOwned();
      _ownsViewModel = widget.viewModel == null;
      _viewModel = widget.viewModel ?? _createOwnedViewModel();
    }
  }

  @override
  void dispose() {
    _disposeOwned();
    super.dispose();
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
            return AnimatedTheme(
              data: activeTheme,
              duration: AppMotion.duration(context, AppMotion.medium),
              curve: AppMotion.standard,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: _ownsViewModel && !_viewModel.isHydrated
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : DesktopShell(
                  viewModel: _viewModel,
                  onPickFiles: widget.onPickFiles,
                  onPickFolder: widget.onPickFolder,
                ),
        );
      },
    );
  }
}
