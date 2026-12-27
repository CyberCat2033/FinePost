import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/material.dart';

import '../state/studio_view_model.dart';
import 'l10n_helpers.dart';

Widget settingsDropdown<T extends Object>(
  String id,
  T? value,
  Map<T, String> labels,
  ValueChanged<T> onChanged, {
  String? label,
}) => InputDecorator(
  decoration: InputDecoration(labelText: label),
  child: DropdownButtonHideUnderline(
    child: DropdownButton<T>(
      key: Key(id),
      value: value,
      isExpanded: true,
      isDense: true,
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
      items: [
        for (final entry in labels.entries)
          DropdownMenuItem<T>(
            value: entry.key,
            child: Text(
              entry.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    ),
  ),
);

class SecretVaultField extends StatefulWidget {
  const SecretVaultField({
    super.key,
    required this.vm,
    required this.id,
    required this.secretKey,
    required this.label,
    this.hasSaved,
    this.firstSaveKey,
  });

  final StudioViewModel vm;
  final String id;
  final String secretKey;
  final bool? hasSaved;
  final String? firstSaveKey;
  final String label;

  @override
  State<SecretVaultField> createState() => _SecretVaultFieldState();
}

class _SecretVaultFieldState extends State<SecretVaultField> {
  final _controller = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  int _revision = 0;

  @override
  void didUpdateWidget(SecretVaultField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.secretKey != widget.secretKey) {
      _revision++;
      _controller.clear();
      _obscure = true;
      _busy = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _update({bool clear = false}) async {
    if (_busy || (!clear && _controller.text.trim().isEmpty)) return;
    setState(() {
      _busy = true;
      _obscure = true;
    });
    final revision = _revision;
    final ok = clear
        ? await widget.vm.clearSecret(widget.secretKey)
        : await widget.vm.saveSecret(
            widget.firstSaveKey ?? widget.secretKey,
            _controller.text,
          );
    if (!mounted || revision != _revision) return;
    if (ok) _controller.clear();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final saved = widget.hasSaved ?? widget.vm.hasSecret(widget.secretKey);
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Discard the previous field's undo history as well as its text.
        KeyedSubtree(
          key: ValueKey(widget.secretKey),
          child: TextField(
            key: Key(widget.id),
            controller: _controller,
            enabled: !_busy,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            onSubmitted: (_) => _update(),
            decoration: InputDecoration(
              labelText: widget.label,
              hintText: saved ? l.settingsSecretPlaceholderSaved : null,
              suffixIcon: IconButton(
                tooltip: _obscure ? l.actionShowSecret : l.actionHideSecret,
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: _busy
                    ? null
                    : () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FpStatusBadge(
              label: saved ? l.settingsSecretSaved : l.settingsSecretNotSet,
              tone: saved ? FpStatusTone.ok : FpStatusTone.neutral,
            ),
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (context, value, _) => FilledButton.tonal(
                key: Key('btn_save_${widget.id}'),
                onPressed: _busy || value.text.trim().isEmpty ? null : _update,
                child: Text(l.actionSave),
              ),
            ),
            if (saved)
              TextButton(
                key: Key('btn_clear_${widget.id}'),
                onPressed: _busy ? null : () => _update(clear: true),
                child: Text(l.actionClear),
              ),
          ],
        ),
      ],
    );
  }
}
