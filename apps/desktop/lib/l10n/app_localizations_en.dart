// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'FinePost';

  @override
  String get appLogoBadge => 'FP';

  @override
  String get searchPlaceholder => 'Filter groups, tags, camera...';

  @override
  String aiStatusPill(String model) {
    return 'Ollama · $model';
  }

  @override
  String get aiStatusTooltip => 'Local Ollama OpenAI-compatible server';

  @override
  String get actionImportPhotos => '+ Import Photos';

  @override
  String get actionImportFiles => 'Import Files…';

  @override
  String get actionImportFolder => 'Import Folder…';

  @override
  String get actionCancel => 'Cancel';

  @override
  String importProgressLabel(int done, int total) {
    return 'Importing photos ($done / $total)…';
  }

  @override
  String get actionTextPost => '+ Text Post';

  @override
  String get tooltipToggleCanvas =>
      'Toggle Neutral Canvas / Dynamic Material You (M)';

  @override
  String get tooltipShortcuts => 'Keyboard shortcuts (?)';

  @override
  String get navStudio => 'Studio';

  @override
  String get navHistory => 'History';

  @override
  String get navSettings => 'Settings';

  @override
  String get navKeys => 'Keys';

  @override
  String get pageTitleHistory => 'Publish History';

  @override
  String get pageTitleSettings => 'Settings';

  @override
  String get groupsLabel => 'Groups';

  @override
  String get noMatches => 'No matches';

  @override
  String get noMatchesSubtitle =>
      'Try clearing the filter or create a new post.';

  @override
  String get emptyWorkspaceTitle => 'No photos yet';

  @override
  String get emptyWorkspaceSubtitle =>
      'Import photos or a folder, or create a text-only post to get started.';

  @override
  String get actionClearFilter => 'Clear filter';

  @override
  String get groupTextShort => 'Text';

  @override
  String groupTooltip(String title, int count) {
    return '$title · $count photos';
  }

  @override
  String groupTooltipTextOnly(String title) {
    return '$title · Text only';
  }

  @override
  String get duplicatePhotoTooltip => 'Contains duplicate photo';

  @override
  String get duplicateBadgeShort => 'DUP';

  @override
  String get duplicateBadge => 'Duplicate';

  @override
  String get autoGroupLabel => 'Auto-group';

  @override
  String autoGroupPercent(int percent) {
    return '$percent%';
  }

  @override
  String get autoGroupSliderSemantics => 'Auto-group sensitivity';

  @override
  String photoDragTooltip(String fileName) {
    return '$fileName · Drag to reorder or move to another group';
  }

  @override
  String get actionCover => 'Cover';

  @override
  String get actionSetCover => 'Set cover';

  @override
  String get actionReorderLeft => 'Move photo left';

  @override
  String get actionReorderRight => 'Move photo right';

  @override
  String get actionSplitGroup => 'Split';

  @override
  String get tooltipSplitGroup => 'Split group at selected photo';

  @override
  String get actionMergeGroup => 'Merge…';

  @override
  String get tooltipMergeGroup => 'Merge another group into this post';

  @override
  String get actionUnlockGroups => 'Unlock auto-group';

  @override
  String get tooltipUnlockGroups =>
      'Unlock manual groups and re-cluster automatically';

  @override
  String get groupLockedBadge => 'Locked';

  @override
  String get exifGpsStripped => 'GPS stripped';

  @override
  String get exifGpsKept => 'GPS kept';

  @override
  String get moveToPlaceholder => 'Move to…';

  @override
  String get moveToSemantics => 'Move active photo to another group';

  @override
  String get igFrameShort => 'IG';

  @override
  String get cropOriginal => 'Original';

  @override
  String get crop4x5 => '4:5';

  @override
  String get crop1x1 => '1:1';

  @override
  String get cropFitWhite => 'Fit White';

  @override
  String get cropFitBlur => 'Fit Blur';

  @override
  String get cropGridTooltip => 'Rule of thirds grid';

  @override
  String get publishToLabel => 'Publish to';

  @override
  String get demoIgError => 'Demo IG error';

  @override
  String get platformTelegram => 'Telegram';

  @override
  String get platformInstagram => 'Instagram';

  @override
  String get platformPinterest => 'Pinterest';

  @override
  String get platformDisabledNoPhoto => 'Requires at least one photo';

  @override
  String get optionTgOriginals => 'Attach originals in comments · TG';

  @override
  String get optionStripGps => 'Strip GPS';

  @override
  String get optionExifToAi => 'Camera EXIF → AI';

  @override
  String get aiStyleSemantics => 'AI style';

  @override
  String get styleEditorial => 'Editorial';

  @override
  String get styleMinimal => 'Minimal';

  @override
  String get styleStorytelling => 'Storytelling';

  @override
  String get stylePhotojournalism => 'Photojournalism';

  @override
  String get styleCustom => 'Custom';

  @override
  String get actionGenerateAi => 'Generate with AI';

  @override
  String get actionGeneratingAi => 'Generating…';

  @override
  String actionRegeneratePlatform(String platform) {
    return 'Regenerate $platform';
  }

  @override
  String get actionRegenerateHashtags => 'Regenerate hashtags';

  @override
  String get actionDismiss => 'Dismiss';

  @override
  String aiProgressPreparing(int done, int total) {
    return 'Preparing photos ($done / $total)…';
  }

  @override
  String aiProgressGenerating(String model) {
    return 'Generating via $model…';
  }

  @override
  String aiProgressRegeneratingPlatform(String platform, String model) {
    return 'Regenerating $platform via $model…';
  }

  @override
  String aiProgressRegeneratingHashtags(String model) {
    return 'Regenerating hashtags via $model…';
  }

  @override
  String get aiContextHintPlaceholder => 'Add context for AI';

  @override
  String get telegramCaptionLabel => 'Telegram caption';

  @override
  String get instagramCaptionLabel => 'Instagram caption';

  @override
  String get hashtagsLabel => 'Hashtags';

  @override
  String get pinTitleLabel => 'Pin title';

  @override
  String get pinDescriptionLabel => 'Pin description';

  @override
  String get pinBoardSemantics => 'Pinterest board';

  @override
  String get optionPinterestAll => 'All photos as separate pins';

  @override
  String get statusReady => 'Ready';

  @override
  String get statusPublished => 'Published';

  @override
  String get statusSending => 'Sending';

  @override
  String get statusFailed => 'Failed';

  @override
  String get statusReviewDuplicate => 'Review duplicate';

  @override
  String get statusNoTargets => 'No targets';

  @override
  String get actionPublish => 'Publish';

  @override
  String get igTargetAccountMismatch =>
      'The Instagram account ID or login method has changed. Restore the original account and login method to retry.';

  @override
  String get pinTokenPersistenceFailed =>
      'Could not save refreshed Pinterest credentials. Check the vault and reconnect Pinterest before retrying.';

  @override
  String get ambiguousLegacyTarget =>
      'The original account could not be identified. Check your accounts and publish as a new post.';

  @override
  String get unknownOutcomeTitle => 'Publication status unknown';

  @override
  String get unknownOutcomeWarning =>
      'The request timed out. The post may already be live. Check the platform before retrying to avoid a duplicate.';

  @override
  String get retryAnyway => 'Retry anyway';

  @override
  String get retryDestination => 'Retry destination';

  @override
  String get unknownDestination => 'Unknown destination';

  @override
  String get actionRetryFailedOnly => 'Retry Failed Only';

  @override
  String get deliveryStagingR2 => 'Staging via Cloudflare R2...';

  @override
  String get deliveryUploading => 'Uploading...';

  @override
  String get deliveryIgTimeout => 'IG container timeout (R2 temp file deleted)';

  @override
  String get deliveryTgPosted => 'Posted to Telegram';

  @override
  String deliveryTgPostedWithOriginals(int count) {
    return 'Posted + $count originals in comments';
  }

  @override
  String get deliveryIgPublished => 'Published · R2 staged object cleaned';

  @override
  String deliveryPinPublished(String board) {
    return 'Pinned to \"$board\"';
  }

  @override
  String get livePreviewSubtitle => 'Live preview';

  @override
  String get previewDevicePhone => 'Phone';

  @override
  String get previewDeviceWide => 'Wide';

  @override
  String get previewAccountStudio => 'FinePost Studio';

  @override
  String get previewPublicChannel => 'Public channel';

  @override
  String previewChannelPostMeta(String time) {
    return '$time · Channel post';
  }

  @override
  String get previewOffBadge => 'Off';

  @override
  String previewDiscussionSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discussion · $count originals',
      one: 'Discussion · 1 original',
    );
    return '$_temp0';
  }

  @override
  String get previewAutoReplySubtitle => 'Auto-reply to forwarded post';

  @override
  String get previewNoCommentAttachments => 'No attachments in comments';

  @override
  String get previewPrevPhoto => 'Previous photo';

  @override
  String get previewNextPhoto => 'Next photo';

  @override
  String previewPhotoIndex(int current, int total) {
    return '$current / $total';
  }

  @override
  String previewPhotoTooltip(int index) {
    return 'Photo $index';
  }

  @override
  String get previewPinCoverOnly => 'Cover only';

  @override
  String previewPinOfTotal(int current, int total) {
    return 'Pin $current of $total';
  }

  @override
  String previewMoreFromBoard(String board) {
    return 'More from $board';
  }

  @override
  String get previewTextOnlyTag => 'Just now · Text only';

  @override
  String get previewJustNow => 'Just now';

  @override
  String fileSizeMb(String size) {
    return '$size MB';
  }

  @override
  String get historyTextSample => 'Aa';

  @override
  String get historyPosts => 'Posts';

  @override
  String get historySearch => 'Search posts';

  @override
  String get historyAll => 'All';

  @override
  String get historyIssues => 'Partial / Failed';

  @override
  String get historyPartial => 'Partial';

  @override
  String get historyPublic => 'Public @channel';

  @override
  String get historyPrivate => 'Private -100…';

  @override
  String get historyEmpty => 'No matching posts';

  @override
  String get historyClear => 'Clear filters';

  @override
  String historyPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get historyText => 'Text only';

  @override
  String get historyPin => 'PIN';

  @override
  String historyExposure(String count) {
    return '$count views';
  }

  @override
  String get historyRefresh => 'Refresh stats';

  @override
  String get historyDuplicate => 'Duplicate to Studio';

  @override
  String get historyRetry => 'Retry failed';

  @override
  String get historyDuplicated => 'Draft duplicated to Studio';

  @override
  String get historyMissingMedia =>
      'Draft copied to Studio. Missing or changed originals were skipped.';

  @override
  String get historyRetryUnsafe =>
      'The original files or their order could not be verified. Use Duplicate to Studio and review the draft.';

  @override
  String get historyTgEmbedAndSubscribers =>
      'Views from the public Telegram post and channel subscriber count.';

  @override
  String get historyTgPrivateViewsUnavailable =>
      'Views unavailable via Bot API';

  @override
  String get historyTgEmbedViewsUnavailable =>
      'Telegram did not return public post views.';

  @override
  String get historyTgLegacyChannelUnknown =>
      'This older post has no saved channel ID.';

  @override
  String get historyIgInsightsPermissionMissing =>
      'Additional permissions are required for Instagram Insights.';

  @override
  String get historyIgTokenRevoked =>
      'Instagram access was revoked. Reconnect with a new token.';

  @override
  String get historyIgInsightsUnavailable =>
      'Instagram Insights are unavailable for this post.';

  @override
  String get historyIgPermissionDenied =>
      'Instagram denied access to post metrics.';

  @override
  String get historyPinSandboxNoAnalytics =>
      'Pinterest analytics are unavailable in the sandbox.';

  @override
  String get historyPinPartialMetrics =>
      'Pinterest returned only some metrics.';

  @override
  String get historyPinPermissionDenied =>
      'Pinterest denied access to pin metrics.';

  @override
  String get historyAnalyticsProviderUnavailable =>
      'The analytics provider is unavailable.';

  @override
  String get historyAnalyticsConfigMissing =>
      'Set up the platform connection to refresh statistics.';

  @override
  String get historyAnalyticsRefreshFailed => 'Could not refresh statistics.';

  @override
  String get historyAnalyticsCancelled => 'Statistics refresh cancelled.';

  @override
  String get historyUnavailable =>
      'The original post or its files are no longer available.';

  @override
  String get historyViews => 'Views';

  @override
  String get historyLikes => 'Likes';

  @override
  String get historySaves => 'Saves';

  @override
  String get historyInteractions => 'Comments & Shares';

  @override
  String get historyLastSynced => 'Last synced';

  @override
  String get historyEmptyChart => 'Refresh stats to record trend snapshots';

  @override
  String get historySnapshot => 'Published post';

  @override
  String get historyAttempt => 'Attempted post';

  @override
  String get historyLegacy =>
      'Summary only (published before snapshot history)';

  @override
  String get historyRemote => 'Remote ID';

  @override
  String get historyCopy => 'Copy link';

  @override
  String get historyCopied => 'Link copied';

  @override
  String get historyOpen => 'Open on platform';

  @override
  String get historyLinkError => 'Could not open link';

  @override
  String historyMetrics(String platform) {
    return '$platform metrics';
  }

  @override
  String get historyPostViews => 'Post views';

  @override
  String get historyNoViews => 'Views unavailable via Bot API';

  @override
  String get historySubscribers => 'Channel subscribers';

  @override
  String get historyOriginals => 'Originals in comments';

  @override
  String get historyDelivered => 'Delivered';

  @override
  String get historyPending => 'Pending';

  @override
  String get historyReach => 'Reach';

  @override
  String get historyComments => 'Comments';

  @override
  String get historyShares => 'Shares';

  @override
  String get historyPermission =>
      'Some insights require additional permissions.';

  @override
  String get historyImpressions => 'Impressions';

  @override
  String get historyClicks => 'Pin clicks';

  @override
  String get historyOutbound => 'Outbound clicks';

  @override
  String get historySandbox => 'Trial / Sandbox';

  @override
  String get historyUnsupported => 'Statistics unavailable';

  @override
  String get historyNotSynced => 'Not synced';

  @override
  String get historyShortcutOpen => 'History · Inspect selected post';

  @override
  String get historyShortcutTab => 'History · Switch platform';

  @override
  String get historyShortcutRefresh => 'History · Refresh stats';

  @override
  String get historyShortcutClose => 'History · Close photo or inspector';

  @override
  String get historyShortcutMove => 'History · Select next or previous post';

  @override
  String get historyTargetTg => 'TG';

  @override
  String get historyTargetTgOrig => 'TG + Orig';

  @override
  String get historyTargetTgOk => 'TG OK';

  @override
  String get historyTargetIg => 'IG';

  @override
  String get historyTargetIgFailed => 'IG Failed (Retryable)';

  @override
  String get historyTargetPin => 'Pinterest';

  @override
  String historyTargetFailed(String platform) {
    return '$platform Failed';
  }

  @override
  String get settingsLanguageLabel => 'Language';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsLanguageRu => 'Russian';

  @override
  String get settingsStorageTitle => 'Local storage';

  @override
  String get settingsStorageVaultLabel => 'Secret vault';

  @override
  String get settingsStorageSqliteReady => 'SQLite ready';

  @override
  String get settingsStorageMemoryOnly => 'In memory only';

  @override
  String get settingsDefaultsTitle => 'Publishing & EXIF defaults';

  @override
  String get settingsDefaultsDesc => 'These settings apply to new posts.';

  @override
  String get settingsDefaultStripGps => 'Remove GPS coordinates';

  @override
  String get settingsDefaultExifToAi => 'Include camera EXIF in AI prompts';

  @override
  String get settingsDefaultTgOriginals =>
      'Attach originals in Telegram comments';

  @override
  String get settingsDefaultPinterestAll =>
      'Create a separate pin for each photo';

  @override
  String get settingsAiApiKeyLabel => 'API key (optional)';

  @override
  String get settingsAiCustomModelHint => 'Enter a model name';

  @override
  String get actionTestConnection => 'Test connection';

  @override
  String get actionTestingConnection => 'Testing connection…';

  @override
  String get actionSave => 'Save';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionShowSecret => 'Show secret';

  @override
  String get actionHideSecret => 'Hide secret';

  @override
  String get settingsSecretSaved => 'Saved';

  @override
  String get settingsSecretNotSet => 'Not set';

  @override
  String get settingsSecretPlaceholderSaved =>
      'Enter a new value to replace the saved one';

  @override
  String get settingsTgSectionTitle => 'Telegram bot';

  @override
  String get settingsTgBotTokenLabel => 'Bot token';

  @override
  String get settingsTgChannelLabel => 'Channel @username or ID';

  @override
  String get settingsTgDiscussionLabel => 'Discussion group ID';

  @override
  String get settingsTgDiscussionHint =>
      'Detected when you test the channel connection';

  @override
  String get settingsIgAuthModeLabel => 'Instagram API mode';

  @override
  String get settingsIgModeUnified => 'Unified Login (SUAT)';

  @override
  String get settingsIgModeLogin => 'Instagram Login';

  @override
  String get settingsIgUnifiedNote =>
      'Facebook Login for Business uses graph.facebook.com. A System-User Access Token set to Never does not expire automatically, but Meta can revoke it. Enter the Instagram account ID because /me identifies the system user. Grant only instagram_basic, instagram_content_publish and instagram_manage_insights. No ads, direct messages or comment permissions are needed.';

  @override
  String get settingsIgLoginNote =>
      'Instagram Login uses graph.instagram.com. FinePost checks your profile via /me and automatically refreshes the 60-day token.';

  @override
  String get settingsIgSystemUserTokenLabel => 'System-User Access Token';

  @override
  String get settingsIgAccountIdLabel => 'Instagram account ID';

  @override
  String get settingsIgAccountIdUnifiedHint =>
      'Required. Enter the numeric ID of your professional account.';

  @override
  String get settingsIgUserIdLoginHint =>
      'Test the connection to fill this in automatically.';

  @override
  String get settingsIgTokenLabel => 'Long-lived access token';

  @override
  String get settingsIgUserIdLabel => 'Instagram user ID';

  @override
  String get settingsIgAppIdLabel => 'Instagram app ID';

  @override
  String get settingsIgAppSecretLabel => 'Instagram app secret';

  @override
  String get igTokenRequired => 'Enter an Instagram access token.';

  @override
  String get igAccountIdRequired =>
      'Enter the numeric ID of your professional Instagram account.';

  @override
  String get igAccountMismatch =>
      'The Instagram account ID does not match the connected account.';

  @override
  String get igPermissionDenied =>
      'Instagram denied access. Check the permissions granted to this token.';

  @override
  String get igAccountNotAccessible =>
      'Instagram could not find this account. Check the ID and make sure the account is assigned to the system user.';

  @override
  String get igRateLimited =>
      'Instagram’s request limit was reached. Try again later.';

  @override
  String igConnected(String username) {
    return '@$username connected';
  }

  @override
  String igConnectedUnified(String username) {
    return '@$username connected via Unified Login';
  }

  @override
  String get settingsPinAppIdLabel => 'Pinterest app ID';

  @override
  String get settingsPinAppSecretLabel => 'Pinterest app secret';

  @override
  String get settingsPinTokenLabel => 'Access token';

  @override
  String get settingsPinAccessTierLabel => 'Access level';

  @override
  String get settingsPinTierTrial => 'Trial (sandbox)';

  @override
  String get settingsPinTierStandard => 'Standard';

  @override
  String get settingsR2AccountIdLabel => 'Cloudflare account ID';

  @override
  String get settingsR2BucketLabel => 'Bucket name';

  @override
  String get settingsR2PublicUrlLabel => 'Public base URL (HTTPS)';

  @override
  String get settingsR2AccessKeyLabel => 'Access key ID';

  @override
  String get settingsR2SecretKeyLabel => 'Secret access key';

  @override
  String get settingsCloudflaredPathLabel => 'Path to cloudflared';

  @override
  String get settingsCloudflaredPathHint =>
      'Leave blank to find cloudflared in PATH';

  @override
  String get settingsStatusConfigured => 'Configured';

  @override
  String get settingsStatusNotConfigured => 'Not configured';

  @override
  String get settingsStatusStandard => 'Standard Access';

  @override
  String get settingsStatusError => 'Error';

  @override
  String get noticeSecretSaved => 'Secret saved';

  @override
  String get noticeSecretCleared => 'Secret removed';

  @override
  String get noticeConnectionOk => 'Connection successful';

  @override
  String get noticeConnectionFailed => 'Connection failed';

  @override
  String get noticePersistenceError => 'Could not save changes locally';

  @override
  String get settingsAppearanceTitle => 'Appearance & Color Accuracy';

  @override
  String get settingsAppearanceDesc =>
      'Choose between a strictly neutral surface for color-critical photo grading, or Material You dynamic tinting adapted to your active photo series.';

  @override
  String get settingsCanvasNeutral => 'Neutral Canvas';

  @override
  String get settingsCanvasDynamic => 'Dynamic Material You';

  @override
  String get settingsBrightnessDark => 'Dark';

  @override
  String get settingsBrightnessLight => 'Light';

  @override
  String get settingsAiTitle => 'Local AI Backend (OpenAI-Compatible)';

  @override
  String get settingsAiUrlLabel => 'AI Base URL';

  @override
  String get settingsAiModelLabel => 'VLM Model';

  @override
  String get settingsAiModelGemma4b =>
      'gemma4:e4b (Recommended · Variable Aspect)';

  @override
  String get settingsAiModelGemma2b => 'gemma4:e2b (Fast · AMD iGPU / CPU)';

  @override
  String get settingsAiModelQwen4b => 'qwen3-vl:4b (Strong OCR & Details)';

  @override
  String get settingsAiFootNote =>
      'Auto-grouping runs locally on CPU via quantized SigLIP ONNX (~45 ms/photo, never wakes dGPU).';

  @override
  String get settingsStatusConnected => 'Connected';

  @override
  String get settingsStatusTrial => 'Trial Access';

  @override
  String get settingsStagingTitle => 'Instagram Media Staging';

  @override
  String get settingsStagingR2 =>
      'Cloudflare R2 (Primary · Auto-delete after publish)';

  @override
  String get settingsStagingTunnel =>
      'cloudflared Quick Tunnel (Local Fallback)';

  @override
  String get settingsStagingFootNote =>
      'Temporary files are removed immediately in finally + backed by 24h bucket lifecycle rule.';

  @override
  String get settingsSiglipTitle => 'Local Visual Grouping (SigLIP ONNX CPU)';

  @override
  String get settingsSiglipEngineCpu => 'CPU-only native core';

  @override
  String get settingsSiglipEngineUnavailable => 'Native core unavailable';

  @override
  String get settingsSiglipStatusReady => 'Model ready';

  @override
  String get settingsSiglipStatusDownloading => 'Downloading…';

  @override
  String get settingsSiglipStatusNotDownloaded =>
      'Not downloaded — using fast visual fallback';

  @override
  String get settingsSiglipStatusError => 'Model error';

  @override
  String get settingsSiglipDesc =>
      'Computes quantized SigLIP visual embeddings strictly on CPU without waking dGPU. Until downloaded, grouping uses a fast local histogram fallback.';

  @override
  String get actionDownloadSiglip => 'Download SigLIP (~95 MB)';

  @override
  String get actionReembedWorkspace => 'Re-embed workspace';

  @override
  String siglipReembeddingProgress(int done, int total) {
    return 'Re-embedding ($done / $total)…';
  }

  @override
  String siglipDownloadProgress(String downloaded, String total) {
    return '$downloaded / $total MB';
  }

  @override
  String get shortcutsTitle => 'Keyboard Shortcuts';

  @override
  String get shortcutsSubtitle =>
      'Keyboard-first navigation with full mouse parity';

  @override
  String get actionClose => 'Close';

  @override
  String get shortcutNextPrevGroup => 'Next / prev group';

  @override
  String get shortcutNextPrevPhoto => 'Next / prev photo';

  @override
  String get shortcutNavigateBackForward => 'Navigate back / forward';

  @override
  String get shortcutFocusTraverse => 'Move focus between controls';

  @override
  String get shortcutCycleChannel => 'Switch preview channel';

  @override
  String get shortcutFocusSearch => 'Focus filter search';

  @override
  String get shortcutGenerateAi => 'Generate AI captions';

  @override
  String get shortcutPublish => 'Publish / retry active post';

  @override
  String get shortcutToggleCanvas => 'Neutral / Dynamic theme';

  @override
  String get shortcutSetCover => 'Set active photo as cover';

  @override
  String get shortcutToggleHelp => 'Toggle shortcuts overlay';

  @override
  String get shortcutEscape => 'Close dialog / clear focus';

  @override
  String get shortcutOr => 'or';

  @override
  String get noticeThemeDynamic =>
      'Theme: Dynamic Material You (from active group)';

  @override
  String get noticeThemeNeutral => 'Theme: Neutral Color-Accurate Canvas';

  @override
  String noticeCoverSet(String fileName) {
    return 'Set $fileName as group cover';
  }

  @override
  String get noticeClusterSplit =>
      'Re-clustered in RAM: split 1 distinct frame into a new group';

  @override
  String get noticeClusterMerged =>
      'Re-clustered in RAM: merged similar frames back';

  @override
  String noticeMovedPhoto(String fileName, String groupTitle) {
    return 'Moved $fileName → $groupTitle';
  }

  @override
  String get noticeImportedPhoto =>
      'Imported 1 photo (CPU SigLIP embedding: 44 ms)';

  @override
  String get noticeCreatedTextPost =>
      'Created text-only post (Instagram/Pinterest disabled without photo)';

  @override
  String noticeAiGenerating(String style, String model) {
    return 'Generating ($style) via Ollama $model...';
  }

  @override
  String get noticeAiUpdated => 'AI captions & hashtags updated';

  @override
  String noticeAiPlatformUpdated(String platform) {
    return 'Updated $platform draft with AI';
  }

  @override
  String noticeAiHashtagsUpdated(String platform) {
    return 'Updated $platform hashtags with AI';
  }

  @override
  String get noticeAiCancelled => 'AI generation cancelled';

  @override
  String noticeAiFailed(String reason) {
    return 'AI generation failed: $reason';
  }

  @override
  String get noticeNoTargets => 'Select at least one platform';

  @override
  String get noticeNoPending => 'No pending destinations';

  @override
  String get noticePublishPartial =>
      'Partially published — click Retry Failed Only (no duplicates!)';

  @override
  String get noticePublishSuccess =>
      'Published cleanly to all selected platforms!';

  @override
  String noticeImportedBatch(int count, int groups) {
    return 'Imported $count photos into $groups groups';
  }

  @override
  String noticeImportedBatchWithSkipped(int count, int skipped) {
    return 'Imported $count photos ($skipped unsupported skipped)';
  }

  @override
  String noticeImportUnsupportedOnly(int skipped) {
    return 'No supported photos found ($skipped unsupported skipped; JPEG/PNG/WebP only)';
  }

  @override
  String get noticeImportNoneFound => 'No images found in selection';

  @override
  String get noticeImportCancelled => 'Photo import cancelled';

  @override
  String get noticeImportFailed => 'Failed to import selected images';

  @override
  String get noticeMediaCoreUnavailable => 'Native media core is unavailable';

  @override
  String noticeGroupSplit(String groupTitle) {
    return 'Split into new group: $groupTitle';
  }

  @override
  String noticeGroupMerged(String sourceTitle, String targetTitle) {
    return 'Merged $sourceTitle into $targetTitle';
  }

  @override
  String noticeGroupsUnlocked(int count) {
    return 'Unlocked manual groups and re-clustered into $count groups';
  }

  @override
  String get noticeSiglipReady =>
      'SigLIP ONNX model is ready for CPU visual grouping';

  @override
  String get noticeSiglipDownloadCancelled => 'SigLIP model download cancelled';

  @override
  String noticeSiglipReembedded(int count) {
    return 'Updated visual embeddings for $count photos';
  }

  @override
  String tgOversizedWarning(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count originals exceed Telegram\'s 50 MB Bot API limit ($names)',
      one: '1 original exceeds Telegram\'s 50 MB Bot API limit ($names)',
    );
    return '$_temp0';
  }

  @override
  String get optionSkipOversizedOriginals => 'Skip originals over 50 MB';

  @override
  String get previewOversizedBadge => '> 50 MB';

  @override
  String get previewMore => 'more';

  @override
  String get previewLess => 'less';

  @override
  String get actionSyncBoards => 'Sync boards';

  @override
  String get actionSyncingBoards => 'Syncing…';

  @override
  String get settingsPinRefreshTokenLabel => 'Refresh token (optional)';

  @override
  String settingsPinBoardsSynced(int count) {
    return '$count boards cached';
  }

  @override
  String get deliveryPreparingMedia => 'Preparing media...';

  @override
  String get deliveryStagingTunnel => 'Staging via cloudflared tunnel...';

  @override
  String get deliveryTgWaitingForward =>
      'Post sent · waiting for discussion forward...';

  @override
  String get deliveryTgUploadingOriginals =>
      'Uploading originals to comments...';

  @override
  String get deliveryTgCommentTimeout =>
      'Post sent · discussion comment timed out (retry comment only)';

  @override
  String get deliveryTgPostedOversizedSkipped =>
      'Posted to Telegram (originals > 50 MB skipped)';

  @override
  String get deliveryIgPublishedTunnel =>
      'Published · cloudflared tunnel stopped';

  @override
  String get deliveryIgPublishedCleanupWarning =>
      'Published · could not delete R2 temp file (24h lifecycle applies)';

  @override
  String get deliveryIgTimeoutCleanupFailed =>
      'IG container timeout (could not confirm R2 deletion; 24h lifecycle applies)';

  @override
  String deliveryPinPublishedTrial(String board) {
    return 'Pinned to \"$board\" (Trial sandbox)';
  }

  @override
  String deliveryPinPublishedStandard(String board) {
    return 'Pinned to \"$board\" (Standard)';
  }

  @override
  String get historyTargetTgCommentFailed => 'TG (comments failed)';

  @override
  String historyTargetPartialFailed(String platform) {
    return '$platform Partial';
  }

  @override
  String get noticePublishFailed =>
      'Publish failed — check platform errors below';

  @override
  String get noticePublishCancelled => 'Publish cancelled';

  @override
  String noticeBoardsSynced(int count) {
    return 'Synced $count Pinterest boards';
  }

  @override
  String noticeBoardsSyncFailed(String reason) {
    return 'Could not sync Pinterest boards: $reason';
  }

  @override
  String get previewChannelSwitcherSemantics => 'Preview platform';

  @override
  String get previewDeviceSwitcherSemantics => 'Preview layout';

  @override
  String get settingsCanvasSemantics => 'Canvas color mode';

  @override
  String get settingsBrightnessSemantics => 'Theme brightness';

  @override
  String presetPillLabel(String name) {
    return '$name';
  }

  @override
  String get presetCustomLabel => 'Custom';

  @override
  String get presetNoPresets => 'No presets';

  @override
  String get presetTooltip => 'Switch account preset';

  @override
  String get presetDefaultSection => 'Default for new posts';

  @override
  String get presetApplyToPost => 'Apply to current post';

  @override
  String get presetManageAccounts => 'Manage accounts…';

  @override
  String routingTargetTooltip(String platform, String target) {
    return '$platform: $target';
  }

  @override
  String get routingNoAccount => 'Not set';

  @override
  String get routingNoChannel => 'No channel';

  @override
  String get routingManageChannels => 'Manage channels…';

  @override
  String get routingManageAccounts => 'Manage accounts…';

  @override
  String routingBotGroupLabel(String bot) {
    return 'Bot · $bot';
  }

  @override
  String get routingDiscussionLinked => 'Discussion linked';

  @override
  String get routingNoDiscussion => 'No discussion group';

  @override
  String get routingNoDiscussionOriginalsWarning =>
      'Selected channel has no linked discussion group — originals cannot be posted to comments.';

  @override
  String get routingSwitchDestinationTooltip => 'Switch destination';

  @override
  String get routingTrialBadge => 'Trial';

  @override
  String get routingStandardBadge => 'Standard';

  @override
  String duplicateSameDestinationNote(String destination) {
    return 'Already posted to $destination';
  }

  @override
  String duplicateOtherDestinationNote(String destination) {
    return 'Posted earlier to $destination — clear for current target';
  }

  @override
  String get settingsAccountsTitle => 'Accounts & Channels';

  @override
  String get settingsPresetsTitle => 'Quick Presets';

  @override
  String get settingsPresetsEmpty =>
      'No presets yet. Combine a Telegram channel, Instagram and Pinterest account for 1-click switching.';

  @override
  String get actionAddPreset => 'New preset';

  @override
  String get actionEditPreset => 'Edit';

  @override
  String get actionDeletePreset => 'Delete';

  @override
  String get presetNameLabel => 'Preset name';

  @override
  String get presetTelegramChannelLabel => 'Telegram channel';

  @override
  String get presetInstagramAccountLabel => 'Instagram account';

  @override
  String get presetPinterestAccountLabel => 'Pinterest account';

  @override
  String get presetNoneOption => 'None (keep default)';

  @override
  String get settingsTgBotsTitle => 'Telegram bots & channels';

  @override
  String get actionAddTgBot => 'Add bot';

  @override
  String get actionAddTgChannel => 'Add channel';

  @override
  String get settingsBotNameLabel => 'Bot label';

  @override
  String get settingsChannelNameLabel => 'Channel label';

  @override
  String get actionVerifyChannel => 'Verify channel';

  @override
  String get actionSetDefault => 'Set default';

  @override
  String get badgeDefault => 'Default';

  @override
  String get actionDeleteAccount => 'Delete';

  @override
  String get settingsNoTgChannels => 'No channels added under this bot yet.';

  @override
  String get settingsIgAccountsTitle => 'Instagram accounts';

  @override
  String get actionAddIgAccount => 'Add account';

  @override
  String get settingsPinAccountsTitle => 'Pinterest accounts';

  @override
  String get actionAddPinAccount => 'Add account';

  @override
  String get settingsAccountLabelField => 'Account label';

  @override
  String get settingsConfirmDeleteAccountTitle => 'Delete account?';

  @override
  String settingsConfirmDeleteBotBody(int count) {
    return 'This bot has $count linked channels that will also be removed, and its token will be cleared from the Vault.';
  }

  @override
  String get settingsConfirmDeleteAccountBody =>
      'Saved credentials for this account will be cleared from the Vault.';

  @override
  String get actionConfirmDelete => 'Delete';

  @override
  String get noticeAccountAdded => 'Account added';

  @override
  String get noticeAccountDeleted => 'Account removed';

  @override
  String get noticeTelegramChannelAdded => 'Telegram channel added';

  @override
  String get noticeTelegramChannelDeleted => 'Telegram channel removed';

  @override
  String get noticePresetSaved => 'Preset saved';

  @override
  String get noticePresetDeleted => 'Preset removed';

  @override
  String noticePresetApplied(String name) {
    return 'Applied preset: $name';
  }

  @override
  String noticePresetDefaultChanged(String name) {
    return 'Default preset: $name';
  }

  @override
  String historyTargetWithDestination(String platform, String destination) {
    return '$platform · $destination';
  }
}
