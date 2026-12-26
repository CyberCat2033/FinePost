import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'state/studio_view_model.dart';
import 'ui/l10n_helpers.dart';
import 'ui/shell/desktop_shell.dart';

class FinePostApp extends StatefulWidget {
  const FinePostApp({super.key, this.viewModel, this.locale});

  final StudioViewModel? viewModel;
  final Locale? locale;

  @override
  State<FinePostApp> createState() => _FinePostAppState();
}

class _FinePostAppState extends State<FinePostApp> {
  late StudioViewModel _viewModel;
  late bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel = widget.viewModel ?? StudioViewModel();
  }

  @override
  void didUpdateWidget(covariant FinePostApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      if (_ownsViewModel) _viewModel.dispose();
      _ownsViewModel = widget.viewModel == null;
      _viewModel = widget.viewModel ?? StudioViewModel();
    }
  }

  @override
  void dispose() {
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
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
          locale: widget.locale ?? const Locale('en'),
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
          home: DesktopShell(viewModel: _viewModel),
        );
      },
    );
  }
}
