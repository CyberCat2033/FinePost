import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/studio_view_model.dart';
import '../../update/app_update_controller.dart';
import '../../update/app_update_view.dart';
import '../dialogs/retry_dialog.dart';
import '../dialogs/shortcuts_dialog.dart';
import '../l10n_helpers.dart';
import '../pages/history_page.dart';
import '../pages/schedule_page.dart';
import '../pages/settings_page.dart';
import '../studio/ai_inspector_drawer.dart';
import '../studio/media_tools_drawer.dart';
import '../studio/platform_lab_view.dart';
import '../studio/video_inspector_drawer.dart';
import 'desktop_navigation_gesture.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell({
    super.key,
    required this.viewModel,
    this.appUpdateController,
    this.onPickFiles,
    this.onPickFolder,
  });

  final StudioViewModel viewModel;
  final AppUpdateController? appUpdateController;
  final Future<List<String>> Function()? onPickFiles;
  final Future<String?> Function()? onPickFolder;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  static const _fileDrops = MethodChannel('finepost/file_drop');
  late AppSection _lastSection;
  GlobalKey _editorKey = GlobalKey();
  GlobalKey<SchedulePageState> _scheduleKey = GlobalKey<SchedulePageState>();
  GlobalKey<HistoryPageState> _historyKey = GlobalKey<HistoryPageState>();
  final FocusNode _shellFocusNode = FocusNode(debugLabel: 'desktop_shell');
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'search_input');
  final MenuController _importMenuController = MenuController();
  final MenuController _presetMenuController = MenuController();
  late final TextEditingController _searchController;

  int _lastHandledNoticeSeq = 0;
  bool _shortcutsDialogOpen = false;
  final Set<MenuController> _openChildMenus = <MenuController>{};

  bool _menuClosedInCurrentTurn = false;

  // TapRegion can close a menu before the same pointer down reaches us.
  void _markMenuClosedInCurrentTurn() {
    _menuClosedInCurrentTurn = true;
    scheduleMicrotask(() => _menuClosedInCurrentTurn = false);
  }

  void _handleChildMenuStateChanged(MenuController controller, bool open) {
    if (open) {
      _openChildMenus.add(controller);
    } else {
      _openChildMenus.remove(controller);
      _markMenuClosedInCurrentTurn();
    }
  }

  bool _closeOpenMenus() {
    final menus = [
      if (_importMenuController.isOpen) _importMenuController,
      ..._openChildMenus.where((menu) => menu.isOpen),
    ];
    for (final menu in menus) {
      menu.close();
    }
    _openChildMenus.clear();
    return menus.isNotEmpty;
  }

  bool _isHistoryDrawerOpen() =>
      widget.viewModel.section == AppSection.history &&
      widget.viewModel.historyController.isDrawerOpen;

  bool _closeHistoryDrawerIfOpen() {
    if (!_isHistoryDrawerOpen()) return false;
    if (_historyKey.currentState?.handleKey(
          LogicalKeyboardKey.escape,
          repeat: false,
          shellFocused: false,
        ) !=
        true) {
      widget.viewModel.historyController.closeDrawer();
    }
    return true;
  }

  bool _handleBackNavigation() {
    if (_closeOpenMenus() || _menuClosedInCurrentTurn) return true;
    if (_closeHistoryDrawerIfOpen()) return true;
    return widget.viewModel.navigateBack();
  }

  bool _handleForwardNavigation() {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (_isAnyMenuOpen() ||
        _menuClosedInCurrentTurn ||
        _isHistoryDrawerOpen()) {
      return false;
    }
    return widget.viewModel.navigateForward();
  }

  bool _isAnyMenuOpen() {
    if (_importMenuController.isOpen || _presetMenuController.isOpen) {
      return true;
    }
    _openChildMenus.removeWhere((menu) => !menu.isOpen);
    if (_openChildMenus.isNotEmpty) return true;
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is MenuItemButton ||
        ctx.findAncestorWidgetOfExactType<MenuItemButton>() != null;
  }

  @override
  void initState() {
    super.initState();
    _fileDrops.setMethodCallHandler((call) async {
      if (call.method != 'importPaths' ||
          !mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          call.arguments is! List) {
        return;
      }
      final paths = (call.arguments as List).whereType<String>().toList();
      await widget.viewModel.importPaths(paths);
    });
    _lastSection = widget.viewModel.section;
    _searchController = TextEditingController(
      text: widget.viewModel.searchQuery,
    );
    _lastHandledNoticeSeq = widget.viewModel.latestNotice?.seq ?? 0;
    widget.viewModel.addListener(_onViewModelChanged);
  }

  @override
  void didUpdateWidget(covariant DesktopShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      _syncHistoryKey();
      _lastHandledNoticeSeq = widget.viewModel.latestNotice?.seq ?? 0;
      widget.viewModel.addListener(_onViewModelChanged);
    }
  }

  @override
  void dispose() {
    _fileDrops.setMethodCallHandler(null);
    widget.viewModel.removeListener(_onViewModelChanged);
    _shellFocusNode.dispose();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _syncHistoryKey() {
    final section = widget.viewModel.section;
    if (section == _lastSection) return;
    // The fade-through may still be displaying the previous page.
    if (section == AppSection.studio) {
      _editorKey = GlobalKey();
    }
    if (section == AppSection.schedule) {
      _scheduleKey = GlobalKey<SchedulePageState>();
    }
    if (section == AppSection.history) {
      _historyKey = GlobalKey<HistoryPageState>();
    }
    _lastSection = section;
  }

  void _onViewModelChanged() {
    _syncHistoryKey();
    final query = widget.viewModel.searchQuery;
    if (_searchController.text != query) {
      _searchController.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }

    final notice = widget.viewModel.latestNotice;
    if (notice != null && notice.seq != _lastHandledNoticeSeq) {
      _lastHandledNoticeSeq = notice.seq;
      if (mounted) {
        final message = formatNoticeMessage(context.l10n, notice);
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger != null) {
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(message),
                behavior: SnackBarBehavior.floating,
                duration: notice.kind == StudioNoticeKind.videoUnavailable
                    ? const Duration(seconds: 8)
                    : const Duration(milliseconds: 2400),
                action: notice.kind == StudioNoticeKind.videoUnavailable
                    ? SnackBarAction(
                        label: context.l10n.navSettings,
                        onPressed: () => widget.viewModel.setNavigationPage(
                          AppSection.settings,
                        ),
                      )
                    : null,
              ),
            );
        }
      }
    }
  }

  bool _isEditingText() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _isSliderFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is Slider ||
        ctx.findAncestorWidgetOfExactType<Slider>() != null;
  }

  Future<void> _openShortcutsDialog() async {
    if (_shortcutsDialogOpen || !mounted) return;
    final previousFocus = FocusManager.instance.primaryFocus;
    _shortcutsDialogOpen = true;
    await showShortcutsDialog(context);
    _shortcutsDialogOpen = false;
    if (!mounted) return;
    if (previousFocus != null &&
        previousFocus.context != null &&
        previousFocus.canRequestFocus) {
      previousFocus.requestFocus();
    } else {
      _shellFocusNode.requestFocus();
    }
  }

  Future<void> _handleImportFiles({bool videosOnly = false}) async {
    final l = context.l10n;
    final paths = widget.onPickFiles != null
        ? await widget.onPickFiles!()
        : (await openFiles(
            acceptedTypeGroups: <XTypeGroup>[
              XTypeGroup(
                label: videosOnly ? l.videoFiles : l.videoMediaFiles,
                extensions: [
                  if (!videosOnly) ...supportedImageExtensions,
                  ...supportedVideoExtensions,
                ],
                mimeTypes: [
                  if (!videosOnly) ...['image/jpeg', 'image/png', 'image/webp'],
                  'video/mp4',
                  'video/quicktime',
                  'video/webm',
                  'video/x-matroska',
                  'video/x-m4v',
                ],
              ),
            ],
          )).map((file) => file.path).toList(growable: false);
    if (!mounted || paths.isEmpty) return;
    await widget.viewModel.importPaths(paths);
  }

  Future<void> _handleImportFolder() async {
    final directory = widget.onPickFolder != null
        ? await widget.onPickFolder!()
        : await getDirectoryPath();
    if (!mounted || directory == null || directory.isEmpty) return;
    await widget.viewModel.importPaths(<String>[directory]);
  }

  Widget _buildPresetMenu(BuildContext context, bool compact) {
    final vm = widget.viewModel;
    final l10n = context.l10n;
    final presets = vm.accountPresets;
    final hasPost = vm.section == AppSection.studio && vm.hasGroups;
    final preset = hasPost
        ? vm.matchingPresetForGroup(vm.activeGroup)
        : vm.activePreset;
    final label =
        preset?.name ??
        (presets.isEmpty ? l10n.presetNoPresets : l10n.presetCustomLabel);

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        title,
        style: context.textTheme.labelSmall?.copyWith(
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    return MenuAnchor(
      controller: _presetMenuController,
      onOpen: () => _handleChildMenuStateChanged(_presetMenuController, true),
      onClose: () => _handleChildMenuStateChanged(_presetMenuController, false),
      menuChildren: [
        heading(l10n.presetDefaultSection),
        for (final item in presets)
          MenuItemButton(
            key: Key('menu_preset_default_${item.id}'),
            leadingIcon: vm.activePreset?.id == item.id
                ? const Icon(Icons.check_rounded, size: 18)
                : const SizedBox(width: 18),
            onPressed: () => vm.setActivePreset(item.id),
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (hasPost && presets.isNotEmpty) ...[
          const Divider(height: 1),
          heading(l10n.presetApplyToPost),
          for (final item in presets)
            MenuItemButton(
              key: Key('menu_preset_apply_${item.id}'),
              onPressed: vm.isPublishingActiveGroup
                  ? null
                  : () => vm.applyPresetToActiveGroup(item.id),
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        const Divider(height: 1),
        MenuItemButton(
          key: const Key('menu_preset_manage'),
          leadingIcon: const Icon(Icons.manage_accounts_outlined, size: 18),
          onPressed: () => vm.setNavigationPage(AppSection.settings),
          child: Text(l10n.presetManageAccounts),
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: l10n.presetTooltip,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 164 : 210),
          child: FilledButton.tonal(
            key: const Key('btn_preset_switcher'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 7),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.presetPillLabel(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_shortcutsDialogOpen) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final isRepeat = event is KeyRepeatEvent;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    final hasModifier =
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed;

    if (!isRepeat) {
      final altOnly =
          keyboard.isAltPressed &&
          !keyboard.isControlPressed &&
          !keyboard.isMetaPressed &&
          !keyboard.isShiftPressed;
      if (key == LogicalKeyboardKey.browserBack ||
          (altOnly &&
              key == LogicalKeyboardKey.arrowLeft &&
              !_isEditingText())) {
        if (!isCurrentRoute) return KeyEventResult.ignored;
        return _handleBackNavigation()
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
      if (key == LogicalKeyboardKey.browserForward ||
          (altOnly &&
              key == LogicalKeyboardKey.arrowRight &&
              !_isEditingText())) {
        if (!isCurrentRoute) return KeyEventResult.ignored;
        return _handleForwardNavigation()
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
    }

    if (key == LogicalKeyboardKey.escape) {
      if (_closeOpenMenus()) return KeyEventResult.handled;
      if (!isCurrentRoute) {
        return KeyEventResult.ignored;
      }
      if (widget.viewModel.section == AppSection.schedule &&
          _scheduleKey.currentState?.handleKey(
                key,
                shellFocused: node.hasPrimaryFocus,
              ) ==
              true) {
        return KeyEventResult.handled;
      }
      if (widget.viewModel.section == AppSection.history &&
          _historyKey.currentState?.handleKey(
                key,
                repeat: isRepeat,
                shellFocused: node.hasPrimaryFocus,
              ) ==
              true) {
        return KeyEventResult.handled;
      }
      if (_searchFocusNode.hasFocus) {
        widget.viewModel.setSearchQuery('');
        _searchController.clear();
        _shellFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (_isEditingText()) {
        _shellFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (widget.viewModel.aiLoading) {
        widget.viewModel.cancelAiGeneration();
        return KeyEventResult.handled;
      }
      if (widget.viewModel.section == AppSection.studio &&
          widget.viewModel.isPublishingActiveGroup) {
        widget.viewModel.cancelActivePublish();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (!isCurrentRoute || _isAnyMenuOpen()) {
      return KeyEventResult.ignored;
    }

    if (keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        key == LogicalKeyboardKey.tab &&
        !isRepeat &&
        widget.viewModel.section == AppSection.studio) {
      widget.viewModel.cyclePreviewChannel(
        delta: keyboard.isShiftPressed ? -1 : 1,
      );
      return KeyEventResult.handled;
    }

    if (hasModifier) return KeyEventResult.ignored;

    // Never intercept single-character shortcuts while typing inside an input.
    if (_isEditingText() &&
        !(widget.viewModel.section == AppSection.history &&
            widget.viewModel.historyController.isDrawerOpen)) {
      return KeyEventResult.ignored;
    }

    final isQuestion =
        event.character == '?' ||
        key == LogicalKeyboardKey.question ||
        (key == LogicalKeyboardKey.slash && keyboard.isShiftPressed);

    if (isQuestion && !isRepeat) {
      unawaited(_openShortcutsDialog());
      return KeyEventResult.handled;
    }

    if (widget.viewModel.section == AppSection.history &&
        _historyKey.currentState?.handleKey(
              key,
              repeat: isRepeat,
              shellFocused: node.hasPrimaryFocus,
            ) ==
            true) {
      return KeyEventResult.handled;
    }
    if (!isRepeat &&
        key == LogicalKeyboardKey.keyS &&
        !keyboard.isShiftPressed) {
      widget.viewModel.setNavigationPage(AppSection.schedule);
      _shellFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if (widget.viewModel.section == AppSection.schedule &&
        _scheduleKey.currentState?.handleKey(
              key,
              shellFocused: node.hasPrimaryFocus,
            ) ==
            true) {
      if (!node.hasPrimaryFocus) _shellFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.slash || event.character == '/') &&
        !isRepeat) {
      _searchFocusNode.requestFocus();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyM && !isRepeat) {
      widget.viewModel.toggleCanvasMode();
      return KeyEventResult.handled;
    }

    if (widget.viewModel.section != AppSection.studio) {
      return KeyEventResult.ignored;
    }

    if (!isRepeat) {
      final editor = _editorKey.currentContext;
      final hasVideo = widget.viewModel.activeVideo != null;
      if (editor != null &&
          hasVideo &&
          !keyboard.isShiftPressed &&
          key == LogicalKeyboardKey.keyV) {
        unawaited(showVideoInspector(editor, widget.viewModel));
        return KeyEventResult.handled;
      }
      if (editor != null &&
          !hasVideo &&
          !keyboard.isShiftPressed &&
          (key == LogicalKeyboardKey.keyW || key == LogicalKeyboardKey.keyR)) {
        unawaited(
          showMediaTools(
            editor,
            widget.viewModel,
            key == LogicalKeyboardKey.keyW
                ? MediaToolTab.watermark
                : MediaToolTab.culls,
          ),
        );
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit1 ||
          key == LogicalKeyboardKey.numpad1) {
        widget.viewModel.setPreviewChannel(PlatformKind.telegram);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2 ||
          key == LogicalKeyboardKey.numpad2) {
        widget.viewModel.setPreviewChannel(PlatformKind.instagram);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit3 ||
          key == LogicalKeyboardKey.numpad3) {
        widget.viewModel.setPreviewChannel(PlatformKind.pinterest);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.bracketRight || event.character == ']') {
        widget.viewModel.cyclePreviewChannel(delta: 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.bracketLeft || event.character == '[') {
        widget.viewModel.cyclePreviewChannel(delta: -1);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.keyJ || key == LogicalKeyboardKey.arrowDown) {
      widget.viewModel.stepGroup(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.arrowUp) {
      widget.viewModel.stepGroup(-1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyL ||
        (key == LogicalKeyboardKey.arrowRight && !_isSliderFocused())) {
      widget.viewModel.stepPhoto(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyH ||
        (key == LogicalKeyboardKey.arrowLeft && !_isSliderFocused())) {
      widget.viewModel.stepPhoto(-1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyG && !isRepeat) {
      unawaited(
        runAiAction(
          context,
          widget.viewModel,
          widget.viewModel.generateAiCaptions,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP && !isRepeat) {
      final retry =
          widget.viewModel.activeGroupStatus == GroupStatusKind.failed;
      unawaited(
        retry
            ? retryFailed(context, widget.viewModel)
            : widget.viewModel.publishActiveGroup(),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyC && !isRepeat) {
      widget.viewModel.setActivePhotoAsCover();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackNavigation();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if ((event.buttons & kForwardMouseButton) != 0 &&
              (event.buttons & kBackMouseButton) == 0) {
            _handleForwardNavigation();
          }
        },
        child: Focus(
          focusNode: _shellFocusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: _buildScaffold(context),
        ),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final vm = widget.viewModel;

    return Scaffold(
      body: DesktopNavigationGesture(
        canGoBack: () => _isHistoryDrawerOpen() || vm.canGoBack,
        onBack: () => Navigator.of(context).maybePop(),
        canGoForward: () => !_isHistoryDrawerOpen() && vm.canGoForward,
        onForward: _handleForwardNavigation,
        shouldIgnoreGesture: _isAnyMenuOpen,
        gestureScope: () => (vm.section, _isHistoryDrawerOpen()),
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final isDynamic =
                vm.settings.canvasMode ==
                CanvasModePreference.dynamicMaterialYou;
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final railWidth =
                (84.0 + ((textScale - 1.0).clamp(0.0, 1.0) * 52.0))
                    .roundToDouble();

            return Column(
              children: <Widget>[
                // Top App Bar (min 56px; wraps cleanly at narrow width / 2x text scale)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final effectiveWidth =
                            constraints.maxWidth / textScale.clamp(1.0, 2.0);
                        final showAiPill = vm.section == AppSection.studio;
                        final showSectionTitle =
                            effectiveWidth >= 980 &&
                            vm.section != AppSection.studio;
                        final compactButtons = effectiveWidth < 940;
                        final wrapTopBar =
                            effectiveWidth < (showAiPill ? 1050 : 880);
                        final presetMenu = _buildPresetMenu(
                          context,
                          compactButtons && !wrapTopBar,
                        );

                        final brandWidget = Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ClipRRect(
                              borderRadius: AppRadii.xsBorder,
                              child: Image.asset(
                                'assets/branding/app_icon.png',
                                width: 28,
                                height: 28,
                                filterQuality: FilterQuality.medium,
                                excludeFromSemantics: true,
                                errorBuilder: (_, _, _) => DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: AppRadii.xsBorder,
                                  ),
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: Center(
                                      child: Text(
                                        l10n.appLogoBadge,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: scheme.onPrimary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.appName,
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        );

                        final searchField = ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: 120,
                            maxWidth: wrapTopBar
                                ? (constraints.maxWidth - 28).clamp(
                                    140.0,
                                    260.0,
                                  )
                                : (compactButtons ? 190 : 250),
                            minHeight: 36,
                          ),
                          child: TextField(
                            key: const Key('search_input'),
                            focusNode: _searchFocusNode,
                            controller: _searchController,
                            onChanged: vm.setSearchQuery,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: l10n.searchPlaceholder,
                              hintStyle: textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              suffixIcon: vm.searchQuery.isNotEmpty
                                  ? IconButton(
                                      tooltip: l10n.actionClearFilter,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 28,
                                        minHeight: 28,
                                      ),
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                      ),
                                      onPressed: () {
                                        vm.setSearchQuery('');
                                        _searchController.clear();
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: AppRadii.pillBorder,
                                borderSide: BorderSide(color: scheme.outline),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: AppRadii.pillBorder,
                                borderSide: BorderSide(color: scheme.outline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: AppRadii.pillBorder,
                                borderSide: BorderSide(
                                  color: scheme.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        );

                        final route = vm.aiRouteLabel(l10n);
                        final connected = vm
                            .connectionResult(ConnectionServiceKind.ai)
                            ?.ok;
                        final warning =
                            connected == false || vm.aiErrorMessage != null;
                        final aiBadge = ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                (constraints.maxWidth *
                                        (wrapTopBar ? 0.43 : 0.21))
                                    .clamp(180, 400),
                          ),
                          child: Tooltip(
                            message: '${l10n.aiStatusTooltip} · $route',
                            child: FilledButton.tonal(
                              key: const Key('ai_route_pill'),
                              clipBehavior: Clip.antiAlias,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () =>
                                  showAiInspectorDrawer(context, vm),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 6,
                                children: [
                                  if (vm.aiLoading)
                                    SizedBox.square(
                                      dimension: 14,
                                      child: FpCircularProgress(
                                        strokeWidth: 2,
                                        semanticsLabel: l10n.actionGeneratingAi,
                                      ),
                                    )
                                  else
                                    Icon(
                                      warning
                                          ? Icons.error_outline
                                          : connected == true
                                          ? Icons.check_circle_outline
                                          : Icons.auto_awesome_outlined,
                                      size: 16,
                                      color: warning
                                          ? scheme.error
                                          : scheme.onSecondaryContainer,
                                      semanticLabel: warning
                                          ? l10n.settingsStatusError
                                          : connected == true
                                          ? l10n.settingsStatusConnected
                                          : null,
                                    ),
                                  Flexible(
                                    child: Text(
                                      route,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelMedium,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.expand_more_rounded,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );

                        final importMenu = MenuAnchor(
                          controller: _importMenuController,
                          onClose: _markMenuClosedInCurrentTurn,
                          menuChildren: <Widget>[
                            MenuItemButton(
                              key: const Key('menu_import_files'),
                              leadingIcon: const Icon(
                                Icons.photo_library_outlined,
                                size: 18,
                              ),
                              onPressed: () => unawaited(_handleImportFiles()),
                              child: Text(l10n.actionImportFiles),
                            ),
                            MenuItemButton(
                              key: const Key('menu_import_video'),
                              leadingIcon: const Icon(
                                Icons.video_file_outlined,
                              ),
                              onPressed: () => unawaited(
                                _handleImportFiles(videosOnly: true),
                              ),
                              child: Text(l10n.actionImportVideo),
                            ),
                            MenuItemButton(
                              key: const Key('menu_import_folder'),
                              leadingIcon: const Icon(
                                Icons.create_new_folder_outlined,
                                size: 18,
                              ),
                              onPressed: () => unawaited(_handleImportFolder()),
                              child: Text(l10n.actionImportFolder),
                            ),
                          ],
                          builder: (context, controller, child) {
                            return FilledButton.tonal(
                              key: const Key('btn_import_photos'),
                              onPressed: vm.isImporting
                                  ? null
                                  : () {
                                      if (controller.isOpen) {
                                        controller.close();
                                      } else {
                                        controller.open();
                                      }
                                    },
                              style: compactButtons
                                  ? FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                    )
                                  : null,
                              child: Text(l10n.actionImportPhotos),
                            );
                          },
                        );

                        final textPostButton = OutlinedButton(
                          key: const Key('btn_text_post'),
                          onPressed: vm.createTextPost,
                          style: compactButtons
                              ? OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                )
                              : null,
                          child: Text(l10n.actionTextPost),
                        );

                        final quickCanvasBtn = IconButton(
                          key: const Key('btn_quick_canvas'),
                          tooltip: l10n.tooltipToggleCanvas,
                          isSelected: isDynamic,
                          onPressed: vm.toggleCanvasMode,
                          icon: Icon(
                            isDynamic
                                ? Icons.palette_rounded
                                : Icons.contrast_rounded,
                          ),
                        );

                        final shortcutsBtn = IconButton(
                          key: const Key('btn_shortcuts'),
                          tooltip: l10n.tooltipShortcuts,
                          onPressed: () => unawaited(_openShortcutsDialog()),
                          icon: const Icon(Icons.help_outline_rounded),
                        );

                        if (vm.section == AppSection.history ||
                            vm.section == AppSection.schedule) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: brandWidget,
                                  ),
                                ),
                                quickCanvasBtn,
                                shortcutsBtn,
                              ],
                            ),
                          );
                        }
                        if (wrapTopBar) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                brandWidget,
                                SizedBox(
                                  width: (constraints.maxWidth - 28).clamp(
                                    140.0,
                                    240.0,
                                  ),
                                  child: searchField,
                                ),
                                presetMenu,
                                if (showAiPill) aiBadge,
                                importMenu,
                                textPostButton,
                                quickCanvasBtn,
                                shortcutsBtn,
                              ],
                            ),
                          );
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Row(
                                  children: <Widget>[
                                    brandWidget,
                                    const SizedBox(width: 14),
                                    Flexible(child: searchField),
                                    if (showSectionTitle) ...<Widget>[
                                      const SizedBox(width: 16),
                                      Flexible(
                                        child: Text(
                                          vm.section == AppSection.history
                                              ? l10n.pageTitleHistory
                                              : l10n.pageTitleSettings,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.titleSmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              presetMenu,
                              const SizedBox(width: 8),
                              if (showAiPill) ...<Widget>[
                                aiBadge,
                                const SizedBox(width: 10),
                              ],
                              importMenu,
                              const SizedBox(width: 8),
                              textPostButton,
                              const SizedBox(width: 6),
                              quickCanvasBtn,
                              shortcutsBtn,
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),

                if (widget.appUpdateController != null &&
                    vm.section != AppSection.settings)
                  AppUpdateBanner(controller: widget.appUpdateController!),
                if (vm.isImporting)
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: DecoratedBox(
                      key: const Key('import_progress_banner'),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        border: Border(
                          bottom: BorderSide(color: scheme.outlineVariant),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: FpCircularProgress(
                                strokeWidth: 2,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                l10n.importProgressLabel(
                                  vm.importDone,
                                  vm.importTotal,
                                ),
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelMedium?.copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: AppRadii.pillBorder,
                                child: FpLinearProgress(
                                  minHeight: 6,
                                  value: vm.importTotal > 0
                                      ? (vm.importDone / vm.importTotal).clamp(
                                          0.0,
                                          1.0,
                                        )
                                      : null,
                                  semanticsLabel: l10n.importProgressLabel(
                                    vm.importDone,
                                    vm.importTotal,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            TextButton(
                              key: const Key('btn_cancel_import'),
                              onPressed: vm.cancelImport,
                              child: Text(l10n.actionCancel),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Main Workspace Body: NavigationRail + Active Section
                Expanded(
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: railWidth,
                        child: NavigationRail(
                          minWidth: railWidth,
                          scrollable: true,
                          trailingAtBottom: true,
                          labelType: NavigationRailLabelType.all,
                          selectedIndex: vm.section.index,
                          onDestinationSelected: (index) {
                            vm.setNavigationPage(AppSection.values[index]);
                            if (vm.section == AppSection.schedule) {
                              _shellFocusNode.requestFocus();
                            }
                          },
                          destinations: <NavigationRailDestination>[
                            NavigationRailDestination(
                              icon: const Icon(
                                Icons.dashboard_outlined,
                                key: Key('nav_studio'),
                              ),
                              selectedIcon: const Icon(
                                Icons.dashboard_rounded,
                                key: Key('nav_studio'),
                              ),
                              label: Text(
                                l10n.navStudio,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            NavigationRailDestination(
                              icon: ListenableBuilder(
                                listenable: vm.scheduleController,
                                builder: (context, _) {
                                  final missed =
                                      vm.scheduleController.missedCount;
                                  final upcoming =
                                      vm.scheduleController.upcomingCount;
                                  return Semantics(
                                    label: l10n.scheduleCounts(
                                      upcoming,
                                      missed,
                                    ),
                                    child: Badge.count(
                                      count: missed > 0 ? missed : upcoming,
                                      isLabelVisible: missed + upcoming > 0,
                                      backgroundColor: missed > 0
                                          ? scheme.error
                                          : scheme.primary,
                                      textColor: missed > 0
                                          ? scheme.onError
                                          : scheme.onPrimary,
                                      child: const Icon(
                                        Icons.calendar_month_outlined,
                                        key: Key('nav_schedule'),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              label: Text(
                                l10n.navSchedule,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            NavigationRailDestination(
                              icon: const Icon(
                                Icons.history_rounded,
                                key: Key('nav_history'),
                              ),
                              label: Text(
                                l10n.navHistory,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            NavigationRailDestination(
                              icon: const Icon(
                                Icons.settings_outlined,
                                key: Key('nav_settings'),
                              ),
                              selectedIcon: const Icon(
                                Icons.settings_rounded,
                                key: Key('nav_settings'),
                              ),
                              label: Text(
                                l10n.navSettings,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          trailing: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                            child: _RailKeysButton(
                              label: l10n.navKeys,
                              tooltip: l10n.tooltipShortcuts,
                              onPressed: () =>
                                  unawaited(_openShortcutsDialog()),
                            ),
                          ),
                        ),
                      ),
                      const VerticalDivider(width: 1, thickness: 1),
                      Expanded(
                        child: FpFadeThroughSwitcher(
                          child: switch (vm.section) {
                            AppSection.studio => PlatformLabView(
                              editorKey: _editorKey,
                              key: const ValueKey<AppSection>(
                                AppSection.studio,
                              ),
                              viewModel: vm,
                              onMenuStateChanged: _handleChildMenuStateChanged,
                            ),
                            AppSection.schedule => SchedulePage(
                              key: _scheduleKey,
                              viewModel: vm,
                            ),
                            AppSection.history => HistoryPage(
                              key: _historyKey,
                              viewModel: vm,
                            ),
                            AppSection.settings => SettingsPage(
                              appUpdateController: widget.appUpdateController,
                              key: const ValueKey<AppSection>(
                                AppSection.settings,
                              ),
                              viewModel: vm,
                            ),
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RailKeysButton extends StatelessWidget {
  const _RailKeysButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return FpSelectableTile(
      key: const Key('nav_keys'),
      onTap: onPressed,
      borderRadius: AppRadii.mdBorder,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      tooltip: tooltip,
      semanticLabel: tooltip,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.keyboard_outlined,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
