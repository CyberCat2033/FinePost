// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appName => 'FinePost';

  @override
  String get appLogoBadge => 'FP';

  @override
  String get searchPlaceholder => 'Поиск по группам, тегам, камере...';

  @override
  String aiStatusPill(String model) {
    return 'Ollama · $model';
  }

  @override
  String get aiStatusTooltip =>
      'Локальный сервер Ollama (OpenAI-совместимый API)';

  @override
  String get actionImportPhotos => '+ Импорт фото';

  @override
  String get actionImportFiles => 'Импорт файлов…';

  @override
  String get actionImportFolder => 'Импорт папки…';

  @override
  String get actionCancel => 'Отмена';

  @override
  String importProgressLabel(int done, int total) {
    return 'Импорт фото ($done / $total)…';
  }

  @override
  String get actionTextPost => '+ Текстовый пост';

  @override
  String get tooltipToggleCanvas =>
      'Переключить Нейтральный холст / Dynamic Material You (M)';

  @override
  String get tooltipShortcuts => 'Горячие клавиши (?)';

  @override
  String get navStudio => 'Студия';

  @override
  String get navHistory => 'История';

  @override
  String get navSettings => 'Настройки';

  @override
  String get navKeys => 'Клавиши';

  @override
  String get pageTitleHistory => 'История публикаций';

  @override
  String get pageTitleSettings => 'Настройки';

  @override
  String get groupsLabel => 'Группы';

  @override
  String get noMatches => 'Нет совпадений';

  @override
  String get noMatchesSubtitle => 'Очистите фильтр или создайте новый пост.';

  @override
  String get emptyWorkspaceTitle => 'Пока нет фото';

  @override
  String get emptyWorkspaceSubtitle =>
      'Импортируйте фото или папку, либо создайте текстовый пост.';

  @override
  String get actionClearFilter => 'Сбросить фильтр';

  @override
  String get groupTextShort => 'Текст';

  @override
  String groupTooltip(String title, int count) {
    return '$title · $count фото';
  }

  @override
  String groupTooltipTextOnly(String title) {
    return '$title · Только текст';
  }

  @override
  String get duplicatePhotoTooltip => 'Содержит дубликат фото';

  @override
  String get duplicateBadgeShort => 'ДУБЛЬ';

  @override
  String get duplicateBadge => 'Дубликат';

  @override
  String get autoGroupLabel => 'Автогруппировка';

  @override
  String autoGroupPercent(int percent) {
    return '$percent%';
  }

  @override
  String get autoGroupSliderSemantics => 'Чувствительность автогруппировки';

  @override
  String photoDragTooltip(String fileName) {
    return '$fileName · Перетащите для порядка или в другую группу';
  }

  @override
  String get actionCover => 'Обложка';

  @override
  String get actionSetCover => 'Сделать обложкой';

  @override
  String get actionReorderLeft => 'Сдвинуть фото влево';

  @override
  String get actionReorderRight => 'Сдвинуть фото вправо';

  @override
  String get actionSplitGroup => 'Разделить';

  @override
  String get tooltipSplitGroup => 'Разделить группу с выбранного фото';

  @override
  String get actionMergeGroup => 'Объединить…';

  @override
  String get tooltipMergeGroup => 'Объединить другую группу с этим постом';

  @override
  String get actionUnlockGroups => 'Сбросить ручные группы';

  @override
  String get tooltipUnlockGroups =>
      'Разблокировать ручные группы и перегруппировать автоматически';

  @override
  String get groupLockedBadge => 'Зафиксировано';

  @override
  String get exifGpsStripped => 'GPS будет удалён';

  @override
  String get exifGpsKept => 'GPS сохранится';

  @override
  String get moveToPlaceholder => 'Переместить в…';

  @override
  String get moveToSemantics => 'Переместить активное фото в другую группу';

  @override
  String get igFrameShort => 'IG';

  @override
  String get cropOriginal => 'Оригинал';

  @override
  String get crop4x5 => '4:5';

  @override
  String get crop1x1 => '1:1';

  @override
  String get cropFitWhite => 'Поля белые';

  @override
  String get cropFitBlur => 'Поля размытие';

  @override
  String get cropGridTooltip => 'Сетка третей';

  @override
  String get publishToLabel => 'Публиковать в';

  @override
  String get demoIgError => 'Демо-ошибка IG';

  @override
  String get platformTelegram => 'Telegram';

  @override
  String get platformInstagram => 'Instagram';

  @override
  String get platformPinterest => 'Pinterest';

  @override
  String get platformDisabledNoPhoto => 'Требуется хотя бы одно фото';

  @override
  String get optionTgOriginals => 'Оригиналы в комментариях · TG';

  @override
  String get optionStripGps => 'Удалять GPS';

  @override
  String get optionExifToAi => 'EXIF камеры → ИИ';

  @override
  String get localAiLabel => 'Локальный ИИ';

  @override
  String get aiStyleSemantics => 'Стиль ИИ';

  @override
  String get styleEditorial => 'Редакционный';

  @override
  String get styleMinimal => 'Минимализм';

  @override
  String get styleStorytelling => 'Сторителлинг';

  @override
  String get stylePhotojournalism => 'Фотожурналистика';

  @override
  String get styleCustom => 'Свой';

  @override
  String get actionGenerateAi => 'Сгенерировать ИИ';

  @override
  String get actionGeneratingAi => 'Генерация…';

  @override
  String actionRegeneratePlatform(String platform) {
    return 'Перегенерировать $platform';
  }

  @override
  String get actionRegenerateHashtags => 'Перегенерировать хештеги';

  @override
  String get actionDismiss => 'Скрыть';

  @override
  String aiProgressPreparing(int done, int total) {
    return 'Подготовка фото ($done / $total)…';
  }

  @override
  String aiProgressGenerating(String model) {
    return 'Генерация через $model…';
  }

  @override
  String aiProgressRegeneratingPlatform(String platform, String model) {
    return 'Перегенерация $platform через $model…';
  }

  @override
  String aiProgressRegeneratingHashtags(String model) {
    return 'Перегенерация хештегов через $model…';
  }

  @override
  String get aiContextHintPlaceholder => 'Добавьте контекст для ИИ';

  @override
  String get telegramCaptionLabel => 'Подпись для Telegram';

  @override
  String get instagramCaptionLabel => 'Подпись для Instagram';

  @override
  String get hashtagsLabel => 'Хештеги';

  @override
  String get pinTitleLabel => 'Заголовок пина';

  @override
  String get pinDescriptionLabel => 'Описание пина';

  @override
  String get pinBoardSemantics => 'Доска Pinterest';

  @override
  String get optionPinterestAll => 'Все фото отдельными пинами';

  @override
  String get statusReady => 'Готов';

  @override
  String get statusPublished => 'Опубликован';

  @override
  String get statusSending => 'Отправка';

  @override
  String get statusFailed => 'Ошибка';

  @override
  String get statusReviewDuplicate => 'Проверьте дубликат';

  @override
  String get statusNoTargets => 'Нет площадок';

  @override
  String get actionPublish => 'Опубликовать';

  @override
  String get actionRetryFailedOnly => 'Повторить упавшие';

  @override
  String get deliveryStagingR2 => 'Временная загрузка в Cloudflare R2...';

  @override
  String get deliveryUploading => 'Отправка...';

  @override
  String get deliveryIgTimeout =>
      'Таймаут контейнера IG (временный файл R2 удалён)';

  @override
  String get deliveryTgPosted => 'Опубликовано в Telegram';

  @override
  String deliveryTgPostedWithOriginals(int count) {
    return 'Опубликовано + $count оригиналов в комментариях';
  }

  @override
  String get deliveryIgPublished => 'Опубликовано · временный объект R2 удалён';

  @override
  String deliveryPinPublished(String board) {
    return 'Пин добавлен на доску «$board»';
  }

  @override
  String get livePreviewSubtitle => 'Живой предпросмотр';

  @override
  String get previewDevicePhone => 'Телефон';

  @override
  String get previewDeviceWide => 'Широкий';

  @override
  String get previewAccountStudio => 'FinePost Studio';

  @override
  String get previewAccountIgHandle => 'finepost_studio';

  @override
  String get previewPublicChannel => 'Публичный канал';

  @override
  String previewChannelPostMeta(String time) {
    return '$time · Пост в канале';
  }

  @override
  String get previewOffBadge => 'Выкл';

  @override
  String previewDiscussionSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Обсуждение · $count оригиналов',
      few: 'Обсуждение · $count оригинала',
      one: 'Обсуждение · 1 оригинал',
    );
    return '$_temp0';
  }

  @override
  String get previewAutoReplySubtitle => 'Автоответ на пересланный пост';

  @override
  String get previewNoCommentAttachments => 'Без вложений в комментариях';

  @override
  String get previewPrevPhoto => 'Предыдущее фото';

  @override
  String get previewNextPhoto => 'Следующее фото';

  @override
  String previewPhotoIndex(int current, int total) {
    return '$current / $total';
  }

  @override
  String previewPhotoTooltip(int index) {
    return 'Фото $index';
  }

  @override
  String get previewPinCoverOnly => 'Только обложка';

  @override
  String previewPinOfTotal(int current, int total) {
    return 'Пин $current из $total';
  }

  @override
  String previewMoreFromBoard(String board) {
    return 'Ещё с доски «$board»';
  }

  @override
  String get previewTextOnlyTag => 'Только что · Только текст';

  @override
  String get previewJustNow => 'Только что';

  @override
  String fileSizeMb(String size) {
    return '$size МБ';
  }

  @override
  String get historyTitle => 'История публикаций и индекс дубликатов';

  @override
  String historyMeta(int count, String date) {
    return '$count фото · $date';
  }

  @override
  String historyMetaTextOnly(String date) {
    return 'Текстовый пост · $date';
  }

  @override
  String get historyTargetTg => 'TG';

  @override
  String get historyTargetTgOrig => 'TG + ориг.';

  @override
  String get historyTargetTgOk => 'TG OK';

  @override
  String get historyTargetIg => 'IG';

  @override
  String get historyTargetIgFailed => 'IG ошибка (можно повторить)';

  @override
  String get historyTargetPin => 'Pinterest';

  @override
  String historyTargetFailed(String platform) {
    return '$platform ошибка';
  }

  @override
  String get settingsLanguageLabel => 'Язык';

  @override
  String get settingsLanguageEn => 'Английский';

  @override
  String get settingsLanguageRu => 'Русский';

  @override
  String get settingsStorageTitle => 'Локальное хранилище';

  @override
  String get settingsStorageVaultLabel => 'Хранилище секретов';

  @override
  String get settingsStorageSqliteReady => 'SQLite готова';

  @override
  String get settingsStorageMemoryOnly => 'Только в памяти';

  @override
  String get settingsDefaultsTitle => 'Публикация и EXIF по умолчанию';

  @override
  String get settingsDefaultsDesc =>
      'Эти настройки применяются к новым постам.';

  @override
  String get settingsDefaultStripGps => 'Удалять GPS-координаты';

  @override
  String get settingsDefaultExifToAi => 'Передавать ИИ данные EXIF камеры';

  @override
  String get settingsDefaultTgOriginals =>
      'Прикреплять оригиналы в комментариях Telegram';

  @override
  String get settingsDefaultPinterestAll =>
      'Создавать отдельный пин для каждого фото';

  @override
  String get settingsAiApiKeyLabel => 'Ключ API (необязательно)';

  @override
  String get settingsAiCustomModelHint => 'Введите название модели';

  @override
  String get actionTestConnection => 'Проверить подключение';

  @override
  String get actionTestingConnection => 'Проверка подключения…';

  @override
  String get actionSave => 'Сохранить';

  @override
  String get actionClear => 'Очистить';

  @override
  String get actionShowSecret => 'Показать секрет';

  @override
  String get actionHideSecret => 'Скрыть секрет';

  @override
  String get settingsSecretSaved => 'Сохранено';

  @override
  String get settingsSecretNotSet => 'Не задано';

  @override
  String get settingsSecretPlaceholderSaved =>
      'Введите новое значение для замены сохранённого';

  @override
  String get settingsTgSectionTitle => 'Бот Telegram';

  @override
  String get settingsTgBotTokenLabel => 'Токен бота';

  @override
  String get settingsTgChannelLabel => '@username или ID канала';

  @override
  String get settingsTgDiscussionLabel => 'ID группы обсуждений';

  @override
  String get settingsTgDiscussionHint =>
      'Определяется при проверке подключения к каналу';

  @override
  String get settingsIgSectionTitle => 'Instagram';

  @override
  String get settingsIgTokenLabel => 'Долгосрочный токен доступа';

  @override
  String get settingsIgUserIdLabel => 'ID пользователя Instagram';

  @override
  String get settingsIgAppIdLabel => 'ID приложения Instagram';

  @override
  String get settingsIgAppSecretLabel => 'Секрет приложения Instagram';

  @override
  String get settingsPinSectionTitle => 'Pinterest';

  @override
  String get settingsPinAppIdLabel => 'ID приложения Pinterest';

  @override
  String get settingsPinAppSecretLabel => 'Секрет приложения Pinterest';

  @override
  String get settingsPinTokenLabel => 'Токен доступа';

  @override
  String get settingsPinAccessTierLabel => 'Уровень доступа';

  @override
  String get settingsPinTierTrial => 'Пробный (песочница)';

  @override
  String get settingsPinTierStandard => 'Стандартный';

  @override
  String get settingsR2AccountIdLabel => 'ID аккаунта Cloudflare';

  @override
  String get settingsR2BucketLabel => 'Имя бакета';

  @override
  String get settingsR2PublicUrlLabel => 'Публичный базовый URL (HTTPS)';

  @override
  String get settingsR2AccessKeyLabel => 'ID ключа доступа';

  @override
  String get settingsR2SecretKeyLabel => 'Секретный ключ доступа';

  @override
  String get settingsCloudflaredPathLabel => 'Путь к cloudflared';

  @override
  String get settingsCloudflaredPathHint =>
      'Оставьте поле пустым для поиска cloudflared в PATH';

  @override
  String get settingsStatusConfigured => 'Настроено';

  @override
  String get settingsStatusNotConfigured => 'Не настроено';

  @override
  String get settingsStatusStandard => 'Стандартный доступ';

  @override
  String get settingsStatusError => 'Ошибка';

  @override
  String get noticeSecretSaved => 'Секрет сохранён';

  @override
  String get noticeSecretCleared => 'Секрет удалён';

  @override
  String get noticeConnectionOk => 'Подключение установлено';

  @override
  String get noticeConnectionFailed => 'Не удалось подключиться';

  @override
  String get noticePersistenceError =>
      'Не удалось сохранить изменения на устройстве';

  @override
  String get settingsAppearanceTitle => 'Оформление и точность цвета';

  @override
  String get settingsAppearanceDesc =>
      'Выберите строго нейтральный холст для точной оценки цвета фотографий или динамическую палитру Material You под активную серию.';

  @override
  String get settingsCanvasNeutral => 'Нейтральный холст';

  @override
  String get settingsCanvasDynamic => 'Dynamic Material You';

  @override
  String get settingsBrightnessDark => 'Тёмная';

  @override
  String get settingsBrightnessLight => 'Светлая';

  @override
  String get settingsAiTitle => 'Локальный ИИ-сервер (OpenAI-совместимый)';

  @override
  String get settingsAiUrlLabel => 'Базовый URL ИИ';

  @override
  String get settingsAiModelLabel => 'Модель VLM';

  @override
  String get settingsAiModelGemma4b =>
      'gemma4:e4b (Рекомендуется · переменный формат)';

  @override
  String get settingsAiModelGemma2b => 'gemma4:e2b (Быстрая · AMD iGPU / CPU)';

  @override
  String get settingsAiModelQwen4b => 'qwen3-vl:4b (Сильный OCR и детали)';

  @override
  String get settingsAiFootNote =>
      'Автогруппировка работает локально на CPU через квантизованный SigLIP ONNX (~45 мс/фото, не будит dGPU).';

  @override
  String get settingsPlatformsTitle =>
      'Подключённые площадки (шифрованный keyring)';

  @override
  String get settingsPlatformTgRow => 'Telegram Bot + группа обсуждений';

  @override
  String get settingsPlatformIgRow =>
      'Instagram Login API (автообновление 60 дн.)';

  @override
  String get settingsPlatformPinRow => 'Pinterest API v5';

  @override
  String get settingsStatusConnected => 'Подключено';

  @override
  String get settingsStatusTrial => 'Пробный доступ';

  @override
  String get settingsStagingTitle => 'Временный стейджинг медиа для Instagram';

  @override
  String get settingsStagingR2 =>
      'Cloudflare R2 (основной · автоудаление после поста)';

  @override
  String get settingsStagingTunnel =>
      'cloudflared Quick Tunnel (локальный резерв)';

  @override
  String get settingsStagingFootNote =>
      'Временные файлы удаляются сразу в finally и дополнительно защищены 24-часовым правилом очистки бакета.';

  @override
  String get settingsSiglipTitle =>
      'Локальная визуальная группировка (SigLIP ONNX CPU)';

  @override
  String get settingsSiglipEngineCpu => 'Нативное CPU-ядро';

  @override
  String get settingsSiglipEngineUnavailable => 'Нативное ядро недоступно';

  @override
  String get settingsSiglipStatusReady => 'Модель готова';

  @override
  String get settingsSiglipStatusDownloading => 'Загрузка…';

  @override
  String get settingsSiglipStatusNotDownloaded =>
      'Не загружена — быстрый визуальный фолбэк';

  @override
  String get settingsSiglipStatusError => 'Ошибка модели';

  @override
  String get settingsSiglipDesc =>
      'Вычисляет квантованные эмбеддинги SigLIP строго на CPU без пробуждения dGPU. До загрузки используется быстрый локальный фолбэк.';

  @override
  String get actionDownloadSiglip => 'Скачать SigLIP (~95 МБ)';

  @override
  String get actionReembedWorkspace => 'Пересчитать эмбеддинги';

  @override
  String siglipReembeddingProgress(int done, int total) {
    return 'Пересчёт ($done / $total)…';
  }

  @override
  String siglipDownloadProgress(String downloaded, String total) {
    return '$downloaded / $total МБ';
  }

  @override
  String get shortcutsTitle => 'Горячие клавиши';

  @override
  String get shortcutsSubtitle =>
      'Навигация с клавиатуры с полным паритетом мыши';

  @override
  String get actionClose => 'Закрыть';

  @override
  String get shortcutNextPrevGroup => 'Следующая / предыдущая группа';

  @override
  String get shortcutNextPrevPhoto => 'Следующее / предыдущее фото';

  @override
  String get shortcutFocusTraverse => 'Переход фокуса по элементам';

  @override
  String get shortcutCycleChannel => 'Переключить канал превью';

  @override
  String get shortcutFocusSearch => 'Перейти в поиск';

  @override
  String get shortcutGenerateAi => 'Сгенерировать подписи ИИ';

  @override
  String get shortcutPublish => 'Опубликовать / повторить пост';

  @override
  String get shortcutToggleCanvas => 'Нейтральная / динамическая тема';

  @override
  String get shortcutSetCover => 'Сделать активное фото обложкой';

  @override
  String get shortcutToggleHelp => 'Открыть / закрыть справку клавиш';

  @override
  String get shortcutEscape => 'Закрыть окно / снять фокус';

  @override
  String get shortcutOr => 'или';

  @override
  String get noticeThemeDynamic =>
      'Тема: Dynamic Material You (от активной группы)';

  @override
  String get noticeThemeNeutral =>
      'Тема: нейтральный холст без цветового оттенка';

  @override
  String noticeCoverSet(String fileName) {
    return 'Обложкой группы выбрано фото $fileName';
  }

  @override
  String get noticeClusterSplit =>
      'Перегруппировка в RAM: выделен 1 отдельный кадр в новую группу';

  @override
  String get noticeClusterMerged =>
      'Перегруппировка в RAM: похожие кадры объединены обратно';

  @override
  String noticeMovedPhoto(String fileName, String groupTitle) {
    return 'Фото $fileName перенесено → $groupTitle';
  }

  @override
  String get noticeImportedPhoto =>
      'Импортировано 1 фото (CPU SigLIP эмбеддинг: 44 мс)';

  @override
  String get noticeCreatedTextPost =>
      'Создан текстовый пост (Instagram и Pinterest отключены без фото)';

  @override
  String noticeAiGenerating(String style, String model) {
    return 'Генерация ($style) через Ollama $model...';
  }

  @override
  String get noticeAiUpdated => 'Подписи и хештеги ИИ обновлены';

  @override
  String noticeAiPlatformUpdated(String platform) {
    return 'Черновик $platform обновлён с ИИ';
  }

  @override
  String noticeAiHashtagsUpdated(String platform) {
    return 'Хештеги $platform обновлены с ИИ';
  }

  @override
  String get noticeAiCancelled => 'Генерация ИИ отменена';

  @override
  String noticeAiFailed(String reason) {
    return 'Ошибка генерации ИИ: $reason';
  }

  @override
  String get noticeNoTargets => 'Выберите хотя бы одну площадку';

  @override
  String get noticeNoPending => 'Нет ожидающих площадок';

  @override
  String get noticePublishPartial =>
      'Опубликовано частично — нажмите «Повторить упавшие» (без дублей!)';

  @override
  String get noticePublishSuccess =>
      'Успешно опубликовано на все выбранные площадки!';

  @override
  String noticeImportedBatch(int count, int groups) {
    return 'Импортировано $count фото в $groups групп';
  }

  @override
  String noticeImportedBatchWithSkipped(int count, int skipped) {
    return 'Импортировано $count фото (пропущено неподдерживаемых: $skipped)';
  }

  @override
  String noticeImportUnsupportedOnly(int skipped) {
    return 'Поддерживаемые фото не найдены (пропущено: $skipped; только JPEG/PNG/WebP)';
  }

  @override
  String get noticeImportNoneFound => 'В выборе не найдено изображений';

  @override
  String get noticeImportCancelled => 'Импорт фото отменён';

  @override
  String get noticeImportFailed =>
      'Не удалось импортировать выбранные изображения';

  @override
  String get noticeMediaCoreUnavailable => 'Нативное медиаядро недоступно';

  @override
  String noticeGroupSplit(String groupTitle) {
    return 'Разделено в новую группу: $groupTitle';
  }

  @override
  String noticeGroupMerged(String sourceTitle, String targetTitle) {
    return 'Группа «$sourceTitle» объединена с «$targetTitle»';
  }

  @override
  String noticeGroupsUnlocked(int count) {
    return 'Ручные группы сняты — перегруппировано в $count групп';
  }

  @override
  String get noticeSiglipReady =>
      'Модель SigLIP ONNX готова для визуальной группировки на CPU';

  @override
  String get noticeSiglipDownloadCancelled => 'Загрузка модели SigLIP отменена';

  @override
  String noticeSiglipReembedded(int count) {
    return 'Обновлены визуальные эмбеддинги для $count фото';
  }

  @override
  String tgOversizedWarning(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count оригиналов превышают лимит Telegram Bot API 50 МБ ($names)',
      few: '$count оригинала превышают лимит Telegram Bot API 50 МБ ($names)',
      one: '1 оригинал превышает лимит Telegram Bot API 50 МБ ($names)',
    );
    return '$_temp0';
  }

  @override
  String get optionSkipOversizedOriginals => 'Пропускать оригиналы > 50 МБ';

  @override
  String get previewOversizedBadge => '> 50 МБ';

  @override
  String get previewMore => 'ещё';

  @override
  String get previewLess => 'свернуть';

  @override
  String get actionSyncBoards => 'Обновить доски';

  @override
  String get actionSyncingBoards => 'Обновление…';

  @override
  String get settingsPinRefreshTokenLabel => 'Токен обновления (необязательно)';

  @override
  String settingsPinBoardsSynced(int count) {
    return 'В кэше досок: $count';
  }

  @override
  String get deliveryPreparingMedia => 'Подготовка медиа...';

  @override
  String get deliveryStagingTunnel => 'Временный туннель cloudflared...';

  @override
  String get deliveryTgWaitingForward =>
      'Пост отправлен · ожидание форварда в обсуждении...';

  @override
  String get deliveryTgUploadingOriginals =>
      'Отправка оригиналов в комментарии...';

  @override
  String get deliveryTgCommentTimeout =>
      'Пост отправлен · таймаут комментария (повторить только комментарий)';

  @override
  String get deliveryTgPostedOversizedSkipped =>
      'Опубликовано в Telegram (оригиналы > 50 МБ пропущены)';

  @override
  String get deliveryIgPublishedTunnel =>
      'Опубликовано · туннель cloudflared остановлен';

  @override
  String get deliveryIgPublishedCleanupWarning =>
      'Опубликовано · не удалось удалить временный файл R2 (сработает TTL 24 ч)';

  @override
  String get deliveryIgTimeoutCleanupFailed =>
      'Таймаут контейнера IG (удаление R2 не подтверждено; сработает TTL 24 ч)';

  @override
  String deliveryPinPublishedTrial(String board) {
    return 'Пин на доске «$board» (песочница Trial)';
  }

  @override
  String deliveryPinPublishedStandard(String board) {
    return 'Пин на доске «$board» (Standard)';
  }

  @override
  String get historyTargetTgCommentFailed => 'TG (коммент не ушёл)';

  @override
  String historyTargetPartialFailed(String platform) {
    return '$platform частично';
  }

  @override
  String get noticePublishFailed =>
      'Публикация не удалась — проверьте ошибки площадок ниже';

  @override
  String get noticePublishCancelled => 'Публикация отменена';

  @override
  String noticeBoardsSynced(int count) {
    return 'Загружено досок Pinterest: $count';
  }

  @override
  String noticeBoardsSyncFailed(String reason) {
    return 'Не удалось обновить доски Pinterest: $reason';
  }

  @override
  String get previewChannelSwitcherSemantics => 'Площадка предпросмотра';

  @override
  String get previewDeviceSwitcherSemantics => 'Режим предпросмотра';

  @override
  String get settingsCanvasSemantics => 'Режим цвета холста';

  @override
  String get settingsBrightnessSemantics => 'Яркость темы';

  @override
  String presetPillLabel(String name) {
    return '$name';
  }

  @override
  String get presetCustomLabel => 'Своя связка';

  @override
  String get presetNoPresets => 'Нет пресетов';

  @override
  String get presetTooltip => 'Переключить пресет аккаунтов';

  @override
  String get presetDefaultSection => 'По умолчанию для новых постов';

  @override
  String get presetApplyToPost => 'Применить к текущему посту';

  @override
  String get presetManageAccounts => 'Настроить аккаунты…';

  @override
  String routingTargetTooltip(String platform, String target) {
    return '$platform: $target';
  }

  @override
  String get routingNoAccount => 'Не выбран';

  @override
  String get routingNoChannel => 'Нет канала';

  @override
  String get routingManageChannels => 'Настроить каналы…';

  @override
  String get routingManageAccounts => 'Настроить аккаунты…';

  @override
  String routingBotGroupLabel(String bot) {
    return 'Бот · $bot';
  }

  @override
  String get routingDiscussionLinked => 'Обсуждения подключены';

  @override
  String get routingNoDiscussion => 'Без группы обсуждений';

  @override
  String get routingNoDiscussionOriginalsWarning =>
      'У выбранного канала нет привязанной группы обсуждений — оригиналы не отправятся в комментарии.';

  @override
  String get routingSwitchDestinationTooltip => 'Сменить канал или аккаунт';

  @override
  String get routingTrialBadge => 'Trial';

  @override
  String get routingStandardBadge => 'Standard';

  @override
  String duplicateSameDestinationNote(String destination) {
    return 'Уже публиковалось в $destination';
  }

  @override
  String duplicateOtherDestinationNote(String destination) {
    return 'Ранее выкладывалось в $destination — свободно для текущей цели';
  }

  @override
  String get settingsAccountsTitle => 'Аккаунты и каналы';

  @override
  String get settingsPresetsTitle => 'Быстрые связки (пресеты)';

  @override
  String get settingsPresetsEmpty =>
      'Пресетов пока нет. Объедините TG-канал, Instagram и Pinterest для переключения в один клик.';

  @override
  String get actionAddPreset => 'Новый пресет';

  @override
  String get actionEditPreset => 'Изменить';

  @override
  String get actionDeletePreset => 'Удалить';

  @override
  String get presetNameLabel => 'Название пресета';

  @override
  String get presetTelegramChannelLabel => 'Канал Telegram';

  @override
  String get presetInstagramAccountLabel => 'Аккаунт Instagram';

  @override
  String get presetPinterestAccountLabel => 'Аккаунт Pinterest';

  @override
  String get presetNoneOption => 'Нет (оставить по умолчанию)';

  @override
  String get settingsTgBotsTitle => 'Telegram-боты и каналы';

  @override
  String get actionAddTgBot => 'Добавить бота';

  @override
  String get actionAddTgChannel => 'Добавить канал';

  @override
  String get settingsBotNameLabel => 'Название бота';

  @override
  String get settingsChannelNameLabel => 'Название канала';

  @override
  String get actionVerifyChannel => 'Проверить канал';

  @override
  String get actionSetDefault => 'По умолчанию';

  @override
  String get badgeDefault => 'По умолчанию';

  @override
  String get actionDeleteAccount => 'Удалить';

  @override
  String get settingsNoTgChannels =>
      'У этого бота пока нет добавленных каналов.';

  @override
  String get settingsIgAccountsTitle => 'Аккаунты Instagram';

  @override
  String get actionAddIgAccount => 'Добавить аккаунт';

  @override
  String get settingsPinAccountsTitle => 'Аккаунты Pinterest';

  @override
  String get actionAddPinAccount => 'Добавить аккаунт';

  @override
  String get settingsAccountLabelField => 'Название аккаунта';

  @override
  String get settingsConfirmDeleteAccountTitle => 'Удалить аккаунт?';

  @override
  String settingsConfirmDeleteBotBody(int count) {
    return 'У этого бота привязано каналов: $count. Они также будут удалены, а токен очистится из Vault.';
  }

  @override
  String get settingsConfirmDeleteAccountBody =>
      'Сохранённые ключи этого аккаунта будут удалены из Vault.';

  @override
  String get actionConfirmDelete => 'Удалить';

  @override
  String get noticeAccountAdded => 'Аккаунт добавлен';

  @override
  String get noticeAccountDeleted => 'Аккаунт удалён';

  @override
  String get noticeTelegramChannelAdded => 'Канал Telegram добавлен';

  @override
  String get noticeTelegramChannelDeleted => 'Канал Telegram удалён';

  @override
  String get noticePresetSaved => 'Пресет сохранён';

  @override
  String get noticePresetDeleted => 'Пресет удалён';

  @override
  String noticePresetApplied(String name) {
    return 'Применён пресет: $name';
  }

  @override
  String noticePresetDefaultChanged(String name) {
    return 'Пресет по умолчанию: $name';
  }

  @override
  String historyTargetWithDestination(String platform, String destination) {
    return '$platform · $destination';
  }
}
