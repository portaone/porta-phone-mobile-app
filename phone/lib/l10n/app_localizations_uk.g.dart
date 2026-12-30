// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.g.dart';

// ignore_for_file: type=lint

/// The translations for Ukrainian (`uk`).
class AppLocalizationsUk extends AppLocalizations {
  AppLocalizationsUk([String locale = 'uk']) : super(locale);

  @override
  String get account_selfCarePasswordExpired_message =>
      'Термін дії вашого пароля самообслуговування минув. Оновіть його за допомогою самообслуговування.\nДоки пароль не буде змінено, доступ до служби буде обмежено.';

  @override
  String get actionpad_SemanticsLabel_backspace => 'Стерти';

  @override
  String agoTicker_daysAgo(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days днів тому',
      many: '$days днів тому',
      few: '$days дні тому',
      one: '$days день тому',
      zero: '',
    );
    return '$_temp0';
  }

  @override
  String agoTicker_hoursAgo(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours годин тому',
      many: '$hours годин тому',
      few: '$hours години тому',
      one: '$hours годину тому',
      zero: '',
    );
    return '$_temp0';
  }

  @override
  String agoTicker_minutesAgo(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes хвилин тому',
      many: '$minutes хвилин тому',
      few: '$minutes хвилини тому',
      one: '$minutes хвилину тому',
      zero: '',
    );
    return '$_temp0';
  }

  @override
  String agoTicker_secondsAgo(num seconds) {
    final intl.NumberFormat secondsNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String secondsString = secondsNumberFormat.format(seconds);

    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$secondsString секунд тому',
      many: '$secondsString секунд тому',
      few: '$secondsString секунди тому',
      one: '$secondsString секунду тому',
      zero: 'Щойно',
    );
    return '$_temp0';
  }

  @override
  String get alertDialogActions_no => 'Ні';

  @override
  String get alertDialogActions_ok => 'Ок';

  @override
  String get alertDialogActions_yes => 'Так';

  @override
  String get attachmentsSettings_CachePart_audio => 'Аудіо';

  @override
  String get attachmentsSettings_CachePart_files => 'Файли';

  @override
  String get attachmentsSettings_CachePart_other => 'Інше';

  @override
  String get attachmentsSettings_CachePart_partlyDownloaded => 'Завантажено частково';

  @override
  String get attachmentsSettings_CachePart_photos => 'Фото';

  @override
  String get attachmentsSettings_CachePart_videos => 'Відео';

  @override
  String get attachmentsSettings_Cache_description =>
      'Зображення, відео та файли повідомлень, збережені на цьому пристрої, разом із мініатюрами. Очищення звільняє місце; файл завантажиться знову, коли його буде показано або відкрито.';

  @override
  String get attachmentsSettings_Cache_title => 'Файли на цьому пристрої';

  @override
  String get attachmentsSettings_Heading_autoDownload => 'Автоматичне завантаження';

  @override
  String get attachmentsSettings_Heading_storage => 'Сховище';

  @override
  String get attachmentsSettings_Tile_keepDays => 'Зберігати невідкриті файли';

  @override
  String get attachmentsSettings_Tile_mobileLimit => 'Автоматично завантажувати через мобільні дані';

  @override
  String get attachmentsSettings_Tile_sizeLimit => 'Обмеження розміру кешу';

  @override
  String get attachmentsSettings_Tile_wifiLimit => 'Автоматично завантажувати через Wi-Fi';

  @override
  String attachmentsSettings_Value_days(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days днів',
      few: '$days дні',
      one: '$days день',
    );
    return '$_temp0';
  }

  @override
  String attachmentsSettings_Value_months(int months) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: '$months місяця',
      many: '$months місяців',
      few: '$months місяці',
      one: '$months місяць',
    );
    return '$_temp0';
  }

  @override
  String get attachmentsSettings_Value_noLimit => 'Без обмежень';

  @override
  String get attachmentsSettings_Value_off => 'Вимкнено';

  @override
  String attachmentsSettings_Value_upTo(String size) {
    return 'Файли до $size';
  }

  @override
  String get attachmentsSettings_Value_week => '1 тиждень';

  @override
  String get attachmentsSettings_Value_year => '1 рік';

  @override
  String get audioClip_Label_speaker => 'Гучномовець';

  @override
  String audioClip_Label_speed(String speed) {
    return '$speed×';
  }

  @override
  String get audioClip_SemanticsLabel_nowPlaying => 'Зараз грає';

  @override
  String get audioClip_SemanticsLabel_stopAndClose => 'Зупинити й закрити';

  @override
  String get audioClip_SemanticsLabel_speed => 'Швидкість відтворення';

  @override
  String get audioClip_Label_playbackError => 'Помилка відтворення';

  @override
  String get audioClip_Label_retry => 'Спробувати ще раз';

  @override
  String get audioClip_SemanticsLabel_loading => 'Завантаження';

  @override
  String get audioClip_SemanticsLabel_pause => 'Пауза';

  @override
  String get audioClip_SemanticsLabel_play => 'Відтворити';

  @override
  String get audioClip_SemanticsLabel_playAgain => 'Відтворити ще раз';

  @override
  String audioClip_SemanticsValue_position(String position, String duration) {
    return '$position із $duration';
  }

  @override
  String get autoprovision_errorSnackBar_invalidToken =>
      'Облікові дані для автоконфігурації відхилено сервером. Запросіть нове посилання для конфігурації.';

  @override
  String get autoprovision_ReloginDialog_confirm => 'Підтвердити';

  @override
  String get autoprovision_ReloginDialog_decline => 'Відмовитися';

  @override
  String get autoprovision_ReloginDialog_text =>
      'Використати нові облікові дані для автентифікації з посилання? Поточну сесію буде завершено.';

  @override
  String get autoprovision_ReloginDialog_title => 'Підтвердження повторного входу';

  @override
  String get autoprovision_successSnackBar_used =>
      'Ваші налаштування було успішно отримано, застосунок готовий до використання';

  @override
  String get callCenter_AppBarTitle => 'Мої черги';

  @override
  String get callCenter_Button_retry => 'Спробувати ще раз';

  @override
  String get callCenter_Snackbar_changeFailed => 'Не вдалося змінити ваш статус у черзі. Спробуйте ще раз.';

  @override
  String get callCenter_Snackbar_queueGone => 'Ця черга більше не ваша. Список оновлено.';

  @override
  String get callCenter_Snackbar_readOnly =>
      'Сервер зараз працює лише на читання, тож статус у черзі змінити не можна.';

  @override
  String get callCenter_Switch_allQueues => 'Усі черги';

  @override
  String callCenter_Text_agentsOfTotal(int loggedIn, int total) {
    return 'агентів: $loggedIn з $total';
  }

  @override
  String get callCenter_Text_loadFailed => 'Не вдалося завантажити ваші черги.';

  @override
  String callCenter_Text_callersWaiting(int count) {
    return 'очікують: $count';
  }

  @override
  String get callCenter_Text_callersWaitingUnknown => 'очікують: —';

  @override
  String callCenter_Text_loggedInOfTotal(int loggedIn, int total) {
    return 'На лінії в $loggedIn з $total черг';
  }

  @override
  String get callCenter_Text_noQueues => 'Ви не є агентом жодної черги дзвінків.';

  @override
  String get callCenter_Text_offline => 'Не на лінії';

  @override
  String get callCenter_Text_online => 'На лінії';

  @override
  String get callTileActions_contact => 'Контакт';

  @override
  String get callTileActions_history => 'Історія';

  @override
  String get callTileActions_message => 'Повідомлення';

  @override
  String cacheManagement_Watch_clearQuestion(String name) {
    return 'Очистити: $name?';
  }

  @override
  String get cacheManagement_Button_clear => 'Очистити';

  @override
  String get cacheManagement_Label_empty => 'На цьому пристрої немає кешованих даних';

  @override
  String cacheManagement_Label_itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count запису',
      many: '$count записів',
      few: '$count записи',
      one: '$count запис',
    );
    return '$_temp0';
  }

  @override
  String cacheManagement_Label_sizeBytes(String size) {
    return '$size Б';
  }

  @override
  String cacheManagement_Label_sizeGigabytes(String size) {
    return '$size ГБ';
  }

  @override
  String cacheManagement_Label_sizeKilobytes(String size) {
    return '$size КБ';
  }

  @override
  String cacheManagement_Label_sizeMegabytes(String size) {
    return '$size МБ';
  }

  @override
  String get cacheManagement_Label_unknown => 'Невідомо';

  @override
  String get cacheManagement_Widget_screenTitle => 'Сховище та кеш';

  @override
  String get callTileActions_more => 'Більше';

  @override
  String get call_SemanticsLabel_hideControls => 'Сховати керування дзвінком';

  @override
  String get call_SemanticsLabel_showControls => 'Показати керування дзвінком';

  @override
  String get call_SemanticsLabel_openCrm => 'Відкрити CRM';

  @override
  String get keypad_SemanticsLabel_number => 'Номер телефону';

  @override
  String get keypad_SemanticsAction_paste => 'Вставити номер';

  @override
  String get callCameraPreview_SemanticsLabel_switchCamera => 'Перемкнути камеру';

  @override
  String get callThumbnail_SemanticsAction_moveTopLeft => 'Перемістити у верхній лівий кут';

  @override
  String get callThumbnail_SemanticsAction_moveTopRight => 'Перемістити у верхній правий кут';

  @override
  String get callThumbnail_SemanticsAction_moveMiddleLeft => 'Перемістити ліворуч по центру';

  @override
  String get callThumbnail_SemanticsAction_moveMiddleRight => 'Перемістити праворуч по центру';

  @override
  String get callThumbnail_SemanticsAction_moveBottomLeft => 'Перемістити у нижній лівий кут';

  @override
  String get callThumbnail_SemanticsAction_moveBottomRight => 'Перемістити у нижній правий кут';

  @override
  String get callThumbnail_SemanticsLabel_returnToCall => 'Повернутися до дзвінка';

  @override
  String callTile_SemanticsLabel_call(String name) {
    return 'Подзвонити $name';
  }

  @override
  String callTile_SemanticsLabel_videoCall(String name) {
    return 'Відеодзвінок $name';
  }

  @override
  String get callerId_SemanticsLabel_addMatch => 'Додати відповідність телефонного коду';

  @override
  String get callerId_SemanticsLabel_matchNumber => 'Номер, який показувати для цього телефонного коду';

  @override
  String get callerId_SemanticsLabel_defaultNumber => 'Номер, з якого телефонувати за замовчуванням';

  @override
  String callerId_SemanticsLabel_matchPrefix(String country) {
    return 'Телефонний код для відповідності, зараз $country';
  }

  @override
  String callerId_SemanticsLabel_removeMatch(String dialCode) {
    return 'Видалити відповідність для $dialCode';
  }

  @override
  String callerId_SemanticsLabel_matchRule(String dialCode, String number) {
    return 'Дзвінки на $dialCode показують $number';
  }

  @override
  String callerId_SemanticsLabel_matchRuleWithCountry(String dialCode, String country, String number) {
    return 'Дзвінки на $dialCode, $country, показують $number';
  }

  @override
  String get call_CallActionsTooltip_accept => 'Прийняти';

  @override
  String get call_CallActionsTooltip_accept_inviteToAttendedTransfer => 'Прийняти переадресацію';

  @override
  String get call_CallActionsTooltip_attended_transfer => 'Керована переадресація';

  @override
  String get call_CallActionsTooltip_unattendedTransferHint => 'Переадресувати, не поговоривши спершу';

  @override
  String get call_CallActionsTooltip_attendedTransferHint => 'Спершу поговорити, потім переадресувати';

  @override
  String get call_CallActionsTooltip_transferToCallHint => 'З\'єднати з цим дзвінком';

  @override
  String get call_CallActionsTooltip_transferChooseHint => 'Переадресувати на інший номер';

  @override
  String get call_CallActionsTooltip_addParticipantHint => 'Подзвонити комусь і додати до цієї розмови';

  @override
  String get call_CallActionsTooltip_addParticipantHint_conference => 'Подзвонити комусь і додати до конференції';

  @override
  String get call_CallActionsTooltip_cancelInviteHint => 'Перестати дзвонити й повернутися до розмови';

  @override
  String get call_CallActionsTooltip_cancelInviteHint_conference => 'Перестати дзвонити й повернутися до конференції';

  @override
  String get call_CallActionsTooltip_addOrTransfer => 'Додати або переадресувати';

  @override
  String get call_CallActionsTooltip_addParticipant => 'Додати учасника';

  @override
  String call_CallActionsTooltip_cancelInvite(String name) {
    return 'Скасувати запрошення для $name';
  }

  @override
  String get call_CallActionsTooltip_changeAudioDevice => 'Змінити аудіопристрій';

  @override
  String get call_CallActionsTooltip_decline_inviteToAttendedTransfer => 'Відхилити переадресацію';

  @override
  String get call_CallActionsTooltip_device_bluetooth => 'Бездротова гарнітура';

  @override
  String get call_CallActionsTooltip_device_earpiece => 'Розмовний динамік';

  @override
  String get call_CallActionsTooltip_device_speaker => 'Гучномовець';

  @override
  String get call_CallActionsTooltip_device_streaming => 'Потокове відтворення';

  @override
  String get call_CallActionsTooltip_device_unknown => 'Невідомий пристрій';

  @override
  String get call_CallActionsTooltip_device_wiredHeadset => 'Дротова гарнітура';

  @override
  String get call_CallActionsTooltip_disableCamera => 'Вимкнути камеру';

  @override
  String get call_CallActionsTooltip_disableSpeaker => 'Вимкнути гучномовець';

  @override
  String get call_CallActionsTooltip_enableCamera => 'Увімкнути камеру';

  @override
  String get call_CallActionsTooltip_cameraPermissionDenied =>
      'Доступ до камери заборонено. Торкніться, щоб відкрити налаштування';

  @override
  String get call_CallActionsTooltip_enableSpeaker => 'Увімкнути гучномовець';

  @override
  String get call_CallActionsTooltip_hangup => 'Завершити';

  @override
  String get call_CallActionsTooltip_hideKeypad => 'Приховати клавіатуру';

  @override
  String get call_CallActionsTooltip_hold => 'Поставити на утримання';

  @override
  String get call_CallActionsTooltip_mute => 'Вимкнути мікрофон';

  @override
  String get call_CallActionsTooltip_showKeypad => 'Показати клавіатуру';

  @override
  String get call_CallActionsTooltip_transfer => 'Переадресація';

  @override
  String get call_CallActionsTooltip_transfer_choose => 'Вибрати номер';

  @override
  String get call_CallActionsTooltip_unattended_transfer => 'Некерована переадресація';

  @override
  String get call_CallActionsTooltip_unhold => 'Зняти з утримання';

  @override
  String get call_CallActionsTooltip_unmute => 'Увімкнути мікрофон';

  @override
  String get call_CallList_incoming => 'Вхідний';

  @override
  String get call_CallList_outgoing => 'Вихідний';

  @override
  String get conferenceRefusal_conferenceDisabled => 'Конференції недоступні для цього облікового запису';

  @override
  String get conferenceRefusal_conferenceAlreadyActive => 'Конференція вже триває';

  @override
  String get conferenceRefusal_lineAlreadyInConference => 'Цей дзвінок уже в конференції';

  @override
  String get conferenceRefusal_callsAreGone => 'Ці дзвінки вже не можна обʼєднати';

  @override
  String get conferenceRefusal_lineNotReady => 'Цей учасник ще приєднується';

  @override
  String get conferenceRefusal_unavailable => 'Не вдалося обʼєднати дзвінки';

  @override
  String get call_CallList_add => 'Додати';

  @override
  String get call_SemanticsLabel_add => 'Додати дзвінки до конференції';

  @override
  String get call_Text_addParticipantNoFreeLine => 'Усі лінії зайняті';

  @override
  String call_CallList_outsideHeader(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дзвінків поза конференцією',
      few: '$count дзвінки поза конференцією',
      one: '$count дзвінок поза конференцією',
    );
    return '$_temp0';
  }

  @override
  String call_ConferencePanel_header(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Конференція - $count учасників',
      few: 'Конференція - $count учасники',
      one: 'Конференція - $count учасник',
    );
    return '$_temp0';
  }

  @override
  String get call_ConferencePanel_you => 'Ви';

  @override
  String get call_ConferencePanel_hostStatus => 'Ведучий';

  @override
  String get call_ConferencePanel_hostStatusAside => 'В іншому дзвінку';

  @override
  String get call_ConferencePanel_parkedNote => 'Ви в іншому дзвінку';

  @override
  String get call_ConferencePanel_participantStatus => 'У конференції';

  @override
  String get call_ConferencePanel_participantMuted => 'Заглушений для всіх';

  @override
  String get call_ConferencePanel_end => 'Завершити';

  @override
  String get call_ConferenceFullScreen_switchCamera => 'Перемкнути камеру';

  @override
  String call_ConferenceFullScreen_participantLeft(String name) {
    return '$name більше не в конференції';
  }

  @override
  String call_ConferenceFullScreen_title(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Конференція · $count учасників',
      few: 'Конференція · $count учасники',
      one: 'Конференція · $count учасник',
    );
    return '$_temp0';
  }

  @override
  String call_ConferenceFullScreen_sharing(String name) {
    return '$name показує екран';
  }

  @override
  String get call_conferenceWithoutVideo_hint => 'Цей дзвінок у конференції без відео';

  @override
  String get call_ConferenceFullScreen_holdUnavailable => 'Утримання недоступне в конференції';

  @override
  String get call_ConferenceFullScreen_videoNotSupported => 'Відео не підтримується';

  @override
  String get call_ConferenceFullScreen_showLarge => 'Показати великим';

  @override
  String call_SemanticsLabel_conferenceParticipantMenu(String name) {
    return 'Ще для $name';
  }

  @override
  String get call_SemanticsLabel_conferenceFullScreen => 'Показати конференцію на весь екран';

  @override
  String call_SemanticsLabel_conferenceParticipantMute(String name) {
    return 'Заглушити $name для всіх';
  }

  @override
  String call_SemanticsLabel_conferenceParticipantUnmute(String name) {
    return 'Увімкнути звук $name для всіх';
  }

  @override
  String call_SemanticsLabel_conferenceParticipantHangup(String name) {
    return 'Завершити дзвінок з $name';
  }

  @override
  String get call_SemanticsLabel_conferenceEnd => 'Завершити конференцію і всі дзвінки в ній';

  @override
  String get call_CallList_merge => 'Обʼєднати';

  @override
  String get call_SemanticsLabel_merge => 'Обʼєднати дзвінки в конференцію';

  @override
  String call_CallList_header(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дзвінка - торкніться, щоб вибрати',
      many: '$count дзвінків - торкніться, щоб вибрати',
      few: '$count дзвінки - торкніться, щоб вибрати',
      one: '$count дзвінок - торкніться, щоб вибрати',
    );
    return '$_temp0';
  }

  @override
  String get call_CallList_statusOnCall => 'Розмова';

  @override
  String call_FocusedActionHint_actingOn(String name) {
    return 'Дія для: $name';
  }

  @override
  String call_FocusedActionHint_willBeEnded(String name) {
    return 'Дзвінок з $name буде завершено';
  }

  @override
  String call_FocusedActionHint_willBeHeld(String name) {
    return 'Дзвінок з $name буде поставлено на утримання';
  }

  @override
  String get call_ToolbarStatus_connecting => 'Підключення...';

  @override
  String call_SemanticsLabel_noiseReductionOff(String action) {
    return '$action. Шумозаглушення вимкнено';
  }

  @override
  String get call_ToolbarStatus_noiseReductionOff => 'Шумозаглушення вимкнено';

  @override
  String get call_ToolbarStatus_reconnecting => 'Перепідключення...';

  @override
  String get call_Watch_more => 'Ще';

  @override
  String get call_Watch_mute => 'Без звуку';

  @override
  String get call_Watch_speaker => 'Динамік';

  @override
  String get call_Watch_audio => 'Звук';

  @override
  String get call_Watch_keypad => 'Клавіші';

  @override
  String get call_Watch_hold => 'Утримати';

  @override
  String get call_Watch_resume => 'Відновити';

  @override
  String get call_Watch_transfer => 'Переадр.';

  @override
  String get call_Watch_camera => 'Камера';

  @override
  String get call_Watch_switchCamera => 'Змінити';

  @override
  String get call_Watch_blur => 'Розмиття';

  @override
  String get call_Watch_calls => 'Дзвінки';

  @override
  String get call_Watch_conference => 'Група';

  @override
  String get call_Watch_drop => 'Відключити';

  @override
  String get call_description_held => 'На утриманні';

  @override
  String get call_description_peerReportsMuted => 'Співрозмовник повідомив, що вас заглушено';

  @override
  String get call_description_peerReportsHostAway => 'Співрозмовник повідомив, що він в іншому дзвінку';

  @override
  String get call_description_incoming => 'Вхідний дзвінок';

  @override
  String get call_description_inviteToAttendedTransfer => 'Вас запросили приєднатися до керованої переадресації';

  @override
  String get call_description_outgoing => 'Вихідний дзвінок';

  @override
  String get call_description_requestToAttendedTransfer => 'Запит на переадресацію';

  @override
  String get call_description_transferProcessing => 'Обробка переадресації';

  @override
  String get call_errorRegisteringSelfManagedPhoneAccount =>
      'Виникла проблема під час реєстрації самокерованого телефонного облікового запису.';

  @override
  String get call_FailureAcknowledgeDialog_title => 'Помилка';

  @override
  String get callProcessingStatus_answering => 'Прийняття виклику, будь ласка, зачекайте…';

  @override
  String get callProcessingStatus_disconnecting => 'Відключення дзвінка, будь ласка, зачекайте…';

  @override
  String get callProcessingStatus_init_media => 'Ініціалізація медіапристроїв';

  @override
  String get callProcessingStatus_invite => 'Створення SIP-сесії';

  @override
  String get callProcessingStatus_preparing => 'Підготовка';

  @override
  String get callProcessingStatus_ringing => 'Іде виклик…';

  @override
  String get callProcessingStatus_routing => 'З\'єднання з абонентом';

  @override
  String get callProcessingStatus_signaling_connecting => 'З\'єднання з віддаленим сервером';

  @override
  String get iceConnectionIssue_iceFail => 'Помилка медіазʼєднання. Перевірте мережу';

  @override
  String get iceConnectionIssue_iceFailNoIcePath => 'Помилка медіазʼєднання. Спробуйте перейти на іншу мережу';

  @override
  String get iceConnectionIssue_iceFailNoIcePathViaVpn => 'VPN може блокувати дзвінок. Спробуйте вимкнути його';

  @override
  String get callNetworkQuality_yourAudioWeak => 'Ваш звук слабкий';

  @override
  String get callNetworkQuality_yourVideoWeak => 'Ваше відео слабке';

  @override
  String get callNetworkQuality_theirAudioWeak => 'Звук співрозмовника слабкий';

  @override
  String get callNetworkQuality_theirVideoWeak => 'Відео співрозмовника слабке';

  @override
  String get callPullBadge_dialogTitle => 'Дзвінки для перехоплення';

  @override
  String get callPullBadge_pickupButtonTitle => 'Перехопити';

  @override
  String get callRecordings_Cache_description =>
      'Відтворення запису розмови зберігає його локальну копію для миттєвого повторного прослуховування. Очищення звільняє місце; запис завантажиться знову під час наступного відтворення.';

  @override
  String get callRecordings_Cache_title => 'Записи розмов';

  @override
  String get call_settings_additional_options => 'Додаткові параметри';

  @override
  String get callStatus_appUnregistered => 'Незареєстровано';

  @override
  String get callStatus_connectError => 'Помилка підключення';

  @override
  String get callStatus_connectIssue => 'Проблема з\'єднання';

  @override
  String get callStatus_connectivityNone => 'Немає інтернет-з\'єднання';

  @override
  String get callStatus_inProgress => 'Підключення…';

  @override
  String get callStatus_ready => 'Підключення встановлено';

  @override
  String get call_SystemErrorDialog_description =>
      'Щоб відновити можливість здійснювати дзвінки, необхідно перезавантажити телефон. Це виправить тимчасову системну помилку.';

  @override
  String get callStatus_serviceUnavailable => 'Сервіс тимчасово недоступний';

  @override
  String get call_SystemErrorDialog_title => 'Системна помилка';

  @override
  String get call_ScreenShareTile_title => 'Показ екрана';

  @override
  String get call_ScreenShareTile_stop => 'Зупинити';

  @override
  String get call_ConferenceFullScreen_screenWaiting => 'Очікування екрана';

  @override
  String get call_screenShare_actionLabel_share => 'Показати екран';

  @override
  String get call_screenShare_actionLabel_stop => 'Зупинити показ';

  @override
  String get call_ThumbnailAvatar_currentlyNoActiveCall => 'Зараз немає активних дзвінків';

  @override
  String get call_videoBackground_actionLabel_disableBlur => 'Вимкнути розмиття';

  @override
  String get call_videoBackground_actionLabel_enableBlur => 'Увімкнути розмиття';

  @override
  String get call_videoView_actionLabel_cover => 'Заповнити';

  @override
  String get call_videoView_actionLabel_fit => 'Вмістити';

  @override
  String get cdrs_noMissedCalls_message => 'Немає пропущених дзвінків';

  @override
  String get cdrs_noRecentCalls_message => 'Немає останніх дзвінків';

  @override
  String get cdrs_noRecordedCalls_message => 'Немає записаних дзвінків';

  @override
  String get cdrs_SemanticsLabel_recorded => 'Записано';

  @override
  String get cdrs_Text_recording => 'Запис розмови';

  @override
  String get cdrs_refreshFailed_message => 'Не вдалося оновити історію дзвінків - спробуйте ще раз';

  @override
  String get common_Watch_openOnPhone_message => 'Відкривається на телефоні';

  @override
  String get common_Watch_openOnPhone_hint => 'Читайте на підключеному телефоні';

  @override
  String get common_Watch_openOnPhone_action => 'Відкрити на телефоні';

  @override
  String get common_Watch_openOnPhone_sent => 'Перевірте телефон';

  @override
  String get common_Watch_openOnPhone_sentHint => 'Сторінку відкрито там';

  @override
  String get common_Watch_openOnPhone_failed => 'Телефон не підключено';

  @override
  String get common_Watch_openOnPhone_failedHint => 'Підключіть телефон і спробуйте ще раз';

  @override
  String get common_Watch_openOnPhone_retry => 'Спробувати ще раз';

  @override
  String get common_Watch_phoneOnly => 'Відкрийте це в застосунку на телефоні';

  @override
  String get common_SemanticsLabel_loading => 'Завантаження';

  @override
  String get common_noInternetConnection_message =>
      'Схоже, ви не підключені до Інтернету. Перевірте своє підключення і спробуйте ще раз.';

  @override
  String get common_noInternetConnection_retryButton => 'Спробувати ще раз';

  @override
  String get common_noInternetConnection_title => 'Немає підключення до Інтернету';

  @override
  String get common_problemWithLoadingPage => 'Виникла проблема з завантаженням сторінки.';

  @override
  String contact_SemanticsLabel_addFavorite(String number) {
    return 'Додати $number до обраних';
  }

  @override
  String contact_SemanticsLabel_optionInfo(String option) {
    return 'Що означає $option';
  }

  @override
  String contact_SemanticsLabel_removeFavorite(String number) {
    return 'Прибрати $number з обраних';
  }

  @override
  String contact_SemanticsLabel_sendEmail(String address) {
    return 'Написати листа на $address';
  }

  @override
  String contact_SemanticsLabel_transfer(String number) {
    return 'Переадресувати поточний дзвінок на $number';
  }

  @override
  String contact_SemanticsLabel_addParticipant(String number) {
    return 'Додати $number до розмови';
  }

  @override
  String contact_SemanticsLabel_attendedTransfer(String number) {
    return 'Поговорити з $number перед переадресацією дзвінка';
  }

  @override
  String get contacts_ContactsScreen_emptyFavorites =>
      'Серед ваших контактів ще немає обраних.\nДодайте контакт, натиснувши зірочку на його картці.';

  @override
  String get contacts_ContactsScreen_searchSemanticsLabel => 'Пошук контактів';

  @override
  String get contacts_ContactsScreen_sourceSemanticsLabel => 'Джерело контактів';

  @override
  String get contacts_agreement_button_text => 'Продовжити';

  @override
  String get contacts_agreement_checkbox_text =>
      'Я погоджуюсь дозволити застосунку доступ до моїх контактів для покращення досвіду користувача.';

  @override
  String get contacts_agreement_toggle_text => 'Дозволити доступ до контактів';

  @override
  String get contacts_agreement_description =>
      'З вашого дозволу застосунок показує контакти вашого телефона у вкладці «Контакти». Ви можете поділитися всіма контактами або лише вибраними. \n\nДані контактів тимчасово зберігаються локально на вашому пристрої для забезпечення функцій, таких як здійснення дзвінків прямо зі застосунку. \n\nЦі дані не збираються, не передаються та не поширюються за межами застосунку.';

  @override
  String get contacts_agreement_title => 'Збір даних';

  @override
  String get contacts_DestinationNumberPicker_title => 'Виберіть номер для дзвінка';

  @override
  String get contacts_ExternalTabButton_refresh => 'Оновити';

  @override
  String get contacts_ExternalTabSnackBar_requestFailed => 'Не вдалося зв\'язатися з сервером - спробуйте ще раз';

  @override
  String get contacts_ExternalTabText_empty => 'Немає контактів';

  @override
  String get contacts_ExternalTabText_emptyOnSearching => 'Контакти не знайдено';

  @override
  String get contacts_ExternalTabText_failure => 'Не вдалося отримати контакти хмарної АТС';

  @override
  String get contacts_LocalTabButton_changeSelection => 'Змінити вибір';

  @override
  String get contacts_LocalTabButton_contactsAgreement => 'Відкрити Налаштування';

  @override
  String get contacts_LocalTabButton_openAppSettings => 'Надати доступ до контактів вашого телефону';

  @override
  String get contacts_LocalTabButton_refresh => 'Оновити';

  @override
  String get contacts_LocalTabText_contactsAgreementFailure =>
      'Щоб синхронізувати локальні контакти, потрібно прийняти угоду в Налаштуваннях.';

  @override
  String get contacts_LocalTabText_empty => 'Немає контактів';

  @override
  String get contacts_LocalTabText_emptyOnSearching => 'Контакти не знайдено';

  @override
  String get contacts_LocalTabText_failure => 'Не вдалося отримати контакти з вашого телефону';

  @override
  String get contacts_LocalTabText_permissionFailure => 'Відсутні дозволи для доступу до контактів вашого телефону';

  @override
  String get contactsSourceFavorites => 'Обрані';

  @override
  String get contactsSourceExternal => 'Хмарна АТС';

  @override
  String get contactsSourceLocal => 'Ваш телефон';

  @override
  String get contacts_LocalTabText_selectionOnly => 'Показано лише вибрані контакти';

  @override
  String get contacts_LocalTabText_selectionOnlyEmpty => 'Показуються лише вибрані контакти, і жодного ще не вибрано';

  @override
  String get contacts_DialogsInfoView_title => 'Інформація про дзвінки (BLF):';

  @override
  String contacts_ContactTile_inCall(Object destination) {
    return 'Розмовляє з: $destination';
  }

  @override
  String get contacts_ContactScreen_options => 'Параметри:';

  @override
  String get contacts_ContactScreen_presenceViaSip => 'Підписатися на статус користувача через SIP (Presence)';

  @override
  String get contacts_ContactScreen_presenceViaSip_tooltip =>
      'Окрім прямого обміну даними (додаток-до-додатку), підписка через функцію SIP-Presence дозволяє отримувати інформацію про статус від інших користувацьких агентів (настільні телефони, окремі софтфони тощо). Рекомендується вмикати лише якщо контакт використовує застарілі клієнти і ви хочете бачити його статус на всіх пристроях.';

  @override
  String get contacts_ContactScreen_dialogsViaSipBlf => 'Підписатись на статус викликів через SIP (BLF/Dialogs)';

  @override
  String get contacts_ContactScreen_dialogsViaSipBlf_tooltip =>
      'Окрім прямого обміну даними (додаток-до-додатку), підписка через функцію SIP-Dialogs дозволяє отримувати інформацію про стан викликів від інших користувацьких агентів (настільні телефони, окремі софтфони тощо). Рекомендується вмикати лише якщо контакт використовує застарілі клієнти і ви хочете бачити стан його викликів на всіх пристроях.';

  @override
  String get copyToClipboard_floatingSnackBar => 'Текст скопійовано';

  @override
  String get copyToClipboard_popupMenuItem => 'Скопіювати в буфер обміну';

  @override
  String get database_Cache_description =>
      'Локальна копія даних із сервера: історія дзвінків, список голосових повідомлень, чати й контакти. Очищення видаляє всі локальні записи; дані завантажаться знову під час наступної синхронізації.';

  @override
  String get database_Cache_title => 'Локальна база даних';

  @override
  String get default_CannotRemoveOwnerMessagingSocketException => 'Неможливо видалити власника';

  @override
  String get default_ChatMemberNotFoundMessagingSocketException => 'Учасника чату не знайдено';

  @override
  String get default_ChatNotFoundMessagingSocketException => 'Чат не знайдено';

  @override
  String get default_ClientExceptionError => 'Сталася проблема з клієнтом HTTP';

  @override
  String get default_ErrorDetails => 'Деталі помилки';

  @override
  String get default_ErrorMessage => 'Повідомлення про помилку';

  @override
  String get default_ErrorPath => 'Шлях помилки';

  @override
  String get default_ErrorTransactionId => 'Ідентифікатор транзакції';

  @override
  String get default_ForbiddenMessagingSocketException => 'Доступ заборонено';

  @override
  String get default_FormatExceptionError => 'Виникла проблема формату відповіді';

  @override
  String get default_InternalErrorMessagingSocketException => 'Внутрішня помилка сервера';

  @override
  String get default_InvalidChatTypeMessagingSocketException => 'Недійсний тип чату';

  @override
  String get default_JoinCrashedMessagingSocketException => 'Під час приєднання до розмови сталася помилка';

  @override
  String get default_MessagingSocketException => 'Сталася помилка при обробці запиту';

  @override
  String get default_RequestFailureError => 'Сталася помилка на сервері';

  @override
  String get default_SelfAuthorityAssignmentForbiddenMessagingSocketException => 'Призначення власних прав заборонено';

  @override
  String get default_SelfRemovalForbiddenMessagingSocketException => 'Видалення себе заборонено';

  @override
  String get default_SmsConversationNotFoundMessagingSocketException => 'SMS-розмову не знайдено';

  @override
  String get default_TimeoutExceptionError => 'Сталася проблема з таймаутом сервера';

  @override
  String get default_TimeoutMessagingSocketException => 'Час очікування відповіді сервера вичерпано';

  @override
  String get default_TlsExceptionError => 'Виникла проблема з безпековим мережевим протоколом (TLS/SSL)';

  @override
  String get default_TypeErrorError => 'Виникла проблема з відповіддю';

  @override
  String get default_UnauthorizedMessagingSocketException => 'Помилка авторизації';

  @override
  String get default_UnauthorizedRequestFailureError => 'Сталася помилка несанкціонованого запиту';

  @override
  String default_UnknownExceptionError(String error) {
    return 'Сталася невідома помилка: $error';
  }

  @override
  String get default_UserAlreadyInChatMessagingSocketException => 'Користувач вже в чаті';

  @override
  String get diagnostic_AppBar_title => 'Діагностика';

  @override
  String get diagnostic_battery_groupTitle => 'Батарея';

  @override
  String get diagnostic_batteryMode_optimized_description =>
      'Фонова активність застосунку керується системою для економії батареї. Може працювати некоректно для вхідних дзвінків, що активуються через push-сповіщення.';

  @override
  String get diagnostic_batteryMode_optimized_title => 'Оптимізовано';

  @override
  String get diagnostic_batteryMode_restricted_description =>
      'Фонова активність застосунку обмежена для економії заряду батареї. Вхідні дзвінки можуть бути пропущені.';

  @override
  String get diagnostic_batteryMode_restricted_title => 'Обмежено';

  @override
  String get diagnostic_batteryMode_unknown_description =>
      'Статус режиму батареї невідомий. Застосунок може поводитися непередбачувано.';

  @override
  String get diagnostic_batteryMode_unknown_title => 'Невідомо';

  @override
  String get diagnostic_batteryMode_unrestricted_description =>
      'Застосунок має повний доступ для роботи у фоновому режимі без обмежень.';

  @override
  String get diagnostic_batteryMode_unrestricted_title => 'Без обмежень';

  @override
  String get diagnostic_battery_navigate_section => 'Перейдіть до розділу «Батарея»';

  @override
  String get diagnostic_battery_tile_title => 'Режим батареї';

  @override
  String get diagnostic_callingMode_groupTitle => 'Режим дзвінків';

  @override
  String get diagnostic_callingMode_tile_title => 'Режим дзвінків';

  @override
  String get diagnostic_callingMode_standalone_title => 'Обмежений режим дзвінків';

  @override
  String get diagnostic_callingMode_standalone_caption =>
      'Автономний режим — можливі обмеження сигналу дзвінка й вибору гарнітури';

  @override
  String get diagnostic_callingMode_standalone_description =>
      'Цей пристрій не підтримує системний механізм дзвінків (Telecom), тому вхідні дзвінки використовують обмежену фонову службу. Дзвінки можуть затримуватися або не надходити, коли система обмежує фонові застосунки. Вибір Bluetooth- чи дротової гарнітури в цьому режимі недоступний.';

  @override
  String get diagnostic_fullScreenIntent_tile_title => 'Повноекранні дзвінки';

  @override
  String get diagnostic_fullScreenIntent_navigate_section => 'Перейдіть до розділу повноекранних сповіщень';

  @override
  String get diagnostic_fullScreenIntent_groupTitle => 'Дзвінки на заблокованому екрані';

  @override
  String get diagnostic_fullScreenIntent_caption => 'Дзвінки приходять сповіщенням, а не на весь екран';

  @override
  String get diagnostic_fullScreenIntent_description =>
      'Дозволяє показувати вхідний дзвінок на весь екран поверх заблокованого екрана, щоб відповісти одразу. Без цього дзвінок приходить сповіщенням, а для відповіді на телефоні з PIN-кодом, графічним ключем або відбитком спершу треба його розблокувати.';

  @override
  String get diagnostic_permission_camera_description =>
      'Цей застосунок потребує дозволу на доступ до камери для здійснення відеодзвінків.';

  @override
  String get diagnostic_permission_camera_title => 'Камера';

  @override
  String get diagnostic_permission_contacts_description =>
      'Контакти, якими ви поділилися, показуються в застосунку, щоб ви могли телефонувати їм і бачити, хто дзвонить. Достатньо поділитися лише вибраними контактами.';

  @override
  String get diagnostic_permission_contacts_title => 'Контакти';

  @override
  String get diagnostic_Watch_openSettings => 'Відкрити налаштування';

  @override
  String get diagnostic_Watch_allow => 'Дозволити';

  @override
  String get diagnostic_Watch_runAgain => 'Перевірити знову';

  @override
  String get diagnosticPermissionDetails_button_managePermission => 'Керування дозволами';

  @override
  String get diagnosticPermissionDetails_button_requestPermission => 'Запит дозволу';

  @override
  String get diagnosticPermissionDetails_title_statusPermission => 'Статус дозволу';

  @override
  String get diagnostic_permission_microphone_description =>
      'Цей застосунок потребує дозволу на доступ до мікрофона для здійснення аудіодзвінків.';

  @override
  String get diagnostic_permission_microphone_title => 'Мікрофон';

  @override
  String get diagnostic_permission_notification_description => 'Дозволяє застосунку активувати вхідні дзвінки.';

  @override
  String get diagnostic_permission_notification_title => 'Сповіщення';

  @override
  String get diagnostic_permissionStatus_denied => 'Доступ заборонено';

  @override
  String get diagnostic_permissionStatus_granted => 'Доступ надано';

  @override
  String get diagnostic_permissionStatus_limited => 'Обмежений доступ';

  @override
  String get diagnostic_permissionStatus_permanentlyDenied => 'Доступ назавжди заборонено';

  @override
  String get diagnostic_permissionStatus_provisional => 'Тимчасовий доступ';

  @override
  String get diagnostic_permissionStatus_restricted => 'Обмежений доступ';

  @override
  String get diagnostic_specialPermissionStatus_denied => 'Доступ заборонено';

  @override
  String get diagnostic_specialPermissionStatus_granted => 'Доступ надано';

  @override
  String get diagnostic_specialPermissionStatus_unknown => 'Невідомо';

  @override
  String get diagnostic_xiaomi_backgroundActivityStart_description =>
      'MIUI/HyperOS не дозволяє показувати екран вхідного дзвінка, поки застосунок працює у фоновому режимі, якщо для нього не надано дозвіл «Показ спливаючих вікон під час роботи у фоновому режимі».';

  @override
  String get diagnostic_xiaomi_backgroundActivityStart_tile_title =>
      'Показ спливаючих вікон під час роботи у фоновому режимі';

  @override
  String get diagnostic_xiaomi_groupTitle => 'Дозволи Xiaomi';

  @override
  String get diagnostic_xiaomi_navigate_section => 'Перейдіть до розділу дозволів заблокованого екрана';

  @override
  String get diagnostic_xiaomi_showWhenLocked_description =>
      'MIUI/HyperOS не дозволяє показувати екран вхідного дзвінка поверх заблокованого екрана, якщо для цього застосунку не надано дозвіл «Показ на заблокованому екрані».';

  @override
  String get diagnostic_xiaomi_showWhenLocked_tile_title => 'Показ на заблокованому екрані';

  @override
  String get diagnosticPushDetails_configuration_title => 'Налаштування служби push-сповіщень';

  @override
  String get diagnosticPushDetails_errorMessage_intro => 'Декілька кроків, які можна спробувати:\n';

  @override
  String get diagnosticPushDetails_errorMessage_step1 => '1. Переконайтеся, що ваш телефон підключений до Інтернету.\n';

  @override
  String get diagnosticPushDetails_errorMessage_step2 =>
      '2. Якщо підключено, перевірте, чи може ваш телефон отримати доступ до сервісів Google, відвідавши веб-сайт.\n';

  @override
  String get diagnosticPushDetails_errorMessage_step3 =>
      '3. Зачекайте кілька хвилин і спробуйте знову – сервери Firebase можуть тимчасово не працювати.\n';

  @override
  String get diagnosticPushDetails_errorMessage_step4 =>
      '4. Перезапустіть сервіси Google Play, щоб переконатися, що вони працюють належним чином.\n';

  @override
  String get diagnosticPushDetails_errorMessage_step5 =>
      '5. Переконайтеся, що сервіси Google Play встановлені на вашому пристрої.\n';

  @override
  String get diagnosticPushDetails_successMessage =>
      'Служба сповіщень успішно налаштована та готова до використання для отримання повідомлень і обробки вхідних дзвінків.';

  @override
  String get diagnostic_pushTokenStatusType_progress => 'В процесі';

  @override
  String get diagnostic_pushTokenStatusType_success => 'Службу успішно налаштовано';

  @override
  String get diagnosticReportDialogAddNoteExpansionTileTitle => 'Додати примітку (необов’язково)';

  @override
  String get diagnosticReportDialogCancelButtonLabel => 'Скасувати';

  @override
  String get diagnosticReportDialogCommentTextFieldHintText => 'Опишіть, що трапилося...';

  @override
  String get diagnosticReportDialogContent =>
      'Цей звіт містить технічні дані, які допоможуть нам виявити проблеми з підключенням.';

  @override
  String get diagnosticReportDialogIncludeSystemLogsSwitchTileSubtitle => 'Потрібні додаткові дозволи.';

  @override
  String get diagnosticReportDialogIncludeSystemLogsSwitchTileTitle => 'Додати системні логи';

  @override
  String get diagnosticReportDialogSendReportButtonLabel => 'Надіслати звіт';

  @override
  String get diagnosticReportDialogTitle => 'Надіслати звіт про діагностику';

  @override
  String get diagnosticScreen_contacts_agreement_description =>
      'Дозвольте застосунку отримати доступ до ваших контактів для покращення досвіду користувача.';

  @override
  String get diagnosticScreen_contacts_agreement_group_title => 'Угода';

  @override
  String get diagnosticScreen_contacts_agreement_title => 'Угода про контакти';

  @override
  String get diagnosticScreen_permissionsGroup_title => 'Дозволи';

  @override
  String get diagnosticScreen_pushNotificationService_title => 'Служба push-сповіщень';

  @override
  String get diagnostic_network_groupTitle => 'Мережа';

  @override
  String get diagnosticNetworkTest_status_offline => 'Офлайн';

  @override
  String get diagnosticNetworkTest_status_reachable => 'Доступно';

  @override
  String get diagnosticNetworkTest_status_restricted => 'Обмежено';

  @override
  String get diagnosticNetworkTest_status_checking => 'Перевірка…';

  @override
  String get diagnosticNetworkTest_status_unreachable => 'Недоступно';

  @override
  String get diagnosticNetworkTestItem_subtitle_noNetwork => 'Немає мережевого підключення';

  @override
  String diagnosticNetworkTestItem_subtitle_publicIps(String ips) {
    return 'Публічна: $ips';
  }

  @override
  String get diagnosticNetworkTestItem_subtitle_stunBlocked => 'STUN заблоковано · ретранслятор доступний';

  @override
  String get diagnosticNetworkTestItem_subtitle_stunUnreachable => 'STUN недоступний · тільки локально';

  @override
  String get diagnosticNetworkTestItem_subtitle_noCandidates => 'ICE-кандидатів не зібрано';

  @override
  String get diagnosticNetworkTestItem_network_wifi => 'WiFi';

  @override
  String get diagnosticNetworkTestItem_network_mobile => 'Мобільна';

  @override
  String get diagnosticNetworkTestItem_network_ethernet => 'Ethernet';

  @override
  String get diagnosticNetworkTestItem_network_vpn => 'VPN';

  @override
  String get diagnosticNetworkTestDetails_title => 'Доступність мережі';

  @override
  String get diagnosticNetworkTestDetails_description =>
      'Перевіряє, чи може пристрій здійснювати та приймати дзвінки через інтернет, зондуючи мережеве підключення.\nServer-reflexive (srflx) кандидати підтверджують доступність публічної IP-адреси через STUN. Relay-кандидати означають, що прямий доступ заблоковано і потрібен TURN-сервер. Лише host-кандидати означають, що STUN недоступний і можливі лише локальні з\'єднання.';

  @override
  String get diagnosticNetworkTestDetails_status => 'Статус';

  @override
  String get diagnosticNetworkTestDetails_candidates => 'Кандидати';

  @override
  String get diagnosticNetworkTestDetails_noNetwork => 'Немає мережевого підключення';

  @override
  String get diagnosticNetworkTestDetails_noCandidates => 'ICE-кандидатів не зібрано';

  @override
  String get favorites_BodyCenter_empty =>
      'Наразі у вас немає обраних номерів.\nДодайте обрані номери з Контактів, використовуючи іконку \"зірочка\"';

  @override
  String get favorites_DeleteConfirmDialog_content => 'Ви впевнені, що хочете видалити поточний обраний номер?';

  @override
  String get favorites_DeleteConfirmDialog_title => 'Підтвердити видалення';

  @override
  String get favorites_SemanticsLabel_reorderDone => 'Завершити впорядкування';

  @override
  String get favorites_SemanticsLabel_reorder => 'Змінити порядок обраних';

  @override
  String favorites_SnackBar_deleted(String name) {
    return '$name видалено';
  }

  @override
  String get favorites_Watch_empty => 'Обраних ще немає';

  @override
  String get favorites_Watch_emptyHint => 'Позначте контакт зірочкою';

  @override
  String get favorites_Watch_notFound => 'Обраних не знайдено';

  @override
  String get favorites_Watch_remove => 'Видалити з обраних';

  @override
  String get favorites_Watch_removeQuestion => 'Видалити з обраних?';

  @override
  String formatPhone(String style, String main, String ext) {
    String _temp0 = intl.Intl.selectLogic(style, {
      'full': '$main (внутр.: $ext)',
      'simple': '$main',
      'only_ext': 'внутр.: $ext',
      'empty': 'Немає номера телефону',
      'other': '$main',
    });
    return '$_temp0';
  }

  @override
  String get locale_default => 'За замовчуванням';

  @override
  String get locale_en => 'Англійська';

  @override
  String get locale_it => 'Італійська';

  @override
  String get locale_uk => 'Українська';

  @override
  String get locale_th => 'Тайська';

  @override
  String get locale_fr => 'Французька';

  @override
  String get locale_pt => 'Португальська';

  @override
  String get login_Button_coreUrlAssignProceed => 'Продовжити';

  @override
  String get login_Button_otpSigninRequestProceed => 'Продовжити';

  @override
  String get login_Button_otpSigninVerifyProceed => 'Перевірити';

  @override
  String get login_Button_otpSigninVerifyRepeat => 'Повторно надіслати код';

  @override
  String login_Button_otpSigninVerifyRepeatInterval(int seconds) {
    return 'Повторно надіслати код ($seconds с.)';
  }

  @override
  String get login_Button_passwordSigninProceed => 'Продовжити';

  @override
  String get login_Button_signIn => 'Увійти';

  @override
  String get login_Button_signupRequestProceed => 'Продовжити';

  @override
  String get login_Button_signUpToDemoInstance => 'Зареєструватися / Увійти';

  @override
  String get login_Button_signupVerifyProceed => 'Перевірити';

  @override
  String get login_Button_signupVerifyRepeat => 'Повторно надіслати код';

  @override
  String login_Button_signupVerifyRepeatInterval(int seconds) {
    return 'Повторно надіслати код ($seconds с.)';
  }

  @override
  String get login_ButtonTooltip_signInToYourInstance => 'Увійти до свого Cloud Backend';

  @override
  String get login_Button_customCoreShort => 'Cloud Backend';

  @override
  String login_CoreVersionUnsupportedExceptionError(String actual, String supportedConstraint) {
    return 'Непідтримувана версія екземпляра, будь ласка, зверніться до адміністратора вашої системи (фактична: $actual, підтримувана: $supportedConstraint)';
  }

  @override
  String login_AppVersionUnsupportedExceptionError(String actual, String minSupported) {
    return 'Версія вашого застосунку більше не підтримується, будь ласка, оновіть застосунок, щоб продовжити (поточна: $actual, мінімальна потрібна: $minSupported)';
  }

  @override
  String get login_RequestFailureAddonRequiredError =>
      'Ваш обліковий запис не має доступу до цього застосунку. Зверніться до свого постачальника послуг';

  @override
  String get login_RequestFailureDeliveryChannelUnspecifiedError =>
      'Цей обліковий запис не має налаштованого способу зв\'язку для отримання коду підтвердження';

  @override
  String get login_RequestFailureDeliveryChannelUnspecifiedPhoneError =>
      'Обліковий запис із цим номером телефону не має налаштованого способу зв\'язку для отримання коду підтвердження';

  @override
  String get login_RequestFailureDeliveryChannelUnspecifiedEmailError =>
      'Обліковий запис із цією адресою електронної пошти не має налаштованого способу зв\'язку для отримання коду підтвердження';

  @override
  String get login_RequestFailureDeviceLimitReachedError => 'Досягнуто ліміту пристроїв. Зверніться до адміністратора.';

  @override
  String get login_RequestFailureDeviceLimitStillReachedError =>
      'Ліміт пристроїв усе ще досягнуто. Вийдіть ще з одного пристрою.';

  @override
  String get login_RequestFailureDeviceSwitchLimitReachedError =>
      'Досягнуто ліміту зміни пристроїв. Зверніться до адміністратора.';

  @override
  String get login_RequestFailurePendingLoginNotFoundError => 'Вхід не було завершено вчасно. Увійдіть ще раз.';

  @override
  String get login_RequestFailurePendingLoginSessionNotFoundError => 'З цього пристрою вже вийшли. Оберіть інший.';

  @override
  String get login_RequestFailureEmptyEmailError => 'Не вдалося надіслати код підтвердження';

  @override
  String get login_RequestFailureIdentifierIsNotValid => 'Ідентифікатор недійсний або не існує';

  @override
  String get login_RequestFailureIncorrectOtpCodeError => 'Неправильний код підтвердження';

  @override
  String get login_RequestFailureOtpAlreadyVerifiedError => 'Перевірка вже пройдена';

  @override
  String get login_RequestFailureOtpExpiredError => 'Термін дії перевірки закінчився';

  @override
  String get login_RequestFailureOtpNotFoundError => 'Код верифікації не знайдено';

  @override
  String get login_RequestFailureOtpVerificationAttemptsExceededError => 'Перевищено кількість спроб підтвердження';

  @override
  String get login_RequestFailureParametersApplyIssueError => 'Надані дані не можуть бути оброблені';

  @override
  String get login_RequestFailurePhoneNotFoundError => 'Номер телефону не знайдено';

  @override
  String get login_RequestFailureAmbiguousUserRefError =>
      'Цю електронну адресу використовують кілька облікових записів. Увійдіть за ідентифікатором облікового запису (номером телефону).';

  @override
  String get login_RequestFailureIncorrectCredentialsError => 'Неправильне ім\'я користувача або пароль';

  @override
  String get login_RequestFailureUserNotFoundError => 'Користувача не знайдено';

  @override
  String get login_RequestFailureUnconfiguredBundleIdError => 'Ваш Cloud Backend не підтримує цей застосунок';

  @override
  String get login_SemanticsLabel_hidePassword => 'Сховати пароль';

  @override
  String get login_SemanticsLabel_showPassword => 'Показати пароль';

  @override
  String get login_SupportedLoginTypeMissedExceptionError =>
      'Поточний Cloud Backend не підтримує жодного типу входу, сумісного з цим застосунком';

  @override
  String login_Text_coreUrlAssignPostDescription(Object email) {
    return 'Якщо у вас ще немає власного екземпляра Cloud Backend, зв\'яжіться з відділом продажів за адресою $email.';
  }

  @override
  String get login_Text_coreUrlAssignPreDescription =>
      'Щоб робити дзвінки через вашу власну систему VoIP, будь ласка, введіть URL Cloud Backend (як це було надано вашим менеджером) нижче.';

  @override
  String get login_TextFieldLabelText_coreUrlAssign => 'Введіть URL вашого Cloud Backend';

  @override
  String get login_TextFieldLabelText_coreUrlAssignShort => 'URL';

  @override
  String get login_TextFieldLabelText_otpSigninCode => 'Введіть код підтвердження';

  @override
  String get login_TextFieldLabelText_otpSigninUserRef => 'Введіть свій номер телефону чи електронну пошту';

  @override
  String get login_TextFieldLabelText_otpSigninUserRefPhone => 'Введіть свій номер телефону';

  @override
  String get login_TextFieldLabelText_otpSigninUserRefEmail => 'Введіть свою електронну пошту';

  @override
  String get login_TextFieldLabelText_passwordSigninPassword => 'Введіть ваш пароль';

  @override
  String get login_TextFieldLabelText_passwordSigninUserRef => 'Введіть свій номер телефону чи електронну пошту';

  @override
  String get login_TextFieldLabelText_signupCode => 'Введіть код підтвердження';

  @override
  String get login_TextFieldLabelText_signupEmail => 'Введіть свою електронну пошту';

  @override
  String get login_Text_deviceLimitDescription =>
      'У цей обліковий запис уже ввійшли з максимально дозволеної кількості пристроїв. Вийдіть з одного з них, щоб продовжити на цьому пристрої.';

  @override
  String get login_Text_deviceLimitTitle => 'Досягнуто ліміту пристроїв';

  @override
  String get login_Text_otpSigninRequestPostDescription => '';

  @override
  String get login_Text_otpSigninRequestPreDescription => '';

  @override
  String login_Text_otpSigninVerifyPostDescriptionFromEmail(String email) {
    return 'Якщо ви не бачите електронного листа з кодом підтвердження від $email у своїй скриньці вхідних, будь ласка, перевірте папку \"Спам\".';
  }

  @override
  String get login_Text_otpSigninVerifyPostDescriptionGeneral =>
      'Якщо ви не бачите листа з кодом підтвердження у вхідних, перевірте папку «Спам».';

  @override
  String get login_Text_otpSigninVerifyPreDescriptionSms =>
      'Одноразовий код підтвердження надіслано SMS на мобільний номер, прив\'язаний до вашого облікового запису.';

  @override
  String login_Text_otpSigninVerifyPreDescriptionUserRef(String userRef) {
    return 'На електронну пошту, прив\'язану до наданого номера телефону чи електронної пошти, надіслано одноразовий код підтвердження.';
  }

  @override
  String get login_Text_passwordSigninPostDescription => '';

  @override
  String get login_Text_passwordSigninPreDescription => '';

  @override
  String get login_Text_signupRequestPostDescription => '';

  @override
  String get login_Text_signupRequestPostDescriptionDemo =>
      'Якщо у вас ще немає облікового запису, він буде автоматично створений';

  @override
  String get login_Text_signupRequestPreDescription => '';

  @override
  String get login_Text_signupRequestPreDescriptionDemo => '';

  @override
  String login_Text_signupVerifyPostDescriptionFromEmail(String email) {
    return 'Якщо ви не бачите електронного листа з кодом підтвердження від $email у своїй скриньці вхідних, будь ласка, перевірте папку \"Спам\".';
  }

  @override
  String get login_Text_signupVerifyPostDescriptionGeneral =>
      'Якщо ви не бачите листа з кодом підтвердження у вхідних, перевірте папку «Спам».';

  @override
  String login_Text_signupVerifyPreDescriptionEmail(String email) {
    return 'На $email надіслано одноразовий код підтвердження.';
  }

  @override
  String get login_Text_qrSigninScanHint => 'Відскануйте QR-код, щоб увійти.';

  @override
  String get login_Text_qrSigninVerifyingTitle => 'Виконуємо вхід...';

  @override
  String get login_Text_qrSigninVerifyingDescription => 'QR-код відскановано. Перевірка на сервері.';

  @override
  String get login_Text_qrSigninCameraPermissionTitle => 'Доступ до камери вимкнено';

  @override
  String get login_Text_qrSigninCameraPermissionDescription =>
      'Для сканування QR-коду потрібен доступ до камери. Увімкніть його, щоб продовжити.';

  @override
  String get login_Button_qrSigninAllowCameraAccess => 'Продовжити';

  @override
  String get login_Button_qrSigninOpenSettings => 'Відкрити налаштування';

  @override
  String get login_Text_qrSigninInvalidCodeError => 'Цей QR-код не можна використати для входу.';

  @override
  String get loginType_otpSigninShort => 'OTP';

  @override
  String get loginType_passwordSigninShort => 'Пароль';

  @override
  String get loginType_signupShort => 'Реєстрація';

  @override
  String get loginType_otpSignin => 'Увійти за OTP';

  @override
  String get loginType_passwordSignin => 'Вхід за паролем';

  @override
  String get loginType_qrSignin => 'QR-код';

  @override
  String get loginType_signup => 'Зареєструватися';

  @override
  String get login_validationCoreUrlError => 'Будь ласка, введіть правильний URL';

  @override
  String get login_validationCoreUrlUnreachableError => 'Не вдалося з\'єднатися з сервісом за цією адресою';

  @override
  String get login_validationEmailError => 'Будь ласка, введіть правильну електронну пошту';

  @override
  String get login_validationPhoneError => 'Будь ласка, введіть правильний номер телефону';

  @override
  String get login_validationUserRefError => 'Будь ласка, введіть правильний номер телефону чи електронну пошту';

  @override
  String get logRecordsConsole_AppBarTitle => 'Консоль журналу';

  @override
  String get logRecordsConsole_Button_failureRefresh => 'Оновити';

  @override
  String get logRecordsConsole_Text_failure => 'Виникла неочікувана помилка';

  @override
  String logRecordsConsole_Text_recordsCountHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count записи',
      many: '$count записів',
      few: '$count записи',
      one: '$count запис',
    );
    return 'Відображено останні $_temp0. Використайте Поділитись для експорту повного журналу.';
  }

  @override
  String get logRecordsConsole_Button_infoClose => 'Зрозуміло';

  @override
  String get logRecordsConsole_PopupMenuItem_info => 'Інформація';

  @override
  String get logRecordsConsole_PopupMenuItem_clear => 'Очистити';

  @override
  String get main_Button_cancelPicking => 'Скасувати';

  @override
  String get main_BottomNavigationBarItemLabel_callCenter => 'Кол-центр';

  @override
  String get main_BottomNavigationBarItemLabel_chats => 'Чати';

  @override
  String get main_Text_blindTransferInitiated => 'Переадресація без попередження';

  @override
  String get main_Text_addParticipantInitiated => 'Оберіть, кого додати до розмови';

  @override
  String get main_Text_attendedTransferInitiated => 'Оберіть, з ким поговорити перед переадресацією';

  @override
  String get main_BottomNavigationBarItemLabel_contacts => 'Контакти';

  @override
  String get main_BottomNavigationBarItemLabel_favorites => 'Обрані';

  @override
  String get main_BottomNavigationBarItemLabel_keypad => 'Клавіатура';

  @override
  String get main_BottomNavigationBarItemLabel_recents => 'Останні';

  @override
  String get main_BottomNavigationBarItemLabel_voicemail => 'Голосова пошта';

  @override
  String get main_Button_settings => 'Налаштування';

  @override
  String get main_CompatibilityIssueDialogActions_logout => 'Вийти';

  @override
  String get main_CompatibilityIssueDialogActions_update => 'Оновити';

  @override
  String main_CompatibilityIssueDialog_contentCoreVersionUnsupportedExceptionError(
    String actual,
    String supportedConstraint,
  ) {
    return 'Несумісна версія Cloud Backend, зверніться до адміністратора системи.\n\nВерсія екземпляра:\n$actual\n\nПідтримувана версія:\n$supportedConstraint';
  }

  @override
  String get main_CompatibilityIssueDialog_title => 'Проблема сумісності';

  @override
  String get main_AppUpdateRequiredDialog_title => 'Потрібне оновлення';

  @override
  String get main_AppUpdateRequiredDialog_description =>
      'Версія вашого застосунку більше не підтримується. Будь ласка, оновіть застосунок, щоб продовжити.';

  @override
  String get main_AppUpdateRequiredDialog_currentVersionLabel => 'Версія застосунку';

  @override
  String get main_AppUpdateRequiredDialog_buildVersionLabel => 'Версія збірки';

  @override
  String main_AppUpdateRequiredDialog_currentVersionValue(String storeVersion, String appVersion) {
    return '$appVersion (збірка $storeVersion)';
  }

  @override
  String get main_AppUpdateRequiredDialog_minimumVersionLabel => 'Мінімальна потрібна версія';

  @override
  String get messaging_ActionBtn_retry => 'Повторити спробу';

  @override
  String get messaging_ChooseContact_cancel => 'Скасувати';

  @override
  String get messaging_ChooseContact_empty => 'Контакти не знайдено';

  @override
  String get messaging_ChooseContact_title => 'Виберіть контакт:';

  @override
  String get messaging_ConversationBuilders_add => 'Додати';

  @override
  String get messaging_ConversationBuilders_back => 'Назад';

  @override
  String get messaging_ConversationBuilders_cancel => 'Скасувати';

  @override
  String messaging_ConversationBuilders_contactExtension(String extension) {
    return 'Внутр.: $extension';
  }

  @override
  String get messaging_ConversationBuilders_contactOrNumberSearch_hint => 'Введіть ім\'я або номер телефону';

  @override
  String get messaging_ConversationBuilders_contactSearch_hint => 'Пошук контактів';

  @override
  String get messaging_ConversationBuilders_create => 'Створити';

  @override
  String get messaging_ConversationBuilders_createGroup => 'Створити групу';

  @override
  String get messaging_ConversationBuilders_createGroupTollFree =>
      'З безкоштовних номерів не можна надсилати групові повідомлення';

  @override
  String get messaging_ConversationBuilders_externalContacts_heading => 'Контакти хмарної АТС';

  @override
  String get messaging_ConversationBuilders_invalidNumber_message1 =>
      'Контакт має недійсний номер телефону. Він має бути у форматі ';

  @override
  String get messaging_ConversationBuilders_invalidNumber_message2 =>
      '. Будь ласка, виправте це у своїй телефонній книзі.';

  @override
  String get messaging_ConversationBuilders_invalidNumber_ok => 'Закрити';

  @override
  String get messaging_ConversationBuilders_invalidNumber_title => 'Неправильний номер телефону';

  @override
  String get messaging_ConversationBuilders_invite_heading => 'Запросити користувачів:';

  @override
  String get messaging_ConversationBuilders_localContacts_heading => 'Локальні контакти';

  @override
  String get messaging_ConversationBuilders_membersHeadline => 'Учасники';

  @override
  String get messaging_ConversationBuilders_nameFieldEmpty => 'Будь ласка, введіть назву групи';

  @override
  String get messaging_ConversationBuilders_nameFieldLabel => 'Назва групи';

  @override
  String get messaging_ConversationBuilders_nameFieldShort => 'Назва групи має містити не менше 3 символів';

  @override
  String get messaging_ConversationBuilders_next_action => 'Далі';

  @override
  String get messaging_ConversationBuilders_noContacts => 'Немає контактів, що відповідають результату пошуку';

  @override
  String get messaging_ConversationBuilders_numberFormatExample =>
      '+ [код країни] [код регіону/оператора] [номер абонента]';

  @override
  String get messaging_ConversationBuilders_numberSearch_errorError =>
      'Введений номер телефону недійсний. Його слід ввести у форматі: ';

  @override
  String get messaging_ConversationBuilders_numberSearch_errorHint => 'Формат номера телефону: ';

  @override
  String messaging_ConversationBuilders_addNumber(String number) {
    return 'Додати $number';
  }

  @override
  String get messaging_ConversationBuilders_groupFull => 'Група заповнена';

  @override
  String get messaging_ConversationBuilders_numbers_heading => 'Номери:';

  @override
  String messaging_ConversationBuilders_recipientsLimit(int count, int max) {
    return 'Одержувачів: $count з $max';
  }

  @override
  String messaging_ConversationBuilders_removeRecipient(String number) {
    return 'Вилучити $number';
  }

  @override
  String messaging_ConversationBuilders_writeToNumber(String number) {
    return 'Написати на $number';
  }

  @override
  String get messaging_ConversationBuilders_title_group => 'Створити групу';

  @override
  String get messaging_ConversationBuilders_title_new => 'Новий чат';

  @override
  String get messaging_ConversationMedia_title => 'Медіа та файли';

  @override
  String get messaging_ConversationMedia_tabMedia => 'Медіа';

  @override
  String get messaging_ConversationMedia_tabFiles => 'Файли';

  @override
  String get messaging_ConversationMedia_emptyMedia => 'У цій розмові ще немає фото чи відео';

  @override
  String get messaging_ConversationMedia_emptyFiles => 'У цій розмові ще немає файлів';

  @override
  String get messaging_ConversationMedia_failure =>
      'Не вдалося завантажити вкладення. Перевірте з\'єднання і спробуйте ще раз.';

  @override
  String get messaging_ConversationMedia_moreFailed => 'Не вдалося завантажити більше';

  @override
  String get messaging_Conversation_failure => 'Помилка завантаження розмови';

  @override
  String get messaging_ConversationScreen_titleAvailable => 'доступний';

  @override
  String get messaging_ConversationScreen_titlePrefix => 'Діалог:';

  @override
  String get messaging_ConversationsScreen_chatsSearch_hint => 'Введіть ім\'я чату або користувача';

  @override
  String get messaging_ConversationsScreen_empty => 'Немає переписок';

  @override
  String get messaging_ConversationsScreen_messages_title => 'Повідомлення';

  @override
  String get messaging_ConversationsScreen_noNumberAlert_text =>
      'Щоб надсилати SMS-повідомлення, потрібно мати номер телефону, прив’язаний до вашого облікового запису';

  @override
  String get messaging_ConversationsScreen_noNumberAlert_title => 'Немає номера телефону';

  @override
  String get messaging_ConversationsScreen_selectNumberSheet_title => 'Виберіть номер';

  @override
  String get messaging_ConversationsScreen_smses_title => 'SMS';

  @override
  String get messaging_ConversationsScreen_smssSearch_hint => 'Введіть номер телефону';

  @override
  String get messaging_ConversationsScreen_unsupported =>
      'Обмін повідомленнями не підтримується віддаленою системою. Зверніться до адміністратора, щоб увімкнути його';

  @override
  String get messaging_Conversations_tile_empty => 'Поки немає повідомлень';

  @override
  String get messaging_Conversations_tile_you => 'Ви';

  @override
  String get messaging_DeleteConversationDialog_content =>
      'Її буде прибрано і з цього пристрою, і з облікового запису.';

  @override
  String get messaging_DeleteConversationDialog_title => 'Видалити цю розмову?';

  @override
  String get messaging_DialogInfo_deleteAsk => 'Ви впевнені, що хочете видалити цей діалог?';

  @override
  String get messaging_DialogInfo_deleteBtn => 'Видалити діалог';

  @override
  String get messaging_DialogInfo_title => 'Контактна інформація';

  @override
  String get messaging_GroupAuthorities_moderator => 'модератор';

  @override
  String get messaging_GroupAuthorities_noauthorities => 'учасник';

  @override
  String get messaging_GroupAuthorities_owner => 'власник';

  @override
  String get messaging_GroupInfo_addUserBtnText => 'Додати користувача';

  @override
  String get messaging_GroupInfo_deleteLeaveBtnText => 'Видалити й вийти';

  @override
  String get messaging_GroupInfo_groupMembersHeadline => 'Учасники групи';

  @override
  String get messaging_LeaveGroupDialog_content =>
      'Ви більше не отримуватимете її повідомлень. Для інших розмова залишиться.';

  @override
  String get messaging_LeaveGroupDialog_title => 'Вийти з цієї групи?';

  @override
  String get messaging_GroupInfo_leaveAndDeleteAsk => 'Ви впевнені, що бажаєте вийти та видалити цю групу?';

  @override
  String get messaging_GroupInfo_leaveAsk => 'Ви впевнені, що бажаєте залишити цю групу?';

  @override
  String get messaging_GroupInfo_leaveBtnText => 'Вийти з групи';

  @override
  String get messaging_GroupInfo_makeModeratorAsk => 'Ви впевнені, що хочете зробити цього користувача модератором?';

  @override
  String get messaging_GroupInfo_makeModeratorBtnText => 'Зробити модератором';

  @override
  String get messaging_GroupInfo_removeModeratorAsk =>
      'Ви впевнені, що хочете видалити цього користувача з модераторів?';

  @override
  String get messaging_GroupInfo_removeUserAsk => 'Ви впевнені, що хочете видалити цього користувача з групи?';

  @override
  String get messaging_GroupInfo_removeUserBtnText => 'Видалити';

  @override
  String get messaging_GroupInfo_title => 'Інформація про групу';

  @override
  String messaging_GroupInfo_titlePrefix(int id) {
    return 'Група $id';
  }

  @override
  String get messaging_GroupInfo_unmakeModeratorBtnText => 'Забрати права модератора';

  @override
  String get messaging_Conversation_actionFailed => 'Зараз це не вдалося. Спробуйте ще раз, коли буде з’єднання.';

  @override
  String get messaging_GroupMmsInfo_deleteAsk => 'Видалити цю групову розмову?';

  @override
  String get messaging_GroupMmsInfo_deleteAskContent =>
      'Повідомлення буде видалено лише для вас, інші учасники їх збережуть. Нове повідомлення поверне розмову.';

  @override
  String get messaging_GroupMmsInfo_deleteForMe => 'Видалити для мене';

  @override
  String get messaging_MessageListView_groupMmsNotMember => 'Ви більше не в цій групі';

  @override
  String get messaging_MessageView_notSentGroupMmsNotSupported => 'Групові повідомлення недоступні';

  @override
  String get messaging_MessageView_notSentAttachmentFailed => 'Не вдалося надіслати файл';

  @override
  String get messaging_MessageView_notSentAttachmentGone => 'Вкладення більше недоступне';

  @override
  String get messaging_MessageView_notSentMmsMediaTooLarge => 'Файли завеликі для одного повідомлення';

  @override
  String get messaging_MessageView_notSentMmsNotSupported => 'У цій розмові не можна надсилати файли';

  @override
  String get messaging_MessageView_notSentTooManyAttachments => 'Забагато файлів для одного повідомлення';

  @override
  String get messaging_MessageView_notSentAttachmentKindNotAllowed => 'Файл такого типу тут надсилати не можна';

  @override
  String get messaging_MessageView_notSentAttachmentTooLarge => 'Файл завеликий для надсилання';

  @override
  String get messaging_MessageView_notSentPendingUploadsTooLarge =>
      'Файли, що очікують надсилання, разом завеликі, спробуйте пізніше';

  @override
  String get messaging_MessageView_share => 'Поділитися';

  @override
  String get messaging_MessageListView_attachmentKindNotAllowed => 'Файли цього типу тут надсилати не можна';

  @override
  String get messaging_MessageListView_attachmentTooLarge => 'Файл завеликий для надсилання';

  @override
  String get messaging_MessageListView_attachmentTooLong => 'Запис задовгий для надсилання';

  @override
  String get messaging_MessageListView_attachmentFileTooLong => 'Файл задовгий для надсилання';

  @override
  String get messaging_MessageListView_attachmentFormatNotSupported => 'Цей формат аудіо тут не підтримується';

  @override
  String messaging_MessageListView_splitConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Надіслати $count повідомленнями?',
      many: 'Надіслати $count повідомленнями?',
      few: 'Надіслати $count повідомленнями?',
      one: 'Надіслати $count повідомленням?',
    );
    return '$_temp0';
  }

  @override
  String get messaging_MessageListView_splitConfirmContent => 'Ці файли не вміщуються в одне повідомлення.';

  @override
  String get messaging_MessageListView_splitConfirmSend => 'Надіслати';

  @override
  String get messaging_MessageListView_splitConfirmCancel => 'Скасувати';

  @override
  String get messaging_MessageListView_attachmentUnreadable => 'Не вдалося прочитати файл';

  @override
  String get messaging_AttachMenu_gallery => 'Фото та відео';

  @override
  String get messaging_AttachMenu_cameraPhoto => 'Зробити фото';

  @override
  String get messaging_AttachMenu_cameraVideo => 'Записати відео';

  @override
  String get messaging_AttachMenu_file => 'Файл';

  @override
  String get messaging_AttachMenu_contact => 'Контакт';

  @override
  String get messaging_Attachment_photo => 'Фото';

  @override
  String get messaging_Attachment_gif => 'GIF';

  @override
  String get messaging_Attachment_video => 'Відео';

  @override
  String get messaging_Attachment_voice => 'Голосове повідомлення';

  @override
  String get messaging_Attachment_audio => 'Аудіо';

  @override
  String get messaging_Attachment_document => 'Документ';

  @override
  String get messaging_Attachment_contact => 'Контакт';

  @override
  String get messaging_Attachment_file => 'Файл';

  @override
  String messaging_Attachment_several(int count) {
    return 'Вкладень: $count';
  }

  @override
  String get messaging_Attachment_noAppToOpen => 'Немає застосунку, щоб відкрити цей файл';

  @override
  String get messaging_Attachment_downloadFailed => 'Не вдалося завантажити файл';

  @override
  String get messaging_Attachment_importing => 'Отримання вкладення';

  @override
  String get messaging_Attachment_importFailed => 'Вкладення не отримано';

  @override
  String get messaging_Attachment_notSent => 'Не вдалося надіслати';

  @override
  String get messaging_MessageListView_microphoneDenied =>
      'Дозвольте доступ до мікрофона, щоб записати голосове повідомлення';

  @override
  String get messaging_MessageListView_cameraDenied =>
      'Дозвольте доступ до камери, щоб зробити фото або записати відео';

  @override
  String get messaging_MessageListView_voiceFailed => 'Не вдалося записати голосове повідомлення';

  @override
  String get messaging_VoicePanel_cancel => 'Скасувати запис';

  @override
  String get messaging_VoicePanel_send => 'Надіслати голосове повідомлення';

  @override
  String messaging_VoicePanel_recording(String duration) {
    return 'Запис, $duration';
  }

  @override
  String messaging_VoicePanel_recorded(String duration) {
    return 'Записано, $duration';
  }

  @override
  String get messaging_Attachment_playFailed => 'Не вдалося відтворити запис';

  @override
  String get messaging_AttachmentViewer_close => 'Закрити';

  @override
  String messaging_AttachmentViewer_position(int position, int count) {
    return '$position із $count';
  }

  @override
  String get messaging_AttachmentViewer_failure => 'Не вдалося завантажити зображення';

  @override
  String get messaging_AttachmentViewer_videoFailure => 'Не вдалося відтворити відео';

  @override
  String get messaging_AttachmentViewer_menu => 'Дії з файлом';

  @override
  String get messaging_AttachmentViewer_download => 'Завантажити';

  @override
  String get messaging_AttachmentViewer_saveToGallery => 'Зберегти в галерею';

  @override
  String get messaging_AttachmentViewer_share => 'Поділитися';

  @override
  String get messaging_AttachmentViewer_downloaded => 'Завантажено';

  @override
  String get messaging_AttachmentViewer_savedToGallery => 'Збережено в галерею';

  @override
  String get messaging_AttachmentViewer_actionFailed => 'Не вдалося виконати. Спробуйте ще раз';

  @override
  String get messaging_MessageView_notSentGroupMmsTollFree => 'З цього номера не можна надсилати групові повідомлення';

  @override
  String get messaging_MessageView_notSentSmsTollFree => 'З цього номера не можна надсилати SMS';

  @override
  String messaging_MessageView_notDeliveredTo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'не доставлено $count отримувачам',
      many: 'не доставлено $count отримувачам',
      few: 'не доставлено $count отримувачам',
      one: 'не доставлено $count отримувачу',
    );
    return '$_temp0';
  }

  @override
  String get messaging_MessageView_deliveryDetails => 'Деталі доставки';

  @override
  String get messaging_GroupMmsDeliverySheet_title => 'Доставка';

  @override
  String get messaging_MessageView_failureCannotReceiveSms => 'Цей номер не може отримувати SMS';

  @override
  String get messaging_MessageView_failureCannotReceiveGroup => 'Не може отримувати групові повідомлення';

  @override
  String get messaging_MessageView_failureOptedOut => 'Відписався від вашого номера';

  @override
  String get messaging_MessageView_failureBlocked => 'Заблоковано оператором';

  @override
  String get messaging_MessageView_failureSenderNotAllowed =>
      'Вашому номеру не дозволено надсилати SMS. Зверніться до адміністратора.';

  @override
  String get messaging_GroupMmsInfo_oneToOneRepliesNote =>
      'Учасники, у яких на телефоні вимкнено групові повідомлення, відповідають вам в особистій розмові.';

  @override
  String get messaging_GroupMmsInfo_participantsHeadline => 'Учасники';

  @override
  String get messaging_MessageListView_groupMmsReadOnly => 'Ця група завелика, щоб на неї відповісти.';

  @override
  String get messaging_MessageListView_groupMmsTollFree =>
      'З вашого безкоштовного номера не можна надсилати групові повідомлення.';

  @override
  String get messaging_MessageListView_smsTollFree => 'З вашого безкоштовного номера не можна надсилати SMS.';

  @override
  String get messaging_GroupMmsInfo_yourNumber => 'Ваш номер';

  @override
  String get messaging_MessageField_hint => 'Введіть повідомлення';

  @override
  String get messaging_MessageListView_typingTrail => 'друкує...';

  @override
  String get messaging_MessageView_actionsHint => 'відкрити дії з повідомленням';

  @override
  String get messaging_MessageView_delete => 'Видалити';

  @override
  String get messaging_MessageView_deleteNotSent => 'Не видалено';

  @override
  String get messaging_MessageView_deleted => '[видалено]';

  @override
  String get messaging_MessageView_discard => 'Скасувати';

  @override
  String get messaging_MessageView_edit => 'Редагувати';

  @override
  String get messaging_MessageView_editNotSent => 'Зміну не збережено';

  @override
  String get messaging_MessageView_edited => '[відредаговано]';

  @override
  String get messaging_MessageView_forward => 'Переслати';

  @override
  String get messaging_MessageView_notSent => 'Не надіслано';

  @override
  String get messaging_MessageView_reply => 'Відповісти';

  @override
  String get messaging_MessageView_retry => 'Повторити';

  @override
  String get messaging_MessageView_textcopy => 'Копіювати в буфер обміну';

  @override
  String get messaging_MessageView_today => 'Сьогодні';

  @override
  String get messaging_MessageView_yesterday => 'Вчора';

  @override
  String get messaging_NotificationMute_title => 'Сповіщення';

  @override
  String get messaging_NotificationMute_on => 'Увімкнено';

  @override
  String get messaging_NotificationMute_muted => 'Вимкнено';

  @override
  String messaging_NotificationMute_mutedUntil(String time) {
    return 'Вимкнено до $time';
  }

  @override
  String get messaging_NotificationMute_sheetTitle => 'Вимкнути сповіщення';

  @override
  String get messaging_NotificationMute_forOneHour => 'На 1 годину';

  @override
  String get messaging_NotificationMute_forEightHours => 'На 8 годин';

  @override
  String get messaging_NotificationMute_forTwoDays => 'На 2 дні';

  @override
  String get messaging_NotificationMute_forever => 'Назавжди';

  @override
  String get messaging_NotificationMute_unmute => 'Увімкнути';

  @override
  String get messaging_ParticipantName_unknown => 'Невідомий користувач';

  @override
  String get messaging_ParticipantName_you => 'Ви';

  @override
  String get messaging_SendingStatus_delivered => 'доставлено';

  @override
  String get messaging_SendingStatus_failed => 'не доставлено';

  @override
  String get messaging_SendingStatus_sent => 'надіслано';

  @override
  String get messaging_SendingStatus_waiting => 'очікування';

  @override
  String get messaging_StateBar_connecting => 'ПІДКЛЮЧЕННЯ';

  @override
  String get messaging_Watch_search => 'Пошук у чатах';

  @override
  String get messaging_Watch_searchSms => 'Пошук у SMS';

  @override
  String get messaging_Watch_list => 'Список';

  @override
  String get messaging_Watch_statusInitializing => 'Запуск чатів';

  @override
  String get messaging_Watch_statusConnecting => 'Підключення до чатів';

  @override
  String get messaging_Watch_statusDisconnected => 'Чати не підключені';

  @override
  String messaging_Watch_nextMembers(int count) {
    return 'Далі ($count)';
  }

  @override
  String get messaging_Watch_notFound => 'Розмов не знайдено';

  @override
  String get messaging_Watch_newChat => 'Новий чат';

  @override
  String get messaging_Watch_newSms => 'Нове SMS';

  @override
  String get messaging_Watch_mine => 'Ви';

  @override
  String get messaging_Watch_markDelivered => 'Доставлено';

  @override
  String get messaging_Watch_markPending => 'Надсилається';

  @override
  String get messaging_Watch_markSent => 'Надіслано';

  @override
  String get messaging_Watch_markRead => 'Прочитано';

  @override
  String get messaging_StateBar_error => 'ВІДКЛЮЧЕНО';

  @override
  String get messaging_StateBar_initializing => 'ІНІЦІАЛІЗАЦІЯ';

  @override
  String get notifications_errorSnackBarAction_callSdpConfiguration => 'Неправильна конфігурація SDP';

  @override
  String get notifications_errorSnackBarAction_callUserMedia => 'Перевірити';

  @override
  String get notifications_messageSnackBar_callVideoDowngraded => 'Відповідь без камери - доступ до камери не надано';

  @override
  String get notifications_messageSnackBarAction_callVideoDowngraded => 'Налаштування';

  @override
  String get notifications_messageSnackBar_screenShareFailed => 'Не вдалося почати показ екрана';

  @override
  String get notifications_messageSnackBar_screenShareVideoRefused =>
      'Співрозмовник не приймає відео - показ екрана зупинено';

  @override
  String get notifications_messageSnackBar_conferenceFailed => 'Не вдалося створити конференцію';

  @override
  String get notifications_messageSnackBar_conferenceVideoLeg => 'Відеодзвінок не може приєднатися до конференції';

  @override
  String get notifications_messageSnackBar_conferenceVideoUnavailable =>
      'Відео для цієї конференції зараз недоступне - спробуйте ще раз';

  @override
  String get notifications_messageSnackBar_conferenceEnded => 'Конференцію завершено, дзвінки тривають';

  @override
  String get notifications_messageSnackBar_conferenceCameraLimit =>
      'Відео недоступне: конференція досягла ліміту камер';

  @override
  String notifications_messageSnackBar_conferenceCameraLimitCount(int limit) {
    return 'Відео недоступне: конференція досягла ліміту камер ($limit)';
  }

  @override
  String get notifications_errorSnackBar_activeLineBlindTransferWarning =>
      'Ви вже розмовляєте з абонентом, на якого намагаєтеся переадресувати дзвінок';

  @override
  String get notifications_errorSnackBar_blindTransferFailed =>
      'Переадресація не вдалась, повертаємо до активного дзвінка';

  @override
  String get notifications_errorSnackBar_attendedTransferDeclined => 'Відхилено, повертаємось до розмови';

  @override
  String get notifications_errorSnackBar_attendedTransferUnanswered => 'Не відповідає, повертаємось до розмови';

  @override
  String get notifications_errorSnackBar_appOffline => 'Ваш застосунок зараз офлайн';

  @override
  String get notifications_errorSnackBar_appOnline => 'Ваш застосунок онлайн';

  @override
  String get notifications_errorSnackBar_appUnregistered =>
      'Вибачте, ваш застосунок наразі відключений від серверів і не може здійснювати дзвінки. Будь ласка, перейдіть на сторінку налаштувань і перемкніть вимикач стану онлайн у вимкнуте та знову в увімкнуте положення, щоб відновити з\'єднання.';

  @override
  String get notifications_errorSnackBar_callConnect => 'Підключення до ядра не вдалося, спроба з\'єднання';

  @override
  String get notifications_errorSnackBar_callNegotiationTimeout => 'Не вдається здійснити виклик, спробуйте пізніше';

  @override
  String get notifications_errorSnackBar_generalUnableToCall => 'Не вдається здійснити виклик, спробуйте пізніше';

  @override
  String get notifications_errorSnackBar_callServiceBusyLine =>
      'Неможливо здійснити дзвінок зараз, оскільки лінія зайнята. Спробуйте пізніше.';

  @override
  String get notifications_errorSnackBar_callSignalingClientNotConnect =>
      'Не вдається ініціювати дзвінок, перевірте статус з\'єднання';

  @override
  String get notifications_errorSnackBar_callSignalingClientSessionMissed =>
      'Помилка автентифікації, будь ласка увійдіть знову';

  @override
  String get notifications_errorSnackBar_callUndefinedLine => 'Немає вільних ліній для ініціювання дзвінка';

  @override
  String get notifications_errorSnackBar_callMediaTrackSetup => 'Не вдалося налаштувати дзвінок, спробуйте ще раз';

  @override
  String get notifications_errorSnackBar_callUserMedia =>
      'Дзвінок не може використати мікрофон чи камеру. Перевірте дозволи застосунку';

  @override
  String get notifications_errorSnackBar_callWhileOffline =>
      'Не вдається ініціювати дзвінок, перевірте статус з\'єднання';

  @override
  String get notifications_errorSnackBar_callWhileUnregistered =>
      'Зараз ви не можете здійснювати дзвінки. Перевірте статус свого облікового запису або зверніться до служби підтримки.';

  @override
  String get notifications_errorSnackBar_sessionExpired =>
      'Термін дії вашої сесії закінчився. Будь ласка, увійдіть знову.';

  @override
  String get notifications_errorSnackBar_accountNotFound =>
      'Ваш обліковий запис не знайдено. Можливо, його деактивовано або видалено. Зверніться до адміністратора.';

  @override
  String get notifications_errorSnackBar_SignalingConnectFailed => 'Підключення до ядра не вдалося, спроба з\'єднання';

  @override
  String notifications_errorSnackBar_signalingDisconnectWithCodeName(String codeName) {
    return 'Від’єднано від ядра за кодом: $codeName';
  }

  @override
  String notifications_errorSnackBar_signalingDisconnectWithSystemReason(String reason) {
    return 'Від’єднано від ядра з причини: $reason';
  }

  @override
  String notifications_errorSnackBar_emergencyNumber(String number) {
    return '$number - екстрений номер, його не можна набрати з застосунку';
  }

  @override
  String get notifications_errorSnackBarAction_emergencyNumber => 'Відкрити телефон';

  @override
  String get notifications_errorSnackBar_SignalingSessionMissed => 'Помилка автентифікації, будь ласка увійдіть знову';

  @override
  String get notifications_errorSnackBar_sipRegistrationFailed_Unavailable =>
      'Помилка реєстрації у віддаленій системі VoIP, послуга недоступна';

  @override
  String get notifications_errorSnackBar_sipRegistrationFailed_Unexpected =>
      'Помилка реєстрації у віддаленій системі VoIP через неочікувану помилку';

  @override
  String notifications_errorSnackBar_sipRegistrationFailed_WithSystemReason(String reason) {
    return 'Помилка реєстрації у віддаленій системі VoIP з причини: $reason';
  }

  @override
  String get notifications_errorSnackBar_sipServiceUnavailable => 'Помилка автентифікації у віддаленій системі VoIP';

  @override
  String get notifications_messageSnackBar_appOffline => 'Ваш застосунок зараз офлайн';

  @override
  String get notifications_successSnackBar_appOnline => 'Ваш застосунок онлайн';

  @override
  String notifications_call_incomingDescription(String callerName) {
    return 'Вхідний дзвінок від $callerName';
  }

  @override
  String get notifications_call_incomingVideoTitle => 'Вхідний відеодзвінок';

  @override
  String notifications_call_incomingVideoDescription(String callerName) {
    return 'Вхідний відеодзвінок від $callerName';
  }

  @override
  String get notifications_call_answerButton => 'Відповісти';

  @override
  String get notifications_call_declineButton => 'Відхилити';

  @override
  String get notifications_call_hangUpButton => 'Завершити';

  @override
  String get notifications_call_unknownCaller => 'Невідомий абонент';

  @override
  String get notifications_call_activeTitle => 'Активний дзвінок';

  @override
  String get notifications_call_activeSeveralTitle => 'Активні дзвінки';

  @override
  String get notifications_call_queuedTitle => 'Дзвінок очікує';

  @override
  String notifications_call_queuedDescription(String callerName) {
    return '$callerName очікує, поки дзвонить інший дзвінок';
  }

  @override
  String get notifications_call_declineRingingButton => 'Відхилити поточний';

  @override
  String get notifications_call_screenShareTitle => 'Ви показуєте екран';

  @override
  String get notifications_call_screenShareDescription => 'Співрозмовник бачить ваш екран';

  @override
  String get notifications_call_outgoingTitle => 'Вихідний дзвінок';

  @override
  String get notifications_signaling_title => 'Служба дзвінків';

  @override
  String get notifications_signaling_description => 'Очікування вхідних дзвінків';

  @override
  String get notifications_missedCall_title => 'Пропущений дзвінок';

  @override
  String get notifications_missedCall_unknownCaller => 'Невідомий';

  @override
  String get numberActions_audioCall => 'Аудіодзвінок';

  @override
  String numberActions_callFrom(String number) {
    return 'Зателефонувати з $number';
  }

  @override
  String get numberActions_callLog => 'Переглянути історію дзвінків';

  @override
  String get numberActions_chat => 'Надіслати повідомлення в чаті';

  @override
  String get numberActions_copyCallId => 'Скопіювати ID дзвінка';

  @override
  String get numberActions_copyNumber => 'Скопіювати номер';

  @override
  String get numberActions_delete => 'Видалити';

  @override
  String get numberActions_sendSms => 'Надіслати SMS-повідомлення';

  @override
  String get numberActions_transfer => 'Переадресувати поточний дзвінок';

  @override
  String get numberActions_videoCall => 'Відеодзвінок';

  @override
  String get numberActions_viewContact => 'Переглянути контакт';

  @override
  String get permission_Button_notNow => 'Не зараз';

  @override
  String get permission_Button_request => 'Продовжити';

  @override
  String get permission_fullScreenNotification_Text_optional =>
      'Можна продовжити без цього. Вхідні дзвінки приходитимуть сповіщенням, а не на весь екран, і якщо телефон захищено PIN-кодом, графічним ключем або відбитком, для відповіді з заблокованого екрана його доведеться спершу розблокувати.';

  @override
  String get permission_manageFullScreenNotificationInstructions_step1 => 'Відкрийте налаштування телефону.';

  @override
  String get permission_manageFullScreenNotificationInstructions_step2 =>
      'Перейдіть у «Спеціальний доступ додатків» у розділі «Додатки та сповіщення».';

  @override
  String get permission_manageFullScreenNotificationInstructions_step3 =>
      'Знайдіть і натисніть «Керування повноекранними намірами».';

  @override
  String get permission_manageFullScreenNotificationInstructions_step4 =>
      'Виберіть застосунок, для якого потрібно керувати повноекранними сповіщеннями.';

  @override
  String get permission_manageFullScreenNotificationInstructions_step5 =>
      'Увімкніть або вимкніть дозвіл для повноекранних сповіщень цього застосунку.';

  @override
  String get permission_manageFullScreenNotificationPermissions => 'Керування дозволами повноекранних сповіщень';

  @override
  String get permission_manufacturer_Button_gotIt => 'Зрозуміло';

  @override
  String get permission_manufacturer_Button_toSettings => 'Відкрити налаштування застосунку';

  @override
  String get permission_manufacturer_Text_heading =>
      'Щоб забезпечити найкращу взаємодію з користувачем, застосунку потрібно вручну надати такі дозволи:';

  @override
  String get permission_manufacturer_Text_trailing => 'Дозволи можуть бути змінені в будь-який час у майбутньому.';

  @override
  String get permission_manufacturer_Text_xiaomi_tip1 =>
      'Відкрийте екран «Інші дозволи» цього застосунку кнопкою нижче.';

  @override
  String get permission_manufacturer_Text_xiaomi_tip2 =>
      'Увімкніть «Показ спливаючих вікон під час роботи у фоні», щоб вхідні дзвінки з\'являлися, поки застосунок працює у фоновому режимі.';

  @override
  String get permission_manufacturer_Text_xiaomi_tip3 =>
      'Увімкніть «Показ на екрані блокування», щоб вхідні дзвінки з\'являлися поверх екрана блокування.';

  @override
  String get permission_Text_description =>
      'Для зручної роботи застосунку потрібні такі дозволи: мікрофон для аудіодзвінків, камера для відеодзвінків і контакти, щоб їм легше було телефонувати із застосунку.\n\nДозволи можна змінити будь-коли.';

  @override
  String get permission_Text_title => 'Дозволи';

  @override
  String get persistentConnectionReminderTitle => 'Важливе нагадування';

  @override
  String get batteryOptimizationWarningTitle => 'Оптимізацію батареї активовано';

  @override
  String get batteryOptimizationWarningContent =>
      'На цьому пристрої активна оптимізація батареї. Це може призвести до пропущених дзвінків, коли екран вимкнено. Вимкніть її, щоб підтримувати постійне з\'єднання.';

  @override
  String get batteryOptimizationWarningOpenSettings => 'Відкрити налаштування';

  @override
  String get presence_activity_appointment_name => 'На зустрічі';

  @override
  String get presence_activity_away_name => 'Відійшов';

  @override
  String get presence_activity_busy_name => 'Зайнятий';

  @override
  String get presence_activity_doNotDisturb_name => 'Не турбувати';

  @override
  String get presence_activity_inTransit_name => 'У дорозі';

  @override
  String get presence_activity_meal_name => 'Обідає';

  @override
  String get presence_activity_meeting_name => 'На нараді';

  @override
  String get presence_activity_none_name => 'Не вказано';

  @override
  String get presence_activity_onThePhone_name => 'Розмовляє телефоном';

  @override
  String get presence_activity_permanentAbsence_name => 'Відсутній';

  @override
  String get presence_activity_sleeping_name => 'Спить';

  @override
  String get presence_activity_travel_name => 'В подорожі';

  @override
  String get presence_activity_vacation_name => 'У відпустці';

  @override
  String get presence_badge_state_available => 'Доступний';

  @override
  String get presence_badge_state_onCall => 'У розмові';

  @override
  String get presence_badge_state_registered => 'Зареєстровано';

  @override
  String get presence_badge_state_unavailable => 'Недоступний';

  @override
  String get presence_badge_state_unregistered => 'Не зареєстровано';

  @override
  String get presence_infoView_activity => 'Активність:';

  @override
  String get presence_infoView_available => 'Доступний:';

  @override
  String get presence_infoView_available_false => 'Недоступний';

  @override
  String get presence_infoView_available_true => 'Доступний';

  @override
  String get presence_infoView_client => 'Клієнт:';

  @override
  String get presence_infoView_device => 'Пристрій:';

  @override
  String get presence_infoView_localTime => 'Місцевий час:';

  @override
  String get presence_infoView_note => 'Примітка:';

  @override
  String get presence_infoView_statusIcon => 'Іконка статусу:';

  @override
  String get presence_infoView_timeZone => 'Часовий пояс:';

  @override
  String get presence_infoView_title => 'Інформація про присутність:';

  @override
  String get presence_infoView_updated => 'Оновлено:';

  @override
  String presence_infoView_source(Object source) {
    return 'Джерело: $source';
  }

  @override
  String get presence_infoView_source_direct => 'між застосунками (напряму)';

  @override
  String get presence_infoView_source_registration => 'реєстрація на АТС';

  @override
  String get presence_infoView_source_sip => 'SIP-присутність';

  @override
  String get presence_infoView_source_sipAndDirect => 'SIP-присутність і між застосунками';

  @override
  String get presence_infoView_legendButton => 'Що означають позначки статусу';

  @override
  String get presence_legendDialog_title => 'Як читати статус';

  @override
  String get presence_legendDialog_sourcesTitle => 'Звідки береться статус';

  @override
  String get presence_legendDialog_sourceDirect =>
      'Між застосунками (напряму): те, що контакт встановив у цьому застосунку або в його вебверсії.';

  @override
  String get presence_legendDialog_sourceSip =>
      'SIP-присутність: те, що публікує настільний телефон або інший SIP-застосунок. Показується для контактів, на які ви підписані.';

  @override
  String get presence_legendDialog_sourceRegistration =>
      'Реєстрація на АТС: чи підключений телефон контакту. Використовується, коли статус не опубліковано.';

  @override
  String get presence_legendDialog_sourcesNote =>
      'Показується перше джерело, якому щось відомо. Якщо пристроїв кілька, діє статус, встановлений останнім.';

  @override
  String get presence_legendDialog_marksTitle => 'Що означають позначки';

  @override
  String get presence_legendDialog_markAvailable => 'Опублікований статус: доступний';

  @override
  String get presence_legendDialog_markUnavailable => 'Опублікований статус: недоступний';

  @override
  String get presence_legendDialog_markActivity => 'Опублікований статус з активністю, наприклад «відійшов»';

  @override
  String get presence_legendDialog_markDoNotDisturb => 'Не турбувати або зайнятий';

  @override
  String get presence_legendDialog_markOnCall => 'Розмовляє';

  @override
  String get presence_legendDialog_markRegistered => 'Статус не опубліковано, телефон зареєстровано';

  @override
  String get presence_legendDialog_markUnregistered => 'Статус не опубліковано, телефон не зареєстровано';

  @override
  String get presence_preset_absent_name => 'Відсутній';

  @override
  String get presence_preset_absent_note => 'Відсутній';

  @override
  String get presence_preset_appointment_name => 'Запланована зустріч';

  @override
  String get presence_preset_appointment_note => 'На запланованій зустрічі';

  @override
  String get presence_preset_available_name => 'Доступний';

  @override
  String get presence_preset_away_name => 'Відійшов';

  @override
  String get presence_preset_away_note => 'Відійшов';

  @override
  String get presence_preset_dnd_name => 'Не турбувати';

  @override
  String get presence_preset_dnd_note => 'Не турбувати';

  @override
  String get presence_preset_inTransit_name => 'У дорозі';

  @override
  String get presence_preset_inTransit_note => 'У дорозі';

  @override
  String get presence_preset_meal_name => 'Обід';

  @override
  String get presence_preset_meal_note => 'Обідає';

  @override
  String get presence_preset_meeting_name => 'Зустріч';

  @override
  String get presence_preset_meeting_note => 'На нараді';

  @override
  String get presence_preset_sleeping_name => 'Спить';

  @override
  String get presence_preset_sleeping_note => 'Спить';

  @override
  String get presence_preset_travel_name => 'В подорожі';

  @override
  String get presence_preset_travel_note => 'В подорожі';

  @override
  String get presence_preset_unavailable_name => 'Недоступний';

  @override
  String get presence_preset_vacation_name => 'Відпустка';

  @override
  String get presence_preset_vacation_note => 'У відпустці';

  @override
  String get presence_settings_activity_label => 'Активність';

  @override
  String get presence_settings_activity_tooltip =>
      'Детально описує поточну активність. Використовує елемент \"activities\" розширення SIP \"RPID\" у вмісті pidf (див. RFC 4480)';

  @override
  String get presence_settings_availability_title => 'Доступність:';

  @override
  String get presence_settings_availability_tooltip =>
      'Відображає загальну доступність для спілкування в службі SIP. Використовує елемент SIP \"Status\" у вмісті pidf зі значеннями \"open/closed\" (див. RFC 3863)';

  @override
  String get presence_Watch_configOnPhone => 'Доступність, примітка, активність та іконка статусу: на телефоні';

  @override
  String get presence_settings_config_title => 'Конфігурація:';

  @override
  String get presence_settings_dnd_title => 'Відхиляти дзвінки (DND)';

  @override
  String get presence_settings_dnd_tooltip =>
      'Коли увімкнено, всі вхідні дзвінки будуть автоматично відхилені сервером з відповіддю \"603 Declined\".';

  @override
  String get presence_settings_note_label => 'Примітка';

  @override
  String get presence_settings_note_tooltip =>
      'Короткий текстовий опис поточного стану. Використовує елемент SIP \"note\" у вмісті pidf (див. RFC 3863)';

  @override
  String get presence_settings_presets_label => 'Виберіть пресет';

  @override
  String get presence_settings_presets_label_custom => 'Власний';

  @override
  String get presence_settings_presets_title => 'Пресети:';

  @override
  String get presence_settings_statusIcon_none => 'Немає';

  @override
  String get presence_settings_statusIcon_title => 'Іконка статусу:';

  @override
  String get recents_ActionsButton_label => 'Інші дії';

  @override
  String recents_BodyCenter_empty(Object filter) {
    return 'Зараз у вас немає $filterостанніх дзвінків.';
  }

  @override
  String get recents_ClearHistoryAction_label => 'Очистити історію дзвінків';

  @override
  String get recents_ClearHistoryDialog_contentAccount =>
      'Усі дзвінки буде прибрано з Останніх на всіх пристроях, де виконано вхід у цей обліковий запис. Нові дзвінки з\'являтимуться як звичайно.';

  @override
  String get recents_ClearHistoryDialog_contentDevice =>
      'Усі дзвінки буде прибрано з Останніх на цьому пристрої. Нові дзвінки з\'являтимуться як звичайно.';

  @override
  String get recents_ClearHistoryDialog_title => 'Очистити історію дзвінків?';

  @override
  String get recents_DeleteConfirmDialog_content => 'Ви впевнені, що хочете видалити цей запис дзвінка?';

  @override
  String get recents_DeleteConfirmDialog_title => 'Підтвердження видалення';

  @override
  String get recents_FilterPicker_label => 'Показати дзвінки';

  @override
  String get recents_HistoryTile_missedCallText => 'Пропущено';

  @override
  String recents_snackBar_deleted(String name) {
    return '$name видалено';
  }

  @override
  String get recents_snackBar_historyClearFailed =>
      'Не вдалося очистити історію дзвінків. Перевірте з\'єднання і спробуйте ще раз.';

  @override
  String get recents_snackBar_historyClearUnsupported => 'Цей сервер не підтримує очищення історії дзвінків.';

  @override
  String get recents_snackBar_historyCleared => 'Історію дзвінків очищено';

  @override
  String get recentsVisibilityFilter_all => 'Усі';

  @override
  String get recentsVisibilityFilter_all_preposit => 'всі';

  @override
  String get recentsVisibilityFilter_incoming => 'Вхідні';

  @override
  String get recentsVisibilityFilter_incoming_preposit => 'вхідних';

  @override
  String get recentsVisibilityFilter_missed => 'Пропущені';

  @override
  String get recentsVisibilityFilter_missed_preposit => 'пропущених';

  @override
  String get recentsVisibilityFilter_outgoing => 'Вихідні';

  @override
  String get recentsVisibilityFilter_outgoing_preposit => 'вихідних';

  @override
  String get recentsVisibilityFilter_recorded => 'Записані';

  @override
  String get recentsVisibilityFilter_recorded_preposit => 'записаних';

  @override
  String recentTimeAfterMidnight(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.yMd(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$timeString';
  }

  @override
  String recentTimeBeforeMidnight(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$timeString';
  }

  @override
  String get request_Id => 'Ідентифікатор запиту';

  @override
  String get request_StatusCode => 'Код статусу запиту';

  @override
  String get request_StatusName => 'Назва статусу запиту';

  @override
  String get pushDelivery_action_check => 'Перевірити';

  @override
  String get pushDelivery_action_dismiss => 'Не попереджати в цій мережі';

  @override
  String get pushDelivery_action_openDiagnostic => 'Відкрити діагностику';

  @override
  String get pushDelivery_stepStatus_failed => 'Помилка';

  @override
  String get pushDelivery_stepStatus_passed => 'OK';

  @override
  String get pushDelivery_stepStatus_pending => 'Не перевірено';

  @override
  String get pushDelivery_stepStatus_running => 'Перевірка...';

  @override
  String get pushDelivery_stepStatus_skipped => 'Недоступно';

  @override
  String get pushDelivery_step_deliveryChannel => 'З\'єднання з сервером push-сповіщень';

  @override
  String get pushDelivery_step_pushService => 'Сервіси Google Play';

  @override
  String get pushDelivery_step_pushToken => 'Реєстрація push-сповіщень';

  @override
  String get pushDelivery_step_testPush => 'Тестове push-сповіщення';

  @override
  String get pushDelivery_step_pushService_failed =>
      'Їх немає, вони вимкнені або потребують оновлення, тому жодне push-сповіщення не надійде.';

  @override
  String get pushDelivery_step_pushToken_failed => 'Реєстрація не завершилася, тому серверу нікуди надіслати дзвінок.';

  @override
  String get pushDelivery_step_deliveryChannel_failed => 'Ця мережа не пропускає телефон до сервера push-сповіщень.';

  @override
  String get pushDelivery_step_testPush_failed => 'Тестове push-сповіщення не надійшло вчасно.';

  @override
  String get pushDelivery_step_testPush_skipped =>
      'Сервер ще не вміє надсилати тестове push-сповіщення, тому результат спирається на кроки вище.';

  @override
  String get pushDelivery_verdict_delivered => 'Push-сповіщення доходять до цього телефона в цій мережі.';

  @override
  String get pushDelivery_verdict_notDelivered =>
      'Push-сповіщення не доходять до цього телефона в цій мережі. Поки застосунок закритий, вхідні дзвінки можуть не надходити.';

  @override
  String get pushDelivery_verdict_offline => 'Немає з\'єднання із сервером. Перевірка можлива, коли телефон онлайн.';

  @override
  String get pushDelivery_verdict_running => 'Перевірка...';

  @override
  String get pushDelivery_verdict_unknown => 'У цій мережі ще не перевірялося.';

  @override
  String get sessionIssue_pushDelivery_caption => 'Push-сповіщення не доходять у цій мережі';

  @override
  String get sessionIssue_pushDelivery_title => 'Push-сповіщення';

  @override
  String get sessionStatus_AppBar_waitingForNetwork => 'Очікування мережі...';

  @override
  String get sessionStatus_AppBar_waitingForConnection => 'Очікування підключення...';

  @override
  String get sessionStatus_AppBar_disconnected => 'Відключено';

  @override
  String get sessionStatus_AppBar_connecting => 'Підключення...';

  @override
  String get sessionStatus_AppBar_serviceUnavailable => 'Сервіс тимчасово недоступний';

  @override
  String get sessionStatus_pushNotificationServiceProblem => 'Проблема з налаштуванням служби push-сповіщень';

  @override
  String get sessionStatus_subtitle_connectivityNone => 'Перевірте Wi-Fi або мобільні дані';

  @override
  String get sessionStatus_subtitle_diagnostic => 'Торкніться для діагностики';

  @override
  String get sessionStatus_subtitle_inProgress => 'З\'єднуємося з сервером...';

  @override
  String get sessionStatus_subtitle_ready => 'Дзвінки надходять на цей обліковий запис';

  @override
  String get sessionStatus_subtitle_registrationOff => 'Реєстрацію вимкнено';

  @override
  String get sessionStatus_subtitle_serviceUnavailable => 'Зі зʼєднанням усе гаразд, натисніть для деталей';

  @override
  String get session_Teardown_progressText => 'Вихід із системи...';

  @override
  String get session_Restart_progressText => 'Застосовуємо зміни із сервера...';

  @override
  String get session_Restart_loadingText => 'Завантажуємо ваші налаштування із сервера...';

  @override
  String get session_Restart_unreachableText =>
      'Не вдалося зв\'язатися із сервером, щоб завантажити налаштування. Перевірте з\'єднання і спробуйте ще раз.';

  @override
  String get session_Restart_retryButton => 'Спробувати ще';

  @override
  String get session_Restart_logoutButton => 'Вийти';

  @override
  String get sessions_AppBar_title => 'Активні сесії';

  @override
  String get sessions_AppType_android => 'Застосунок Android';

  @override
  String get sessions_AppType_ios => 'Застосунок iOS';

  @override
  String get sessions_AppType_linux => 'Застосунок Linux';

  @override
  String get sessions_AppType_macos => 'Застосунок macOS';

  @override
  String get sessions_AppType_smart => 'Розумний пристрій';

  @override
  String get sessions_AppType_unknown => 'Невідомий пристрій';

  @override
  String get sessions_AppType_web => 'Вебзастосунок';

  @override
  String get sessions_AppType_windows => 'Застосунок Windows';

  @override
  String get sessions_AutoTerminate_title => 'Завершувати неактивні сесії';

  @override
  String get sessions_AutoTerminate_never => 'Ніколи';

  @override
  String get sessions_AutoTerminate_oneWeek => '1 тиждень';

  @override
  String get sessions_AutoTerminate_oneMonth => '1 місяць';

  @override
  String get sessions_AutoTerminate_threeMonths => '3 місяці';

  @override
  String sessions_AutoTerminate_days(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days днів',
      few: '$days дні',
      one: '$days день',
    );
    return '$_temp0';
  }

  @override
  String sessions_AutoTerminate_default(String period) {
    return 'За замовчуванням ($period)';
  }

  @override
  String get sessions_AutoTerminate_other => 'Інше…';

  @override
  String sessions_AutoTerminate_adminLimitNote(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days днів',
      few: '$days дні',
      one: '$days день',
    );
    return 'Сесії, неактивні довше ніж $_temp0, завершуються автоматично. Цей ліміт встановлює ваш адміністратор.';
  }

  @override
  String sessions_AutoTerminate_info(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days днів',
      few: '$days дні',
      one: '$days день',
    );
    return 'Неактивні сесії завершуються через $_temp0';
  }

  @override
  String get sessions_AutoTerminateOther_title => 'Свій строк';

  @override
  String get sessions_AutoTerminateOther_label => 'Днів';

  @override
  String sessions_AutoTerminateOther_range(int max) {
    return 'Від 1 до $max';
  }

  @override
  String get sessions_AutoTerminateOther_save => 'Зберегти';

  @override
  String get sessions_Button_retry => 'Спробувати ще раз';

  @override
  String get sessions_Watch_revokeAllOthers => 'Вийти на інших пристроях';

  @override
  String get sessions_Button_revokeAllOthers => 'Вийти з інших сесій';

  @override
  String get sessions_Placeholder_empty => 'Немає активних сесій';

  @override
  String get sessions_Placeholder_failure => 'Не вдалося завантажити активні сесії';

  @override
  String get sessions_RevokeAllConfirmDialog_content =>
      'Інші пристрої, у яких виконано вхід із цим обліковим записом, буде відключено.';

  @override
  String get sessions_RevokeAllConfirmDialog_title => 'Вийти з інших сесій?';

  @override
  String get sessions_RevokeConfirmDialog_content => 'Цей пристрій буде відключено від облікового запису.';

  @override
  String get sessions_RevokeConfirmDialog_title => 'Вийти з цієї сесії?';

  @override
  String get sessions_SnackBar_autoTerminateFailed => 'Не вдалося змінити строк неактивних сесій';

  @override
  String get sessions_SnackBar_autoTerminateLimitChanged => 'Адміністратор змінив ліміт. Оберіть строк ще раз.';

  @override
  String get sessions_SnackBar_autoTerminateNotSupported => 'Вибір строку неактивних сесій більше недоступний';

  @override
  String sessions_Section_otherDevices(int count) {
    return 'Інші пристрої · $count';
  }

  @override
  String get sessions_SnackBar_revokeFailed => 'Не вдалося завершити сесію';

  @override
  String get sessions_Tile_activeNow => 'Активна зараз';

  @override
  String sessions_Tile_appVersion(String version) {
    return 'Застосунок $version';
  }

  @override
  String get sessions_Tile_currentSession => 'Цей пристрій';

  @override
  String get sessions_Tile_revokeTooltip => 'Вийти';

  @override
  String get settings_AboutText_ApplicationEmbeddedLinks => 'Вбудовані посилання застосунку';

  @override
  String get settings_AboutText_BackendCapabilities => 'Можливості бекенда';

  @override
  String get settings_AboutBackendCapabilities_none => 'Бекенд не називає жодної можливості.';

  @override
  String get settings_AboutBackendCapabilities_removedOnServer =>
      'Вимкнено на сервері - діє до наступного запуску застосунку';

  @override
  String get settings_AboutBackendCapabilities_addedOnServer =>
      'Увімкнено на сервері - почне діяти після наступного запуску застосунку';

  @override
  String get settings_AboutText_ThirdPartyLicenses => 'Ліцензії третіх сторін';

  @override
  String get settings_AboutText_AppSessionIdentifier => 'Ідентифікатор сесії застосунку';

  @override
  String get settings_AboutText_AppVersion => 'Версія застосунку';

  @override
  String get settings_AboutText_BundleVersion => 'Версія бандла';

  @override
  String get settings_AboutText_CoreVersion => 'Версія Core';

  @override
  String get settings_AboutText_CoreVersionUndefined => '?.?.?';

  @override
  String get settings_AboutText_FCMPushNotificationToken => 'Токен push-сповіщень FCM';

  @override
  String get settings_AboutText_StoreVersion => 'Версія збірки в магазині';

  @override
  String get settings_AccountDeleteConfirmDialog_content => 'Ви впевнені, що хочете видалити обліковий запис?';

  @override
  String get settings_AccountDeleteConfirmDialog_title => 'Підтвердіть видалення облікового запису';

  @override
  String get settings_AccountDeleteNotSupported_message =>
      'На жаль, ваш продукт не підтримує видалення облікового запису.';

  @override
  String get settings_AppBarTitle_myAccount => 'Мій обліковий запис';

  @override
  String get settings_SemanticsLabel_editAccount => 'Редагувати дані облікового запису';

  @override
  String get settings_audioProcessing_Section_AGC_title => 'Автоматичне регулювання посилення';

  @override
  String get settings_audioProcessing_Section_AM_title => 'Віддзеркалення аудіо';

  @override
  String get settings_audioProcessing_Section_EC_title => 'Ехоподавлення';

  @override
  String get settings_audioProcessing_Section_HPF_title => 'Фільтр високих частот';

  @override
  String get settings_audioProcessing_Section_NS_title => 'Системне шумозаглушення';

  @override
  String get settings_audioProcessing_Section_title => 'Попередня обробка аудіо';

  @override
  String get settings_audioProcessing_Section_tooltip =>
      'Можна використовувати для налаштування якості аудіо для певних потреб або умов. Як-от студійний запис або зовнішній мікрофон. \n\nОбійти обробку голосу — повідомляє системі не застосовувати апаратну обробку голосу (потрібно перезапустити застосунок).';

  @override
  String get settings_audioProcessing_Section_VNR_title => 'Додаткове шумозаглушення (RNNoise)';

  @override
  String get settings_audioProcessing_Section_VP_title => 'Обхід обробки голосу';

  @override
  String get settings_call_codecs_preferred_audio_default => 'Автоматично';

  @override
  String get settings_call_codecs_preferred_audio_tip =>
      'Використовується для аудіодзвінків. Якщо кодек не підтримується пристроєм, дзвінок буде встановлено за допомогою наступного доступного кодеку.';

  @override
  String get settings_call_codecs_preferred_audio_title => 'Бажаний аудіокодек';

  @override
  String get settings_call_codecs_preferred_video_default => 'Автоматично';

  @override
  String get settings_call_codecs_preferred_video_tip =>
      'Використовується для відеодзвінків. Якщо кодек не підтримується пристроєм, дзвінок буде встановлено за допомогою наступного доступного кодеку.';

  @override
  String get settings_call_codecs_preferred_video_title => 'Бажаний відеокодек';

  @override
  String get settings_certificateVerification_Section_title => 'Перевірка сертифіката TURN';

  @override
  String get settings_certificateVerification_Section_tooltip =>
      'Як перевіряється сертифікат сервера ретрансляції. Змінюйте, лише якщо дзвінки не з\'єднуються і підтримка попросила це зробити.';

  @override
  String get settings_certificateVerification_verify => 'Перевіряти';

  @override
  String get settings_certificateVerification_disabled => 'Не перевіряти';

  @override
  String get settings_certificateVerification_warning =>
      'Без перевірки з\'єднання із сервером ретрансляції можна перехопити. Звук і відео дзвінка лишаються зашифрованими в обох випадках. Увімкніть назад, щойно сервер виправлять.';

  @override
  String get settings_speakerOnMinimize_Section_title => 'Гучномовець при виході з дзвінка';

  @override
  String get settings_speakerOnMinimize_Section_tooltip =>
      'Чи переходить аудіодзвінок на гучномовець, коли ви залишаєте екран дзвінка, і назад на розмовний динамік, коли повертаєтесь.';

  @override
  String get settings_media_Watch_onPhone => 'Власна якість, обробка звуку, відео, ICE і TURN: на телефоні';

  @override
  String get settings_media_Watch_resetQuestion => 'Скинути всі налаштування медіа до типових?';

  @override
  String get settings_speakerOnMinimize_switch => 'Вмикати гучномовець при виході з екрана дзвінка';

  @override
  String settings_Watch_onPhone(String setting) {
    return '$setting: на телефоні';
  }

  @override
  String get settings_callerId_cancel_button => 'Скасувати';

  @override
  String get settings_callerId_defaultTitle => 'Caller ID за замовчуванням';

  @override
  String get settings_callerId_dialcode => 'Телефонний код:';

  @override
  String get settings_callerId_dialCodeMatching_title => 'Відповідність телефонних кодів';

  @override
  String get settings_callerId_duplicate_dialcode_error =>
      'Будь ласка, виберіть інший телефонний код — цей уже використовується.';

  @override
  String get settings_callerId_number => 'Номер:';

  @override
  String get settings_callerId_number_hint => 'Виберіть номер';

  @override
  String get settings_callerId_save_button => 'Зберегти';

  @override
  String get settings_connectionSection_title => 'Поведінка з’єднання та викликів';

  @override
  String get settings_connectionSection_tooltip =>
      'Налаштуйте, як ваш пристрій обробляє встановлення зʼєднання, узгодження медіа та оновлення дзвінків під час однорангового звʼязку.';

  @override
  String get settings_encoding_AppBar_reset_tooltip => 'Скинути до стандартних налаштувань';

  @override
  String get settings_encoding_Section_audio_ptime => 'Цільовий ptime аудіо: ';

  @override
  String get settings_encoding_Section_audio_ptime_limit => 'Ліміт ptime аудіо: ';

  @override
  String get settings_encoding_Section_bandwidth_prefix => 'Частота дискретизації: ';

  @override
  String get settings_encoding_Section_bitrate_prefix => 'Бітрейт: ';

  @override
  String get settings_encoding_Section_bitrate_title => 'Налаштування бітрейту кодеків';

  @override
  String get settings_encoding_Section_bitrate_tooltip =>
      'Налаштування бітрейту для аудіо- та відеокодеків. Нижчі значення зменшують використання трафіку, але погіршують якість; вищі покращують якість, але збільшують трафік.';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeREMBFeedback => 'Видалити REMB зворотний зв\'язок';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeREMBFeedback_tooltip =>
      'Видаляє рядки goog-remb RTCP feedback з SDP. Вимикає оцінку пропускної здатності на стороні отримувача на деяких точках.';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback => 'Видалити TWCC зворотний зв\'язок';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback_tooltip =>
      'Видаляє transport-cc RTCP feedback та extmap transport-wide-cc з SDP. Вимикає загальний контроль перевантаження.';

  @override
  String get settings_encoding_Section_rtp_extensions_title => 'RTP-розширення';

  @override
  String get settings_encoding_Section_rtp_extensions_tooltip =>
      'Вимкнути окремі розширення заголовків RTP під час узгодження SDP.';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_twcc => 'TWCC';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_absSendTime => 'Abs-Send-Time';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_playoutDelay => 'Playout-Delay';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoContentType => 'Video-Content-Type';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoTiming => 'Video-Timing';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_colorSpace => 'Color-Space';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_audioLevel => 'Audio-Level';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_tOffset => 'TOffset';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoOrientation => 'Video-Orientation';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_rtpStreamId => 'RTP-Stream-ID';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_repairedRtpStreamId => 'Repaired-RTP-Stream-ID';

  @override
  String get settings_encoding_Section_extra_sdp_mod_remapTE8 => 'Перепризначити код TE_8k на 101';

  @override
  String get settings_encoding_Section_extra_sdp_mod_remapTE8_tooltip =>
      'Змінити тип навантаження TE8 на 101 в SDP для кращої сумісності з деякими SIP клієнтами.';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps => 'Видалити статичні rtpmap рядки';

  @override
  String get settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps_tooltip =>
      'Видалити статичні RTP map рядки для аудіо кодеків (наприклад, PCMU, PCMA) з SDP для зменшення розміру SDP. Може допомогти з проблемами фрагментації MTU на деяких SIP клієнтах.';

  @override
  String get settings_encoding_Section_extra_sdp_mod_title => 'Додаткові модифікації SDP';

  @override
  String get settings_encoding_Section_measure_hz => 'Hz';

  @override
  String get settings_encoding_Section_measure_kbps => 'Kbps';

  @override
  String get settings_encoding_Section_measure_ms => 'ms';

  @override
  String get settings_encoding_Section_opus_bandwidth => 'Перевизначення частотного діапазону: ';

  @override
  String get settings_encoding_Section_opus_bitrate => 'Перевизначення бітрейту: ';

  @override
  String get settings_encoding_Section_opus_channels => 'Перевизначення режиму каналів: ';

  @override
  String get settings_encoding_Section_opus_dtx => 'Перевизначення режиму DTX: ';

  @override
  String get settings_encoding_Section_opus_samplingRate => 'Перевизначення частоти дискретизації: ';

  @override
  String get settings_encoding_Section_opus_title => 'Налаштування кодека Opus';

  @override
  String get settings_encoding_Section_opus_tooltip =>
      'Налаштування кодека Opus, які можна використовувати для зменшення використання пропускної здатності або покращення якості звуку';

  @override
  String get settings_encoding_Section_packetization_title => 'Пакетизація аудіо';

  @override
  String get settings_encoding_Section_packetization_tooltip =>
      'Налаштування часу пакетування аудіо в мілісекундах, можна використовувати для зменшення затримки аудіо або вирішення проблем із розміром MTU мережі';

  @override
  String get settings_encoding_Section_packetization_warning_title => 'Увага:';

  @override
  String get settings_encoding_Section_packetization_warning_message =>
      'Деякі кодеки можуть погано працювати з нестандартними значеннями ptime, що спричиняє чутні збої або тишу. Використовуйте лише якщо розумієте, що робите.';

  @override
  String get settings_encoding_Section_preset => 'Профіль';

  @override
  String get settings_encoding_Section_preset_balance => 'Збалансований';

  @override
  String get settings_encoding_Section_preset_balance_tooltip => 'Збалансовує якість дзвінків і використання даних.';

  @override
  String get settings_encoding_Section_preset_eco => 'Низька пропускна здатність';

  @override
  String get settings_encoding_Section_preset_eco_tooltip =>
      'Використовує менше інтернет-даних і краще працює при повільному або нестабільному з\'єднанні.';

  @override
  String get settings_encoding_Section_preset_custom => 'Власний';

  @override
  String get settings_encoding_Section_preset_custom_tooltip => 'Вручну налаштовуйте параметри якості дзвінка.';

  @override
  String get settings_encoding_Section_preset_default => 'Рекомендовано';

  @override
  String get settings_encoding_Section_preset_default_tooltip =>
      'Стандартні налаштування якості медіа для цього застосунку. Підходять для більшості дзвінків.';

  @override
  String get settings_encoding_Section_preset_bypass => 'Режим сумісності';

  @override
  String get settings_encoding_Section_preset_bypass_tooltip =>
      'Пропускає застосування налаштувань якості медіа та використовує незмінену конфігурацію дзвінка. Допомагає вирішити проблеми сумісності.';

  @override
  String get settings_encoding_Section_preset_full_flex => 'Максимум';

  @override
  String get settings_encoding_Section_preset_quality => 'Найкраща якість';

  @override
  String get settings_encoding_Section_preset_quality_tooltip =>
      'Забезпечує найкращу якість аудіо та відео. Вимагає швидкого та стабільного інтернет-з\'єднання.';

  @override
  String get settings_encoding_Section_preset_title => 'Конфігурації кодування медіа';

  @override
  String get settings_encoding_Section_preset_tooltip =>
      'Готові профілі для аудіо- та відеокодеків. Нижчі значення зменшують трафік, але погіршують якість; вищі покращують якість, але збільшують трафік. Рекомендований профіль задає ваш постачальник відповідно до свого середовища.';

  @override
  String get settings_encoding_Section_ptime_prefix => 'Ptime: ';

  @override
  String get settings_encoding_Section_rtp_override_audio => 'Перевизначення аудіо профілів';

  @override
  String get settings_encoding_Section_rtp_override_conference => 'Перевизначення аудіо профілів конференції';

  @override
  String get settings_encoding_Section_rtp_override_title => 'Пріоритизація та вилучення профілів RTP';

  @override
  String get settings_encoding_Section_rtp_override_tooltip =>
      'Можна використовувати для зміни порядку пріоритету профілів аудіо та відео rtp або виключення деяких профілів зі списку узгодження SDP, це можна використовувати для примусового використання певних кодеків або виключення деяких кодеків, якщо вони погано підтримуються пристроєм, мережею чи віддаленою системою';

  @override
  String get settings_encoding_Section_rtp_override_video => 'Перевизначення відео профілів';

  @override
  String get settings_encoding_Section_rtp_override_warning_message =>
      'Перевизначення профілів може вплинути на сумісність з іншими пристроями чи медіасистемами та спричинити помилки виклику. Використовуйте, лише якщо знаєте, що робите';

  @override
  String get settings_encoding_Section_rtp_override_warning_title => 'Попередження:';

  @override
  String get settings_encoding_Section_target_audio_bitrate => 'Цільовий бітрейт аудіо: ';

  @override
  String get settings_encoding_Section_target_video_bitrate => 'Цільовий бітрейт відео: ';

  @override
  String get settings_encoding_Section_value_auto => 'Авто';

  @override
  String get settings_encoding_Section_value_disable => 'Вимкнено';

  @override
  String get settings_encoding_Section_value_enable => 'Увімкнено';

  @override
  String get settings_encoding_Section_value_mono => 'Моно';

  @override
  String get settings_encoding_Section_value_off => 'Вимк.';

  @override
  String get settings_encoding_Section_value_on => 'Увімк.';

  @override
  String get settings_encoding_Section_value_stereo => 'Стерео';

  @override
  String get settings_iceSettings_Section_netfilter_skipv4 => 'Пропустити IPv4-кандидатів';

  @override
  String get settings_iceSettings_Section_netfilter_skipv6 => 'Пропустити IPv6-кандидатів';

  @override
  String get settings_iceSettings_Section_netfilter_title => 'Мережевий протокол';

  @override
  String get settings_iceSettings_Section_noskip => 'Без фільтрації';

  @override
  String get settings_iceSettings_Section_title => 'Фільтрація ICE-кандидатів';

  @override
  String get settings_iceSettings_Section_tooltip =>
      'Фільтр ICE-кандидатів на основі параметрів мережі може допомогти уникнути проблем з мережею';

  @override
  String get settings_iceSettings_Section_trfilter_skipTcp => 'Пропустити TCP-кандидатів';

  @override
  String get settings_iceSettings_Section_trfilter_skipUdp => 'Пропустити UDP-кандидатів';

  @override
  String get settings_iceSettings_Section_trfilter_title => 'Транспортний протокол';

  @override
  String get settings_ListViewTileSubtitle_registeredNeedsConnection => 'Потрібен зв\'язок';

  @override
  String get settings_ListViewTileSubtitle_registeredOff => 'Вхідні дзвінки відхиляються';

  @override
  String get settings_ListViewTileSubtitle_registeredOn => 'Обліковий запис приймає дзвінки';

  @override
  String get settings_ListViewTileSubtitle_registeredUpdating => 'Оновлюємо...';

  @override
  String get settings_ListViewTileSubtitle_registeredWaitingForConnection => 'Очікуємо зв\'язок...';

  @override
  String get settings_ListViewTileTitle_about => 'Про застосунок';

  @override
  String get settings_ListViewTileTitle_accountDelete => 'Видалити обліковий запис';

  @override
  String get settings_ListViewTileTitle_attachments => 'Вкладення повідомлень';

  @override
  String get settings_ListViewTileTitle_call_codecs => 'Кодеки дзвінка';

  @override
  String get settings_ListViewTileTitle_cacheManagement => 'Сховище та кеш';

  @override
  String get settings_ListViewTileTitle_callerId => 'Caller ID';

  @override
  String get settings_ListViewTileTitle_encoding => 'Кодування медіа';

  @override
  String get settings_ListViewTileTitle_features => 'СЕРВІСИ';

  @override
  String get settings_ListViewTileTitle_help => 'Допомога';

  @override
  String get settings_ListViewTileTitle_language => 'Мова';

  @override
  String get settings_ListViewTileTitle_logout => 'Вийти';

  @override
  String get settings_ListViewTileTitle_logRecordsConsole => 'Консоль записів журналу';

  @override
  String get settings_ListViewTileTitle_mediaSettings => 'Параметри медіа';

  @override
  String get settings_ListViewTileTitle_network => 'Налаштування мережі';

  @override
  String get settings_ListViewTileTitle_presence => 'SIP-присутність';

  @override
  String get settings_ListViewTileTitle_registered => 'Зареєстровано';

  @override
  String get settings_ListViewTileTitle_self_config => 'Сторінка самоналаштування';

  @override
  String get settings_ListViewTileTitle_callCenter => 'Кол-центр';

  @override
  String get settings_ListViewTileTitle_sessions => 'Сесії';

  @override
  String get settings_ListViewTileTitle_settings => 'НАЛАШТУВАННЯ';

  @override
  String get settings_ListViewTileTitle_termsConditions => 'Умови та положення';

  @override
  String get settings_ListViewTileTitle_themeMode => 'Режим теми';

  @override
  String get settings_ListViewTileTitle_toolbox => 'ІНСТРУМЕНТИ';

  @override
  String get settings_ListViewTileTitle_voicemail => 'Голосова пошта';

  @override
  String get settings_LogoutConfirmDialog_content => 'Ви впевнені, що хочете вийти?';

  @override
  String get settings_LogoutConfirmDialog_title => 'Підтвердження виходу';

  @override
  String get settings_missingMicrophoneIndicator_title =>
      'Відсутній дозвіл на використання мікрофона. Неможливо здійснювати дзвінки.';

  @override
  String get settings_network_Watch_howTheyDiffer => 'Чим вони відрізняються';

  @override
  String get settings_network_incomingCallType_activate => 'Використовувати цей спосіб';

  @override
  String get settings_network_incomingCallType_active => 'Використовується';

  @override
  String get settings_network_incomingCallType_inactive => 'Вимкнено';

  @override
  String get settings_network_incomingCallType_onThisNetwork => 'У цій мережі';

  @override
  String get settings_network_incomingCallType_pushNotification_description =>
      'Коли застосунок не використовується, він зупиняється і споживає мінімальну кількість ресурсів, що допомагає заощаджувати заряд батареї. Під час вхідного дзвінка сервер надсилає push-сповіщення на телефон, після чого мобільна операційна система запускає застосунок для обробки дзвінка. Однак цей метод не гарантує отримання всіх дзвінків, оскільки, якщо телефон довго не використовується, деякі версії Android можуть обмежувати отримання push-сповіщень, що може призвести до пропущеного дзвінка.';

  @override
  String get settings_network_incomingCallType_pushNotification_summary => 'Будить застосунок для дзвінка.';

  @override
  String get settings_network_incomingCallType_pushNotification_title => 'Push-сповіщення';

  @override
  String get settings_network_incomingCallType_socket_description =>
      'Застосунок продовжує працювати у фоновому режимі та завжди підтримує активне підключення до сервера. Це збільшує шанси отримати вхідний дзвінок, але може швидше розряджати батарею.';

  @override
  String get settings_network_incomingCallType_socket_reminder =>
      'Після перезавантаження телефону застосунок відновлює з\'єднання сам. Деякі телефони не дають застосункам запускатися самостійно після перезавантаження: якщо після нього вхідні дзвінки не надходять, дозвольте застосунку автозапуск у налаштуваннях батареї або запуску застосунків чи відкрийте застосунок один раз.';

  @override
  String get settings_network_incomingCallType_socket_summary => 'Тримає власне з\'єднання із сервером.';

  @override
  String get settings_network_incomingCallType_socket_title => 'Постійне підключення до сервера';

  @override
  String get settings_network_incomingCallType_status => 'Стан';

  @override
  String get settings_network_incomingCallType_title => 'Отримання вхідних дзвінків';

  @override
  String get settings_registerStatusSnackBar_requestFailed => 'Не вдалося зв\'язатися з сервером - спробуйте ще раз';

  @override
  String get settings_registerStatusSnackBar_unavailable =>
      'Немає зв\'язку з сервером - це налаштування зараз не змінити';

  @override
  String get settings_videoCapturing_Section_framerate_prefix => 'кадрів: ';

  @override
  String get settings_videoCapturing_Section_framerate_title => 'Частота кадрів зображення';

  @override
  String get settings_videoCapturing_Section_resolution_prefix => 'вертикальних точок: ';

  @override
  String get settings_videoCapturing_Section_resolution_title => 'Роздільна здатність зображення';

  @override
  String get settings_videoCapturing_Section_title => 'Захоплення відео';

  @override
  String get settings_videoCapturing_Section_tooltip =>
      'Можна використовувати для налаштування якості відео для певних потреб або умов.';

  @override
  String get settings_videoOffer_option_ignore =>
      'Відповідати без відео\nТрек не буде додано, якщо це не буде узгоджено пізніше.';

  @override
  String get settings_videoOffer_option_includeInactive =>
      'Додавати неактивний відеотрек\nЗабезпечує сумісність із відеопропозиціями для майбутньої активації.';

  @override
  String get settings_videoOffer_title => 'Визначте, як цей пристрій реагує на пропозицію, що містить відео.';

  @override
  String get signalingResponseCode_ambiguousRequest => 'Не вдалося зрозуміти ваш запит.';

  @override
  String get signalingResponseCode_busyEverywhere => 'Абонент, якому ви дзвоните, зайнятий. Спробуйте пізніше.';

  @override
  String get signalingResponseCode_callNotExist => 'Дзвінок не існує.';

  @override
  String get signalingResponseCode_declineCall => 'Ваш дзвінок було відхилено.';

  @override
  String get signalingResponseCode_errorAttachingPlugin =>
      'Не вдалося підключити функцію. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_errorDetachingPlugin =>
      'Не вдалося відключити функцію. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_errorSendingMessage =>
      'Не вдалося надіслати повідомлення. Перевірте з’єднання з мережею та спробуйте ще раз.';

  @override
  String get signalingResponseCode_exchangeRoutingError =>
      'Ми не можемо знайти маршрут для виконання вашого запиту. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_handleNotFound =>
      'Не вдалося знайти необхідний елемент. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_incompatibleDestination => 'Напрямок, на який ви дзвоните, несумісний.';

  @override
  String get signalingResponseCode_invalidElementType => 'Щось пішло не так. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_invalidJson =>
      'Сталася помилка під час обробки ваших даних. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_invalidJsonObject =>
      'Деякі надані дані є недійсними. Будь ласка, перевірте їх і спробуйте ще раз.';

  @override
  String get signalingResponseCode_invalidNumberFormat => 'Неправильний формат номера';

  @override
  String get signalingResponseCode_invalidPath => 'Запитувана дія недоступна. Будь ласка, спробуйте інший варіант.';

  @override
  String get signalingResponseCode_invalidSdp => 'Виникла технічна помилка. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_invalidStream => 'Запитаний потік недоступний. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_loopDetected => 'Виявлено петлю у маршрутизації дзвінка. Спробуйте ще раз.';

  @override
  String get signalingResponseCode_missingMandatoryElement =>
      'Не вистачає необхідної інформації. Будь ласка, заповніть усі обов’язкові поля.';

  @override
  String get signalingResponseCode_missingRequest =>
      'Щось пішло не так із вашим запитом. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_normalUnspecified => 'Щось пішло не так. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_notAcceptable => 'Дзвінок позначено як неприйнятний. Перевірте вихідні маршрути.';

  @override
  String get signalingResponseCode_notAcceptingNewSessions =>
      'Ми не можемо розпочати нові сесії зараз. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_notFoundRoutesInReplyFromBE =>
      'Ми не змогли знайти маршрут для виконання вашого запиту. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_pluginNotFound =>
      'Не знайдено необхідного компонента. Спробуйте перезапустити застосунок.';

  @override
  String get signalingResponseCode_rejected => 'Виклик відхилено';

  @override
  String get signalingResponseCode_requestTerminated => 'Ваш запит було перервано. Спробуйте ще раз.';

  @override
  String get signalingResponseCode_sessionIdInUse => 'Ця сесія вже активна. Спробуйте використати іншу.';

  @override
  String get signalingResponseCode_sessionNotFound =>
      'Не вдалося знайти вашу сесію. Будь ласка, увійдіть у систему та спробуйте ще раз.';

  @override
  String get signalingResponseCode_tokenNotFound =>
      'Ваш токен доступу відсутній або недійсний. Будь ласка, увійдіть у систему знову.';

  @override
  String get signalingResponseCode_transportSpecificError =>
      'Виникла проблема із підключенням. Перевірте свою мережу та спробуйте ще раз.';

  @override
  String get signalingResponseCodeType_callHangup => 'Ваш дзвінок було завершено.';

  @override
  String get signalingResponseCodeType_plugin => 'Не працює необхідна функція. Спробуйте перезапустити застосунок.';

  @override
  String get signalingResponseCodeType_request => 'Сталася помилка у вашому запиті. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCodeType_session =>
      'Виникла проблема з вашою сесією. Будь ласка, увійдіть у систему знову або перезапустіть застосунок.';

  @override
  String get signalingResponseCodeType_token => 'Ваш токен доступу недійсний. Будь ласка, увійдіть у систему знову.';

  @override
  String get signalingResponseCodeType_transport =>
      'Виникли труднощі з підключенням до сервера. Перевірте з’єднання та спробуйте ще раз.';

  @override
  String get signalingResponseCodeType_unauthorized =>
      'У вас немає належного доступу. Будь ласка, увійдіть у систему або зверніться до служби підтримки.';

  @override
  String get signalingResponseCodeType_unknown => 'Сталася несподівана помилка. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCodeType_webrtc =>
      'Виникла проблема з підключенням дзвінка. Завершіть дзвінок і спробуйте знову.';

  @override
  String get signalingResponseCode_unauthorizedAccess =>
      'У вас немає дозволу на доступ до цієї функції. Якщо це помилка, зверніться до служби підтримки.';

  @override
  String get signalingResponseCode_unauthorizedRequest =>
      'Не вдалося авторизувати запит. Будь ласка, увійдіть у систему знову.';

  @override
  String get signalingResponseCode_unexpectedAnswer => 'Отримано несподівану відповідь. Будь ласка, спробуйте ще раз.';

  @override
  String get signalingResponseCode_unknownError => 'Сталася несподівана помилка. Будь ласка, спробуйте пізніше.';

  @override
  String get signalingResponseCode_unknownRequest =>
      'Запит не розпізнано. Будь ласка, спробуйте ще раз або зверніться до служби підтримки.';

  @override
  String get signalingResponseCode_unsupportedJsepType => 'Ця дія не підтримується вашими поточними налаштуваннями.';

  @override
  String get signalingResponseCode_unwanted => 'Одержувач позначив дзвінок як небажаний.';

  @override
  String get signalingResponseCode_userBusy => 'Абонент зайнятий';

  @override
  String get signalingResponseCode_userNotExist => 'Користувача не існує';

  @override
  String get signalingResponseCode_unableToComplete => 'Не вдалося здійснити виклик.';

  @override
  String get signalingResponseCode_paymentRequired => 'На вашому рахунку недостатньо коштів для цього дзвінка.';

  @override
  String get signalingResponseCode_destinationNotCovered => 'Дзвінки на цей номер не входять у ваш тарифний план.';

  @override
  String get signalingResponseCode_wrongWebrtcState =>
      'Сталася помилка, пов’язана з викликом. Завершіть виклик і спробуйте ще раз.';

  @override
  String get socketError_connectionRefused => 'З\'єднання відхилено';

  @override
  String get socketError_connectionRefusedDescription =>
      'Сервер відхилив з\'єднання. Можливо, сервер недоступний або відхиляє запити. Спробуйте пізніше.';

  @override
  String get socketError_connectionReset => 'З\'єднання було скинуто';

  @override
  String get socketError_connectionResetDescription => 'З\'єднання було скинуто сервером. Спробуйте знову.';

  @override
  String get socketError_connectionTimedOut => 'Час з\'єднання вичерпано';

  @override
  String get socketError_connectionTimedOutDescription =>
      'Час з\'єднання вичерпано. Це може бути викликано повільним або нестабільним інтернет-з\'єднанням. Перевірте підключення та спробуйте ще раз.';

  @override
  String get socketError_default => 'Мережева помилка';

  @override
  String socketError_defaultDescription(int? errorCode) {
    return 'Виникла неочікувана мережева помилка (Код помилки: $errorCode). Це може бути спричинено проблемами з мережею або сервером. Спробуйте пізніше.';
  }

  @override
  String get socketError_networkUnreachable => 'Мережа недоступна';

  @override
  String get socketError_networkUnreachableDescription =>
      'Мережа недоступна. Це може бути спричинено слабким інтернет-з\'єднанням, обмеженнями мережі, такими як фаєрволи, або неправильними налаштуваннями DNS. Якщо ви використовуєте корпоративну або обмежену мережу, зверніться до адміністратора або спробуйте підключитися до іншої мережі.';

  @override
  String get socketError_serverUnreachable => 'Сервер недоступний через проблеми з мережею';

  @override
  String get socketError_serverUnreachableDescription =>
      'Сервер недоступний. Це може бути спричинено відсутністю інтернет-з\'єднання або технічним обслуговуванням сервера. Перевірте інтернет-з\'єднання та спробуйте знову.';

  @override
  String get system_notifications_screen_list_empty => 'Немає сповіщень';

  @override
  String get system_notifications_Watch_deleteQuestion => 'Видалити це сповіщення?';

  @override
  String get system_notifications_Watch_deleteContent =>
      'Його буде видалено з облікового запису, а не лише з цього годинника.';

  @override
  String get system_notifications_screen_title => 'Сповіщення';

  @override
  String get system_notifications_Dialog_deleteAllContent =>
      'Їх буде видалено з вашого облікового запису, а не лише з цього пристрою. Цю дію не можна скасувати.';

  @override
  String system_notifications_Dialog_deleteAllTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Видалити $count сповіщення?',
      many: 'Видалити $count сповіщень?',
      few: 'Видалити $count сповіщення?',
      one: 'Видалити $count сповіщення?',
    );
    return '$_temp0';
  }

  @override
  String get system_notifications_SemanticsAction_delete => 'Видалити';

  @override
  String get system_notifications_SemanticsLabel_deleteAll => 'Видалити всі сповіщення';

  @override
  String get themeMode_dark => 'Темний';

  @override
  String get themeMode_light => 'Світлий';

  @override
  String get themeMode_system => 'Системний';

  @override
  String get undefined_autoprovision_invalidToken =>
      'Облікові дані для автоконфігурації були відхилені сервером. Будь ласка, запросіть нове посилання для конфігурації';

  @override
  String get undefined_autoprovision_invalidToken_title => 'Недійсна конфігурація';

  @override
  String get undefined_stackScreenNotSupported => 'Функція не підтримується. Зверніться до адміністратора.';

  @override
  String get undefined_stackScreenNotSupported_title => 'Функція не підтримується';

  @override
  String get user_agreement_agrement_link => 'Умови договору';

  @override
  String get user_agreement_button_text => 'Продовжити';

  @override
  String get user_agreement_terms_button_text => 'Прочитати умови';

  @override
  String get user_agreement_toggle_text => 'Я прочитав умови й приймаю їх';

  @override
  String user_agreement_checkbox_text(Object url) {
    return 'Я прочитав(-ла) $url і погоджуюся з ними.';
  }

  @override
  String user_agreement_description(Object appName) {
    return 'Ласкаво просимо до $appName';
  }

  @override
  String get validationBlankError => 'Будь ласка, введіть значення';

  @override
  String get voicemail_Cache_description =>
      'Відтворення голосового повідомлення зберігає локальну копію аудіо для миттєвого повторного прослуховування. Очищення звільняє місце; аудіо завантажиться знову під час наступного відтворення.';

  @override
  String get voicemail_Cache_title => 'Аудіо голосової пошти';

  @override
  String get voicemail_Description_notSupported =>
      'Функція голосової пошти не підтримується у вашій системі. Зверніться до адміністратора для отримання додаткової інформації.';

  @override
  String get voicemail_Dialog_deletePermanentlyContent =>
      'Це повідомлення буде вилучено зі скриньки без можливості відновити.';

  @override
  String get voicemail_Dialog_deletePermanentlyTitle => 'Видалити назавжди?';

  @override
  String get voicemail_Dialog_deleteSelectedContent =>
      'Обрані голосові повідомлення будуть остаточно видалені. Чи хочете ви продовжити?';

  @override
  String get voicemail_Dialog_deleteSelectedPermanentlyContent =>
      'Вибрані повідомлення буде вилучено зі скриньки без можливості відновити.';

  @override
  String voicemail_Dialog_deleteSelectedPermanentlyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Видалити $count повідомлення назавжди?',
      many: 'Видалити $count повідомлень назавжди?',
      few: 'Видалити $count повідомлення назавжди?',
      one: 'Видалити $count повідомлення назавжди?',
    );
    return '$_temp0';
  }

  @override
  String get voicemail_Dialog_deleteSelectedTitle => 'Видалити обрані голосові повідомлення?';

  @override
  String get voicemail_Dialog_deleteSingleContent =>
      'Це голосове повідомлення буде остаточно видалено. Бажаєте продовжити?';

  @override
  String get voicemail_Dialog_deleteSingleTitle => 'Видалити голосове повідомлення?';

  @override
  String get voicemail_Filter_all => 'Усі';

  @override
  String get voicemail_Filter_saved => 'Збережені';

  @override
  String get voicemail_Filter_trash => 'Кошик';

  @override
  String get voicemail_Filter_unheard => 'Нові';

  @override
  String voicemail_Dialog_emptyTrashContent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count повідомлення з кошика буде вилучено, а місце, яке вони займають, звільнено.',
      many: '$count повідомлень з кошика буде вилучено, а місце, яке вони займають, звільнено.',
      few: '$count повідомлення з кошика буде вилучено, а місце, яке вони займають, звільнено.',
      one: '$count повідомлення з кошика буде вилучено, а місце, яке воно займає, звільнено.',
    );
    return '$_temp0';
  }

  @override
  String get voicemail_Dialog_emptyTrashTitle => 'Очистити кошик?';

  @override
  String get voicemail_Label_call => 'Подзвонити';

  @override
  String get voicemail_Label_copyTranscription => 'Копіювати';

  @override
  String get voicemail_Label_delete => 'Видалити';

  @override
  String get voicemail_Label_deleteAll => 'Видалити всю голосову пошту?';

  @override
  String get voicemail_Label_deleteAllDescription =>
      'Цю дію не можна скасувати: всі голосові повідомлення буде остаточно видалено.';

  @override
  String get voicemail_Label_deletePermanently => 'Видалити назавжди';

  @override
  String get voicemail_Label_empty => 'Немає голосових повідомлень';

  @override
  String get voicemail_Label_emptySaved => 'Немає збережених повідомлень';

  @override
  String get voicemail_Label_emptySavedHint =>
      'Відкрийте меню на повідомленні й виберіть «Зберегти», щоб воно лишилось тут.';

  @override
  String get voicemail_Label_emptyTrash => 'Кошик порожній';

  @override
  String get voicemail_Label_emptyTrashAction => 'Очистити кошик';

  @override
  String get voicemail_Label_emptyTrashHint =>
      'Повідомлення, які ви сюди переносите, далі займають місце у скриньці, доки кошик не очищено.';

  @override
  String get voicemail_Label_forward => 'Переслати';

  @override
  String get voicemail_Label_forwardAgain => 'Переслати ще раз';

  @override
  String get voicemail_Label_forwardChoosing => 'Виберіть, кому переслати';

  @override
  String voicemail_Label_forwardedBy(String name) {
    return 'Переслав(-ла) $name';
  }

  @override
  String get voicemail_Label_markAsHeard => 'Позначити як прослухане';

  @override
  String get voicemail_Label_markAsNew => 'Позначити як нове';

  @override
  String get voicemail_Label_moveToTrash => 'Перемістити в кошик';

  @override
  String voicemail_Label_notForwarded(String name) {
    return 'Не переслано · $name';
  }

  @override
  String get voicemail_Label_openContact => 'Відкрити контакт';

  @override
  String get voicemail_Label_playbackError => 'Помилка відтворення';

  @override
  String get voicemail_Label_restore => 'Відновити';

  @override
  String get voicemail_Label_restoreSelected => 'Відновити вибрані';

  @override
  String get voicemail_Label_retry => 'Спробувати ще раз';

  @override
  String get voicemail_Label_save => 'Зберегти';

  @override
  String get voicemail_Label_showLess => 'Згорнути';

  @override
  String get voicemail_Label_showMore => 'Показати більше';

  @override
  String get voicemail_Label_trashFootnote =>
      'Повідомлення в кошику далі займають місце у скриньці, доки його не очищено.';

  @override
  String get voicemail_Label_undo => 'Скасувати';

  @override
  String voicemail_Label_unheardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нових',
      many: '$count нових',
      few: '$count нові',
      one: '$count нове',
    );
    return '$_temp0';
  }

  @override
  String get voicemail_Label_unsave => 'Прибрати зі збережених';

  @override
  String voicemail_SemanticsLabel_filter(String filter) {
    return 'Фільтр, зараз $filter';
  }

  @override
  String common_SemanticsValue_durationSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds секунди',
      many: '$seconds секунд',
      few: '$seconds секунди',
      one: '$seconds секунда',
    );
    return '$_temp0';
  }

  @override
  String common_SemanticsValue_durationMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes хвилини',
      many: '$minutes хвилин',
      few: '$minutes хвилини',
      one: '$minutes хвилина',
    );
    return '$_temp0';
  }

  @override
  String common_SemanticsValue_durationMinutesSeconds(String minutes, String seconds) {
    return '$minutes $seconds';
  }

  @override
  String voicemail_SemanticsValue_playbackPosition(String position, String duration) {
    return '$position із $duration';
  }

  @override
  String voicemail_SemanticsLabel_forwardTo(String name) {
    return 'Переслати: $name';
  }

  @override
  String voicemail_SemanticsAnnouncement_selectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вибрано $count повідомлення',
      many: 'Вибрано $count повідомлень',
      few: 'Вибрано $count повідомлення',
      one: 'Вибрано $count повідомлення',
      zero: 'Нічого не вибрано',
    );
    return '$_temp0';
  }

  @override
  String get voicemail_SemanticsLabel_forwarding => 'Пересилання';

  @override
  String get voicemail_SemanticsLabel_loading => 'Завантаження';

  @override
  String get voicemail_SemanticsLabel_moreActions => 'Більше';

  @override
  String get voicemail_SemanticsLabel_pause => 'Пауза';

  @override
  String get voicemail_SemanticsLabel_play => 'Відтворити';

  @override
  String get voicemail_SemanticsLabel_saved => 'Збережено';

  @override
  String get voicemail_SemanticsLabel_transcription => 'Текст розпізнано автоматично, можливі помилки';

  @override
  String get voicemail_SemanticsLabel_undoMoveToTrash => 'Скасувати переміщення в кошик';

  @override
  String voicemail_Snackbar_deleteFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося видалити повідомлення',
      one: 'Не вдалося видалити повідомлення',
    );
    return '$_temp0';
  }

  @override
  String voicemail_Snackbar_restoreFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося відновити повідомлення',
      one: 'Не вдалося відновити повідомлення',
    );
    return '$_temp0';
  }

  @override
  String get voicemail_Snackbar_updateFailed => 'Не вдалося оновити повідомлення';

  @override
  String get voicemail_Snackbar_emptyTrashFailed => 'Не вдалося очистити кошик';

  @override
  String get voicemail_Snackbar_refreshFailed => 'Не вдалося оновити список';

  @override
  String get voicemail_Snackbar_messageGone => 'Цього повідомлення вже немає';

  @override
  String get voicemail_Snackbar_movedToTrash => 'Переміщено в кошик';

  @override
  String voicemail_Snackbar_forwardFailed(String name) {
    return 'Не вдалося переслати: $name';
  }

  @override
  String voicemail_Snackbar_forwardRecipientFull(String name) {
    return '$name більше не може приймати переслані повідомлення';
  }

  @override
  String get voicemail_Snackbar_forwardTooLarge => 'Повідомлення завелике, щоб його переслати';

  @override
  String get voicemail_Snackbar_forwardUnavailable => 'Пересилання недоступне';

  @override
  String voicemail_Snackbar_forwarded(String name) {
    return 'Переслано: $name';
  }

  @override
  String get voicemail_Snackbar_contactGone => 'Цього контакту вже немає у вашій адресній книзі';

  @override
  String get voicemail_Snackbar_notConfigured => 'Зверніться до адміністратора, щоб активувати голосову пошту.';

  @override
  String get voicemail_Title_notSupported => 'Функція не підтримується';

  @override
  String get voicemail_Widget_screenTitle => 'Голосова пошта';

  @override
  String get webRegistration_ErrorAcknowledgeDialogActions_retry => 'Повторити';

  @override
  String get webRegistration_ErrorAcknowledgeDialogActions_skip => 'Пропустити';

  @override
  String get webRegistration_ErrorAcknowledgeDialog_title => 'Помилка вебресурсу';

  @override
  String webview_defaultError_details(String description, int code) {
    return '$description (код: $code)';
  }

  @override
  String get webview_defaultError_reload => 'Перезавантажити';

  @override
  String get webview_defaultError_title => 'Щось пішло не так';

  @override
  String get webview_sslError_details => 'Деталі';

  @override
  String get webview_sslError_details_type => 'Тип';

  @override
  String get webview_sslError_details_url => 'URL';

  @override
  String get webview_sslError_message => 'Сертифікат цього сайту не є надійним. Сторінку неможливо відобразити.';

  @override
  String get webview_sslError_title => 'Ваше з’єднання не є приватним';

  @override
  String get webview_sslError_tryAgain => 'Спробувати ще раз';

  @override
  String get cdr_disconnectReason_unknown => 'Невідомо';

  @override
  String get cdr_disconnectReason_validCauseCodeNotYetReceived => 'Коректний код причини ще не отримано';

  @override
  String get cdr_disconnectReason_unallocatedNumber => 'Непризначений номер';

  @override
  String get cdr_disconnectReason_noRouteToSpecifiedTransitNetworkWan =>
      'Немає маршруту до вказаної транзитної мережі (WAN)';

  @override
  String get cdr_disconnectReason_noRouteToDestination => 'Немає маршруту до пункту призначення';

  @override
  String get cdr_disconnectReason_sendSpecialInformationTone => 'Надіслати спеціальний інформаційний тон';

  @override
  String get cdr_disconnectReason_misdialledTrunkPrefix => 'Неправильно набраний префікс транку';

  @override
  String get cdr_disconnectReason_channelUnacceptable => 'Неприйнятний канал';

  @override
  String get cdr_disconnectReason_callAwardedAndBeingDeliveredInAnEstablishedChannel =>
      'Виклик призначено та доставляється встановленим каналом';

  @override
  String get cdr_disconnectReason_prefix0DialedButNotAllowedPreemption =>
      'Набрано префікс 0, але це не дозволено (пріоритетне витіснення)';

  @override
  String get cdr_disconnectReason_prefix1DialedButNotAllowedPreemptionReserved =>
      'Набрано префікс 1, але це не дозволено (резерв пріоритету)';

  @override
  String get cdr_disconnectReason_prefix1DialedButNotRequired => 'Набрано префікс 1, але він не потрібен';

  @override
  String get cdr_disconnectReason_moreDigitsReceivedThanAllowedCallIsProceeding =>
      'Отримано більше цифр, ніж дозволено; виклик продовжується';

  @override
  String get cdr_disconnectReason_normalCallClearing => 'Нормальне завершення виклику';

  @override
  String get cdr_disconnectReason_userBusy => 'Абонент зайнятий';

  @override
  String get cdr_disconnectReason_noUserResponding => 'Абонент не відповідає';

  @override
  String get cdr_disconnectReason_noAnswerFromUser => 'Немає відповіді від абонента';

  @override
  String get cdr_disconnectReason_subscriberIsAbsent => 'Абонент відсутній';

  @override
  String get cdr_disconnectReason_callRejected => 'Виклик відхилено';

  @override
  String get cdr_disconnectReason_numberChanged => 'Номер змінено';

  @override
  String get cdr_disconnectReason_reverseChargingRejected => 'Зворотна тарифікація відхилена';

  @override
  String get cdr_disconnectReason_callSuspended => 'Виклик призупинено';

  @override
  String get cdr_disconnectReason_callResumed => 'Виклик відновлено';

  @override
  String get cdr_disconnectReason_nonSelectedUserClearing => 'Завершення виклику не вибраним абонентом';

  @override
  String get cdr_disconnectReason_destinationOutOfOrder => 'Напрямок поза сервісом';

  @override
  String get cdr_disconnectReason_invalidNumberFormatIncompleteNumber => 'Неправильний формат номера (неповний номер)';

  @override
  String get cdr_disconnectReason_facilityRejected => 'Послугу/функцію відхилено';

  @override
  String get cdr_disconnectReason_responseToStatusEnquiry => 'Відповідь на STATUS ENQUIRY';

  @override
  String get cdr_disconnectReason_normalUnspecified => 'Нормально, не уточнено';

  @override
  String get cdr_disconnectReason_circuitOutOfOrder => 'Канал (circuit) поза сервісом';

  @override
  String get cdr_disconnectReason_noCircuitChannelAvailable => 'Немає доступного каналу/лінії';

  @override
  String get cdr_disconnectReason_destinationUnattainableRequireVpciVciIsNotAvailable =>
      'Напрямок недосяжний (потрібний VPCI/VCI недоступний)';

  @override
  String get cdr_disconnectReason_vpciVciAssignmentFailure => 'Помилка призначення VPCI/VCI';

  @override
  String get cdr_disconnectReason_degradedServiceCallRateIsnNotValid =>
      'Погіршення сервісу (швидкість викликів недійсна)';

  @override
  String get cdr_disconnectReason_networkWanOutOfOrder => 'Мережа (WAN) поза сервісом';

  @override
  String get cdr_disconnectReason_transitDelayRangeCannotBeAchievedPermanentFrameModeIsOutOfService =>
      'Неможливо досягти діапазону транзитної затримки (режим постійного кадру поза сервісом)';

  @override
  String get cdr_disconnectReason_throughputRangeCannotBeAchievedPermanentFrameModeIsOperational =>
      'Неможливо досягти діапазону пропускної здатності (режим постійного кадру працює)';

  @override
  String get cdr_disconnectReason_temporaryFailure => 'Тимчасовий збій';

  @override
  String get cdr_disconnectReason_switchingEquipmentCongestion => 'Перевантаження комутаційного обладнання';

  @override
  String get cdr_disconnectReason_accessInformationDiscarded => 'Інформацію доступу відкинуто';

  @override
  String get cdr_disconnectReason_requestedCircuitChannelNotAvailable => 'Запитаний канал/лінія недоступний(а)';

  @override
  String get cdr_disconnectReason_preEmptedNoVpciVciIsAvailable => 'Витіснено за пріоритетом (VPCI/VCI недоступний)';

  @override
  String get cdr_disconnectReason_precedenceCallBlocked => 'Пріоритетний виклик заблоковано';

  @override
  String get cdr_disconnectReason_resourceUnavailableUnspecified => 'Ресурс недоступний - не уточнено';

  @override
  String get cdr_disconnectReason_dspError => 'Помилка DSP';

  @override
  String get cdr_disconnectReason_qualityOfServiceUnavailable => 'Якість обслуговування недоступна';

  @override
  String get cdr_disconnectReason_requestedFacilityNotSubscribed => 'Запитана послуга/функція не підключена';

  @override
  String get cdr_disconnectReason_reverseChargingNotAllowed => 'Зворотна тарифікація не дозволена';

  @override
  String get cdr_disconnectReason_outgoingCallsBarred => 'Вихідні виклики заборонені';

  @override
  String get cdr_disconnectReason_outgoingCallsBarredWithinCug => 'Вихідні виклики заборонені в межах CUG';

  @override
  String get cdr_disconnectReason_incomingCallsBarred => 'Вхідні виклики заборонені';

  @override
  String get cdr_disconnectReason_incomingCallsBarredWithinCug => 'Вхідні виклики заборонені в межах CUG';

  @override
  String get cdr_disconnectReason_callWaitingNotSubscribed => 'Очікування виклику не підключено';

  @override
  String get cdr_disconnectReason_bearerCapabilityNotAuthorized => 'Несуча здатність не авторизована';

  @override
  String get cdr_disconnectReason_bearerCapabilityNotPresentlyAvailable => 'Несуча здатність наразі недоступна';

  @override
  String get cdr_disconnectReason_inconsistancyInTheInformationAndClass => 'Невідповідність між інформацією та класом';

  @override
  String get cdr_disconnectReason_serviceOrOptionNotAvailableUnspecified => 'Послуга або опція недоступна, не уточнено';

  @override
  String get cdr_disconnectReason_bearerServiceNotImplemented => 'Bearer-послуга не реалізована';

  @override
  String get cdr_disconnectReason_channelTypeNotImplemented => 'Тип каналу не реалізовано';

  @override
  String get cdr_disconnectReason_transitNetworkSelectionNotImplemented => 'Вибір транзитної мережі не реалізовано';

  @override
  String get cdr_disconnectReason_messageNotImplemented => 'Повідомлення не реалізовано';

  @override
  String get cdr_disconnectReason_requestedFacilityNotImplemented => 'Запитану послугу/функцію не реалізовано';

  @override
  String get cdr_disconnectReason_onlyRestrictedDigitalInformationBearerCapabilityIsAvailable =>
      'Доступна лише обмежена цифрова bearer-здатність';

  @override
  String get cdr_disconnectReason_serviceOrOptionNotImplementedUnspecified =>
      'Послуга або опція не реалізована, не уточнено';

  @override
  String get cdr_disconnectReason_invalidCallReferenceValue => 'Недійсне значення посилання виклику';

  @override
  String get cdr_disconnectReason_identifiedChannelDoesNotExist => 'Ідентифікований канал не існує';

  @override
  String get cdr_disconnectReason_aSuspendedCallExistsButThisCallIdentityDoesNot =>
      'Існує призупинений виклик, але такого ідентифікатора виклику немає';

  @override
  String get cdr_disconnectReason_callIdentityInUse => 'Ідентифікатор виклику вже використовується';

  @override
  String get cdr_disconnectReason_noCallSuspended => 'Немає призупиненого виклику';

  @override
  String get cdr_disconnectReason_callHavingTheRequestedCallIdentityHasBeenCleared =>
      'Виклик із запитаним ідентифікатором уже завершено';

  @override
  String get cdr_disconnectReason_calledUserNotMemberOfCug => 'Викликаний абонент не є учасником CUG';

  @override
  String get cdr_disconnectReason_incompatibleDestination => 'Несумісний напрямок';

  @override
  String get cdr_disconnectReason_nonExistentAbbreviatedAddressEntry => 'Неіснуючий запис скороченої адреси';

  @override
  String get cdr_disconnectReason_destinationAddressMissingAndDirectCallNotSubscribed =>
      'Адреса призначення відсутня, і прямий виклик не підключено';

  @override
  String get cdr_disconnectReason_invalidTransitNetworkSelectionNationalUse =>
      'Недійсний вибір транзитної мережі (національне використання)';

  @override
  String get cdr_disconnectReason_invalidFacilityParameter => 'Недійсний параметр послуги/функції';

  @override
  String get cdr_disconnectReason_mandatoryInformationElementIsMissingAalParameterIsNotSupported =>
      'Обов\'язковий інформаційний елемент відсутній (параметр AAL не підтримується)';

  @override
  String get cdr_disconnectReason_invalidMessageUnspecified => 'Недійсне повідомлення, не уточнено';

  @override
  String get cdr_disconnectReason_mandatoryInformationElementIsMissing =>
      'Обов\'язковий інформаційний елемент відсутній';

  @override
  String get cdr_disconnectReason_messageTypeNonExistentOrNotImplemented =>
      'Тип повідомлення не існує або не реалізований';

  @override
  String get cdr_disconnectReason_messageNotCompatibleWithCallStateOrMessageTypeNonExistentOrNotImplemented =>
      'Повідомлення несумісне зі станом виклику або тип повідомлення не існує/не реалізований';

  @override
  String get cdr_disconnectReason_informationElementNonexistantOrNotImplemented =>
      'Інформаційний елемент не існує або не реалізований';

  @override
  String get cdr_disconnectReason_invalidInformationElementContents => 'Недійсний вміст інформаційного елемента';

  @override
  String get cdr_disconnectReason_messageNotCompatibleWithCallState => 'Повідомлення несумісне зі станом виклику';

  @override
  String get cdr_disconnectReason_recoveryOnTimerExpiry => 'Відновлення після спливу таймера';

  @override
  String get cdr_disconnectReason_parameterNonExistentOrNotImplementedPassedOn =>
      'Параметр не існує або не реалізований - передано далі';

  @override
  String get cdr_disconnectReason_urecognizedParameterMessageDiscarded =>
      'Нерозпізнаний параметр, повідомлення відкинуто';

  @override
  String get cdr_disconnectReason_protocolErrorUnspecified => 'Помилка протоколу, не уточнено';

  @override
  String get cdr_disconnectReason_internetworkingUnspecified => 'Взаємодія мереж (internetworking), не уточнено';

  @override
  String get cdr_disconnectReason_nextNodeIsUnreachable => 'Наступний вузол недосяжний';

  @override
  String get cdr_disconnectReason_holstTelephonyServiceProviderModuleHtspmIsOutOfService =>
      'Модуль постачальника телефонних послуг Holst (HTSPM) поза сервісом';

  @override
  String get cdr_disconnectReason_dtlTransitIsNotMyNodeId => 'DTL-транзит не відповідає моєму ID вузла';

  @override
  String get devTools_AppBarTitle => 'Інструменти розробника';

  @override
  String get devTools_signalingService_groupTitle => 'Сервіс сигналізації';

  @override
  String get devTools_signalingService_simulateKill_title => 'Симулювати завершення сервісу';

  @override
  String get devTools_signalingService_simulateKill_subtitle => 'Зупиняє foreground-сервіс без коректного відключення';

  @override
  String get devTools_signalingService_simulateKill_confirmMessage =>
      'Сервіс сигналізації буде зупинено негайно. Він перезапуститься автоматично, якщо облікові дані дійсні.';

  @override
  String get devTools_signalingService_simulateKill_confirm => 'Завершити';

  @override
  String get devTools_signalingService_simulateKill_cancel => 'Скасувати';

  @override
  String get devTools_systemInfo_groupTitle => 'Дані сервера';

  @override
  String get devTools_systemInfo_clear_title => 'Очистити збережені дані сервера';

  @override
  String get devTools_systemInfo_clear_subtitle =>
      'Закриває застосунок; наступний запуск спершу завантажить їх, як після оновлення';

  @override
  String get devTools_systemInfo_clear_confirmMessage =>
      'Збережені дані сервера буде видалено, а застосунок закриється. Відкрийте його знову, щоб почати без них.';

  @override
  String get devTools_systemInfo_clear_confirm => 'Очистити й закрити';

  @override
  String get devTools_systemInfo_clear_cancel => 'Скасувати';

  @override
  String get common_SemanticsLabel_refresh => 'Оновити';

  @override
  String get common_SemanticsLabel_scrollToBottom => 'Прокрутити донизу';

  @override
  String get common_SemanticsLabel_scrollToTop => 'Прокрутити догори';

  @override
  String common_SemanticsValue_unreadCount(int count) {
    return 'непрочитано $count';
  }

  @override
  String common_SemanticsValue_totalCount(int count) {
    return 'усього $count';
  }

  @override
  String common_SemanticsValue_selectedCount(int count) {
    return 'вибрано $count';
  }

  @override
  String get contacts_SemanticsLabel_clearSearch => 'Очистити пошук';

  @override
  String get contacts_SemanticsLabel_closeSearch => 'Закрити пошук';

  @override
  String get messaging_SemanticsLabel_newChat => 'Почати новий чат';

  @override
  String get messaging_SemanticsLabel_newSms => 'Написати нове повідомлення';

  @override
  String get messaging_SemanticsLabel_call => 'Подзвонити';

  @override
  String get messaging_SemanticsLabel_videoCall => 'Відеодзвінок';

  @override
  String get messaging_SemanticsLabel_message => 'Повідомлення';

  @override
  String get messaging_SemanticsLabel_send => 'Надіслати';

  @override
  String get messaging_SemanticsLabel_attach => 'Додати файл';

  @override
  String messaging_SemanticsLabel_removeAttachment(String name) {
    return 'Прибрати $name';
  }

  @override
  String messaging_SemanticsLabel_attachmentOpen(String name) {
    return 'Відкрити $name';
  }

  @override
  String messaging_SemanticsLabel_attachmentCall(String number) {
    return 'Зателефонувати на $number';
  }

  @override
  String messaging_SemanticsLabel_attachmentContactNumbers(String name) {
    return 'Показати номери: $name';
  }

  @override
  String get messaging_SemanticsLabel_recordVoice => 'Записати голосове повідомлення';

  @override
  String messaging_SemanticsLabel_attachmentVoice(String duration) {
    return 'Голосове повідомлення, $duration';
  }

  @override
  String get messaging_SemanticsLabel_attachmentPlay => 'Відтворити';

  @override
  String get messaging_SemanticsLabel_attachmentPause => 'Пауза';

  @override
  String messaging_SemanticsValue_attachmentPlaybackPosition(String position, String duration) {
    return '$position із $duration';
  }

  @override
  String get messaging_SemanticsLabel_attachmentUnavailable => 'Вкладення ще недоступне';

  @override
  String messaging_SemanticsLabel_attachmentSending(String kind) {
    return '$kind, надсилається';
  }

  @override
  String messaging_SemanticsLabel_attachmentFailed(String kind) {
    return '$kind, не вдалося надіслати';
  }

  @override
  String get messaging_SemanticsLabel_conversationDetails => 'Деталі розмови';

  @override
  String get messaging_SemanticsLabel_conversationOptions => 'Параметри розмови';

  @override
  String get messaging_SemanticsLabel_muted => 'Сповіщення вимкнено';

  @override
  String get messaging_SemanticsLabel_replying => 'Відповідь на';

  @override
  String get messaging_SemanticsLabel_editing => 'Редагування';

  @override
  String get messaging_SemanticsLabel_forwarding => 'Пересилання';

  @override
  String get messaging_SemanticsLabel_groupMms => 'Група';

  @override
  String get messaging_SemanticsLabel_stopReplying => 'Скасувати відповідь';

  @override
  String get messaging_SemanticsLabel_stopEditing => 'Скасувати редагування';

  @override
  String get messaging_SemanticsLabel_stopForwarding => 'Скасувати пересилання';

  @override
  String get messaging_SemanticsLabel_sendForward => 'Переслати повідомлення';

  @override
  String callPull_SemanticsLabel_badge(String name) {
    return 'Перехопити дзвінок із $name';
  }

  @override
  String callPull_SemanticsLabel_badgeSeveral(int count) {
    return 'Перехопити один із $count дзвінків';
  }

  @override
  String callPull_SemanticsLabel_pickup(String name) {
    return 'Перехопити дзвінок із $name';
  }

  @override
  String get diagnosticNetworkTest_SemanticsLabel_refresh => 'Запустити тест мережі ще раз';

  @override
  String get presence_settings_statusIcon_searchHint => 'Пошук іконок';

  @override
  String presenceSettings_SemanticsLabel_optionInfo(String option) {
    return 'Що означає $option';
  }

  @override
  String get presenceSettings_SemanticsLabel_preset => 'Пресет статусу';

  @override
  String get presenceSettings_SemanticsLabel_pickStatusIcon => 'Вибрати іконку статусу';

  @override
  String get presenceSettings_SemanticsLabel_clearStatusIcon => 'Прибрати іконку статусу';

  @override
  String get presenceSettings_SemanticsLabel_searchIcons => 'Пошук іконок';

  @override
  String get presenceSettings_SemanticsLabel_stopSearchingIcons => 'Завершити пошук іконок';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryRecent => 'Нещодавно використані';

  @override
  String get presenceSettings_SemanticsLabel_iconCategorySmileys => 'Смайли та люди';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryAnimals => 'Тварини та природа';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryFoods => 'Їжа та напої';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryActivities => 'Активності';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryTravel => 'Подорожі та місця';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryObjects => 'Предмети';

  @override
  String get presenceSettings_SemanticsLabel_iconCategorySymbols => 'Символи';

  @override
  String get presenceSettings_SemanticsLabel_iconCategoryFlags => 'Прапори';
}
