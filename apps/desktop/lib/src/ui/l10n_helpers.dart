import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../state/studio_view_model.dart';

extension FpL10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}

Color seedColorForGroup(PostGroup group) {
  return FpPaletteSeeds.resolve(group.paletteSeed);
}

String formatExifSummary(ExifSummary exif) {
  final parts = <String>[];
  final camera = exif.cameraModel?.trim();
  if (camera != null && camera.isNotEmpty) {
    parts.add(camera);
  }
  final focal = exif.focalLengthMm;
  if (focal != null && focal > 0) {
    final focalText = focal == focal.roundToDouble()
        ? '${focal.round()}mm'
        : '${focal.toStringAsFixed(1)}mm';
    parts.add(focalText);
  }
  final aperture = exif.aperture;
  if (aperture != null && aperture > 0) {
    final apText = aperture == aperture.roundToDouble()
        ? 'f/${aperture.round()}'
        : 'f/${aperture.toStringAsFixed(1)}';
    parts.add(apText);
  }
  final iso = exif.iso;
  if (iso != null && iso > 0) {
    parts.add('ISO $iso');
  }
  return parts.join(' · ');
}

extension RoutingAccountLabel on PlatformAccount {
  String get routingLabel => handle.isNotEmpty ? handle : displayName;
}

String platformLabel(AppLocalizations l10n, PlatformKind platform) {
  return switch (platform) {
    PlatformKind.telegram => l10n.platformTelegram,
    PlatformKind.instagram => l10n.platformInstagram,
    PlatformKind.pinterest => l10n.platformPinterest,
  };
}

IconData platformIcon(PlatformKind platform) {
  return switch (platform) {
    PlatformKind.telegram => Icons.send_rounded,
    PlatformKind.instagram => Icons.photo_camera_outlined,
    PlatformKind.pinterest => Icons.push_pin_outlined,
  };
}

String cropModeLabel(AppLocalizations l10n, InstagramCropMode mode) {
  return switch (mode) {
    InstagramCropMode.original => l10n.cropOriginal,
    InstagramCropMode.crop4x5 => l10n.crop4x5,
    InstagramCropMode.crop1x1 => l10n.crop1x1,
    InstagramCropMode.fitWhite => l10n.cropFitWhite,
    InstagramCropMode.fitBlur => l10n.cropFitBlur,
  };
}

String stylePresetLabel(AppLocalizations l10n, CaptionStylePreset preset) {
  return switch (preset) {
    CaptionStylePreset.editorial => l10n.styleEditorial,
    CaptionStylePreset.minimal => l10n.styleMinimal,
    CaptionStylePreset.storytelling => l10n.styleStorytelling,
    CaptionStylePreset.photojournalism => l10n.stylePhotojournalism,
    CaptionStylePreset.custom => l10n.styleCustom,
  };
}

(String, FpStatusTone) groupStatusPresentation(
  AppLocalizations l10n,
  GroupStatusKind status,
) {
  return switch (status) {
    GroupStatusKind.ready => (l10n.statusReady, FpStatusTone.ok),
    GroupStatusKind.published => (l10n.statusPublished, FpStatusTone.ok),
    GroupStatusKind.sending => (l10n.statusSending, FpStatusTone.neutral),
    GroupStatusKind.failed => (l10n.statusFailed, FpStatusTone.error),
    GroupStatusKind.reviewDuplicate => (
      l10n.statusReviewDuplicate,
      FpStatusTone.warning,
    ),
    GroupStatusKind.noTargets => (l10n.statusNoTargets, FpStatusTone.neutral),
  };
}

String formatGroupTime(AppLocalizations l10n, PostGroup group) {
  final captured = group.capturedAt?.toLocal();
  if (captured == null) {
    return group.mediaIds.isEmpty
        ? l10n.previewTextOnlyTag
        : l10n.previewJustNow;
  }
  final date = DateFormat('MMM dd', l10n.localeName).format(captured);
  final time = DateFormat('HH:mm', l10n.localeName).format(captured);
  return '$date · $time';
}

