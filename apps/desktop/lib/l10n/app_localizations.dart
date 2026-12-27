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
  /// **'Local · {model}'**
  String aiStatusPill(String model);

  /// No description provided for @aiStatusTooltip.
  ///
  /// In en, this message translates to:
  /// **'AI & Cloud Inspector'**
  String get aiStatusTooltip;

  /// No description provided for @aiInspector.
  ///
  /// In en, this message translates to:
  /// **'Inspector'**
  String get aiInspector;

  /// No description provided for @aiChooseProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose a provider'**
  String get aiChooseProvider;

  /// No description provided for @aiLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get aiLocal;

  /// No description provided for @aiOpenRouter.
  ///
  /// In en, this message translates to:
  /// **'OpenRouter'**
  String get aiOpenRouter;

  /// No description provided for @aiCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get aiCustom;

  /// No description provided for @aiCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get aiCloud;

  /// No description provided for @aiCloudStage.
  ///
  /// In en, this message translates to:
  /// **'Cloud · Stage 9'**
  String get aiCloudStage;

  /// No description provided for @aiCloudInfo.
  ///
  /// In en, this message translates to:
  /// **'Local AI and your own API keys will always be free to use in {app}. Providers may charge for usage. The {app} Cloud AI proxy and quotas arrive in Stage 9.'**
  String aiCloudInfo(String app);

  /// No description provided for @aiRoute.
  ///
  /// In en, this message translates to:
  /// **'{provider} · {model}'**
  String aiRoute(String provider, String model);

  /// No description provided for @aiHybridRoute.
  ///
  /// In en, this message translates to:
  /// **'Hybrid · {vision} → {model}'**
  String aiHybridRoute(String vision, String model);

  /// No description provided for @aiOllama.
  ///
  /// In en, this message translates to:
  /// **'Ollama'**
  String get aiOllama;

  /// No description provided for @aiLlama.
  ///
  /// In en, this message translates to:
  /// **'llama-server'**
  String get aiLlama;

  /// No description provided for @aiRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended for cloud'**
  String get aiRecommended;

  /// No description provided for @aiModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModel;

  /// No description provided for @aiCustomModelId.
  ///
  /// In en, this message translates to:
  /// **'Custom model ID'**
  String get aiCustomModelId;

  /// No description provided for @aiApiKey.
  ///
  /// In en, this message translates to:
  /// **'OpenRouter API key'**
  String get aiApiKey;

  /// No description provided for @aiVision.
  ///
  /// In en, this message translates to:
  /// **'Vision · ≤768 px'**
  String get aiVision;

  /// No description provided for @aiTextOnly.
  ///
  /// In en, this message translates to:
  /// **'Text only'**
  String get aiTextOnly;

  /// No description provided for @aiSupportsVision.
  ///
  /// In en, this message translates to:
  /// **'Supports Vision'**
  String get aiSupportsVision;

  /// No description provided for @aiRewrite.
  ///
  /// In en, this message translates to:
  /// **'Text / Rewrite only'**
  String get aiRewrite;

  /// No description provided for @aiHybrid.
  ///
  /// In en, this message translates to:
  /// **'2-Step Hybrid'**
  String get aiHybrid;

  /// No description provided for @aiHybridMode.
  ///
  /// In en, this message translates to:
  /// **'2-Step Hybrid (Local Vision → {provider})'**
  String aiHybridMode(String provider);

  /// No description provided for @aiLocalVision.
  ///
  /// In en, this message translates to:
  /// **'Local vision model'**
  String get aiLocalVision;

  /// No description provided for @aiLoopbackRequired.
  ///
  /// In en, this message translates to:
  /// **'Local needs a server on this computer. Use Custom for a remote URL.'**
  String get aiLoopbackRequired;

  /// No description provided for @aiVisionRequired.
  ///
  /// In en, this message translates to:
  /// **'This model only accepts text. For photos and videos, choose a vision model or enable local image analysis.'**
  String get aiVisionRequired;

  /// No description provided for @aiEnableHybrid.
  ///
  /// In en, this message translates to:
  /// **'Enable 2-Step Hybrid'**
  String get aiEnableHybrid;

  /// No description provided for @aiSwitchLocal.
  ///
  /// In en, this message translates to:
  /// **'Switch to Local'**
  String get aiSwitchLocal;

  /// No description provided for @aiUrlRequired.
  ///
  /// In en, this message translates to:
  /// **'Use a valid HTTPS URL. HTTP is allowed only for a server on this computer.'**
  String get aiUrlRequired;

  /// No description provided for @aiOfflineRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose an offline local model for the first step. Cloud-backed models cannot be used.'**
  String get aiOfflineRequired;

  /// No description provided for @aiMetadataInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the model ID. Enter credentials only in the API key field.'**
  String get aiMetadataInvalid;

  /// No description provided for @aiRebind.
  ///
  /// In en, this message translates to:
  /// **'Re-enter the API key for this origin.'**
  String get aiRebind;

  /// No description provided for @aiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an OpenRouter API key.'**
  String get aiKeyRequired;

  /// No description provided for @aiTlsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not establish a secure connection to the AI server.'**
  String get aiTlsFailed;

  /// No description provided for @captionThisPost.
  ///
  /// In en, this message translates to:
  /// **'This post'**
  String get captionThisPost;

  /// No description provided for @captionNewPosts.
  ///
  /// In en, this message translates to:
  /// **'Default for new posts'**
  String get captionNewPosts;

  /// No description provided for @captionBoth.
  ///
  /// In en, this message translates to:
  /// **'Bilingual EN + RU'**
  String get captionBoth;

  /// No description provided for @captionPerPlatform.
  ///
  /// In en, this message translates to:
  /// **'Per-platform'**
  String get captionPerPlatform;

  /// No description provided for @aiDemoTelegram.
  ///
  /// In en, this message translates to:
  /// **'A closer look at “{title}”'**
  String aiDemoTelegram(String title);

  /// No description provided for @aiDemoOriginals.
  ///
  /// In en, this message translates to:
  /// **'Originals attached below in comments.'**
  String get aiDemoOriginals;

  /// No description provided for @aiDemoInstagram.
  ///
  /// In en, this message translates to:
  /// **'Quiet textures and natural color. Swipe through the full set.'**
  String get aiDemoInstagram;

  /// No description provided for @aiDemoPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Editorial Photo Series'**
  String get aiDemoPinTitle;

  /// No description provided for @aiDemoPin.
  ///
  /// In en, this message translates to:
  /// **'Curated photography set'**
  String get aiDemoPin;

  /// No description provided for @aiDemoIgTags.
  ///
  /// In en, this message translates to:
  /// **'#editorialphoto #35mmframe #colorgrade'**
  String get aiDemoIgTags;

  /// No description provided for @aiDemoPinTags.
  ///
  /// In en, this message translates to:
  /// **'#fineartphoto #editorialset'**
  String get aiDemoPinTags;

  /// No description provided for @aiPrivacyLocal.
  ///
  /// In en, this message translates to:
  /// **'Your local server receives frames and text. Use a trusted server configured to process them offline.'**
  String get aiPrivacyLocal;

  /// No description provided for @aiPrivacyHybrid.
  ///
  /// In en, this message translates to:
  /// **'Use a trusted local server running {model} offline. The app sends only the description and text context to {host}.'**
  String aiPrivacyHybrid(String model, String host);

  /// No description provided for @aiPrivacyText.
  ///
  /// In en, this message translates to:
  /// **'Only text goes to {host}.'**
  String aiPrivacyText(String host);

  /// No description provided for @aiPrivacyExternal.
  ///
  /// In en, this message translates to:
  /// **'{host} receives your text and copies of photos or video frames without GPS data, up to 768 px on the long edge.'**
  String aiPrivacyExternal(String host);

  /// No description provided for @aiConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Send images to {host}?'**
  String aiConsentTitle(String host);

  /// No description provided for @aiConsentBody.
  ///
  /// In en, this message translates to:
  /// **'{host} will receive your text and copies of photos or video frames without GPS data, up to 768 px on the long edge. Your choice applies to all external AI providers. You can change it in Settings → AI Engine.'**
  String aiConsentBody(String host);

  /// No description provided for @aiRemember.
  ///
  /// In en, this message translates to:
  /// **'Continue & remember'**
  String get aiRemember;

  /// No description provided for @aiConsentRequired.
  ///
  /// In en, this message translates to:
  /// **'Confirm image sharing before generating captions.'**
  String get aiConsentRequired;

  /// No description provided for @aiConsentSwitch.
  ///
  /// In en, this message translates to:
  /// **'Allow images to be sent to external AI providers'**
  String get aiConsentSwitch;

  /// No description provided for @aiConsentHint.
  ///
  /// In en, this message translates to:
  /// **'When enabled, all providers may receive GPS-free copies up to 768 px. Turn off to ask again next time.'**
  String get aiConsentHint;

  /// No description provided for @aiRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Rate limit reached (429). Wait before retrying or switch providers.'**
  String get aiRateLimited;

  /// No description provided for @aiRetryAfter.
  ///
  /// In en, this message translates to:
  /// **'Rate limit reached (429). Try again in {seconds} s.'**
  String aiRetryAfter(int seconds);

  /// No description provided for @aiCredits.
  ///
  /// In en, this message translates to:
  /// **'Insufficient credits (402). Check your provider balance or switch to Local.'**
  String get aiCredits;

  /// No description provided for @aiUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Check your API key and provider permissions.'**
  String get aiUnauthorized;

  /// No description provided for @aiUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the AI server. Check the URL and connection.'**
  String get aiUnreachable;

  /// No description provided for @aiTimeout.
  ///
  /// In en, this message translates to:
  /// **'The AI server timed out. Try again later.'**
  String get aiTimeout;

  /// No description provided for @aiBadResponse.
  ///
  /// In en, this message translates to:
  /// **'The model returned an incomplete or invalid response.'**
  String get aiBadResponse;

  /// No description provided for @aiModelMissing.
  ///
  /// In en, this message translates to:
  /// **'Model or chat endpoint not found (404).'**
  String get aiModelMissing;

  /// No description provided for @aiHttpError.
  ///
  /// In en, this message translates to:
  /// **'AI server returned HTTP {status}.'**
  String aiHttpError(int status);

  /// No description provided for @aiPrepFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare frames for AI.'**
  String get aiPrepFailed;

  /// No description provided for @aiUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Could not generate captions. Check your model and connection.'**
  String get aiUnexpected;

  /// No description provided for @aiConfig.
  ///
  /// In en, this message translates to:
  /// **'Check the server URL, model and API key.'**
  String get aiConfig;

  /// No description provided for @aiModelsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Models available: {count}'**
  String aiModelsAvailable(int count);

  /// No description provided for @aiDemoBrief.
  ///
  /// In en, this message translates to:
  /// **'Demo scene from “{title}” with soft light and layered textures.'**
  String aiDemoBrief(String title);

  /// No description provided for @aiDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get aiDemo;

  /// No description provided for @aiPipeline.
  ///
  /// In en, this message translates to:
  /// **'Generation route'**
  String get aiPipeline;

  /// No description provided for @aiInputFrames.
  ///
  /// In en, this message translates to:
  /// **'Frames'**
  String get aiInputFrames;

  /// No description provided for @aiInputText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get aiInputText;

  /// No description provided for @aiOutput.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get aiOutput;

  /// No description provided for @aiStepLocal.
  ///
  /// In en, this message translates to:
  /// **'Step 1/2 · Local Vision · {model}'**
  String aiStepLocal(String model);

  /// No description provided for @aiStepCopy.
  ///
  /// In en, this message translates to:
  /// **'Step 2/2 · Writing with {model}'**
  String aiStepCopy(String model);

  /// No description provided for @aiUsage.
  ///
  /// In en, this message translates to:
  /// **'Last run · {total} tokens · {input} in / {output} out'**
  String aiUsage(int total, int input, int output);

  /// No description provided for @aiLocalTokens.
  ///
  /// In en, this message translates to:
  /// **'+ {tokens} local tokens'**
  String aiLocalTokens(int tokens);

  /// No description provided for @aiElapsed.
  ///
  /// In en, this message translates to:
  /// **'{duration} ms'**
  String aiElapsed(int duration);

  /// No description provided for @aiUsageMissing.
  ///
  /// In en, this message translates to:
  /// **'Token count unavailable'**
  String get aiUsageMissing;

  /// No description provided for @aiSceneBrief.
  ///
  /// In en, this message translates to:
  /// **'Local scene description'**
  String get aiSceneBrief;

  /// No description provided for @aiNewPostHint.
  ///
  /// In en, this message translates to:
  /// **'Select or create a post to generate captions.'**
  String get aiNewPostHint;

  /// No description provided for @actionImportVideo.
  ///
  /// In en, this message translates to:
  /// **'Import Video…'**
  String get actionImportVideo;

  /// No description provided for @videoFiles.
  ///
  /// In en, this message translates to:
  /// **'Video files'**
  String get videoFiles;

  /// No description provided for @videoMediaFiles.
  ///
  /// In en, this message translates to:
  /// **'Photos and videos'**
  String get videoMediaFiles;

  /// No description provided for @videoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t read the video. Check FFmpeg and FFprobe in Settings → Video & FFmpeg.'**
  String get videoUnavailable;

  /// No description provided for @videoBlocked.
  ///
  /// In en, this message translates to:
  /// **'Resolve the video warnings or deselect the affected platforms before publishing.'**
  String get videoBlocked;

  /// No description provided for @videoInspector.
  ///
  /// In en, this message translates to:
  /// **'Frame & Export Inspector'**
  String get videoInspector;

  /// No description provided for @videoShortcut.
  ///
  /// In en, this message translates to:
  /// **'Studio · Toggle Frame & Export Inspector for a video'**
  String get videoShortcut;

  /// No description provided for @videoGpsPresent.
  ///
  /// In en, this message translates to:
  /// **'GPS present'**
  String get videoGpsPresent;

  /// No description provided for @videoGpsAbsent.
  ///
  /// In en, this message translates to:
  /// **'No GPS'**
  String get videoGpsAbsent;

  /// No description provided for @videoFps.
  ///
  /// In en, this message translates to:
  /// **'{fps} FPS'**
  String videoFps(Object fps);

  /// No description provided for @videoDuration.
  ///
  /// In en, this message translates to:
  /// **'Video · {duration}'**
  String videoDuration(Object duration);

  /// No description provided for @videoTg.
  ///
  /// In en, this message translates to:
  /// **'TG'**
  String get videoTg;

  /// No description provided for @videoReels.
  ///
  /// In en, this message translates to:
  /// **'IG Reels'**
  String get videoReels;

  /// No description provided for @videoPin.
  ///
  /// In en, this message translates to:
  /// **'Pinterest Video'**
  String get videoPin;

  /// No description provided for @videoStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get videoStreaming;

  /// No description provided for @videoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'TG > 50 MB'**
  String get videoTooLarge;

  /// No description provided for @videoTranscoding.
  ///
  /// In en, this message translates to:
  /// **'TG · Auto-transcode'**
  String get videoTranscoding;

  /// No description provided for @videoSizeHelp.
  ///
  /// In en, this message translates to:
  /// **'Telegram accepts up to 50 MB. Enable auto-transcoding or skip Telegram.'**
  String get videoSizeHelp;

  /// No description provided for @videoSkipTg.
  ///
  /// In en, this message translates to:
  /// **'Skip Telegram'**
  String get videoSkipTg;

  /// No description provided for @videoSingle.
  ///
  /// In en, this message translates to:
  /// **'Select one video without other media.'**
  String get videoSingle;

  /// No description provided for @videoReview.
  ///
  /// In en, this message translates to:
  /// **'Review video'**
  String get videoReview;

  /// No description provided for @videoInvalidReel.
  ///
  /// In en, this message translates to:
  /// **'Choose one MP4 or MOV video between 3 seconds and 15 minutes for Reels.'**
  String get videoInvalidReel;

  /// No description provided for @videoInvalidPin.
  ///
  /// In en, this message translates to:
  /// **'Choose one video between 4 seconds and 15 minutes with a cover for Pinterest.'**
  String get videoInvalidPin;

  /// No description provided for @videoPinFailed.
  ///
  /// In en, this message translates to:
  /// **'Pinterest couldn’t upload or process this video.'**
  String get videoPinFailed;

  /// No description provided for @videoPinTimeout.
  ///
  /// In en, this message translates to:
  /// **'Pinterest hasn’t confirmed video processing. Check the upload before retrying.'**
  String get videoPinTimeout;

  /// No description provided for @videoReelFormat.
  ///
  /// In en, this message translates to:
  /// **'Reels require an MP4 or MOV file.'**
  String get videoReelFormat;

  /// No description provided for @videoNoMetadata.
  ///
  /// In en, this message translates to:
  /// **'Video metadata is missing or invalid. Check the duration and reimport the video.'**
  String get videoNoMetadata;

  /// No description provided for @videoEditFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save the video changes. Apply them again before publishing or scheduling.'**
  String get videoEditFailed;

  /// No description provided for @videoTooShortIg.
  ///
  /// In en, this message translates to:
  /// **'Reels must be at least 3 seconds long.'**
  String get videoTooShortIg;

  /// No description provided for @videoTooShortPin.
  ///
  /// In en, this message translates to:
  /// **'Video Pins must be at least 4 seconds long.'**
  String get videoTooShortPin;

  /// No description provided for @videoTooLong.
  ///
  /// In en, this message translates to:
  /// **'The video must be 15 minutes or shorter.'**
  String get videoTooLong;

  /// No description provided for @videoMissingPoster.
  ///
  /// In en, this message translates to:
  /// **'Choose a cover frame for the Video Pin.'**
  String get videoMissingPoster;

  /// No description provided for @videoExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Video export failed. Check the source and FFmpeg settings.'**
  String get videoExportFailed;

  /// No description provided for @videoCover.
  ///
  /// In en, this message translates to:
  /// **'Cover frame'**
  String get videoCover;

  /// No description provided for @videoStepBack.
  ///
  /// In en, this message translates to:
  /// **'−1s'**
  String get videoStepBack;

  /// No description provided for @videoStepForward.
  ///
  /// In en, this message translates to:
  /// **'+1s'**
  String get videoStepForward;

  /// No description provided for @videoApplyCover.
  ///
  /// In en, this message translates to:
  /// **'Apply Cover Frame'**
  String get videoApplyCover;

  /// No description provided for @videoKeyframes.
  ///
  /// In en, this message translates to:
  /// **'VLM keyframes'**
  String get videoKeyframes;

  /// No description provided for @videoExtract.
  ///
  /// In en, this message translates to:
  /// **'Re-extract keyframes'**
  String get videoExtract;

  /// No description provided for @videoFrameNote.
  ///
  /// In en, this message translates to:
  /// **'Frames up to 768 px are extracted locally on the CPU.'**
  String get videoFrameNote;

  /// No description provided for @videoNoFrames.
  ///
  /// In en, this message translates to:
  /// **'Re-extract keyframes to generate captions.'**
  String get videoNoFrames;

  /// No description provided for @videoGuide.
  ///
  /// In en, this message translates to:
  /// **'Show Reels 9:16 safe-zone guide'**
  String get videoGuide;

  /// No description provided for @videoGuideHint.
  ///
  /// In en, this message translates to:
  /// **'Shaded areas may be covered by the Reels header, caption and buttons.'**
  String get videoGuideHint;

  /// No description provided for @videoProfile.
  ///
  /// In en, this message translates to:
  /// **'Export profile'**
  String get videoProfile;

  /// No description provided for @videoCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU libx264 (default)'**
  String get videoCpu;

  /// No description provided for @videoHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware encoding (opt-in)'**
  String get videoHardware;

  /// No description provided for @videoAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto-transcode for Telegram ≤ 50 MB'**
  String get videoAuto;

  /// No description provided for @videoStrip.
  ///
  /// In en, this message translates to:
  /// **'Strip video GPS & metadata'**
  String get videoStrip;

  /// No description provided for @videoSettings.
  ///
  /// In en, this message translates to:
  /// **'Video & FFmpeg'**
  String get videoSettings;

  /// No description provided for @videoFfmpegPath.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg path'**
  String get videoFfmpegPath;

  /// No description provided for @videoFfprobePath.
  ///
  /// In en, this message translates to:
  /// **'FFprobe path'**
  String get videoFfprobePath;

  /// No description provided for @videoPathNote.
  ///
  /// In en, this message translates to:
  /// **'Leave paths blank to use the system PATH. Probing and frame extraction use the CPU.'**
  String get videoPathNote;

  /// No description provided for @videoCheck.
  ///
  /// In en, this message translates to:
  /// **'Check tools'**
  String get videoCheck;

  /// No description provided for @videoToolsMissing.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg or FFprobe is unavailable. Check the installation and paths.'**
  String get videoToolsMissing;

  /// No description provided for @videoVersions.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg {ffmpeg} · FFprobe {ffprobe}'**
  String videoVersions(Object ffmpeg, Object ffprobe);

  /// No description provided for @videoSettingsStrip.
  ///
  /// In en, this message translates to:
  /// **'Strip video GPS & container metadata'**
  String get videoSettingsStrip;

  /// No description provided for @videoSettingsAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto-transcode videos over 50 MB for Telegram'**
  String get videoSettingsAuto;

  /// No description provided for @videoSettingsHardware.
  ///
  /// In en, this message translates to:
  /// **'Enable hardware video encoding (NVENC / VAAPI)'**
  String get videoSettingsHardware;

  /// No description provided for @videoHardwareWarning.
  ///
  /// In en, this message translates to:
  /// **'Hardware detection and encoding may wake a discrete GPU on hybrid laptops.'**
  String get videoHardwareWarning;

  /// No description provided for @videoDetect.
  ///
  /// In en, this message translates to:
  /// **'Detect hardware encoders'**
  String get videoDetect;

  /// No description provided for @videoNoHardware.
  ///
  /// In en, this message translates to:
  /// **'No hardware encoders detected. CPU encoding is available.'**
  String get videoNoHardware;

  /// No description provided for @videoEncoders.
  ///
  /// In en, this message translates to:
  /// **'Detected encoders · {encoders}'**
  String videoEncoders(Object encoders);

  /// No description provided for @actionImportPhotos.
  ///
  /// In en, this message translates to:
  /// **'+ Import'**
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
  /// **'Importing media ({done} / {total})…'**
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
  /// **'No media yet'**
  String get emptyWorkspaceTitle;

  /// No description provided for @emptyWorkspaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Import photos, videos or a folder, or create a text-only post.'**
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
  /// **'Preparing frames ({done} / {total})…'**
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

  /// No description provided for @igTargetAccountMismatch.
  ///
  /// In en, this message translates to:
  /// **'The Instagram account ID or login method has changed. Restore the original account and login method to retry.'**
  String get igTargetAccountMismatch;

  /// No description provided for @pinTokenPersistenceFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save refreshed Pinterest credentials. Check the vault and reconnect Pinterest before retrying.'**
  String get pinTokenPersistenceFailed;

  /// No description provided for @ambiguousLegacyTarget.
  ///
  /// In en, this message translates to:
  /// **'The original account could not be identified. Check your accounts and publish as a new post.'**
  String get ambiguousLegacyTarget;

  /// No description provided for @unknownOutcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Publication status unknown'**
  String get unknownOutcomeTitle;

  /// No description provided for @unknownOutcomeWarning.
  ///
  /// In en, this message translates to:
  /// **'The request timed out. The post may already be live. Check the platform before retrying to avoid a duplicate.'**
  String get unknownOutcomeWarning;

  /// No description provided for @retryAnyway.
  ///
  /// In en, this message translates to:
  /// **'Retry anyway'**
  String get retryAnyway;

  /// No description provided for @retryDestination.
  ///
  /// In en, this message translates to:
  /// **'Retry destination'**
  String get retryDestination;

  /// No description provided for @unknownDestination.
  ///
  /// In en, this message translates to:
  /// **'Unknown destination'**
  String get unknownDestination;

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
  /// **'{count, plural, =1{Posted + 1 original in comments} other{Posted + {count} originals in comments}}'**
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

  /// No description provided for @historyTextSample.
  ///
  /// In en, this message translates to:
  /// **'Aa'**
  String get historyTextSample;

  /// No description provided for @historyPosts.
  ///
  /// In en, this message translates to:
  /// **'Posts'**
  String get historyPosts;

  /// No description provided for @historySearch.
  ///
  /// In en, this message translates to:
  /// **'Search posts'**
  String get historySearch;

  /// No description provided for @historyAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get historyAll;

  /// No description provided for @historyIssues.
  ///
  /// In en, this message translates to:
  /// **'Partial / Failed'**
  String get historyIssues;

  /// No description provided for @historyPartial.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get historyPartial;

  /// No description provided for @historyPublic.
  ///
  /// In en, this message translates to:
  /// **'Public @channel'**
  String get historyPublic;

  /// No description provided for @historyPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private -100…'**
  String get historyPrivate;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching posts'**
  String get historyEmpty;

  /// No description provided for @historyClear.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get historyClear;

  /// No description provided for @historyPhotos.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String historyPhotos(int count);

  /// No description provided for @historyText.
  ///
  /// In en, this message translates to:
  /// **'Text only'**
  String get historyText;

  /// No description provided for @historyPin.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get historyPin;

  /// No description provided for @historyExposure.
  ///
  /// In en, this message translates to:
  /// **'{count} views'**
  String historyExposure(String count);

  /// No description provided for @historyRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh stats'**
  String get historyRefresh;

  /// No description provided for @historyDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate to Studio'**
  String get historyDuplicate;

  /// No description provided for @historyRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry failed'**
  String get historyRetry;

  /// No description provided for @historyDuplicated.
  ///
  /// In en, this message translates to:
  /// **'Draft duplicated to Studio'**
  String get historyDuplicated;

  /// No description provided for @historyMissingMedia.
  ///
  /// In en, this message translates to:
  /// **'Draft copied to Studio. Missing or changed originals were skipped.'**
  String get historyMissingMedia;

  /// No description provided for @historyRetryUnsafe.
  ///
  /// In en, this message translates to:
  /// **'The original files or their order could not be verified. Use Duplicate to Studio and review the draft.'**
  String get historyRetryUnsafe;

  /// No description provided for @historyTgEmbedAndSubscribers.
  ///
  /// In en, this message translates to:
  /// **'Views from the public Telegram post and channel subscriber count.'**
  String get historyTgEmbedAndSubscribers;

  /// No description provided for @historyTgPrivateViewsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Views unavailable via Bot API'**
  String get historyTgPrivateViewsUnavailable;

  /// No description provided for @historyTgEmbedViewsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Telegram did not return public post views.'**
  String get historyTgEmbedViewsUnavailable;

  /// No description provided for @historyTgLegacyChannelUnknown.
  ///
  /// In en, this message translates to:
  /// **'This older post has no saved channel ID.'**
  String get historyTgLegacyChannelUnknown;

  /// No description provided for @historyIgInsightsPermissionMissing.
  ///
  /// In en, this message translates to:
  /// **'Additional permissions are required for Instagram Insights.'**
  String get historyIgInsightsPermissionMissing;

  /// No description provided for @historyIgTokenRevoked.
  ///
  /// In en, this message translates to:
  /// **'Instagram access was revoked. Reconnect with a new token.'**
  String get historyIgTokenRevoked;

  /// No description provided for @historyIgInsightsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Instagram Insights are unavailable for this post.'**
  String get historyIgInsightsUnavailable;

  /// No description provided for @historyIgPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Instagram denied access to post metrics.'**
  String get historyIgPermissionDenied;

  /// No description provided for @historyPinSandboxNoAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Pinterest analytics are unavailable in the sandbox.'**
  String get historyPinSandboxNoAnalytics;

  /// No description provided for @historyPinPartialMetrics.
  ///
  /// In en, this message translates to:
  /// **'Pinterest returned only some metrics.'**
  String get historyPinPartialMetrics;

  /// No description provided for @historyPinPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Pinterest denied access to pin metrics.'**
  String get historyPinPermissionDenied;

  /// No description provided for @historyAnalyticsProviderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The analytics provider is unavailable.'**
  String get historyAnalyticsProviderUnavailable;

  /// No description provided for @historyAnalyticsConfigMissing.
  ///
  /// In en, this message translates to:
  /// **'Set up the platform connection to refresh statistics.'**
  String get historyAnalyticsConfigMissing;

  /// No description provided for @historyAnalyticsRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh statistics.'**
  String get historyAnalyticsRefreshFailed;

  /// No description provided for @historyAnalyticsCancelled.
  ///
  /// In en, this message translates to:
  /// **'Statistics refresh cancelled.'**
  String get historyAnalyticsCancelled;

  /// No description provided for @historyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The original post or its files are no longer available.'**
  String get historyUnavailable;

  /// No description provided for @historyViews.
  ///
  /// In en, this message translates to:
  /// **'Views'**
  String get historyViews;

  /// No description provided for @historyLikes.
  ///
  /// In en, this message translates to:
  /// **'Likes'**
  String get historyLikes;

  /// No description provided for @historySaves.
  ///
  /// In en, this message translates to:
  /// **'Saves'**
  String get historySaves;

  /// No description provided for @historyInteractions.
  ///
  /// In en, this message translates to:
  /// **'Comments & Shares'**
  String get historyInteractions;

  /// No description provided for @historyLastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synced'**
  String get historyLastSynced;

  /// No description provided for @historyEmptyChart.
  ///
  /// In en, this message translates to:
  /// **'Refresh stats to record trend snapshots'**
  String get historyEmptyChart;

  /// No description provided for @historySnapshot.
  ///
  /// In en, this message translates to:
  /// **'Published post'**
  String get historySnapshot;

  /// No description provided for @historyAttempt.
  ///
  /// In en, this message translates to:
  /// **'Attempted post'**
  String get historyAttempt;

  /// No description provided for @historyLegacy.
  ///
  /// In en, this message translates to:
  /// **'Summary only (published before snapshot history)'**
  String get historyLegacy;

  /// No description provided for @historyRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote ID'**
  String get historyRemote;

  /// No description provided for @historyCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get historyCopy;

  /// No description provided for @historyCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get historyCopied;

  /// No description provided for @historyOpen.
  ///
  /// In en, this message translates to:
  /// **'Open on platform'**
  String get historyOpen;

  /// No description provided for @historyLinkError.
  ///
  /// In en, this message translates to:
  /// **'Could not open link'**
  String get historyLinkError;

  /// No description provided for @historyMetrics.
  ///
  /// In en, this message translates to:
  /// **'{platform} metrics'**
  String historyMetrics(String platform);

  /// No description provided for @historyPostViews.
  ///
  /// In en, this message translates to:
  /// **'Post views'**
  String get historyPostViews;

  /// No description provided for @historyNoViews.
  ///
  /// In en, this message translates to:
  /// **'Views unavailable via Bot API'**
  String get historyNoViews;

  /// No description provided for @historySubscribers.
  ///
  /// In en, this message translates to:
  /// **'Channel subscribers'**
  String get historySubscribers;

  /// No description provided for @historyOriginals.
  ///
  /// In en, this message translates to:
  /// **'Originals in comments'**
  String get historyOriginals;

  /// No description provided for @historyDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get historyDelivered;

  /// No description provided for @historyPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get historyPending;

  /// No description provided for @historyReach.
  ///
  /// In en, this message translates to:
  /// **'Reach'**
  String get historyReach;

  /// No description provided for @historyComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get historyComments;

  /// No description provided for @historyShares.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get historyShares;

  /// No description provided for @historyPermission.
  ///
  /// In en, this message translates to:
  /// **'Some insights require additional permissions.'**
  String get historyPermission;

  /// No description provided for @historyImpressions.
  ///
  /// In en, this message translates to:
  /// **'Impressions'**
  String get historyImpressions;

  /// No description provided for @historyClicks.
  ///
  /// In en, this message translates to:
  /// **'Pin clicks'**
  String get historyClicks;

  /// No description provided for @historyOutbound.
  ///
  /// In en, this message translates to:
  /// **'Outbound clicks'**
  String get historyOutbound;

  /// No description provided for @historySandbox.
  ///
  /// In en, this message translates to:
  /// **'Trial / Sandbox'**
  String get historySandbox;

  /// No description provided for @historyUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Statistics unavailable'**
  String get historyUnsupported;

  /// No description provided for @historyNotSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synced'**
  String get historyNotSynced;

  /// No description provided for @historyShortcutOpen.
  ///
  /// In en, this message translates to:
  /// **'History · Inspect selected post'**
  String get historyShortcutOpen;

  /// No description provided for @historyShortcutTab.
  ///
  /// In en, this message translates to:
  /// **'History · Switch platform'**
  String get historyShortcutTab;

  /// No description provided for @historyShortcutRefresh.
  ///
  /// In en, this message translates to:
  /// **'History · Refresh stats'**
  String get historyShortcutRefresh;

  /// No description provided for @historyShortcutClose.
  ///
  /// In en, this message translates to:
  /// **'History · Close photo or inspector'**
  String get historyShortcutClose;

  /// No description provided for @historyShortcutMove.
  ///
  /// In en, this message translates to:
  /// **'History · Select next or previous post'**
  String get historyShortcutMove;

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

  /// No description provided for @settingsIgAuthModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram API mode'**
  String get settingsIgAuthModeLabel;

  /// No description provided for @settingsIgModeUnified.
  ///
  /// In en, this message translates to:
  /// **'Unified Login (SUAT)'**
  String get settingsIgModeUnified;

  /// No description provided for @settingsIgModeLogin.
  ///
  /// In en, this message translates to:
  /// **'Instagram Login'**
  String get settingsIgModeLogin;

  /// No description provided for @settingsIgUnifiedNote.
  ///
  /// In en, this message translates to:
  /// **'Facebook Login for Business uses graph.facebook.com. A System-User Access Token set to Never does not expire automatically, but Meta can revoke it. Enter the Instagram account ID because /me identifies the system user. Grant only instagram_basic, instagram_content_publish and instagram_manage_insights. No ads, direct messages or comment permissions are needed.'**
  String get settingsIgUnifiedNote;

  /// No description provided for @settingsIgLoginNote.
  ///
  /// In en, this message translates to:
  /// **'Instagram Login uses graph.instagram.com. FinePost checks your profile via /me and automatically refreshes the 60-day token.'**
  String get settingsIgLoginNote;

  /// No description provided for @settingsIgSystemUserTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'System-User Access Token'**
  String get settingsIgSystemUserTokenLabel;

  /// No description provided for @settingsIgAccountIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Instagram account ID'**
  String get settingsIgAccountIdLabel;

  /// No description provided for @settingsIgAccountIdUnifiedHint.
  ///
  /// In en, this message translates to:
  /// **'Required. Enter the numeric ID of your professional account.'**
  String get settingsIgAccountIdUnifiedHint;

  /// No description provided for @settingsIgUserIdLoginHint.
  ///
  /// In en, this message translates to:
  /// **'Test the connection to fill this in automatically.'**
  String get settingsIgUserIdLoginHint;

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

  /// No description provided for @igTokenRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an Instagram access token.'**
  String get igTokenRequired;

  /// No description provided for @igAccountIdRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the numeric ID of your professional Instagram account.'**
  String get igAccountIdRequired;

  /// No description provided for @igAccountMismatch.
  ///
  /// In en, this message translates to:
  /// **'The Instagram account ID does not match the connected account.'**
  String get igAccountMismatch;

  /// No description provided for @igPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Instagram denied access. Check the permissions granted to this token.'**
  String get igPermissionDenied;

  /// No description provided for @igAccountNotAccessible.
  ///
  /// In en, this message translates to:
  /// **'Instagram could not find this account. Check the ID and make sure the account is assigned to the system user.'**
  String get igAccountNotAccessible;

  /// No description provided for @igRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Instagram’s request limit was reached. Try again later.'**
  String get igRateLimited;

  /// No description provided for @igConnected.
  ///
  /// In en, this message translates to:
  /// **'@{username} connected'**
  String igConnected(String username);

  /// No description provided for @igConnectedUnified.
  ///
  /// In en, this message translates to:
  /// **'@{username} connected via Unified Login'**
  String igConnectedUnified(String username);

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
  /// **'AI Engine'**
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

  /// No description provided for @shortcutNavigateBackForward.
  ///
  /// In en, this message translates to:
  /// **'Navigate back / forward'**
  String get shortcutNavigateBackForward;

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

  /// No description provided for @shortcutWatermarkStudio.
  ///
  /// In en, this message translates to:
  /// **'Open Watermark Studio'**
  String get shortcutWatermarkStudio;

  /// No description provided for @shortcutReviewCulls.
  ///
  /// In en, this message translates to:
  /// **'Open Review Culls'**
  String get shortcutReviewCulls;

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
  /// **'Generating ({style}) via {model}…'**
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
  /// **'Imported {count} files into {groups} groups'**
  String noticeImportedBatch(int count, int groups);

  /// No description provided for @noticeImportedBatchWithSkipped.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} files ({skipped} unsupported skipped)'**
  String noticeImportedBatchWithSkipped(int count, int skipped);

  /// No description provided for @noticeImportUnsupportedOnly.
  ///
  /// In en, this message translates to:
  /// **'No supported photos or videos found ({skipped} skipped)'**
  String noticeImportUnsupportedOnly(int skipped);

  /// No description provided for @noticeImportNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No photos or videos found in selection'**
  String get noticeImportNoneFound;

  /// No description provided for @noticeImportCancelled.
  ///
  /// In en, this message translates to:
  /// **'Import cancelled'**
  String get noticeImportCancelled;

  /// No description provided for @noticeImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to import selected files'**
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

  /// No description provided for @navSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get navSchedule;

  /// No description provided for @scheduleQueue.
  ///
  /// In en, this message translates to:
  /// **'Schedule queue'**
  String get scheduleQueue;

  /// No description provided for @scheduleAgenda.
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get scheduleAgenda;

  /// No description provided for @schedulePost.
  ///
  /// In en, this message translates to:
  /// **'Schedule post'**
  String get schedulePost;

  /// No description provided for @scheduleOffline.
  ///
  /// In en, this message translates to:
  /// **'Keep the app open to publish on time. Missed posts wait for your review.'**
  String get scheduleOffline;

  /// No description provided for @scheduleMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get scheduleMissed;

  /// No description provided for @scheduleReview.
  ///
  /// In en, this message translates to:
  /// **'Check the destination before sending again. A previous attempt may have succeeded.'**
  String get scheduleReview;

  /// No description provided for @scheduleScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get scheduleScheduled;

  /// No description provided for @scheduleCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get scheduleCancelled;

  /// No description provided for @scheduleNow.
  ///
  /// In en, this message translates to:
  /// **'Publish now'**
  String get scheduleNow;

  /// No description provided for @scheduleReschedule.
  ///
  /// In en, this message translates to:
  /// **'Reschedule'**
  String get scheduleReschedule;

  /// No description provided for @scheduleOpenHistory.
  ///
  /// In en, this message translates to:
  /// **'Open in History'**
  String get scheduleOpenHistory;

  /// No description provided for @scheduleAllDays.
  ///
  /// In en, this message translates to:
  /// **'All days'**
  String get scheduleAllDays;

  /// No description provided for @scheduleEmpty.
  ///
  /// In en, this message translates to:
  /// **'No posts in this view'**
  String get scheduleEmpty;

  /// No description provided for @scheduleStudio.
  ///
  /// In en, this message translates to:
  /// **'Go to Studio'**
  String get scheduleStudio;

  /// No description provided for @scheduleHour.
  ///
  /// In en, this message translates to:
  /// **'In 1 hour'**
  String get scheduleHour;

  /// No description provided for @scheduleMorning.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow 09:00'**
  String get scheduleMorning;

  /// No description provided for @scheduleEvening.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow 18:00'**
  String get scheduleEvening;

  /// No description provided for @scheduleTargets.
  ///
  /// In en, this message translates to:
  /// **'Saved destinations'**
  String get scheduleTargets;

  /// No description provided for @schedulePast.
  ///
  /// In en, this message translates to:
  /// **'Choose a time in the future.'**
  String get schedulePast;

  /// No description provided for @scheduleInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the enabled accounts, channel, board and post content in Studio.'**
  String get scheduleInvalid;

  /// No description provided for @scheduleMedia.
  ///
  /// In en, this message translates to:
  /// **'An original is missing or has changed. Import it again in Studio.'**
  String get scheduleMedia;

  /// No description provided for @scheduleBusy.
  ///
  /// In en, this message translates to:
  /// **'This post is already being processed.'**
  String get scheduleBusy;

  /// No description provided for @scheduleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Schedule unavailable. Check local storage and close other instances of the app.'**
  String get scheduleUnavailable;

  /// No description provided for @scheduleSaved.
  ///
  /// In en, this message translates to:
  /// **'Post scheduled'**
  String get scheduleSaved;

  /// No description provided for @scheduleShortcut.
  ///
  /// In en, this message translates to:
  /// **'Open Schedule'**
  String get scheduleShortcut;

  /// No description provided for @scheduleMove.
  ///
  /// In en, this message translates to:
  /// **'Schedule · Select next or previous post'**
  String get scheduleMove;

  /// No description provided for @scheduleEnter.
  ///
  /// In en, this message translates to:
  /// **'Schedule · Reschedule or open in History'**
  String get scheduleEnter;

  /// No description provided for @scheduleClear.
  ///
  /// In en, this message translates to:
  /// **'Schedule · Clear filters'**
  String get scheduleClear;

  /// No description provided for @scheduleCounts.
  ///
  /// In en, this message translates to:
  /// **'Scheduled {scheduled}, missed {missed}'**
  String scheduleCounts(int scheduled, int missed);

  /// No description provided for @mediaToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Media Tools & Caption Languages'**
  String get mediaToolsTitle;

  /// No description provided for @mediaTools.
  ///
  /// In en, this message translates to:
  /// **'Media tools'**
  String get mediaTools;

  /// No description provided for @reviewCulls.
  ///
  /// In en, this message translates to:
  /// **'Review Culls'**
  String get reviewCulls;

  /// No description provided for @watermarkStudio.
  ///
  /// In en, this message translates to:
  /// **'Watermark Studio'**
  String get watermarkStudio;

  /// No description provided for @cullingLabel.
  ///
  /// In en, this message translates to:
  /// **'Culling'**
  String get cullingLabel;

  /// No description provided for @sharpStatus.
  ///
  /// In en, this message translates to:
  /// **'Sharp'**
  String get sharpStatus;

  /// No description provided for @cullUnscored.
  ///
  /// In en, this message translates to:
  /// **'Unscored'**
  String get cullUnscored;

  /// No description provided for @cullSummary.
  ///
  /// In en, this message translates to:
  /// **'{flagged} flagged · {culled} culled'**
  String cullSummary(int flagged, int culled);

  /// No description provided for @cullKept.
  ///
  /// In en, this message translates to:
  /// **'{kept} of {total} kept'**
  String cullKept(int kept, int total);

  /// No description provided for @allCulled.
  ///
  /// In en, this message translates to:
  /// **'Restore at least one photo to continue.'**
  String get allCulled;

  /// No description provided for @cullSafety.
  ///
  /// In en, this message translates to:
  /// **'Excluded frames stay on disk. You can restore them at any time.'**
  String get cullSafety;

  /// No description provided for @cullApply.
  ///
  /// In en, this message translates to:
  /// **'Apply recommended'**
  String get cullApply;

  /// No description provided for @cullRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore all'**
  String get cullRestore;

  /// No description provided for @cullAction.
  ///
  /// In en, this message translates to:
  /// **'Cull'**
  String get cullAction;

  /// No description provided for @keepAction.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get keepAction;

  /// No description provided for @culledBadge.
  ///
  /// In en, this message translates to:
  /// **'Culled'**
  String get culledBadge;

  /// No description provided for @cullBlur.
  ///
  /// In en, this message translates to:
  /// **'Below blur threshold'**
  String get cullBlur;

  /// No description provided for @cullBest.
  ///
  /// In en, this message translates to:
  /// **'Best'**
  String get cullBest;

  /// No description provided for @cullDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Burst duplicate'**
  String get cullDuplicate;

  /// No description provided for @cullBurst.
  ///
  /// In en, this message translates to:
  /// **'Burst {number}'**
  String cullBurst(int number);

  /// No description provided for @cullOther.
  ///
  /// In en, this message translates to:
  /// **'Other frames'**
  String get cullOther;

  /// No description provided for @sharpnessLabel.
  ///
  /// In en, this message translates to:
  /// **'Sharpness'**
  String get sharpnessLabel;

  /// No description provided for @cullDefaults.
  ///
  /// In en, this message translates to:
  /// **'Auto-culling thresholds'**
  String get cullDefaults;

  /// No description provided for @blurThreshold.
  ///
  /// In en, this message translates to:
  /// **'Blur score threshold'**
  String get blurThreshold;

  /// No description provided for @burstThreshold.
  ///
  /// In en, this message translates to:
  /// **'Burst similarity threshold'**
  String get burstThreshold;

  /// No description provided for @thresholdHelp.
  ///
  /// In en, this message translates to:
  /// **'Flag scores below the sharpness threshold. A higher Hamming distance groups more similar frames into bursts.'**
  String get thresholdHelp;

  /// No description provided for @watermarkLabel.
  ///
  /// In en, this message translates to:
  /// **'Watermark'**
  String get watermarkLabel;

  /// No description provided for @watermarkDefault.
  ///
  /// In en, this message translates to:
  /// **'Default watermark'**
  String get watermarkDefault;

  /// No description provided for @useSettingsDefault.
  ///
  /// In en, this message translates to:
  /// **'Use Settings default'**
  String get useSettingsDefault;

  /// No description provided for @watermarkInherit.
  ///
  /// In en, this message translates to:
  /// **'Editing creates an override for this post.'**
  String get watermarkInherit;

  /// No description provided for @watermarkText.
  ///
  /// In en, this message translates to:
  /// **'Watermark text'**
  String get watermarkText;

  /// No description provided for @watermarkPng.
  ///
  /// In en, this message translates to:
  /// **'PNG'**
  String get watermarkPng;

  /// No description provided for @choosePng.
  ///
  /// In en, this message translates to:
  /// **'Choose PNG'**
  String get choosePng;

  /// No description provided for @invalidWatermark.
  ///
  /// In en, this message translates to:
  /// **'Complete the watermark or switch it off.'**
  String get invalidWatermark;

  /// No description provided for @watermarkInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the watermark settings and PNG logo file.'**
  String get watermarkInvalid;

  /// No description provided for @watermarkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The media engine is unavailable. The watermark could not be applied.'**
  String get watermarkUnavailable;

  /// No description provided for @watermarkLogoTampered.
  ///
  /// In en, this message translates to:
  /// **'The PNG logo has changed. Restore the original file before retrying.'**
  String get watermarkLogoTampered;

  /// No description provided for @watermarkCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The saved watermark settings are damaged. Create a new post to publish safely.'**
  String get watermarkCorrupt;

  /// No description provided for @watermarkNeedText.
  ///
  /// In en, this message translates to:
  /// **'Enter watermark text.'**
  String get watermarkNeedText;

  /// No description provided for @watermarkNeedLogo.
  ///
  /// In en, this message translates to:
  /// **'Choose a PNG logo.'**
  String get watermarkNeedLogo;

  /// No description provided for @watermarkMissingLogo.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this PNG. Choose another file.'**
  String get watermarkMissingLogo;

  /// No description provided for @watermarkAnchor.
  ///
  /// In en, this message translates to:
  /// **'Anchor'**
  String get watermarkAnchor;

  /// No description provided for @anchorTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Top left'**
  String get anchorTopLeft;

  /// No description provided for @anchorTopCenter.
  ///
  /// In en, this message translates to:
  /// **'Top center'**
  String get anchorTopCenter;

  /// No description provided for @anchorTopRight.
  ///
  /// In en, this message translates to:
  /// **'Top right'**
  String get anchorTopRight;

  /// No description provided for @anchorCenterLeft.
  ///
  /// In en, this message translates to:
  /// **'Center left'**
  String get anchorCenterLeft;

  /// No description provided for @anchorCenter.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get anchorCenter;

  /// No description provided for @anchorCenterRight.
  ///
  /// In en, this message translates to:
  /// **'Center right'**
  String get anchorCenterRight;

  /// No description provided for @anchorBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'Bottom left'**
  String get anchorBottomLeft;

  /// No description provided for @anchorBottomCenter.
  ///
  /// In en, this message translates to:
  /// **'Bottom center'**
  String get anchorBottomCenter;

  /// No description provided for @anchorBottomRight.
  ///
  /// In en, this message translates to:
  /// **'Bottom right'**
  String get anchorBottomRight;

  /// No description provided for @watermarkOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get watermarkOpacity;

  /// No description provided for @watermarkScale.
  ///
  /// In en, this message translates to:
  /// **'Scale'**
  String get watermarkScale;

  /// No description provided for @watermarkMargin.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get watermarkMargin;

  /// No description provided for @watermarkOriginals.
  ///
  /// In en, this message translates to:
  /// **'Apply to Telegram original files in comments'**
  String get watermarkOriginals;

  /// No description provided for @watermarkOriginalsHelp.
  ///
  /// In en, this message translates to:
  /// **'Originals are sent without a watermark by default. This option also marks the attached copies.'**
  String get watermarkOriginalsHelp;

  /// No description provided for @captionLanguages.
  ///
  /// In en, this message translates to:
  /// **'Caption languages'**
  String get captionLanguages;

  /// No description provided for @captionDefaults.
  ///
  /// In en, this message translates to:
  /// **'Default caption languages'**
  String get captionDefaults;

  /// No description provided for @languageSummary.
  ///
  /// In en, this message translates to:
  /// **'TG {tg} · IG {ig} · PIN {pin}'**
  String languageSummary(String tg, String ig, String pin);

  /// No description provided for @captionPrimary.
  ///
  /// In en, this message translates to:
  /// **'Primary language'**
  String get captionPrimary;

  /// No description provided for @captionSecondary.
  ///
  /// In en, this message translates to:
  /// **'Second language'**
  String get captionSecondary;

  /// No description provided for @captionNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get captionNone;

  /// No description provided for @captionSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved variants'**
  String get captionSaved;

  /// No description provided for @captionHelp.
  ///
  /// In en, this message translates to:
  /// **'Caption languages are independent of the app language.'**
  String get captionHelp;

  /// No description provided for @appUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'App Updates'**
  String get appUpdateTitle;

  /// No description provided for @appUpdateVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String appUpdateVersion(String version);

  /// No description provided for @appUpdateLinux.
  ///
  /// In en, this message translates to:
  /// **'Linux tarball'**
  String get appUpdateLinux;

  /// No description provided for @appUpdateInstaller.
  ///
  /// In en, this message translates to:
  /// **'Windows installer'**
  String get appUpdateInstaller;

  /// No description provided for @appUpdatePortable.
  ///
  /// In en, this message translates to:
  /// **'Windows portable'**
  String get appUpdatePortable;

  /// No description provided for @appUpdateMac.
  ///
  /// In en, this message translates to:
  /// **'macOS bundle'**
  String get appUpdateMac;

  /// No description provided for @appUpdateManual.
  ///
  /// In en, this message translates to:
  /// **'Manual build'**
  String get appUpdateManual;

  /// No description provided for @appUpdateCheck.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get appUpdateCheck;

  /// No description provided for @appUpdateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get appUpdateChecking;

  /// No description provided for @appUpdateCurrent.
  ///
  /// In en, this message translates to:
  /// **'You’re up to date'**
  String get appUpdateCurrent;

  /// No description provided for @appUpdateLastCheck.
  ///
  /// In en, this message translates to:
  /// **'Last checked {date}'**
  String appUpdateLastCheck(String date);

  /// No description provided for @appUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'{appName} {version} is available'**
  String appUpdateAvailable(String appName, String version);

  /// No description provided for @appUpdateVersions.
  ///
  /// In en, this message translates to:
  /// **'{installed} -> {version}'**
  String appUpdateVersions(String installed, String version);

  /// No description provided for @appUpdateReleased.
  ///
  /// In en, this message translates to:
  /// **'Released {date}'**
  String appUpdateReleased(String date);

  /// No description provided for @appUpdateSigned.
  ///
  /// In en, this message translates to:
  /// **'Signed (Ed25519)'**
  String get appUpdateSigned;

  /// No description provided for @appUpdateVerified.
  ///
  /// In en, this message translates to:
  /// **'Ed25519 verified'**
  String get appUpdateVerified;

  /// No description provided for @appUpdateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {version} · {percent}%'**
  String appUpdateDownloading(String version, int percent);

  /// No description provided for @appUpdateBytes.
  ///
  /// In en, this message translates to:
  /// **'{received} of {total} bytes'**
  String appUpdateBytes(String received, String total);

  /// No description provided for @appUpdateVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying the download…'**
  String get appUpdateVerifying;

  /// No description provided for @appUpdateReady.
  ///
  /// In en, this message translates to:
  /// **'Archive verified and ready'**
  String get appUpdateReady;

  /// No description provided for @appUpdateRestarting.
  ///
  /// In en, this message translates to:
  /// **'Applying update and restarting…'**
  String get appUpdateRestarting;

  /// No description provided for @appUpdateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing and relaunching…'**
  String get appUpdateInstalling;

  /// No description provided for @appUpdateRestart.
  ///
  /// In en, this message translates to:
  /// **'Download & restart'**
  String get appUpdateRestart;

  /// No description provided for @appUpdateInstall.
  ///
  /// In en, this message translates to:
  /// **'Download & install'**
  String get appUpdateInstall;

  /// No description provided for @appUpdateArchive.
  ///
  /// In en, this message translates to:
  /// **'Download archive'**
  String get appUpdateArchive;

  /// No description provided for @appUpdateReveal.
  ///
  /// In en, this message translates to:
  /// **'Reveal file'**
  String get appUpdateReveal;

  /// No description provided for @appUpdateRelease.
  ///
  /// In en, this message translates to:
  /// **'Open release page'**
  String get appUpdateRelease;

  /// No description provided for @appUpdateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// No description provided for @appUpdateChanges.
  ///
  /// In en, this message translates to:
  /// **'What\'\'s new'**
  String get appUpdateChanges;

  /// No description provided for @appUpdateAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Check for updates automatically'**
  String get appUpdateAutomatic;

  /// No description provided for @appUpdateNotify.
  ///
  /// In en, this message translates to:
  /// **'Show update notifications'**
  String get appUpdateNotify;

  /// No description provided for @appUpdateNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach GitHub. Check your connection and try again.'**
  String get appUpdateNetworkError;

  /// No description provided for @appUpdateVerificationError.
  ///
  /// In en, this message translates to:
  /// **'Update verification failed. Nothing was installed.'**
  String get appUpdateVerificationError;

  /// No description provided for @appUpdateReplayError.
  ///
  /// In en, this message translates to:
  /// **'This release is older than a build already seen. Check again later.'**
  String get appUpdateReplayError;

  /// No description provided for @appUpdateBusyError.
  ///
  /// In en, this message translates to:
  /// **'Wait for active work to finish, then try again.'**
  String get appUpdateBusyError;

  /// No description provided for @appUpdateStorageError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t access update data. Check free space and permissions.'**
  String get appUpdateStorageError;

  /// No description provided for @appUpdateInstallError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t install the update. Try again or open the release page.'**
  String get appUpdateInstallError;

  /// No description provided for @appUpdateOpenError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the release page.'**
  String get appUpdateOpenError;

  /// No description provided for @appUpdateStartupError.
  ///
  /// In en, this message translates to:
  /// **'The updated version didn’t start. The previous version is running.'**
  String get appUpdateStartupError;

  /// No description provided for @appUpdateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Updates are unavailable for this build.'**
  String get appUpdateUnavailable;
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
