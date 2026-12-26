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

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key});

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
        description: l10n.shortcutCycleChannel,
        keys: const <Widget>[FpKbdBadge('Tab')],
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
        description: l10n.shortcutToggleHelp,
        keys: const <Widget>[FpKbdBadge('?')],
      ),
      _ShortcutEntry(
        description: l10n.shortcutEscape,
        keys: const <Widget>[FpKbdBadge('Esc')],
      ),
    ];

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final isQuestion =
            event.character == '?' ||
            event.logicalKey == LogicalKeyboardKey.question ||
            (event.logicalKey == LogicalKeyboardKey.slash &&
                HardwareKeyboard.instance.isShiftPressed);
        if (event.logicalKey == LogicalKeyboardKey.escape || isQuestion) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        key: const Key('shortcuts_dialog'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 540),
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
                          Text(
                            l10n.shortcutsTitle,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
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
                  child: SingleChildScrollView(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final twoColumns = constraints.maxWidth >= 460;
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
                                child: _ShortcutRow(entry: entry),
                              ),
                          ],
                        );
                      },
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
  const _ShortcutRow({required this.entry});

  final _ShortcutEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: AppRadii.smBorder,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                entry.description,
                style: textTheme.bodySmall?.copyWith(color: scheme.onSurface),
              ),
            ),
            const SizedBox(width: 8),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: entry.keys,
            ),
          ],
        ),
      ),
    );
  }
}