String formatFileSizeMb(AppLocalizations l10n, int bytes) {
  final mb = bytes / (1024 * 1024);
  return l10n.fileSizeMb(mb.toStringAsFixed(1));
}

String videoTime(int milliseconds, {bool padded = false}) {
  final duration = Duration(milliseconds: milliseconds);
  final minutes = duration.inMinutes.toString().padLeft(padded ? 2 : 1, '0');
  return '$minutes:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
}

String historyMediaLabel(
  AppLocalizations l,
  PublishRun run,
  PublishedPostSnapshot? snapshot,
) {
  final video = snapshot?.media
      .where((m) => m.kind == MediaKind.video)
      .firstOrNull;
  if (video != null) return l.videoDuration(videoTime(video.durationMs ?? 0));
  return run.photoCount == 0 ? l.historyText : l.historyPhotos(run.photoCount);
}

String videoIssueMessage(
  AppLocalizations l,
  PlatformKind platform,
  VideoIssue issue,
) => switch (issue) {
  VideoIssue.telegramOver50MiB => l.videoSizeHelp,
  VideoIssue.singleVideoRequired => l.videoSingle,
  VideoIssue.unsupportedReelFormat => l.videoReelFormat,
  VideoIssue.missingMetadata => l.videoNoMetadata,
  VideoIssue.tooShort =>
    platform == PlatformKind.instagram ? l.videoTooShortIg : l.videoTooShortPin,
  VideoIssue.tooLong => l.videoTooLong,
  VideoIssue.missingPoster => l.videoMissingPoster,
};

String? _instagramError(AppLocalizations l, String? code) => switch (code) {
  'ig_token_required' => l.igTokenRequired,
  'ig_account_id_required' => l.igAccountIdRequired,
  'ig_account_mismatch' => l.igAccountMismatch,
  'ig_token_revoked' => l.historyIgTokenRevoked,
  'ig_permission_denied' => l.igPermissionDenied,
  'ig_account_not_accessible' => l.igAccountNotAccessible,
  'ig_rate_limited' => l.igRateLimited,
  _ => null,
};

String aiConnectionMessage(AppLocalizations l, ConnectionCheckResult result) {
  if (result.ok) {
    return l.aiModelsAvailable(result.discoveredModels.toSet().length);
  }
  final status = int.tryParse(result.metadata['statusCode'] ?? '');
  final retry = int.tryParse(result.metadata['retryAfterSeconds'] ?? '');
  return switch (result.metadata['errorCode']) {
    'rateLimited' => retry == null ? l.aiRateLimited : l.aiRetryAfter(retry),
    'insufficientCredits' => l.aiCredits,
    'unauthorized' => l.aiUnauthorized,
    'invalidResponse' => l.aiBadResponse,
    'tls' => l.aiTlsFailed,
    'unreachable' => l.aiUnreachable,
    'timeout' => l.aiTimeout,
    'invalidUrl' => l.aiUrlRequired,
    'localRequired' => l.aiLoopbackRequired,
    'cloudUnavailable' => l.aiCloudStage,
    'missingKey' => l.aiKeyRequired,
    'modelNotFound' => l.aiModelMissing,
    _ => status == null ? l.aiConfig : l.aiHttpError(status),
  };
}

String aiUsageSummary(
  AppLocalizations l,
  AiUsageMetrics usage, {
  required bool demo,
}) => [
  if (demo) l.aiDemo,
  if (usage.modelUsed.isNotEmpty) usage.modelUsed,
  if (usage.totalTokens > 0)
    l.aiUsage(usage.totalTokens, usage.promptTokens, usage.completionTokens)
  else
    l.aiUsageMissing,
  if (usage.localVisionTokens > 0) l.aiLocalTokens(usage.localVisionTokens),
  if (usage.durationMs > 0) l.aiElapsed(usage.durationMs),
].join(' · ');

