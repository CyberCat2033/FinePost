import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/material.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.viewModel});

  final StudioViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final entries = viewModel.historyEntries;
        return Align(
          alignment: Alignment.topLeft,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.historyTitle,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FpSurfaceCard(
                    child: ListView.separated(
                      key: const Key('history_list'),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: entries.length,
                      separatorBuilder: (context, _) =>
                          const Divider(height: 1, thickness: 1),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final dateLabel = entry.dateLabel == 'Just now'
                            ? l10n.previewJustNow
                            : entry.dateLabel;
                        final meta = entry.photoCount > 0
                            ? l10n.historyMeta(entry.photoCount, dateLabel)
                            : l10n.historyMetaTextOnly(dateLabel);
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  Text.rich(
                                    TextSpan(
                                      children: <InlineSpan>[
                                        TextSpan(
                                          text: entry.title,
                                          style: textTheme.bodyMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' · $meta',
                                          style: textTheme.bodyMedium?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  FpStatusBadge(
                                    label: formatHistorySummary(l10n, entry),
                                    tone: entry.isWarning
                                        ? FpStatusTone.warning
                                        : FpStatusTone.ok,
                                  ),
                                ],
                              ),
                              if (entry.targetDestinations.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  key: Key('history_destinations_${entry.id}'),
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    for (final dest
                                        in entry.targetDestinations.entries)
                                      Text(
                                        l10n.historyTargetWithDestination(
                                          platformLabel(l10n, dest.key),
                                          dest.value,
                                        ),
                                        style: textTheme.labelSmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              if (entry.errorSummary != null) ...<Widget>[
                                const SizedBox(height: 6),
                                Text(
                                  entry.errorSummary!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: scheme.error,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
