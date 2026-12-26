import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/studio_view_model.dart';
import '../dialogs/shortcuts_dialog.dart';
import '../l10n_helpers.dart';
import '../pages/history_page.dart';
import '../pages/settings_page.dart';
import '../studio/platform_lab_view.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell({
    super.key,
    required this.viewModel,
    this.onPickFiles,
    this.onPickFolder,
  });

  final StudioViewModel viewModel;
  final Future<List<String>> Function()? onPickFiles;
  final Future<String?> Function()? onPickFolder;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final FocusNode _shellFocusNode = FocusNode(debugLabel: 'desktop_shell');
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'search_input');
  late final TextEditingController _searchController;

  int _lastHandledNoticeSeq = 0;
  bool _shortcutsDialogOpen = false;

  @override
  void initState() {
    super.initState();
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
      _lastHandledNoticeSeq = widget.viewModel.latestNotice?.seq ?? 0;
      widget.viewModel.addListener(_onViewModelChanged);
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    _shellFocusNode.dispose();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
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
                duration: const Duration(milliseconds: 2400),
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
    _shortcutsDialogOpen = true;
    await showShortcutsDialog(context);
    _shortcutsDialogOpen = false;
    if (mounted) {
      _shellFocusNode.requestFocus();
    }
  }

  Future<void> _handleImportFiles() async {
    final paths = widget.onPickFiles != null
        ? await widget.onPickFiles!()
        : (await openFiles(
            acceptedTypeGroups: <XTypeGroup>[
              XTypeGroup(
                label: 'Images',
                extensions: supportedImageExtensions.toList(growable: false),
                mimeTypes: const <String>[
                  'image/jpeg',
                  'image/png',
                  'image/webp',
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

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_shortcutsDialogOpen) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final hasModifier =
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed;

    if (key == LogicalKeyboardKey.escape) {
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

    if (hasModifier) return KeyEventResult.ignored;

    // Never intercept single-character shortcuts while typing inside an input.
    if (_isEditingText()) {
      return KeyEventResult.ignored;
    }

    final isRepeat = event is KeyRepeatEvent;
    final isQuestion =
        event.character == '?' ||
        key == LogicalKeyboardKey.question ||
        (key == LogicalKeyboardKey.slash && keyboard.isShiftPressed);

    if (isQuestion && !isRepeat) {
      unawaited(_openShortcutsDialog());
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

    if (key == LogicalKeyboardKey.tab &&
        !keyboard.isShiftPressed &&
        !isRepeat) {
      widget.viewModel.cyclePreviewChannel();
      return KeyEventResult.handled;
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
      unawaited(widget.viewModel.generateAiCaptions());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP && !isRepeat) {
      final retry =
          widget.viewModel.activeGroupStatus == GroupStatusKind.failed;
      unawaited(widget.viewModel.publishActiveGroup(retryFailedOnly: retry));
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
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final vm = widget.viewModel;

    return Focus(
      focusNode: _shellFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        body: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final isDynamic =
                vm.settings.canvasMode ==
                CanvasModePreference.dynamicMaterialYou;

            return Column(
              children: <Widget>[
                // Top App Bar (56px)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: SizedBox(
                    height: 56,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final showAiPill = constraints.maxWidth >= 1040;
                        final showSectionTitle =
                            constraints.maxWidth >= 980 &&
                            vm.section != AppSection.studio;
                        final compactButtons = constraints.maxWidth < 940;

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Row(
                                  children: <Widget>[
                                    // App logo badge + name
                                    DecoratedBox(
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
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                                  color: scheme.onPrimary,
                                                  fontWeight: FontWeight.w800,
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
                                    const SizedBox(width: 14),
                                    // Search pill
                                    Flexible(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minWidth: 100,
                                          maxWidth: compactButtons ? 190 : 250,
                                        ),
                                        child: SizedBox(
                                          height: 36,
                                          child: TextField(
                                            key: const Key('search_input'),
                                            focusNode: _searchFocusNode,
                                            controller: _searchController,
                                            onChanged: vm.setSearchQuery,
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                                  color: scheme.onSurface,
                                                ),
                                            decoration: InputDecoration(
                                              hintText: l10n.searchPlaceholder,
                                              hintStyle: textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                              prefixIcon: Icon(
                                                Icons.search_rounded,
                                                size: 16,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                              prefixIconConstraints:
                                                  const BoxConstraints(
                                                    minWidth: 34,
                                                    minHeight: 34,
                                                  ),
                                              suffixIcon:
                                                  vm.searchQuery.isNotEmpty
                                                  ? IconButton(
                                                      tooltip: l10n
                                                          .actionClearFilter,
                                                      padding: EdgeInsets.zero,
                                                      constraints:
                                                          const BoxConstraints(
                                                            minWidth: 28,
                                                            minHeight: 28,
                                                          ),
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 14,
                                                      ),
                                                      onPressed: () {
                                                        vm.setSearchQuery('');
                                                        _searchController
                                                            .clear();
                                                      },
                                                    )
                                                  : null,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 0,
                                                  ),
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    AppRadii.pillBorder,
                                                borderSide: BorderSide(
                                                  color: scheme.outlineVariant,
                                                ),
                                              ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    AppRadii.pillBorder,
                                                borderSide: BorderSide(
                                                  color: scheme.outlineVariant,
                                                ),
                                              ),
                                              focusedBorder: OutlineInputBorder(
                                                borderRadius:
                                                    AppRadii.pillBorder,
                                                borderSide: BorderSide(
                                                  color: scheme.primary,
                                                  width: 1.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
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
                              if (showAiPill) ...<Widget>[
                                Tooltip(
                                  message: l10n.aiStatusTooltip,
                                  child: FpStatusBadge(
                                    label: l10n.aiStatusPill(
                                      vm.settings.aiModel,
                                    ),
                                    tone: vm.aiLoading
                                        ? FpStatusTone.ok
                                        : (vm
                                                      .connectionResult(
                                                        ConnectionServiceKind
                                                            .ai,
                                                      )
                                                      ?.ok ==
                                                  false ||
                                              vm.aiErrorMessage != null)
                                        ? FpStatusTone.warning
                                        : vm
                                                  .connectionResult(
                                                    ConnectionServiceKind.ai,
                                                  )
                                                  ?.ok ==
                                              true
                                        ? FpStatusTone.ok
                                        : FpStatusTone.neutral,
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              MenuAnchor(
                                menuChildren: <Widget>[
                                  MenuItemButton(
                                    key: const Key('menu_import_files'),
                                    leadingIcon: const Icon(
                                      Icons.photo_library_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () =>
                                        unawaited(_handleImportFiles()),
                                    child: Text(l10n.actionImportFiles),
                                  ),
                                  MenuItemButton(
                                    key: const Key('menu_import_folder'),
                                    leadingIcon: const Icon(
                                      Icons.create_new_folder_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () =>
                                        unawaited(_handleImportFolder()),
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
                                            ),
                                          )
                                        : null,
                                    child: Text(l10n.actionImportPhotos),
                                  );
                                },
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                key: const Key('btn_text_post'),
                                onPressed: vm.createTextPost,
                                style: compactButtons
                                    ? OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      )
                                    : null,
                                child: Text(l10n.actionTextPost),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                key: const Key('btn_quick_canvas'),
                                tooltip: l10n.tooltipToggleCanvas,
                                isSelected: isDynamic,
                                onPressed: vm.toggleCanvasMode,
                                icon: Icon(
                                  isDynamic
                                      ? Icons.palette_rounded
                                      : Icons.contrast_rounded,
                                ),
                              ),
                              IconButton(
                                key: const Key('btn_shortcuts'),
                                tooltip: l10n.tooltipShortcuts,
                                onPressed: () =>
                                    unawaited(_openShortcutsDialog()),
                                icon: const Icon(Icons.help_outline_rounded),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),

                if (vm.isImporting)
                  DecoratedBox(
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
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            l10n.importProgressLabel(
                              vm.importDone,
                              vm.importTotal,
                            ),
                            style: textTheme.labelMedium?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: AppRadii.pillBorder,
                              child: LinearProgressIndicator(
                                minHeight: 6,
                                value: vm.importTotal > 0
                                    ? (vm.importDone / vm.importTotal).clamp(
                                        0.0,
                                        1.0,
                                      )
                                    : null,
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

                // Main Workspace Body: NavigationRail + Active Section
                Expanded(
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 78,
                        child: NavigationRail(
                          minWidth: 78,
                          labelType: NavigationRailLabelType.all,
                          selectedIndex: vm.section.index,
                          onDestinationSelected: (index) =>
                              vm.setNavigationPage(AppSection.values[index]),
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
                                maxLines: 1,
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
                                maxLines: 1,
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          trailing: Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _RailKeysButton(
                                  label: l10n.navKeys,
                                  tooltip: l10n.tooltipShortcuts,
                                  onPressed: () =>
                                      unawaited(_openShortcutsDialog()),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const VerticalDivider(width: 1, thickness: 1),
                      Expanded(
                        child: FpFadeThroughSwitcher(
                          child: switch (vm.section) {
                            AppSection.studio => PlatformLabView(
                              key: const ValueKey<AppSection>(
                                AppSection.studio,
                              ),
                              viewModel: vm,
                            ),
                            AppSection.history => HistoryPage(
                              key: const ValueKey<AppSection>(
                                AppSection.history,
                              ),
                              viewModel: vm,
                            ),
                            AppSection.settings => SettingsPage(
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

    return Tooltip(
      message: tooltip,
      child: FpSelectableTile(
        key: const Key('nav_keys'),
        onTap: onPressed,
        borderRadius: AppRadii.mdBorder,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
            Text(
              label,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