String formatConnectionMessage(
  AppLocalizations l,
  ConnectionCheckResult result,
) {
  final metadata = result.metadata;
  if (!result.ok) {
    final error = _instagramError(l, metadata['code']);
    if (error != null) return error;
  } else if (metadata.containsKey('instagramUserId')) {
    final username = metadata['username']?.trim() ?? '';
    if (username.isNotEmpty) {
      return metadata['authMode'] ==
              InstagramAuthMode.facebookBusinessSystemUser.name
          ? l.igConnectedUnified(username)
          : l.igConnected(username);
    }
  }
  return result.messageSafe.isEmpty
      ? l.noticeConnectionFailed
      : result.messageSafe;
}

String? publishErrorMessage(AppLocalizations l, String? code) => switch (code) {
  'telegram_video_too_large' => l.videoSizeHelp,
  'ig_invalid_reel' => l.videoInvalidReel,
  'pin_invalid_video' => l.videoInvalidPin,
  'pin_media_failed' || 'pin_upload_failed' => l.videoPinFailed,
  'pin_media_timeout' => l.videoPinTimeout,
  'invalid_video' => l.videoNoMetadata,
  'invalid_video_export' || 'video_cover_failed' => l.videoExportFailed,
  'video_encoder_unavailable' => l.videoUnavailable,
  'ig_reel_too_short' || 'instagram_video_too_short' => l.videoTooShortIg,
  'pin_video_too_short' || 'pinterest_video_too_short' => l.videoTooShortPin,
  'ig_reel_too_long' ||
  'pin_video_too_long' ||
  'video_too_long' ||
  'instagram_video_too_long' ||
  'pinterest_video_too_long' => l.videoTooLong,
  'ig_single_video_required' ||
  'pin_single_video_required' ||
  'single_video_required' => l.videoSingle,
  'ig_unsupported_reel_format' ||
  'unsupported_reel_format' => l.videoReelFormat,
  'video_metadata_invalid' || 'video_metadata_missing' => l.videoNoMetadata,
  'video_keyframes_missing' => l.videoNoFrames,
  'video_poster_missing' || 'pin_video_poster_missing' => l.videoMissingPoster,
  'video_transcode_failed' || 'video_export_failed' => l.videoExportFailed,
  'ffmpeg_unavailable' ||
  'ffprobe_unavailable' ||
  'video_probe_failed' => l.videoUnavailable,
  'watermark_invalid' => l.watermarkInvalid,
  'watermark_unavailable' => l.watermarkUnavailable,
  'watermark_logo_tampered' => l.watermarkLogoTampered,
  'watermark_corrupt' => l.watermarkCorrupt,
  'ig_target_account_mismatch' => l.igTargetAccountMismatch,
  'pin_token_persistence_failed' => l.pinTokenPersistenceFailed,
  'ambiguous_legacy_target' => l.ambiguousLegacyTarget,
  'outcome_unknown' => l.unknownOutcomeTitle,
  _ => _instagramError(l, code),
};

String deliveryDetailText(
  AppLocalizations l10n,
  StudioViewModel vm,
  PostGroup group,
  PlatformKind platform,
  PublishTargetState? state,
) {
  if (state == null) return platformLabel(l10n, platform);
  final boardName = vm
      .boardById(
        group.drafts[PlatformKind.pinterest]?.boardId,
        accountId: vm.resolvedAccountOf(group, PlatformKind.pinterest)?.id,
      )
      .name;
  if (state.status.canRetry) {
    final error = publishErrorMessage(l10n, state.errorCode);
    if (error != null) return error;
    return switch (state.detail) {
      'ig_timeout' => l10n.deliveryIgTimeout,
      'ig_timeout_cleanup_failed' => l10n.deliveryIgTimeoutCleanupFailed,
      'tg_comment_timeout' => l10n.deliveryTgCommentTimeout,
      _ => state.errorMessageSafe ?? platformLabel(l10n, platform),
    };
  }
  return switch (state.detail) {
    'preparing_media' => l10n.deliveryPreparingMedia,
    'staging_r2' => l10n.deliveryStagingR2,
    'staging_tunnel' => l10n.deliveryStagingTunnel,
    'uploading' => l10n.deliveryUploading,
    'tg_waiting_forward' => l10n.deliveryTgWaitingForward,
    'tg_uploading_originals' => l10n.deliveryTgUploadingOriginals,
    'tg_comment_timeout' => l10n.deliveryTgCommentTimeout,
    'tg_posted_oversized_skipped' => l10n.deliveryTgPostedOversizedSkipped,
    'ig_timeout' => l10n.deliveryIgTimeout,
    'ig_timeout_cleanup_failed' => l10n.deliveryIgTimeoutCleanupFailed,
    'tg_posted' => _telegramDelivery(l10n, vm, group, state),
    'ig_published' => l10n.deliveryIgPublished,
    'ig_published_tunnel' => l10n.deliveryIgPublishedTunnel,
    'ig_published_cleanup_warning' => l10n.deliveryIgPublishedCleanupWarning,
    'pin_published' => l10n.deliveryPinPublished(boardName),
    'pin_published_trial' => l10n.deliveryPinPublishedTrial(boardName),
    'pin_published_standard' => l10n.deliveryPinPublishedStandard(boardName),
    _ => state.errorMessageSafe ?? platformLabel(l10n, platform),
  };
}

