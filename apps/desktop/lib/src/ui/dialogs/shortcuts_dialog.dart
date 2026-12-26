import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n_helpers.dart';

Future<void> showShortcutsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (context) => const ShortcutsDialog(),
  );
}

class ShortcutsDialog extends StatefulWidget {
  const ShortcutsDialog({super.key});

  @override
  State<ShortcutsDialog> createState() => _ShortcutsDialogState();
}

class _ShortcutsDialogState extends State<ShortcutsDialog> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _scrollBy(BuildContext context, double delta) {
    if (!_scrollController.hasClients) return false;
    final pos = _scrollController.position;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if (target == pos.pixels) return false;
    final duration = AppMotion.duration(context, AppMotion.fast);
    if (duration == Duration.zero) {
      _scrollController.jumpTo(target);
    } else {
      _scrollController.animateTo(
        target,
        duration: duration,
        curve: AppMotion.standard,
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    final entries = <_ShortcutEntry>[
      _ShortcutEntry(
        description: l10n.shortcutNextPrevGroup,
        keys: <Widget>[
          const FpKbdBadge('j'),
          Text('/', style: textTheme.labelSmall),
          const FpKbdBadge('k'),
          Text(l10n.shortcutOr, style: textTheme.labelSmall),
          const FpKbdBadge('↓'),
          const FpKbdBadge('↑'),
        ],
      ),
      _ShortcutEntry(
        description: l10n.shortcutNextPrevPhoto,
        keys: <Widget>[
          const FpKbdBadge('l'),
          Text('/', style: textTheme.labelSmall),
          const FpKbdBadge('h'),
          Text(l10n.shortcutOr, style: textTheme.labelSmall),
          const FpKbdBadge('→'),
          const FpKbdBadge('←'),
        ],
      ),
      _ShortcutEntry(
        description: l10n.shortcutNavigateBackForward,
        keys: <Widget>[
          const FpKbdBadge('Alt+←'),
          Text('/', style: textTheme.labelSmall),
          const FpKbdBadge('Alt+→'),
        ],
      ),
      _ShortcutEntry(
        description: l10n.shortcutFocusTraverse,
        keys: <Widget>[
          const FpKbdBadge('Tab'),
          Text('/', style: textTheme.labelSmall),
          const FpKbdBadge('Shift+Tab'),
        ],
      ),
      _ShortcutEntry(
        description: l10n.shortcutCycleChannel,
        keys: <Widget>[
          const FpKbdBadge('1–3'),
          Text('/', style: textTheme.labelSmall),
          const FpKbdBadge('['),
          const FpKbdBadge(']'),
          Text(l10n.shortcutOr, style: textTheme.labelSmall),
          const FpKbdBadge('Ctrl+Tab'),
        ],
      ),
      _ShortcutEntry(
        description: l10n.shortcutFocusSearch,
        keys: const <Widget>[FpKbdBadge('/')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutGenerateAi,
        keys: const <Widget>[FpKbdBadge('g')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutPublish,
        keys: const <Widget>[FpKbdBadge('p')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutToggleCanvas,
        keys: const <Widget>[FpKbdBadge('m')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutSetCover,
        keys: const <Widget>[FpKbdBadge('c')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutWatermarkStudio,
        keys: const [FpKbdBadge('w')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutReviewCulls,
        keys: const [FpKbdBadge('r')],
      ),
      _ShortcutEntry(
        description: l10n.videoShortcut,
        keys: const [FpKbdBadge('v')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutToggleHelp,
        keys: const <Widget>[FpKbdBadge('?')],
      ),
      _ShortcutEntry(
        description: l10n.scheduleShortcut,
        keys: const [FpKbdBadge('s')],
      ),
      _ShortcutEntry(
        description: l10n.scheduleMove,
        keys: const [FpKbdBadge('j'), FpKbdBadge('k'), FpKbdBadge('↑↓')],
      ),
      _ShortcutEntry(
        description: l10n.scheduleEnter,
        keys: const [FpKbdBadge('Enter')],
      ),
      _ShortcutEntry(
        description: l10n.scheduleClear,
        keys: const [FpKbdBadge('Esc')],
      ),
      _ShortcutEntry(
        description: l10n.historyShortcutMove,
        keys: const [FpKbdBadge('j'), FpKbdBadge('k'), FpKbdBadge('↑↓←→')],
      ),
      _ShortcutEntry(
        description: l10n.historyShortcutOpen,
        keys: const [FpKbdBadge('Enter')],
      ),
      _ShortcutEntry(
        description: l10n.historyShortcutRefresh,
        keys: const [FpKbdBadge('r')],
      ),
      _ShortcutEntry(
        description: l10n.historyShortcutTab,
        keys: const [FpKbdBadge('1–3')],
      ),
      _ShortcutEntry(
        description: l10n.historyShortcutClose,
        keys: const [FpKbdBadge('Esc')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutEscape,
        keys: const <Widget>[FpKbdBadge('Esc')],
      ),
    ];

    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final maxDialogHeight = (MediaQuery.sizeOf(context).height * 0.85).clamp(
      320.0,
      680.0,
    );

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final isQuestion =
            event.character == '?' ||
            event.logicalKey == LogicalKeyboardKey.question ||
            (event.logicalKey == LogicalKeyboardKey.slash &&
                HardwareKeyboard.instance.isShiftPressed);
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape || isQuestion)) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
            event.logicalKey == LogicalKeyboardKey.keyJ) {
          return _scrollBy(context, 72)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.keyK) {
          return _scrollBy(context, -72)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.pageDown) {
          return _scrollBy(context, 240)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.pageUp) {
          return _scrollBy(context, -240)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        key: const Key('shortcuts_dialog'),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 620,
            maxHeight: maxDialogHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.shortcutsTitle,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.shortcutsSubtitle,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('btn_close_shortcuts'),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: l10n.actionClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      key: const Key('shortcuts_scroll_view'),
                      controller: _scrollController,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final twoColumns =
                              constraints.maxWidth >= 480 && textScale <= 1.35;
                          final itemWidth = twoColumns
                              ? (constraints.maxWidth - 12) / 2
                              : constraints.maxWidth;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: <Widget>[
                              for (final entry in entries)
                                SizedBox(
                                  width: itemWidth,
                                  child: _ShortcutRow(
                                    entry: entry,
                                    stacked: textScale > 1.35,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShortcutEntry {
  const _ShortcutEntry({required this.description, required this.keys});

  final String description;
  final List<Widget> keys;
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.entry, required this.stacked});

  final _ShortcutEntry entry;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final keyWrap = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: entry.keys,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: AppRadii.smBorder,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.description,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  keyWrap,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      entry.description,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: keyWrap),
                ],
              ),
      ),
    );
  }
}
