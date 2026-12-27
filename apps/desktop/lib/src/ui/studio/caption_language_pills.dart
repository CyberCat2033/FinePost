import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import '../settings_fields.dart';

Future<void> showCaptionLanguages(
  BuildContext context,
  StudioViewModel vm, {
  PlatformKind? platform,
  bool defaults = false,
}) async {
  final duration = AppMotion.duration(context, AppMotion.medium);
  await showDialog<void>(
    context: context,
    animationStyle: AnimationStyle(
      duration: duration,
      reverseDuration: duration,
      curve: AppMotion.standard,
    ),
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(
        platform == null
            ? context.l10n.captionLanguages
            : platformLabel(context.l10n, platform),
      ),
      content: SizedBox(
        width: 440,
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) => Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.captionHelp,
                style: context.textTheme.bodyMedium,
              ),
              if (platform == null)
                CaptionLanguagePills(viewModel: vm, defaults: defaults)
              else
                _LanguageChoices(
                  viewModel: vm,
                  platform: platform,
                  defaults: defaults,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.actionClose),
        ),
      ],
    ),
  );
}

class CaptionLanguageSelector extends StatelessWidget {
  const CaptionLanguageSelector({
    super.key,
    required this.viewModel,
    this.defaults = false,
  });
  final StudioViewModel viewModel;
  final bool defaults;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final l = context.l10n;
    final languages = {
      for (final p in PlatformKind.values)
        if (defaults ||
            PlatformRules.isPlatformEligible(
              p,
              hasMedia: vm.activeGroup.mediaIds.isNotEmpty,
            ))
          p: defaults
              ? vm.defaultLanguageFor(p)
              : vm.effectiveLanguageFor(vm.activeGroup, p),
    };
    final common = languages.values
        .map((c) => c.storageKey)
        .toSet()
        .singleOrNull;
    final labels = {
      'en': l.settingsLanguageEn,
      'ru': l.settingsLanguageRu,
      'en+ru': l.captionBoth,
      'perPlatform': l.captionPerPlatform,
    };
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        settingsDropdown<String>(
          'caption_common_language',
          labels.containsKey(common) ? common : 'perPlatform',
          labels,
          (choice) {
            if (choice == 'perPlatform') {
              showCaptionLanguages(context, vm, defaults: defaults);
              return;
            }
            for (final entry in languages.entries) {
              final next = entry.value.copyWith(
                primaryLanguage: choice == 'ru' ? 'ru' : 'en',
                secondaryLanguage: choice == 'en+ru' ? 'ru' : null,
              );
              if (defaults) {
                vm.setDefaultCaptionLanguage(entry.key, next);
              } else {
                vm.setCaptionLanguage(entry.key, next);
              }
            }
          },
          label: defaults ? l.captionNewPosts : l.captionThisPost,
        ),
        CaptionLanguagePills(viewModel: vm, defaults: defaults),
      ],
    );
  }
}

class CaptionLanguagePills extends StatelessWidget {
  const CaptionLanguagePills({
    super.key,
    required this.viewModel,
    this.defaults = false,
  });
  final StudioViewModel viewModel;
  final bool defaults;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final group = vm.activeGroup;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in PlatformKind.values)
          if (defaults ||
              PlatformRules.isPlatformEligible(
                p,
                hasMedia: group.mediaIds.isNotEmpty,
              ))
            Builder(
              builder: (context) {
                final lang = defaults
                    ? vm.defaultLanguageFor(p)
                    : vm.effectiveLanguageFor(group, p);
                final saved = defaults
                    ? <String>[]
                    : _saved(group.drafts[p], lang);
                final name = platformLabel(context.l10n, p);
                return Tooltip(
                  message: [
                    name,
                    lang.displayTag,
                    if (saved.isNotEmpty)
                      '${context.l10n.captionSaved} · ${saved.join(', ')}',
                  ].join(' · '),
                  child: OutlinedButton(
                    key: Key('language_${p.name}'),
                    clipBehavior: Clip.antiAlias,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => showCaptionLanguages(
                      context,
                      vm,
                      platform: p,
                      defaults: defaults,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Icon(platformIcon(p), size: 15),
                        Flexible(
                          child: Text(
                            '$name · ${lang.displayTag}',
                            style: context.textTheme.labelMedium,
                          ),
                        ),
                        if (saved.isNotEmpty)
                          Icon(
                            Icons.bookmarks_outlined,
                            size: 14,
                            semanticLabel: context.l10n.captionSaved,
                          ),
                        const Icon(Icons.arrow_drop_down, size: 16),
                      ],
                    ),
                  ),
                );
              },
            ),
      ],
    );
  }
}

List<String> _saved(PlatformDraft? draft, PlatformLanguageConfig current) => [
  if (draft != null)
    for (final entry in draft.languageVariants.entries)
      if (entry.key != current.storageKey &&
          (entry.value.caption.isNotEmpty ||
              entry.value.hashtags.isNotEmpty ||
              (entry.value.title?.isNotEmpty ?? false)))
        entry.key.toUpperCase(),
];

class _LanguageChoices extends StatelessWidget {
  const _LanguageChoices({
    required this.viewModel,
    required this.platform,
    required this.defaults,
  });
  final StudioViewModel viewModel;
  final PlatformKind platform;
  final bool defaults;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = viewModel;
    final draft = vm.activeGroup.drafts[platform];
    final current = defaults
        ? vm.defaultLanguageFor(platform)
        : vm.effectiveLanguageFor(vm.activeGroup, platform);
    final saved = _saved(draft, current);
    void select(PlatformLanguageConfig next) {
      if (defaults) {
        vm.setDefaultCaptionLanguage(platform, next);
      } else {
        vm.setCaptionLanguage(platform, next);
      }
    }

    Widget choices(bool primary) {
      final selected = primary
          ? current.primaryLanguage
          : current.secondaryLanguage;
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final code in <String?>[
            if (!primary) null,
            for (final lang in defaultCaptionLanguages) lang.code,
          ])
            ChoiceChip(
              key: Key(
                'lang_${primary ? 'primary' : 'secondary'}_${code ?? 'none'}',
              ),
              clipBehavior: Clip.antiAlias,
              label: Text(code?.toUpperCase() ?? l.captionNone),
              selected: selected == code,
              onSelected: !primary && code == current.primaryLanguage
                  ? null
                  : (_) => select(
                      primary
                          ? current.copyWith(primaryLanguage: code)
                          : current.copyWith(secondaryLanguage: code),
                    ),
            ),
        ],
      );
    }

    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!defaults)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.useSettingsDefault),
            value: draft?.languageConfig == null,
            onChanged: (inherit) =>
                vm.setCaptionLanguage(platform, inherit ? null : current),
          ),
        Text(l.captionPrimary, style: context.textTheme.titleSmall),
        choices(true),
        Text(l.captionSecondary, style: context.textTheme.titleSmall),
        choices(false),
        if (!defaults && saved.isNotEmpty) ...[
          Text(l.captionSaved, style: context.textTheme.titleSmall),
          Wrap(
            spacing: 6,
            children: [
              for (final tag in saved)
                ActionChip(
                  label: Text(tag),
                  onPressed: () {
                    final codes = tag.split('+');
                    select(
                      current.copyWith(
                        primaryLanguage: codes.first,
                        secondaryLanguage: codes.elementAtOrNull(1),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