String _telegramDelivery(
  AppLocalizations l,
  StudioViewModel vm,
  PostGroup group,
  PublishTargetState state,
) {
  if (state.commentStatus != CommentDeliveryStatus.delivered) {
    return l.deliveryTgPosted;
  }
  final run = vm.targetRunFor(group.id, PlatformKind.telegram);
  final snapshot = run == null
      ? null
      : vm.historyController.snapshotFor(run.id);
  final count = vm.telegramOriginalCount(group, snapshot: snapshot);
  return count > 0
      ? l.deliveryTgPostedWithOriginals(count)
      : l.deliveryTgPostedOversizedSkipped;
}

String formatNoticeMessage(AppLocalizations l10n, StudioNotice notice) {
  return switch (notice.kind) {
    StudioNoticeKind.historyDuplicated => l10n.historyDuplicated,
    StudioNoticeKind.historyMissingMedia => l10n.historyMissingMedia,
    StudioNoticeKind.historyUnavailable => l10n.historyUnavailable,
    StudioNoticeKind.historyRetryUnsafe => l10n.historyRetryUnsafe,
    StudioNoticeKind.secretSaved => l10n.noticeSecretSaved,
    StudioNoticeKind.secretCleared => l10n.noticeSecretCleared,
    StudioNoticeKind.connectionOk => l10n.noticeConnectionOk,
    StudioNoticeKind.connectionFailed => l10n.noticeConnectionFailed,
    StudioNoticeKind.persistenceError => l10n.noticePersistenceError,
    StudioNoticeKind.themeDynamic => l10n.noticeThemeDynamic,
    StudioNoticeKind.themeNeutral => l10n.noticeThemeNeutral,
    StudioNoticeKind.coverSet => l10n.noticeCoverSet(notice.arg1 ?? ''),
    StudioNoticeKind.clusterSplit => l10n.noticeClusterSplit,
    StudioNoticeKind.clusterMerged => l10n.noticeClusterMerged,
    StudioNoticeKind.movedPhoto => l10n.noticeMovedPhoto(
      notice.arg1 ?? '',
      notice.arg2 ?? '',
    ),
    StudioNoticeKind.importedPhoto => l10n.noticeImportedPhoto,
    StudioNoticeKind.createdTextPost => l10n.noticeCreatedTextPost,
    StudioNoticeKind.aiGenerating => l10n.noticeAiGenerating(
      stylePresetLabel(
        l10n,
        notice.stylePreset ?? CaptionStylePreset.editorial,
      ),
      notice.arg1 ?? '',
    ),
    StudioNoticeKind.aiUpdated => l10n.noticeAiUpdated,
    StudioNoticeKind.aiPlatformUpdated => l10n.noticeAiPlatformUpdated(
      platformLabel(l10n, notice.platform ?? PlatformKind.telegram),
    ),
    StudioNoticeKind.aiHashtagsUpdated => l10n.noticeAiHashtagsUpdated(
      platformLabel(l10n, notice.platform ?? PlatformKind.instagram),
    ),
    StudioNoticeKind.aiCancelled => l10n.noticeAiCancelled,
    StudioNoticeKind.aiFailed => l10n.noticeAiFailed(
      publishErrorMessage(l10n, notice.arg1) ?? notice.arg1 ?? '',
    ),
    StudioNoticeKind.noTargets => l10n.noticeNoTargets,
    StudioNoticeKind.allCulled => l10n.allCulled,
    StudioNoticeKind.invalidWatermark =>
      publishErrorMessage(l10n, notice.arg1) ?? l10n.invalidWatermark,
    StudioNoticeKind.noPending => l10n.noticeNoPending,
    StudioNoticeKind.publishPartial => l10n.noticePublishPartial,
    StudioNoticeKind.publishSuccess => l10n.noticePublishSuccess,
    StudioNoticeKind.publishFailed => l10n.noticePublishFailed,
    StudioNoticeKind.publishCancelled => l10n.noticePublishCancelled,
    StudioNoticeKind.boardsSynced => l10n.noticeBoardsSynced(
      int.tryParse(notice.arg1 ?? '') ?? 0,
    ),
    StudioNoticeKind.boardsSyncFailed => l10n.noticeBoardsSyncFailed(
      notice.arg1 ?? '',
    ),
    StudioNoticeKind.importedBatch => l10n.noticeImportedBatch(
      int.tryParse(notice.arg1 ?? '') ?? 0,
      int.tryParse(notice.arg2 ?? '') ?? 0,
    ),
    StudioNoticeKind.importedBatchWithSkipped =>
      l10n.noticeImportedBatchWithSkipped(
        int.tryParse(notice.arg1 ?? '') ?? 0,
        int.tryParse(notice.arg2 ?? '') ?? 0,
      ),
    StudioNoticeKind.importUnsupportedOnly => l10n.noticeImportUnsupportedOnly(
      int.tryParse(notice.arg1 ?? '') ?? 0,
    ),
    StudioNoticeKind.importNoneFound => l10n.noticeImportNoneFound,
    StudioNoticeKind.importCancelled => l10n.noticeImportCancelled,
    StudioNoticeKind.importFailed => l10n.noticeImportFailed,
    StudioNoticeKind.videoUnavailable => l10n.videoUnavailable,
    StudioNoticeKind.videoEditFailed => l10n.videoEditFailed,
    StudioNoticeKind.videoBlocked => l10n.videoBlocked,
    StudioNoticeKind.mediaCoreUnavailable => l10n.noticeMediaCoreUnavailable,
    StudioNoticeKind.groupSplit => l10n.noticeGroupSplit(notice.arg1 ?? ''),
    StudioNoticeKind.groupMerged => l10n.noticeGroupMerged(
      notice.arg1 ?? '',
      notice.arg2 ?? '',
    ),
    StudioNoticeKind.groupsUnlocked => l10n.noticeGroupsUnlocked(
      int.tryParse(notice.arg1 ?? '') ?? 0,
    ),
    StudioNoticeKind.siglipReady => l10n.noticeSiglipReady,
    StudioNoticeKind.siglipDownloadCancelled =>
      l10n.noticeSiglipDownloadCancelled,
    StudioNoticeKind.siglipReembedded => l10n.noticeSiglipReembedded(
      int.tryParse(notice.arg1 ?? '') ?? 0,
    ),
    StudioNoticeKind.accountAdded => l10n.noticeAccountAdded,
    StudioNoticeKind.accountDeleted => l10n.noticeAccountDeleted,
    StudioNoticeKind.telegramChannelAdded => l10n.noticeTelegramChannelAdded,
    StudioNoticeKind.telegramChannelDeleted =>
      l10n.noticeTelegramChannelDeleted,
    StudioNoticeKind.presetSaved => l10n.noticePresetSaved,
    StudioNoticeKind.presetDeleted => l10n.noticePresetDeleted,
    StudioNoticeKind.presetApplied => l10n.noticePresetApplied(
      notice.arg1 ?? '',
    ),
    StudioNoticeKind.presetDefaultChanged => l10n.noticePresetDefaultChanged(
      notice.arg1 ?? '',
    ),
  };
}

