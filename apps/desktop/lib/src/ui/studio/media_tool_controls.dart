import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';

String watermarkModeLabel(BuildContext context, WatermarkMode mode) =>
    switch (mode) {
      WatermarkMode.off => context.l10n.previewOffBadge,
      WatermarkMode.text => context.l10n.groupTextShort,
      WatermarkMode.png => context.l10n.watermarkPng,
    };

class CullingThresholds extends StatelessWidget {
  const CullingThresholds({super.key, required this.viewModel});
  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final settings = viewModel.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ToolSlider(
          id: 'blur',
          label: l.blurThreshold,
          value: settings.cullBlurThreshold,
          onChanged: (v) => viewModel.updateCullingThresholds(blurThreshold: v),
        ),
        _ToolSlider(
          id: 'burst',
          label: l.burstThreshold,
          max: 64,
          value: settings.cullBurstHammingThreshold.toDouble(),
          onChanged: (v) => viewModel.updateCullingThresholds(
            burstHammingThreshold: v.round(),
          ),
        ),
        Text(
          l.thresholdHelp,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ToolSlider extends StatelessWidget {
  const _ToolSlider({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.percent = false,
  });
  final String id;
  final String label;
  final double min, max, value;
  final bool percent;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final factor = percent ? 100.0 : 1.0;
    final current = (value * factor).clamp(min, max);
    String display(double v) => '${v.round()}${percent ? '%' : ''}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: context.textTheme.labelLarge)),
            Text(
              display(current),
              style: context.textTheme.labelLarge?.copyWith(
                color: context.colorScheme.primary,
              ),
            ),
          ],
        ),
        Semantics(
          label: label,
          child: Slider(
            key: Key('media_slider_$id'),
            value: current,
            min: min,
            max: max,
            divisions: (max - min).round(),
            semanticFormatterCallback: display,
            onChanged: (v) => onChanged(v / factor),
          ),
        ),
      ],
    );
  }
}

class WatermarkControls extends StatefulWidget {
  const WatermarkControls({
    super.key,
    required this.config,
    required this.onChanged,
  });
  final WatermarkConfig config;
  final ValueChanged<WatermarkConfig> onChanged;

  @override
  State<WatermarkControls> createState() => _WatermarkControlsState();
}

class _WatermarkControlsState extends State<WatermarkControls> {
  late final _text = TextEditingController(text: widget.config.text);

  @override
  void didUpdateWidget(WatermarkControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_text.text != widget.config.text) {
      _text.text = widget.config.text;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(BuildContext context) async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: context.l10n.watermarkPng,
            extensions: const ['png'],
            uniformTypeIdentifiers: const ['public.png'],
          ),
        ],
      );
      if (!context.mounted || file == null) return;
      if (path.extension(file.path).toLowerCase() != '.png') {
        throw const FormatException();
      }
      widget.onChanged(widget.config.copyWith(logoPath: file.path));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.watermarkMissingLogo)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final mark = widget.config;
    final onChanged = widget.onChanged;
    final missing =
        mark.mode == WatermarkMode.png &&
        mark.logoPath != null &&
        !File(mark.logoPath!).existsSync();
    final error = switch (mark.validate()) {
      null => missing ? l.watermarkMissingLogo : null,
      'text' => l.watermarkNeedText,
      'logoPath' => l.watermarkNeedLogo,
      _ => l.invalidWatermark,
    };
    final anchorNames = [
      l.anchorTopLeft,
      l.anchorTopCenter,
      l.anchorTopRight,
      l.anchorCenterLeft,
      l.anchorCenter,
      l.anchorCenterRight,
      l.anchorBottomLeft,
      l.anchorBottomCenter,
      l.anchorBottomRight,
    ];
    final grid = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var row = 0; row < 3; row++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final anchor in WatermarkAnchor.values.skip(row * 3).take(3))
                IconButton.filledTonal(
                  key: Key('anchor_${anchor.name}'),
                  tooltip: anchorNames[anchor.index],
                  isSelected: mark.anchor == anchor,
                  onPressed: () => onChanged(mark.copyWith(anchor: anchor)),
                  selectedIcon: const Icon(Icons.check_circle_rounded),
                  icon: const Icon(Icons.circle_outlined, size: 15),
                ),
            ],
          ),
      ],
    );
    final sliders = Column(
      children: [
        _ToolSlider(
          id: 'opacity',
          label: l.watermarkOpacity,
          value: mark.opacity,
          percent: true,
          min: 5,
          onChanged: (v) => onChanged(mark.copyWith(opacity: v)),
        ),
        _ToolSlider(
          id: 'scale',
          label: l.watermarkScale,
          value: mark.scale,
          percent: true,
          min: 4,
          max: 60,
          onChanged: (v) => onChanged(mark.copyWith(scale: v)),
        ),
        _ToolSlider(
          id: 'margin',
          label: l.watermarkMargin,
          value: mark.marginRatio,
          percent: true,
          max: 20,
          onChanged: (v) => onChanged(mark.copyWith(marginRatio: v)),
        ),
      ],
    );
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FpSegmentedPill<WatermarkMode>(
          key: const Key('watermark_mode'),
          semanticLabel: l.watermarkLabel,
          compact: true,
          expand: true,
          selected: mark.mode,
          onSelected: (mode) => onChanged(mark.copyWith(mode: mode)),
          items: [
            for (final mode in WatermarkMode.values)
              FpSegmentItem(
                value: mode,
                label: watermarkModeLabel(context, mode),
              ),
          ],
        ),
        if (mark.mode == WatermarkMode.text)
          TextField(
            key: const Key('watermark_text'),
            controller: _text,
            decoration: InputDecoration(labelText: l.watermarkText),
            onChanged: (value) => onChanged(mark.copyWith(text: value)),
          ),
        if (mark.mode == WatermarkMode.png)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pick(context),
                icon: const Icon(Icons.image_outlined),
                label: Text(l.choosePng),
              ),
              if (mark.logoPath case final file?) ...[
                if (!missing)
                  Image.file(
                    File(file),
                    height: 36,
                    cacheHeight: 72,
                    errorBuilder: (context, _, _) => Text(
                      l.watermarkMissingLogo,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.colorScheme.error,
                      ),
                    ),
                  ),
                Text(path.basename(file), overflow: TextOverflow.ellipsis),
                IconButton(
                  tooltip: l.actionClear,
                  icon: const Icon(Icons.clear),
                  onPressed: () => onChanged(mark.copyWith(logoPath: null)),
                ),
              ],
            ],
          ),
        if (error != null)
          Text(
            error,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.error,
            ),
          ),
        if (mark.isEnabled) ...[
          Text(
            '${l.watermarkAnchor} · ${anchorNames[mark.anchor.index]}',
            style: context.textTheme.labelLarge,
          ),
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth < 370 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20
                ? Column(spacing: 12, children: [grid, sliders])
                : Row(
                    spacing: 16,
                    children: [
                      grid,
                      Expanded(child: sliders),
                    ],
                  ),
          ),
        ],
        SwitchListTile(
          key: const Key('watermark_originals'),
          contentPadding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: AppRadii.smBorder),
          title: Text(l.watermarkOriginals),
          subtitle: Text(l.watermarkOriginalsHelp),
          value: mark.applyToTelegramOriginals,
          onChanged: (value) =>
              onChanged(mark.copyWith(applyToTelegramOriginals: value)),
        ),
      ],
    );
  }
}
