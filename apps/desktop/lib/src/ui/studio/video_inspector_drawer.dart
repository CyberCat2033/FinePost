import 'dart:async';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/studio_view_model.dart';
import '../l10n_helpers.dart';
import 'media_thumbnail_image.dart';
import 'media_tools_drawer.dart';

Future<void> showVideoInspector(BuildContext editor, StudioViewModel vm) =>
    showStudioDrawer(editor, VideoInspectorDrawer(viewModel: vm));

class VideoInspectorDrawer extends StatefulWidget {
  const VideoInspectorDrawer({super.key, required this.viewModel});
  final StudioViewModel viewModel;

  @override
  State<VideoInspectorDrawer> createState() => _VideoInspectorDrawerState();
}

class _VideoInspectorDrawerState extends State<VideoInspectorDrawer> {
  StudioViewModel get vm => widget.viewModel;
  String? _boundMediaId;
  int position = 0;
  Timer? debounce;
  CancelToken? previewToken;
  Uint8List? preview;

  @override
  void initState() {
    super.initState();
    _bindActiveVideo();
    vm.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(VideoInspectorDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel == vm) return;
    oldWidget.viewModel.removeListener(_onChanged);
    _boundMediaId = null;
    _bindActiveVideo();
    vm.addListener(_onChanged);
  }

  void _onChanged() => setState(_bindActiveVideo);

  void _bindActiveVideo() {
    final item = vm.activeVideo;
    final metadata = item?.video;
    if (item?.id != _boundMediaId || metadata == null) {
      _cancelPreview();
      _boundMediaId = item?.id;
      position = metadata?.coverTimestampMs ?? 0;
    }
    position = position.clamp(0, metadata?.durationMs ?? 0);
  }

  bool _isCurrent(MediaItem item) =>
      mounted && _boundMediaId == item.id && vm.activeVideo?.id == item.id;

  void _cancelPreview() {
    debounce?.cancel();
    debounce = null;
    previewToken?.cancel();
    previewToken = null;
    preview = null;
  }

  @override
  void dispose() {
    vm.removeListener(_onChanged);
    _cancelPreview();
    super.dispose();
  }

  void seek(MediaItem item, int next) {
    if (!_isCurrent(item)) return;
    final metadata = item.video!;
    setState(() {
      _cancelPreview();
      position = next.clamp(0, metadata.durationMs);
    });
    if (position == metadata.coverTimestampMs) return;
    // Show the nearest AI frame immediately, then decode the exact position
    // once the user pauses. Only Apply changes the stored cover.
    debounce = Timer(const Duration(milliseconds: 180), () async {
      if (!_isCurrent(item)) return;
      final token = previewToken = CancelToken();
      final bytes = await vm.previewVideoFrame(item, position, token);
      if (_isCurrent(item) && !token.isCancelled && bytes != null) {
        setState(() => preview = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          includeRepeats: false,
        ): () =>
            Navigator.pop(context),
      },
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: AppRadii.mdBorder,
        color: context.colorScheme.surfaceContainerLow,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.videoInspector,
                      style: context.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    autofocus: true,
                    tooltip: l.actionClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _content(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final l = context.l10n;
    final item = vm.activeVideo;
    if (item == null || item.video == null) {
      return Text(l.videoNoMetadata);
    }

    final busy = vm.videoBusy(item.id) || vm.isPublishingActiveGroup;

    return Column(
      key: ValueKey(item.id),
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.fileName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.labelLarge,
        ),

        _frameControls(item, busy),
        _exportControls(busy),
      ],
    );
  }

  Widget _frameControls(MediaItem item, bool busy) {
    final l = context.l10n;
    final video = item.video!;
    final frames = video.keyframePaths;
    final duration = video.durationMs;
    final poster =
        frames.isEmpty || position == video.coverTimestampMs || duration == 0
        ? item
        : item.copyWith(
            thumbnailPath:
                frames[(position * frames.length ~/ duration).clamp(
                  0,
                  frames.length - 1,
                )],
          );
    final fallback = MediaThumbnailImage(media: poster, fit: BoxFit.contain);

    return FpSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            children: [
              Text(l.videoCover, style: context.textTheme.titleSmall),
              Text(
                '${videoTime(position, padded: true)} / ${videoTime(duration, padded: true)}',
                style: context.textTheme.labelLarge,
              ),
            ],
          ),
          ClipRRect(
            borderRadius: AppRadii.mdBorder,
            child: ColoredBox(
              color: context.colorScheme.surfaceContainerHighest,
              child: SizedBox(
                height: 175,
                child: preview == null || position == video.coverTimestampMs
                    ? fallback
                    : Image.memory(
                        preview!,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => fallback,
                      ),
              ),
            ),
          ),
          Semantics(
            label: l.videoCover,
            child: Slider(
              key: const Key('video_scrubber'),
              max: duration.toDouble(),
              value: position.toDouble(),
              semanticFormatterCallback: (v) =>
                  videoTime(v.round(), padded: true),
              onChanged: busy || duration == 0
                  ? null
                  : (v) => seek(item, v.round()),
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final delta in [-1000, 1000])
                OutlinedButton(
                  key: Key(delta < 0 ? 'video_back' : 'video_forward'),
                  onPressed:
                      busy || (delta < 0 ? position == 0 : position == duration)
                      ? null
                      : () => seek(item, position + delta),
                  child: Text(delta < 0 ? l.videoStepBack : l.videoStepForward),
                ),
              FilledButton(
                key: const Key('video_apply_cover'),
                onPressed: busy
                    ? null
                    : () {
                        if (!_isCurrent(item)) return;
                        _cancelPreview();
                        unawaited(vm.setVideoCoverTimestamp(item.id, position));
                      },
                child: Text(l.videoApplyCover),
              ),
            ],
          ),
          if (vm.videoBusy(item.id)) const FpLinearProgress(),