String historyAnalyticsMessage(AppLocalizations l, String code) =>
    switch (code) {
      'tg_embed_and_subscribers' => l.historyTgEmbedAndSubscribers,
      'tg_private_views_unavailable' => l.historyTgPrivateViewsUnavailable,
      'tg_embed_views_unavailable' => l.historyTgEmbedViewsUnavailable,
      'tg_legacy_channel_unknown' => l.historyTgLegacyChannelUnknown,
      'ig_insights_permission_missing' => l.historyIgInsightsPermissionMissing,
      'ig_permission_denied' => l.historyIgPermissionDenied,
      'ig_token_revoked' => l.historyIgTokenRevoked,
      'ig_insights_unavailable' => l.historyIgInsightsUnavailable,
      'pin_sandbox_no_analytics' => l.historyPinSandboxNoAnalytics,
      'pin_token_persistence_failed' => l.pinTokenPersistenceFailed,
      'pin_partial_metrics' => l.historyPinPartialMetrics,
      'pin_permission_denied' => l.historyPinPermissionDenied,
      'analytics_provider_unavailable' => l.historyAnalyticsProviderUnavailable,
      'analytics_config_missing' => l.historyAnalyticsConfigMissing,
      'analytics_refresh_failed' => l.historyAnalyticsRefreshFailed,
      'analytics_cancelled' => l.historyAnalyticsCancelled,
      _ => l.historyAnalyticsRefreshFailed,
    };

