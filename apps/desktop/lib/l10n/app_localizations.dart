import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// Product name
  ///
  /// In en, this message translates to:
  /// **'FinePost'**
  String get appName;

  /// No description provided for @appLogoBadge.
  ///
  /// In en, this message translates to:
  /// **'FP'**
  String get appLogoBadge;

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Filter groups, tags, camera...'**
  String get searchPlaceholder;

  /// No description provided for @aiStatusPill.
  ///
  /// In en, this message translates to:
  /// **'Ollama · {model}'**
  String aiStatusPill(String model);

  /// No description provided for @aiStatusTooltip.
  ///
  /// In en, this message translates to:
  /// **'Local Ollama OpenAI-compatible server'**
  String get aiStatusTooltip;

  /// No description provided for @actionImportPhotos.
  ///
  /// In en, this message translates to:
  /// **'+ Import Photos'**
  String get actionImportPhotos;

  /// No description provided for @actionImportFiles.
  ///
  /// In en, this message translates to:
  /// **'Import Files…'**
  String get actionImportFiles;

  /// No description provided for @actionImportFolder.
  ///
  /// In en, this message translates to:
  /// **'Import Folder…'**
  String get actionImportFolder;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @importProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Importing photos ({done} / {total})…'**
  String importProgressLabel(int done, int total);

  /// No description provided for @actionTextPost.
  ///
  /// In en, this message translates to:
  /// **'+ Text Post'**
  String get actionTextPost;

  /// No description provided for @tooltipToggleCanvas.
  ///
  /// In en, this message translates to:
  /// **'Toggle Neutral Canvas / Dynamic Material You (M)'**
  String get tooltipToggleCanvas;

  /// No description provided for @tooltipShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts (?)'**
  String get tooltipShortcuts;

  /// No description provided for @navStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get navStudio;

  /// No description provided for @navHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get navHistory;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get navKeys;

  /// No description provided for @pageTitleHistory.
  ///
  /// In en, this message translates to:
  /// **'Publish History'**
  String get pageTitleHistory;

  /// No description provided for @pageTitleSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get pageTitleSettings;

  /// No description provided for @groupsLabel.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groupsLabel;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get noMatches;

  /// No description provided for @noMatchesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Try clearing the filter or create a new post.'**
  String get noMatchesSubtitle;

  /// No description provided for @emptyWorkspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'No photos yet'**
  String get emptyWorkspaceTitle;

  /// No description provided for @emptyWorkspaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Import photos or a folder, or create a text-only post to get started.'**
  String get emptyWorkspaceSubtitle;

  /// No description provided for @actionClearFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear filter'**
  String get actionClearFilter;

  /// No description provided for @groupTextShort.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get groupTextShort;

  /// No description provided for @groupTooltip.
  ///
  /// In en, this message translates to:
  /// **'{title} · {count} photos'**
  String groupTooltip(String title, int count);

  /// No description provided for @groupTooltipTextOnly.
  ///
  /// In en, this message translates to:
  /// **'{title} · Text only'**
  String groupTooltipTextOnly(String title);

  /// No description provided for @duplicatePhotoTooltip.
  ///
  /// In en, this message translates to:
  /// **'Contains duplicate photo'**
  String get duplicatePhotoTooltip;

  /// No description provided for @duplicateBadgeShort.
  ///
  /// In en, this message translates to:
  /// **'DUP'**
  String get duplicateBadgeShort;

  /// No description provided for @duplicateBadge.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateBadge;

  /// No description provided for @autoGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Auto-group'**
  String get autoGroupLabel;

  /// No description provided for @autoGroupPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String autoGroupPercent(int percent);

  /// No description provided for @autoGroupSliderSemantics.
  ///
  /// In en, this message translates to:
  /// **'Auto-group sensitivity'**
  String get autoGroupSliderSemantics;

  /// No description provided for @photoDragTooltip.
  ///
  /// In en, this message translates to:
  /// **'{fileName} · Drag to reorder or move to another group'**
  String photoDragTooltip(String fileName);

  /// No description provided for @actionCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get actionCover;

  /// No description provided for @actionSetCover.
  ///
  /// In en, this message translates to:
  /// **'Set cover'**
  String get actionSetCover;

  /// No description provided for @actionReorderLeft.
  ///
  /// In en, this message translates to:
  /// **'Move photo left'**
  String get actionReorderLeft;

  /// No description provided for @actionReorderRight.
  ///
  /// In en, this message translates to:
  /// **'Move photo right'**
  String get actionReorderRight;

  /// No description provided for @actionSplitGroup.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get actionSplitGroup;

  /// No description provided for @tooltipSplitGroup.
  ///
  /// In en, this message translates to:
  /// **'Split group at selected photo'**
  String get tooltipSplitGroup;

  /// No description provided for @actionMergeGroup.
  ///
  /// In en, this message translates to:
  /// **'Merge…'**
  String get actionMergeGroup;

  /// No description provided for @tooltipMergeGroup.
  ///
  /// In en, this message translates to:
  /// **'Merge another group into this post'**
  String get tooltipMergeGroup;

  /// No description provided for @actionUnlockGroups.
  ///
  /// In en, this message translates to:
  /// **'Unlock auto-group'**
  String get actionUnlockGroups;

  /// No description provided for @tooltipUnlockGroups.
  ///
  /// In en, this message translates to:
  /// **'Unlock manual groups and re-cluster automatically'**
  String get tooltipUnlockGroups;

  /// No description provided for @groupLockedBadge.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get groupLockedBadge;

  /// No description provided for @exifGpsStripped.
  ///
  /// In en, this message translates to:
  /// **'GPS stripped'**
  String get exifGpsStripped;

  /// No description provided for @exifGpsKept.
  ///
  /// In en, this message translates to:
  /// **'GPS kept'**
  String get exifGpsKept;

  /// No description provided for @moveToPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Move to…'**
  String get moveToPlaceholder;

  /// No description provided for @moveToSemantics.
  ///
  /// In en, this message translates to:
  /// **'Move active photo to another group'**
  String get moveToSemantics;

  /// No description provided for @igFrameShort.
  ///
  /// In en, this message translates to:
  /// **'IG'**
  String get igFrameShort;

  /// No description provided for @cropOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get cropOriginal;

  /// No description provided for @crop4x5.
  ///
  /// In en, this message translates to:
  /// **'4:5'**
  String get crop4x5;

  /// No description provided for @crop1x1.
  ///
  /// In en, this message translates to:
  /// **'1:1'**
  String get crop1x1;

  /// No description provided for @cropFitWhite.
  ///
  /// In en, this message translates to:
  /// **'Fit White'**
  String get cropFitWhite;

  /// No description provided for @cropFitBlur.
  ///
  /// In en, this message translates to:
  /// **'Fit Blur'**
  String get cropFitBlur;

  /// No description provided for @cropGridTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rule of thirds grid'**
  String get cropGridTooltip;

  /// No description provided for @publishToLabel.
  ///
  /// In en, this message translates to:
  /// **'Publish to'**
  String get publishToLabel;

  /// No description provided for @demoIgError.
  ///
  /// In en, this message translates to:
  /// **'Demo IG error'**
  String get demoIgError;

  /// No description provided for @platformTelegram.
  ///
  /// In en, this message translates to:
  /// **'Telegram'**
  String get platformTelegram;

  /// No description provided for @platformInstagram.
  ///
  /// In en, this message translates to:
  /// **'Instagram'**
  String get platformInstagram;

  /// No description provided for @platformPinterest.
  ///
  /// In en, this message translates to:
  /// **'Pinterest'**
  String get platformPinterest;

  /// No description provided for @platformDisabledNoPhoto.
  ///
  /// In en, this message translates to:
  /// **'Requires at least one photo'**
  String get platformDisabledNoPhoto;

  /// No description provided for @optionTgOriginals.
  ///
  /// In en, this message translates to:
  /// **'Attach originals in comments · TG'**
  String get optionTgOriginals;

  /// No description provided for @optionStripGps.
  ///
  /// In en, this message translates to:
  /// **'Strip GPS'**
  String get optionStripGps;

  /// No description provided for @optionExifToAi.
  ///
  /// In en, this message translates to:
  /// **'Camera EXIF → AI'**
  String get optionExifToAi;

  /// No description provided for @localAiLabel.
  ///
  /// In en, this message translates to:
  /// **'Local AI'**
  String get localAiLabel;

  /// No description provided for @aiStyleSemantics.
  ///
  /// In en, this message translates to:
  /// **'AI style'**
  String get aiStyleSemantics;

  /// No description provided for @styleEditorial.
  ///
  /// In en, this message translates to:
  /// **'Editorial'**
  String get styleEditorial;

  /// No description provided for @styleMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get styleMinimal;

  /// No description provided for @styleStorytelling.
  ///
  /// In en, this message translates to:
  /// **'Storytelling'**
  String get styleStorytelling;

  /// No description provided for @stylePhotojournalism.
  ///
  /// In en, this message translates to:
  /// **'Photojournalism'**
  String get stylePhotojournalism;

  /// No description provided for @styleCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get styleCustom;

  /// No description provided for @actionGenerateAi.
  ///
  /// In en, this message translates to:
  /// **'Generate with AI'**
  String get actionGenerateAi;

  /// No description provided for @actionGeneratingAi.
  ///
  /// In en, this message translates to:
  /// **'Generating…'**
  String get actionGeneratingAi;

  /// No description provided for @actionRegeneratePlatform.
  ///
  /// In en, this message translates to:
  /// **'Regenerate {platform}'**
  String actionRegeneratePlatform(String platform);

  /// No description provided for @actionRegenerateHashtags.
  ///
  /// In en, this message translates to:
  /// **'Regenerate hashtags'**
  String get actionRegenerateHashtags;

  /// No description provided for @actionDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get actionDismiss;

  /// No description provided for @aiProgressPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing photos ({done} / {total})…'**
  String aiProgressPreparing(int done, int total);

  /// No description provided for @aiProgressGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating via {model}…'**
  String aiProgressGenerating(String model);

  /// No description provided for @aiProgressRegeneratingPlatform.
  ///
  /// In en, this message translates to:
  /// **'Regenerating {platform} via {model}…'**
  String aiProgressRegeneratingPlatform(String platform, String model);

  /// No description provided for @aiProgressRegeneratingHashtags.
  ///
  /// In en, this message translates to:
  /// **'Regenerating hashtags via {model}…'**
  String aiProgressRegeneratingHashtags(String model);

  /// No description provided for @aiContextHintPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Add context for AI'**
  String get aiContextHintPlaceholder;

  /// No description provided for @telegramCaptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Telegram caption'**
  String get telegramCaptionLabel;

  /// No description provided for @instagramCaptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram caption'**
  String get instagramCaptionLabel;

  /// No description provided for @hashtagsLabel.
  ///
  /// In en, this message translates to:
  /// **'Hashtags'**
  String get hashtagsLabel;

  /// No description provided for @pinTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Pin title'**
  String get pinTitleLabel;

  /// No description provided for @pinDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Pin description'**
  String get pinDescriptionLabel;

  /// No description provided for @pinBoardSemantics.
  ///
  /// In en, this message translates to:
  /// **'Pinterest board'**
  String get pinBoardSemantics;

  /// No description provided for @optionPinterestAll.
  ///
  /// In en, this message translates to:
  /// **'All photos as separate pins'**
  String get optionPinterestAll;

  /// No description provided for @statusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get statusReady;

  /// No description provided for @statusPublished.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get statusPublished;

  /// No description provided for @statusSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get statusSending;

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get statusFailed;

  /// No description provided for @statusReviewDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Review duplicate'**
  String get statusReviewDuplicate;

  /// No description provided for @statusNoTargets.
  ///
  /// In en, this message translates to:
  /// **'No targets'**
  String get statusNoTargets;

  /// No description provided for @actionPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get actionPublish;

  /// No description provided for @actionRetryFailedOnly.
  ///
  /// In en, this message translates to:
  /// **'Retry Failed Only'**
  String get actionRetryFailedOnly;

  /// No description provided for @deliveryStagingR2.
  ///
  /// In en, this message translates to:
  /// **'Staging via Cloudflare R2...'**
  String get deliveryStagingR2;

  /// No description provided for @deliveryUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading...'**
  String get deliveryUploading;

  /// No description provided for @deliveryIgTimeout.
  ///
  /// In en, this message translates to:
  /// **'IG container timeout (R2 temp file deleted)'**
  String get deliveryIgTimeout;

  /// No description provided for @deliveryTgPosted.
  ///
  /// In en, this message translates to:
  /// **'Posted to Telegram'**
  String get deliveryTgPosted;

  /// No description provided for @deliveryTgPostedWithOriginals.
  ///
  /// In en, this message translates to:
  /// **'Posted + {count} originals in comments'**
  String deliveryTgPostedWithOriginals(int count);

  /// No description provided for @deliveryIgPublished.
  ///
  /// In en, this message translates to:
  /// **'Published · R2 staged object cleaned'**
  String get deliveryIgPublished;

  /// No description provided for @deliveryPinPublished.
  ///
  /// In en, this message translates to:
  /// **'Pinned to \"{board}\"'**
  String deliveryPinPublished(String board);

  /// No description provided for @livePreviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get livePreviewSubtitle;

  /// No description provided for @previewDevicePhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get previewDevicePhone;

  /// No description provided for @previewDeviceWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get previewDeviceWide;

  /// No description provided for @previewAccountStudio.
  ///
  /// In en, this message translates to:
  /// **'FinePost Studio'**
  String get previewAccountStudio;

  /// No description provided for @previewAccountIgHandle.
  ///
  /// In en, this message translates to:
  /// **'finepost_studio'**
  String get previewAccountIgHandle;

  /// No description provided for @previewPublicChannel.
  ///
  /// In en, this message translates to:
  /// **'Public channel'**
  String get previewPublicChannel;

  /// No description provided for @previewChannelPostMeta.
  ///
  /// In en, this message translates to:
  /// **'{time} · Channel post'**
  String previewChannelPostMeta(String time);

  /// No description provided for @previewOffBadge.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get previewOffBadge;

  /// No description provided for @previewDiscussionSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Discussion · 1 original} other{Discussion · {count} originals}}'**
  String previewDiscussionSummary(int count);

  /// No description provided for @previewAutoReplySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-reply to forwarded post'**
  String get previewAutoReplySubtitle;

  /// No description provided for @previewNoCommentAttachments.
  ///
  /// In en, this message translates to:
  /// **'No attachments in comments'**
  String get previewNoCommentAttachments;

  /// No description provided for @previewPrevPhoto.
  ///
  /// In en, this message translates to:
  /// **'Previous photo'**
  String get previewPrevPhoto;

  /// No description provided for @previewNextPhoto.
  ///
  /// In en, this message translates to:
  /// **'Next photo'**
  String get previewNextPhoto;

  /// No description provided for @previewPhotoIndex.
  ///
  /// In en, this message translates to:
  /// **'{current} / {total}'**
  String previewPhotoIndex(int current, int total);

  /// No description provided for @previewPhotoTooltip.
  ///
  /// In en, this message translates to:
  /// **'Photo {index}'**
  String previewPhotoTooltip(int index);

  /// No description provided for @previewPinCoverOnly.
  ///
  /// In en, this message translates to:
  /// **'Cover only'**
  String get previewPinCoverOnly;

  /// No description provided for @previewPinOfTotal.
  ///
  /// In en, this message translates to:
  /// **'Pin {current} of {total}'**
  String previewPinOfTotal(int current, int total);

  /// No description provided for @previewMoreFromBoard.
  ///
  /// In en, this message translates to:
  /// **'More from {board}'**
  String previewMoreFromBoard(String board);

  /// No description provided for @previewTextOnlyTag.
  ///
  /// In en, this message translates to:
  /// **'Just now · Text only'**
  String get previewTextOnlyTag;

  /// No description provided for @previewJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get previewJustNow;

  /// No description provided for @fileSizeMb.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String fileSizeMb(String size);

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'Publish History & Duplicate Guard Index'**
  String get historyTitle;

  /// No description provided for @historyMeta.
  ///
  /// In en, this message translates to:
  /// **'{count} photos · {date}'**
  String historyMeta(int count, String date);

  /// No description provided for @historyMetaTextOnly.
  ///
  /// In en, this message translates to:
  /// **'Text post · {date}'**
  String historyMetaTextOnly(String date);

  /// No description provided for @historyTargetTg.
  ///
  /// In en, this message translates to:
  /// **'TG'**
  String get historyTargetTg;

  /// No description provided for @historyTargetTgOrig.
  ///
  /// In en, this message translates to:
  /// **'TG + Orig'**
  String get historyTargetTgOrig;

  /// No description provided for @historyTargetTgOk.
  ///
  /// In en, this message translates to:
  /// **'TG OK'**
  String get historyTargetTgOk;

  /// No description provided for @historyTargetIg.
  ///
  /// In en, this message translates to:
  /// **'IG'**
  String get historyTargetIg;

  /// No description provided for @historyTargetIgFailed.
  ///
  /// In en, this message translates to:
  /// **'IG Failed (Retryable)'**
  String get historyTargetIgFailed;

  /// No description provided for @historyTargetPin.
  ///
  /// In en, this message translates to:
  /// **'Pinterest'**
  String get historyTargetPin;

  /// No description provided for @historyTargetFailed.
  ///
  /// In en, this message translates to:
  /// **'{platform} Failed'**
  String historyTargetFailed(String platform);

  /// No description provided for @settingsLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageLabel;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @settingsLanguageRu.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get settingsLanguageRu;

  /// No description provided for @settingsStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Local storage'**
  String get settingsStorageTitle;

  /// No description provided for @settingsStorageVaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Secret vault'**
  String get settingsStorageVaultLabel;

  /// No description provided for @settingsStorageSqliteReady.
  ///
  /// In en, this message translates to:
  /// **'SQLite ready'**
  String get settingsStorageSqliteReady;

  /// No description provided for @settingsStorageMemoryOnly.
  ///
  /// In en, this message translates to:
  /// **'In memory only'**
  String get settingsStorageMemoryOnly;

  /// No description provided for @settingsDefaultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Publishing & EXIF defaults'**
  String get settingsDefaultsTitle;

  /// No description provided for @settingsDefaultsDesc.
  ///
  /// In en, this message translates to:
  /// **'These settings apply to new posts.'**
  String get settingsDefaultsDesc;

  /// No description provided for @settingsDefaultStripGps.
  ///
  /// In en, this message translates to:
  /// **'Remove GPS coordinates'**
  String get settingsDefaultStripGps;

  /// No description provided for @settingsDefaultExifToAi.
  ///
  /// In en, this message translates to:
  /// **'Include camera EXIF in AI prompts'**
  String get settingsDefaultExifToAi;

  /// No description provided for @settingsDefaultTgOriginals.
  ///
  /// In en, this message translates to:
  /// **'Attach originals in Telegram comments'**
  String get settingsDefaultTgOriginals;

  /// No description provided for @settingsDefaultPinterestAll.
  ///
  /// In en, this message translates to:
  /// **'Create a separate pin for each photo'**
  String get settingsDefaultPinterestAll;

  /// No description provided for @settingsAiApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key (optional)'**
  String get settingsAiApiKeyLabel;

  /// No description provided for @settingsAiCustomModelHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a model name'**
  String get settingsAiCustomModelHint;

  /// No description provided for @actionTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get actionTestConnection;

  /// No description provided for @actionTestingConnection.
  ///
  /// In en, this message translates to:
  /// **'Testing connection…'**
  String get actionTestingConnection;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClear;

  /// No description provided for @actionShowSecret.
  ///
  /// In en, this message translates to:
  /// **'Show secret'**
  String get actionShowSecret;

  /// No description provided for @actionHideSecret.
  ///
  /// In en, this message translates to:
  /// **'Hide secret'**
  String get actionHideSecret;

  /// No description provided for @settingsSecretSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get settingsSecretSaved;

  /// No description provided for @settingsSecretNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get settingsSecretNotSet;

  /// No description provided for @settingsSecretPlaceholderSaved.
  ///
  /// In en, this message translates to:
  /// **'Enter a new value to replace the saved one'**
  String get settingsSecretPlaceholderSaved;

  /// No description provided for @settingsTgSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Telegram bot'**
  String get settingsTgSectionTitle;

  /// No description provided for @settingsTgBotTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Bot token'**
  String get settingsTgBotTokenLabel;

  /// No description provided for @settingsTgChannelLabel.
  ///
  /// In en, this message translates to:
  /// **'Channel @username or ID'**
  String get settingsTgChannelLabel;

  /// No description provided for @settingsTgDiscussionLabel.
  ///
  /// In en, this message translates to:
  /// **'Discussion group ID'**
  String get settingsTgDiscussionLabel;

  /// No description provided for @settingsTgDiscussionHint.
  ///
  /// In en, this message translates to:
  /// **'Detected when you test the channel connection'**
  String get settingsTgDiscussionHint;

  /// No description provided for @settingsIgSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Instagram'**
  String get settingsIgSectionTitle;

  /// No description provided for @settingsIgTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Long-lived access token'**
  String get settingsIgTokenLabel;

  /// No description provided for @settingsIgUserIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram user ID'**
  String get settingsIgUserIdLabel;

  /// No description provided for @settingsIgAppIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram app ID'**
  String get settingsIgAppIdLabel;

  /// No description provided for @settingsIgAppSecretLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram app secret'**
  String get settingsIgAppSecretLabel;

  /// No description provided for @settingsPinSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Pinterest'**
  String get settingsPinSectionTitle;

  /// No description provided for @settingsPinAppIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Pinterest app ID'**
  String get settingsPinAppIdLabel;

  /// No description provided for @settingsPinAppSecretLabel.
  ///
  /// In en, this message translates to:
  /// **'Pinterest app secret'**
  String get settingsPinAppSecretLabel;

  /// No description provided for @settingsPinTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Access token'**
  String get settingsPinTokenLabel;

  /// No description provided for @settingsPinAccessTierLabel.
  ///
  /// In en, this message translates to:
  /// **'Access level'**
  String get settingsPinAccessTierLabel;

  /// No description provided for @settingsPinTierTrial.
  ///
  /// In en, this message translates to:
  /// **'Trial (sandbox)'**
  String get settingsPinTierTrial;

  /// No description provided for @settingsPinTierStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get settingsPinTierStandard;

  /// No description provided for @settingsR2AccountIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Cloudflare account ID'**
  String get settingsR2AccountIdLabel;

  /// No description provided for @settingsR2BucketLabel.
  ///
  /// In en, this message translates to:
  /// **'Bucket name'**
  String get settingsR2BucketLabel;

  /// No description provided for @settingsR2PublicUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Public base URL (HTTPS)'**
  String get settingsR2PublicUrlLabel;

  /// No description provided for @settingsR2AccessKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Access key ID'**
  String get settingsR2AccessKeyLabel;

  /// No description provided for @settingsR2SecretKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Secret access key'**
  String get settingsR2SecretKeyLabel;

  /// No description provided for @settingsCloudflaredPathLabel.
  ///
  /// In en, this message translates to:
  /// **'Path to cloudflared'**
  String get settingsCloudflaredPathLabel;

  /// No description provided for @settingsCloudflaredPathHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to find cloudflared in PATH'**
  String get settingsCloudflaredPathHint;

  /// No description provided for @settingsStatusConfigured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get settingsStatusConfigured;

  /// No description provided for @settingsStatusNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get settingsStatusNotConfigured;

  /// No description provided for @settingsStatusStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard Access'**
  String get settingsStatusStandard;

  /// No description provided for @settingsStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get settingsStatusError;

  /// No description provided for @noticeSecretSaved.
  ///
  /// In en, this message translates to:
  /// **'Secret saved'**
  String get noticeSecretSaved;

  /// No description provided for @noticeSecretCleared.
  ///
  /// In en, this message translates to:
  /// **'Secret removed'**
  String get noticeSecretCleared;

  /// No description provided for @noticeConnectionOk.
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get noticeConnectionOk;

  /// No description provided for @noticeConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get noticeConnectionFailed;

  /// No description provided for @noticePersistenceError.
  ///
  /// In en, this message translates to:
  /// **'Could not save changes locally'**
  String get noticePersistenceError;

  /// No description provided for @settingsAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance & Color Accuracy'**
  String get settingsAppearanceTitle;

  /// No description provided for @settingsAppearanceDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose between a strictly neutral surface for color-critical photo grading, or Material You dynamic tinting adapted to your active photo series.'**
  String get settingsAppearanceDesc;

  /// No description provided for @settingsCanvasNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral Canvas'**
  String get settingsCanvasNeutral;

  /// No description provided for @settingsCanvasDynamic.
  ///
  /// In en, this message translates to:
  /// **'Dynamic Material You'**
  String get settingsCanvasDynamic;

  /// No description provided for @settingsBrightnessDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsBrightnessDark;

  /// No description provided for @settingsBrightnessLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsBrightnessLight;

  /// No description provided for @settingsAiTitle.
  ///
  /// In en, this message translates to:
  /// **'Local AI Backend (OpenAI-Compatible)'**
  String get settingsAiTitle;

  /// No description provided for @settingsAiUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'AI Base URL'**
  String get settingsAiUrlLabel;

  /// No description provided for @settingsAiModelLabel.
  ///
  /// In en, this message translates to:
  /// **'VLM Model'**
  String get settingsAiModelLabel;

  /// No description provided for @settingsAiModelGemma4b.
  ///
  /// In en, this message translates to:
  /// **'gemma4:e4b (Recommended · Variable Aspect)'**
  String get settingsAiModelGemma4b;

  /// No description provided for @settingsAiModelGemma2b.
  ///
  /// In en, this message translates to:
  /// **'gemma4:e2b (Fast · AMD iGPU / CPU)'**
  String get settingsAiModelGemma2b;

  /// No description provided for @settingsAiModelQwen4b.
  ///
  /// In en, this message translates to:
  /// **'qwen3-vl:4b (Strong OCR & Details)'**
  String get settingsAiModelQwen4b;

  /// No description provided for @settingsAiFootNote.
  ///
  /// In en, this message translates to:
  /// **'Auto-grouping runs locally on CPU via quantized SigLIP ONNX (~45 ms/photo, never wakes dGPU).'**
  String get settingsAiFootNote;

  /// No description provided for @settingsPlatformsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected Platforms (Encrypted Keyring)'**
  String get settingsPlatformsTitle;

  /// No description provided for @settingsPlatformTgRow.
  ///
  /// In en, this message translates to:
  /// **'Telegram Bot + Discussion Group'**
  String get settingsPlatformTgRow;

  /// No description provided for @settingsPlatformIgRow.
  ///
  /// In en, this message translates to:
  /// **'Instagram Login API (60d auto-refresh)'**
  String get settingsPlatformIgRow;

  /// No description provided for @settingsPlatformPinRow.
  ///
  /// In en, this message translates to:
  /// **'Pinterest API v5'**
  String get settingsPlatformPinRow;

  /// No description provided for @settingsStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsStatusConnected;

  /// No description provided for @settingsStatusTrial.
  ///
  /// In en, this message translates to:
  /// **'Trial Access'**
  String get settingsStatusTrial;

  /// No description provided for @settingsStagingTitle.
  ///
  /// In en, this message translates to:
  /// **'Instagram Media Staging'**
  String get settingsStagingTitle;

  /// No description provided for @settingsStagingR2.
  ///
  /// In en, this message translates to:
  /// **'Cloudflare R2 (Primary · Auto-delete after publish)'**
  String get settingsStagingR2;

  /// No description provided for @settingsStagingTunnel.
  ///
  /// In en, this message translates to:
  /// **'cloudflared Quick Tunnel (Local Fallback)'**
  String get settingsStagingTunnel;

  /// No description provided for @settingsStagingFootNote.
  ///
  /// In en, this message translates to:
  /// **'Temporary files are removed immediately in finally + backed by 24h bucket lifecycle rule.'**
  String get settingsStagingFootNote;

  /// No description provided for @settingsSiglipTitle.
  ///
  /// In en, this message translates to:
  /// **'Local Visual Grouping (SigLIP ONNX CPU)'**
  String get settingsSiglipTitle;

  /// No description provided for @settingsSiglipEngineCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU-only native core'**
  String get settingsSiglipEngineCpu;

  /// No description provided for @settingsSiglipEngineUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Native core unavailable'**
  String get settingsSiglipEngineUnavailable;

  /// No description provided for @settingsSiglipStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Model ready'**
  String get settingsSiglipStatusReady;

  /// No description provided for @settingsSiglipStatusDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get settingsSiglipStatusDownloading;

  /// No description provided for @settingsSiglipStatusNotDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Not downloaded — using fast visual fallback'**
  String get settingsSiglipStatusNotDownloaded;

  /// No description provided for @settingsSiglipStatusError.
  ///
  /// In en, this message translates to:
  /// **'Model error'**
  String get settingsSiglipStatusError;

  /// No description provided for @settingsSiglipDesc.
  ///
  /// In en, this message translates to:
  /// **'Computes quantized SigLIP visual embeddings strictly on CPU without waking dGPU. Until downloaded, grouping uses a fast local histogram fallback.'**
  String get settingsSiglipDesc;

  /// No description provided for @actionDownloadSiglip.
  ///
  /// In en, this message translates to:
  /// **'Download SigLIP (~95 MB)'**
  String get actionDownloadSiglip;

  /// No description provided for @actionReembedWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Re-embed workspace'**
  String get actionReembedWorkspace;

  /// No description provided for @siglipReembeddingProgress.
  ///
  /// In en, this message translates to:
  /// **'Re-embedding ({done} / {total})…'**
  String siglipReembeddingProgress(int done, int total);

  /// No description provided for @siglipDownloadProgress.
  ///
  /// In en, this message translates to:
  /// **'{downloaded} / {total} MB'**
  String siglipDownloadProgress(String downloaded, String total);

  /// No description provided for @shortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get shortcutsTitle;

  /// No description provided for @shortcutsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard-first navigation with full mouse parity'**
  String get shortcutsSubtitle;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @shortcutNextPrevGroup.
  ///
  /// In en, this message translates to:
  /// **'Next / prev group'**
  String get shortcutNextPrevGroup;

  /// No description provided for @shortcutNextPrevPhoto.
  ///
  /// In en, this message translates to:
  /// **'Next / prev photo'**
  String get shortcutNextPrevPhoto;

  /// No description provided for @shortcutFocusTraverse.
  ///
  /// In en, this message translates to:
  /// **'Move focus between controls'**
  String get shortcutFocusTraverse;

  /// No description provided for @shortcutCycleChannel.
  ///
  /// In en, this message translates to:
  /// **'Switch preview channel'**
  String get shortcutCycleChannel;

  /// No description provided for @shortcutFocusSearch.
  ///
  /// In en, this message translates to:
  /// **'Focus filter search'**
  String get shortcutFocusSearch;

  /// No description provided for @shortcutGenerateAi.
  ///
  /// In en, this message translates to:
  /// **'Generate AI captions'**
  String get shortcutGenerateAi;

  /// No description provided for @shortcutPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish / retry active post'**
  String get shortcutPublish;

  /// No description provided for @shortcutToggleCanvas.
  ///
  /// In en, this message translates to:
  /// **'Neutral / Dynamic theme'**
  String get shortcutToggleCanvas;

  /// No description provided for @shortcutSetCover.
  ///
  /// In en, this message translates to:
  /// **'Set active photo as cover'**
  String get shortcutSetCover;

  /// No description provided for @shortcutToggleHelp.
  ///
  /// In en, this message translates to:
  /// **'Toggle shortcuts overlay'**
  String get shortcutToggleHelp;

  /// No description provided for @shortcutEscape.
  ///
  /// In en, this message translates to:
  /// **'Close dialog / clear focus'**
  String get shortcutEscape;

  /// No description provided for @shortcutOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get shortcutOr;

  /// No description provided for @noticeThemeDynamic.
  ///
  /// In en, this message translates to:
  /// **'Theme: Dynamic Material You (from active group)'**
  String get noticeThemeDynamic;

  /// No description provided for @noticeThemeNeutral.
  ///
  /// In en, this message translates to:
  /// **'Theme: Neutral Color-Accurate Canvas'**
  String get noticeThemeNeutral;

  /// No description provided for @noticeCoverSet.
  ///
  /// In en, this message translates to:
  /// **'Set {fileName} as group cover'**
  String noticeCoverSet(String fileName);

  /// No description provided for @noticeClusterSplit.
  ///
  /// In en, this message translates to:
  /// **'Re-clustered in RAM: split 1 distinct frame into a new group'**
  String get noticeClusterSplit;

  /// No description provided for @noticeClusterMerged.
  ///
  /// In en, this message translates to:
  /// **'Re-clustered in RAM: merged similar frames back'**
  String get noticeClusterMerged;

  /// No description provided for @noticeMovedPhoto.
  ///
  /// In en, this message translates to:
  /// **'Moved {fileName} → {groupTitle}'**
  String noticeMovedPhoto(String fileName, String groupTitle);

  /// No description provided for @noticeImportedPhoto.
  ///
  /// In en, this message translates to:
  /// **'Imported 1 photo (CPU SigLIP embedding: 44 ms)'**
  String get noticeImportedPhoto;

  /// No description provided for @noticeCreatedTextPost.
  ///
  /// In en, this message translates to:
  /// **'Created text-only post (Instagram/Pinterest disabled without photo)'**
  String get noticeCreatedTextPost;

  /// No description provided for @noticeAiGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating ({style}) via Ollama {model}...'**
  String noticeAiGenerating(String style, String model);

  /// No description provided for @noticeAiUpdated.
  ///
  /// In en, this message translates to:
  /// **'AI captions & hashtags updated'**
  String get noticeAiUpdated;

  /// No description provided for @noticeAiPlatformUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {platform} draft with AI'**
  String noticeAiPlatformUpdated(String platform);

  /// No description provided for @noticeAiHashtagsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {platform} hashtags with AI'**
  String noticeAiHashtagsUpdated(String platform);

  /// No description provided for @noticeAiCancelled.
  ///
  /// In en, this message translates to:
  /// **'AI generation cancelled'**
  String get noticeAiCancelled;

  /// No description provided for @noticeAiFailed.
  ///
  /// In en, this message translates to:
  /// **'AI generation failed: {reason}'**
  String noticeAiFailed(String reason);

  /// No description provided for @noticeNoTargets.
  ///
  /// In en, this message translates to:
  /// **'Select at least one platform'**
  String get noticeNoTargets;

  /// No description provided for @noticeNoPending.
  ///
  /// In en, this message translates to:
  /// **'No pending destinations'**
  String get noticeNoPending;

  /// No description provided for @noticePublishPartial.
  ///
  /// In en, this message translates to:
  /// **'Partially published — click Retry Failed Only (no duplicates!)'**
  String get noticePublishPartial;

  /// No description provided for @noticePublishSuccess.
  ///
  /// In en, this message translates to:
  /// **'Published cleanly to all selected platforms!'**
  String get noticePublishSuccess;

  /// No description provided for @noticeImportedBatch.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} photos into {groups} groups'**
  String noticeImportedBatch(int count, int groups);

  /// No description provided for @noticeImportedBatchWithSkipped.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} photos ({skipped} unsupported skipped)'**
  String noticeImportedBatchWithSkipped(int count, int skipped);

  /// No description provided for @noticeImportUnsupportedOnly.
  ///
  /// In en, this message translates to:
  /// **'No supported photos found ({skipped} unsupported skipped; JPEG/PNG/WebP only)'**
  String noticeImportUnsupportedOnly(int skipped);

  /// No description provided for @noticeImportNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No images found in selection'**
  String get noticeImportNoneFound;

  /// No description provided for @noticeImportCancelled.
  ///
  /// In en, this message translates to:
  /// **'Photo import cancelled'**
  String get noticeImportCancelled;

  /// No description provided for @noticeImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to import selected images'**
  String get noticeImportFailed;

  /// No description provided for @noticeMediaCoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Native media core is unavailable'**
  String get noticeMediaCoreUnavailable;

  /// No description provided for @noticeGroupSplit.
  ///
  /// In en, this message translates to:
  /// **'Split into new group: {groupTitle}'**
  String noticeGroupSplit(String groupTitle);

  /// No description provided for @noticeGroupMerged.
  ///
  /// In en, this message translates to:
  /// **'Merged {sourceTitle} into {targetTitle}'**
  String noticeGroupMerged(String sourceTitle, String targetTitle);

  /// No description provided for @noticeGroupsUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked manual groups and re-clustered into {count} groups'**
  String noticeGroupsUnlocked(int count);

  /// No description provided for @noticeSiglipReady.
  ///
  /// In en, this message translates to:
  /// **'SigLIP ONNX model is ready for CPU visual grouping'**
  String get noticeSiglipReady;

  /// No description provided for @noticeSiglipDownloadCancelled.
  ///
  /// In en, this message translates to:
  /// **'SigLIP model download cancelled'**
  String get noticeSiglipDownloadCancelled;

  /// No description provided for @noticeSiglipReembedded.
  ///
  /// In en, this message translates to:
  /// **'Updated visual embeddings for {count} photos'**
  String noticeSiglipReembedded(int count);

  /// No description provided for @tgOversizedWarning.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 original exceeds Telegram\'\'s 50 MB Bot API limit ({names})} other{{count} originals exceed Telegram\'\'s 50 MB Bot API limit ({names})}}'**
  String tgOversizedWarning(int count, String names);

  /// No description provided for @optionSkipOversizedOriginals.
  ///
  /// In en, this message translates to:
  /// **'Skip originals over 50 MB'**
  String get optionSkipOversizedOriginals;

  /// No description provided for @previewOversizedBadge.
  ///
  /// In en, this message translates to:
  /// **'> 50 MB'**
  String get previewOversizedBadge;

  /// No description provided for @previewMore.
  ///
  /// In en, this message translates to:
  /// **'more'**
  String get previewMore;

  /// No description provided for @previewLess.
  ///
  /// In en, this message translates to:
  /// **'less'**
  String get previewLess;

  /// No description provided for @actionSyncBoards.
  ///
  /// In en, this message translates to:
  /// **'Sync boards'**
  String get actionSyncBoards;

  /// No description provided for @actionSyncingBoards.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get actionSyncingBoards;

  /// No description provided for @settingsPinRefreshTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Refresh token (optional)'**
  String get settingsPinRefreshTokenLabel;

  /// No description provided for @settingsPinBoardsSynced.
  ///
  /// In en, this message translates to:
  /// **'{count} boards cached'**
  String settingsPinBoardsSynced(int count);

  /// No description provided for @deliveryPreparingMedia.
  ///
  /// In en, this message translates to:
  /// **'Preparing media...'**
  String get deliveryPreparingMedia;

  /// No description provided for @deliveryStagingTunnel.
  ///
  /// In en, this message translates to:
  /// **'Staging via cloudflared tunnel...'**
  String get deliveryStagingTunnel;

  /// No description provided for @deliveryTgWaitingForward.
  ///
  /// In en, this message translates to:
  /// **'Post sent · waiting for discussion forward...'**
  String get deliveryTgWaitingForward;

  /// No description provided for @deliveryTgUploadingOriginals.
  ///
  /// In en, this message translates to:
  /// **'Uploading originals to comments...'**
  String get deliveryTgUploadingOriginals;

  /// No description provided for @deliveryTgCommentTimeout.
  ///
  /// In en, this message translates to:
  /// **'Post sent · discussion comment timed out (retry comment only)'**
  String get deliveryTgCommentTimeout;

  /// No description provided for @deliveryTgPostedOversizedSkipped.
  ///
  /// In en, this message translates to:
  /// **'Posted to Telegram (originals > 50 MB skipped)'**
  String get deliveryTgPostedOversizedSkipped;

  /// No description provided for @deliveryIgPublishedTunnel.
  ///
  /// In en, this message translates to:
  /// **'Published · cloudflared tunnel stopped'**
  String get deliveryIgPublishedTunnel;

  /// No description provided for @deliveryIgPublishedCleanupWarning.
  ///
  /// In en, this message translates to:
  /// **'Published · could not delete R2 temp file (24h lifecycle applies)'**
  String get deliveryIgPublishedCleanupWarning;

  /// No description provided for @deliveryIgTimeoutCleanupFailed.
  ///
  /// In en, this message translates to:
  /// **'IG container timeout (could not confirm R2 deletion; 24h lifecycle applies)'**
  String get deliveryIgTimeoutCleanupFailed;

  /// No description provided for @deliveryPinPublishedTrial.
  ///
  /// In en, this message translates to:
  /// **'Pinned to \"{board}\" (Trial sandbox)'**
  String deliveryPinPublishedTrial(String board);

  /// No description provided for @deliveryPinPublishedStandard.
  ///
  /// In en, this message translates to:
  /// **'Pinned to \"{board}\" (Standard)'**
  String deliveryPinPublishedStandard(String board);

  /// No description provided for @historyTargetTgCommentFailed.
  ///
  /// In en, this message translates to:
  /// **'TG (comments failed)'**
  String get historyTargetTgCommentFailed;

  /// No description provided for @historyTargetPartialFailed.
  ///
  /// In en, this message translates to:
  /// **'{platform} Partial'**
  String historyTargetPartialFailed(String platform);

  /// No description provided for @noticePublishFailed.
  ///
  /// In en, this message translates to:
  /// **'Publish failed — check platform errors below'**
  String get noticePublishFailed;

  /// No description provided for @noticePublishCancelled.
  ///
  /// In en, this message translates to:
  /// **'Publish cancelled'**
  String get noticePublishCancelled;

  /// No description provided for @noticeBoardsSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced {count} Pinterest boards'**
  String noticeBoardsSynced(int count);

  /// No description provided for @noticeBoardsSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sync Pinterest boards: {reason}'**
  String noticeBoardsSyncFailed(String reason);

  /// No description provided for @previewChannelSwitcherSemantics.
  ///
  /// In en, this message translates to:
  /// **'Preview platform'**
  String get previewChannelSwitcherSemantics;

  /// No description provided for @previewDeviceSwitcherSemantics.
  ///
  /// In en, this message translates to:
  /// **'Preview layout'**
  String get previewDeviceSwitcherSemantics;

  /// No description provided for @settingsCanvasSemantics.
  ///
  /// In en, this message translates to:
  /// **'Canvas color mode'**
  String get settingsCanvasSemantics;

  /// No description provided for @settingsBrightnessSemantics.
  ///
  /// In en, this message translates to:
  /// **'Theme brightness'**
  String get settingsBrightnessSemantics;

  /// No description provided for @presetPillLabel.
  ///
  /// In en, this message translates to:
  /// **'{name}'**
  String presetPillLabel(String name);

  /// No description provided for @presetCustomLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get presetCustomLabel;

  /// No description provided for @presetNoPresets.
  ///
  /// In en, this message translates to:
  /// **'No presets'**
  String get presetNoPresets;

  /// No description provided for @presetTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch account preset'**
  String get presetTooltip;

  /// No description provided for @presetDefaultSection.
  ///
  /// In en, this message translates to:
  /// **'Default for new posts'**
  String get presetDefaultSection;

  /// No description provided for @presetApplyToPost.
  ///
  /// In en, this message translates to:
  /// **'Apply to current post'**
  String get presetApplyToPost;

  /// No description provided for @presetManageAccounts.
  ///
  /// In en, this message translates to:
  /// **'Manage accounts…'**
  String get presetManageAccounts;

  /// No description provided for @routingTargetTooltip.
  ///
  /// In en, this message translates to:
  /// **'{platform}: {target}'**
  String routingTargetTooltip(String platform, String target);

  /// No description provided for @routingNoAccount.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get routingNoAccount;

  /// No description provided for @routingNoChannel.
  ///
  /// In en, this message translates to:
  /// **'No channel'**
  String get routingNoChannel;

  /// No description provided for @routingManageChannels.
  ///
  /// In en, this message translates to:
  /// **'Manage channels…'**
  String get routingManageChannels;

  /// No description provided for @routingManageAccounts.
  ///
  /// In en, this message translates to:
  /// **'Manage accounts…'**
  String get routingManageAccounts;

  /// No description provided for @routingBotGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Bot · {bot}'**
  String routingBotGroupLabel(String bot);

  /// No description provided for @routingDiscussionLinked.
  ///
  /// In en, this message translates to:
  /// **'Discussion linked'**
  String get routingDiscussionLinked;

  /// No description provided for @routingNoDiscussion.
  ///
  /// In en, this message translates to:
  /// **'No discussion group'**
  String get routingNoDiscussion;

  /// No description provided for @routingNoDiscussionOriginalsWarning.
  ///
  /// In en, this message translates to:
  /// **'Selected channel has no linked discussion group — originals cannot be posted to comments.'**
  String get routingNoDiscussionOriginalsWarning;

  /// No description provided for @routingSwitchDestinationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch destination'**
  String get routingSwitchDestinationTooltip;

  /// No description provided for @routingTrialBadge.
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get routingTrialBadge;

  /// No description provided for @routingStandardBadge.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get routingStandardBadge;

  /// No description provided for @duplicateSameDestinationNote.
  ///
  /// In en, this message translates to:
  /// **'Already posted to {destination}'**
  String duplicateSameDestinationNote(String destination);

  /// No description provided for @duplicateOtherDestinationNote.
  ///
  /// In en, this message translates to:
  /// **'Posted earlier to {destination} — clear for current target'**
  String duplicateOtherDestinationNote(String destination);

  /// No description provided for @settingsAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Accounts & Channels'**
  String get settingsAccountsTitle;

  /// No description provided for @settingsPresetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Presets'**
  String get settingsPresetsTitle;

  /// No description provided for @settingsPresetsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No presets yet. Combine a Telegram channel, Instagram and Pinterest account for 1-click switching.'**
  String get settingsPresetsEmpty;

  /// No description provided for @actionAddPreset.
  ///
  /// In en, this message translates to:
  /// **'New preset'**
  String get actionAddPreset;

  /// No description provided for @actionEditPreset.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEditPreset;

  /// No description provided for @actionDeletePreset.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDeletePreset;

  /// No description provided for @presetNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get presetNameLabel;

  /// No description provided for @presetTelegramChannelLabel.
  ///
  /// In en, this message translates to:
  /// **'Telegram channel'**
  String get presetTelegramChannelLabel;

  /// No description provided for @presetInstagramAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram account'**
  String get presetInstagramAccountLabel;

  /// No description provided for @presetPinterestAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Pinterest account'**
  String get presetPinterestAccountLabel;

  /// No description provided for @presetNoneOption.
  ///
  /// In en, this message translates to:
  /// **'None (keep default)'**
  String get presetNoneOption;

  /// No description provided for @settingsTgBotsTitle.
  ///
  /// In en, this message translates to:
  /// **'Telegram bots & channels'**
  String get settingsTgBotsTitle;

  /// No description provided for @actionAddTgBot.
  ///
  /// In en, this message translates to:
  /// **'Add bot'**
  String get actionAddTgBot;

  /// No description provided for @actionAddTgChannel.
  ///
  /// In en, this message translates to:
  /// **'Add channel'**
  String get actionAddTgChannel;

  /// No description provided for @settingsBotNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Bot label'**
  String get settingsBotNameLabel;

  /// No description provided for @settingsChannelNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Channel label'**
  String get settingsChannelNameLabel;

  /// No description provided for @actionVerifyChannel.
  ///
  /// In en, this message translates to:
  /// **'Verify channel'**
  String get actionVerifyChannel;

  /// No description provided for @actionSetDefault.
  ///
  /// In en, this message translates to:
  /// **'Set default'**
  String get actionSetDefault;

  /// No description provided for @badgeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get badgeDefault;

  /// No description provided for @actionDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDeleteAccount;

  /// No description provided for @settingsNoTgChannels.
  ///
  /// In en, this message translates to:
  /// **'No channels added under this bot yet.'**
  String get settingsNoTgChannels;

  /// No description provided for @settingsIgAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Instagram accounts'**
  String get settingsIgAccountsTitle;

  /// No description provided for @actionAddIgAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get actionAddIgAccount;

  /// No description provided for @settingsPinAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pinterest accounts'**
  String get settingsPinAccountsTitle;

  /// No description provided for @actionAddPinAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get actionAddPinAccount;

  /// No description provided for @settingsAccountLabelField.
  ///
  /// In en, this message translates to:
  /// **'Account label'**
  String get settingsAccountLabelField;

  /// No description provided for @settingsConfirmDeleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account?'**
  String get settingsConfirmDeleteAccountTitle;

  /// No description provided for @settingsConfirmDeleteBotBody.
  ///
  /// In en, this message translates to:
  /// **'This bot has {count} linked channels that will also be removed, and its token will be cleared from the Vault.'**
  String settingsConfirmDeleteBotBody(int count);

  /// No description provided for @settingsConfirmDeleteAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Saved credentials for this account will be cleared from the Vault.'**
  String get settingsConfirmDeleteAccountBody;

  /// No description provided for @actionConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionConfirmDelete;

  /// No description provided for @noticeAccountAdded.
  ///
  /// In en, this message translates to:
  /// **'Account added'**
  String get noticeAccountAdded;

  /// No description provided for @noticeAccountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Account removed'**
  String get noticeAccountDeleted;

  /// No description provided for @noticeTelegramChannelAdded.
  ///
  /// In en, this message translates to:
  /// **'Telegram channel added'**
  String get noticeTelegramChannelAdded;

  /// No description provided for @noticeTelegramChannelDeleted.
  ///
  /// In en, this message translates to:
  /// **'Telegram channel removed'**
  String get noticeTelegramChannelDeleted;

  /// No description provided for @noticePresetSaved.
  ///
  /// In en, this message translates to:
  /// **'Preset saved'**
  String get noticePresetSaved;

  /// No description provided for @noticePresetDeleted.
  ///
  /// In en, this message translates to:
  /// **'Preset removed'**
  String get noticePresetDeleted;

  /// No description provided for @noticePresetApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied preset: {name}'**
  String noticePresetApplied(String name);

  /// No description provided for @noticePresetDefaultChanged.
  ///
  /// In en, this message translates to:
  /// **'Default preset: {name}'**
  String noticePresetDefaultChanged(String name);

  /// No description provided for @historyTargetWithDestination.
  ///
  /// In en, this message translates to:
  /// **'{platform} · {destination}'**
  String historyTargetWithDestination(String platform, String destination);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