          _keyframes(item, busy),
        ],
      ),
    );
  }

  Widget _keyframes(MediaItem item, bool busy) {
    final l = context.l10n;
    final frames = item.video!.keyframePaths;
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text(l.videoKeyframes, style: context.textTheme.titleSmall),
        Text(l.videoFrameNote, style: context.textTheme.bodySmall),
        if (frames.isEmpty)
          Text(l.videoNoFrames)
        else
          Row(
            spacing: 5,
            children: [
              for (final (index, path) in frames.indexed)
                Expanded(
                  child: ClipRRect(
                    key: Key('video_frame_$index'),
                    borderRadius: AppRadii.smBorder,
                    child: SizedBox(
                      height: 74,
                      child: MediaThumbnailImage(
                        media: item.copyWith(thumbnailPath: path),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        OutlinedButton.icon(
          key: const Key('video_refresh_frames'),
          onPressed: busy
              ? null
              : () {
                  if (!_isCurrent(item)) return;
                  unawaited(vm.refreshVideoKeyframes(item.id));
                },
          icon: const Icon(Icons.refresh),
          label: Text(l.videoExtract),
        ),
      ],
    );
  }

  Widget _exportControls(bool busy) {
    final l = context.l10n;
    final config = vm.settings.videoExport;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('video_safe_zone'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.videoGuide),
          subtitle: Text(l.videoGuideHint),
          value: vm.showReelsSafeZoneOverlay,
          onChanged: (_) => vm.toggleReelsSafeZoneOverlay(),
        ),
        const Divider(height: 1),
        Text(l.videoProfile, style: context.textTheme.titleSmall),
        Wrap(
          children: [
            FpStatusBadge(
              icon: Icons.memory,
              label: config.enableHardwareEncoding
                  ? l.videoHardware
                  : l.videoCpu,
            ),
          ],
        ),
        Text(l.videoHardwareWarning, style: context.textTheme.bodySmall),
        SwitchListTile(
          key: const Key('video_transcode'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.videoAuto),
          value: config.autoTranscodeTelegramOver50Mb,
          onChanged: (value) => vm.updateVideoExportSettings(
            config.copyWith(autoTranscodeTelegramOver50Mb: value),
          ),
        ),
        SwitchListTile(
          key: const Key('video_strip_metadata'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.videoStrip),
          value: vm.activeGroup.stripGps,
          onChanged: busy ? null : vm.setStripGps,
        ),
      ],
    );
  }
}