String? historyDestination(
  AppLocalizations l,
  PublishTargetState target,
  PublishedTargetSnapshot? snapshot,
) {
  final label =
      (target.destinationLabel ?? snapshot?.destinationLabel)?.trim() ?? '';
  final address =
      (target.destinationAddress ??
              snapshot?.destinationAddress ??
              target.legacyTelegramAddress)
          ?.trim() ??
      '';
  if (label.isEmpty && address.isEmpty) return null;
  final destination = label.isEmpty ? address : label;
  final text = l.historyTargetWithDestination(
    platformLabel(l, target.platform),
    destination,
  );
  return address.isEmpty || address == destination ? text : '$text · $address';
}

String historyDate(AppLocalizations l, DateTime date) =>
    DateFormat.yMMMd(l.localeName).add_Hm().format(date.toLocal());

FpStatusBadge historyStatus(AppLocalizations l, PublishRun run) {
  final (label, tone) = switch (run.overallStatus) {
    PublishRunStatus.published => (l.statusPublished, FpStatusTone.ok),
    PublishRunStatus.partiallyPublished => (
      l.historyPartial,
      FpStatusTone.warning,
    ),
    PublishRunStatus.failed => (l.statusFailed, FpStatusTone.error),
    _ => (l.statusSending, FpStatusTone.neutral),
  };
  return FpStatusBadge(label: label, tone: tone);
}

String formatHistorySummary(AppLocalizations l10n, PublishHistoryEntry entry) {
  final parts = <String>[];
  for (final platform in PlatformKind.values) {
    final status = entry.targets[platform];
    if (status == null) continue;
    if (status == PublishTargetStatus.partialFailed) {
      if (platform == PlatformKind.telegram) {
        parts.add(l10n.historyTargetTgCommentFailed);
      } else {
        parts.add(
          l10n.historyTargetPartialFailed(platformLabel(l10n, platform)),
        );
      }
      continue;
    }
    if (status.canRetry) {
      if (platform == PlatformKind.instagram) {
        parts.add(l10n.historyTargetIgFailed);
      } else {
        parts.add(l10n.historyTargetFailed(platformLabel(l10n, platform)));
      }
      continue;
    }
    if (platform == PlatformKind.telegram) {
      if (entry.isWarning) {
        parts.add(l10n.historyTargetTgOk);
      } else {
        parts.add(
          entry.tgAttachOriginals
              ? l10n.historyTargetTgOrig
              : l10n.historyTargetTg,
        );
      }
    } else if (platform == PlatformKind.instagram) {
      parts.add(l10n.historyTargetIg);
    } else {
      parts.add(l10n.historyTargetPin);
    }
  }
  return parts.join(' · ');
}
