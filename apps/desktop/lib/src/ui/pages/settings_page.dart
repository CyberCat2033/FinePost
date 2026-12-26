import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.viewModel});

  final StudioViewModel viewModel;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _aiUrlController;

  @override
  void initState() {
    super.initState();
    _aiUrlController = TextEditingController(
      text: widget.viewModel.settings.aiBaseUrl,
    );
  }

  @override
  void dispose() {
    _aiUrlController.dispose();
    super.dispose();
  }

  void _syncUrlController(String url) {
    if (_aiUrlController.text != url) {
      _aiUrlController.value = TextEditingValue(
        text: url,
        selection: TextSelection.collapsed(offset: url.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final settings = widget.viewModel.settings;
        _syncUrlController(settings.aiBaseUrl);

        final appearanceCard = FpSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.settingsAppearanceTitle,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.settingsAppearanceDesc,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              FpSegmentedPill<CanvasModePreference>(
                key: const Key('settings_canvas_switcher'),
                expand: true,
                selected: settings.canvasMode,
                onSelected: widget.viewModel.setCanvasMode,
                items: <FpSegmentItem<CanvasModePreference>>[
                  FpSegmentItem<CanvasModePreference>(
                    value: CanvasModePreference.neutral,
                    label: l10n.settingsCanvasNeutral,
                  ),
                  FpSegmentItem<CanvasModePreference>(
                    value: CanvasModePreference.dynamicMaterialYou,
                    label: l10n.settingsCanvasDynamic,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: FpSegmentedPill<AppBrightnessPreference>(
                  key: const Key('settings_brightness_switcher'),
                  selected: settings.brightness == AppBrightnessPreference.light
                      ? AppBrightnessPreference.light
                      : AppBrightnessPreference.dark,
                  onSelected: widget.viewModel.setBrightness,
                  items: <FpSegmentItem<AppBrightnessPreference>>[
                    FpSegmentItem<AppBrightnessPreference>(
                      value: AppBrightnessPreference.dark,
                      label: l10n.settingsBrightnessDark,
                    ),
                    FpSegmentItem<AppBrightnessPreference>(
                      value: AppBrightnessPreference.light,
                      label: l10n.settingsBrightnessLight,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        final aiCard = FpSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.settingsAiTitle,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('settings_ai_url'),
                controller: _aiUrlController,
                decoration: InputDecoration(labelText: l10n.settingsAiUrlLabel),
                onChanged: widget.viewModel.setAiBaseUrl,
              ),
              const SizedBox(height: 10),
              InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.settingsAiModelLabel,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('settings_ai_model'),
                    value:
                        StudioViewModel.availableAiModels.contains(
                          settings.aiModel,
                        )
                        ? settings.aiModel
                        : StudioViewModel.availableAiModels.first,
                    isExpanded: true,
                    isDense: true,
                    onChanged: (value) {
                      if (value != null) widget.viewModel.setAiModel(value);
                    },
                    items: <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'gemma4:e4b',
                        child: Text(
                          l10n.settingsAiModelGemma4b,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'gemma4:e2b',
                        child: Text(
                          l10n.settingsAiModelGemma2b,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'qwen3-vl:4b',
                        child: Text(
                          l10n.settingsAiModelQwen4b,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.settingsAiFootNote,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );

        final platformsCard = FpSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.settingsPlatformsTitle,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              _ConnectionRow(
                label: l10n.settingsPlatformTgRow,
                badgeLabel: l10n.settingsStatusConnected,
                tone: FpStatusTone.ok,
              ),
              const SizedBox(height: 10),
              _ConnectionRow(
                label: l10n.settingsPlatformIgRow,
                badgeLabel: l10n.settingsStatusConnected,
                tone: FpStatusTone.ok,
              ),
              const SizedBox(height: 10),
              _ConnectionRow(
                label: l10n.settingsPlatformPinRow,
                badgeLabel: l10n.settingsStatusTrial,
                tone: FpStatusTone.warning,
              ),
            ],
          ),
        );

        final stagingCard = FpSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.settingsStagingTitle,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              InputDecorator(
                decoration: const InputDecoration(),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<StagingProviderKind>(
                    key: const Key('settings_staging_provider'),
                    value: settings.stagingProvider,
                    isExpanded: true,
                    isDense: true,
                    onChanged: (value) {
                      if (value != null) {
                        widget.viewModel.setStagingProvider(value);
                      }
                    },
                    items: <DropdownMenuItem<StagingProviderKind>>[
                      DropdownMenuItem<StagingProviderKind>(
                        value: StagingProviderKind.cloudflareR2,
                        child: Text(
                          l10n.settingsStagingR2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem<StagingProviderKind>(
                        value: StagingProviderKind.cloudflaredTunnel,
                        child: Text(
                          l10n.settingsStagingTunnel,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.settingsStagingFootNote,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );

        final cards = <Widget>[
          appearanceCard,
          aiCard,
          platformsCard,
          stagingCard,
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 780;
            return Align(
              alignment: Alignment.topLeft,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 22,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: twoColumns
                      ? Column(
                          children: <Widget>[
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Expanded(child: cards[0]),
                                  const SizedBox(width: 16),
                                  Expanded(child: cards[1]),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Expanded(child: cards[2]),
                                  const SizedBox(width: 16),
                                  Expanded(child: cards[3]),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (var i = 0; i < cards.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 16),
                              cards[i],
                            ],
                          ],
                        ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ConnectionRow extends StatelessWidget {
  const _ConnectionRow({
    required this.label,
    required this.badgeLabel,
    required this.tone,
  });

  final String label;
  final String badgeLabel;
  final FpStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
          ),
        ),
        const SizedBox(width: 10),
        FpStatusBadge(label: badgeLabel, tone: tone),
      ],
    );
  }
}
