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
  /// **'{fileName} · Drag to another group'**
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
