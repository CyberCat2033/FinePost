import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n_helpers.dart';
import '../studio/media_thumbnail_image.dart';

MediaItem historyPhoto(PublishedMediaSnapshot frame) => MediaItem(
  id: frame.mediaId,
  kind: frame.kind,
  fileName: frame.fileName,
  sourcePath: '',
  thumbnailPath: frame.previewPath,
  artAssetPath: frame.artAssetPath,
);

class HistoryLightboxDialog extends StatefulWidget {
  const HistoryLightboxDialog({
    super.key,
    required this.frames,
    required this.index,
  });
  final List<PublishedMediaSnapshot> frames;
  final int index;
  @override
  State<HistoryLightboxDialog> createState() => _HistoryLightboxDialogState();
}

class _HistoryLightboxDialogState extends State<HistoryLightboxDialog> {
  late int index = widget.index;
  void _step(int delta) =>
      setState(() => index = (index + delta) % widget.frames.length);
  @override
  Widget build(BuildContext context) {
    final frame = widget.frames[index];
    final l = context.l10n;
    final count = widget.frames.length;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyUpEvent) return KeyEventResult.ignored;
          final keyboard = HardwareKeyboard.instance;
          if ((event.logicalKey == LogicalKeyboardKey.arrowLeft ||
                  event.logicalKey == LogicalKeyboardKey.arrowRight) &&
              (keyboard.isAltPressed ||
                  keyboard.isControlPressed ||
                  keyboard.isMetaPressed)) {
            return KeyEventResult.ignored;
          }
          switch (event.logicalKey) {
            case LogicalKeyboardKey.arrowRight:
              _step(1);
            case LogicalKeyboardKey.arrowLeft:
              _step(-1);
            case LogicalKeyboardKey.escape:
              Navigator.pop(context);
            default:
              return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      frame.fileName,
                      style: context.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (frame.width > 0 && frame.height > 0)
                    Flexible(
                      child: Text(
                        '${frame.width} × ${frame.height}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  IconButton(
                    tooltip: l.actionClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: SizedBox.expand(
                  child: MediaThumbnailImage(
                    key: ValueKey(index),
                    media: historyPhoto(frame),
                    fit: BoxFit.contain,
                    cacheWidth: 480,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: l.previewPrevPhoto,
                    onPressed: count > 1 ? () => _step(-1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(l.previewPhotoIndex(index + 1, count)),
                  ),
                  IconButton(
                    tooltip: l.previewNextPhoto,
                    onPressed: count > 1 ? () => _step(1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
