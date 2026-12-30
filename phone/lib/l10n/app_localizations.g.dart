import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.g.dart';
import 'app_localizations_fr.g.dart';
import 'app_localizations_it.g.dart';
import 'app_localizations_pt.g.dart';
import 'app_localizations_th.g.dart';
import 'app_localizations_uk.g.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.g.dart';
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
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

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
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
    Locale('it'),
    Locale('pt'),
    Locale('th'),
    Locale('uk'),
  ];

  /// Shown when a web self-care password is expired. By default, such passwords may be created in an expired state or set to expire after a period of time. The user must log in to the self-care portal and set a new password. Until refreshed, access to related services is restricted.
  ///
  /// In en, this message translates to:
  /// **'Your self-care password has expired. Please update it using your self-care.\nUntil the password is changed, access to the service will be limited.'**
  String get account_selfCarePasswordExpired_message;

  /// Accessibility name of the keypad backspace button.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get actionpad_SemanticsLabel_backspace;

  /// Elapsed time relative to now, shown in days.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, zero{} one{{days} day ago} other{{days} days ago}}'**
  String agoTicker_daysAgo(int days);

  /// Elapsed time relative to now, shown in hours.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, zero{} one{{hours} hour ago} other{{hours} hours ago}}'**
  String agoTicker_hoursAgo(int hours);

  /// Elapsed time relative to now, shown in minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, zero{} one{{minutes} minute ago} other{{minutes} minutes ago}}'**
  String agoTicker_minutesAgo(int minutes);

  /// Elapsed time relative to now, shown in seconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, zero{Just now} one{{seconds} second ago} other{{seconds} seconds ago}}'**
  String agoTicker_secondsAgo(num seconds);

  /// No description provided for @alertDialogActions_no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get alertDialogActions_no;

  /// No description provided for @alertDialogActions_ok.
  ///
  /// In en, this message translates to:
  /// **'Ok'**
  String get alertDialogActions_ok;

  /// No description provided for @alertDialogActions_yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get alertDialogActions_yes;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. Voice messages and audio files of messages kept on the device.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get attachmentsSettings_CachePart_audio;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. Documents, contacts and files of any other kind kept on the device.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get attachmentsSettings_CachePart_files;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. What is kept beside the files themselves: thumbnails, and files whose message is gone.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get attachmentsSettings_CachePart_other;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. Parts of files that were played without being downloaded in full, kept so the rest alone is fetched next time.
  ///
  /// In en, this message translates to:
  /// **'Partly downloaded'**
  String get attachmentsSettings_CachePart_partlyDownloaded;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. Pictures of messages kept on the device.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get attachmentsSettings_CachePart_photos;

  /// A part of the space the files of messages take on the device, in the list under their size on the settings screen of message attachments, followed by its size. Videos of messages kept on the device.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get attachmentsSettings_CachePart_videos;

  /// Under the row of the files kept on the device, on the settings screen of message attachments: what they are and what Clear means.
  ///
  /// In en, this message translates to:
  /// **'Pictures, videos and files of messages kept on this device, with their thumbnails. Clearing frees space; a file is downloaded again when it is shown or opened.'**
  String get attachmentsSettings_Cache_description;

  /// The row of the settings of message attachments that shows how much the downloaded files take on the device, with Clear under it.
  ///
  /// In en, this message translates to:
  /// **'Files on this device'**
  String get attachmentsSettings_Cache_title;

  /// Heading of the rows of the settings of message attachments that say how large a received file is downloaded ahead on each network.
  ///
  /// In en, this message translates to:
  /// **'Automatic download'**
  String get attachmentsSettings_Heading_autoDownload;

  /// Heading of the rows of the settings of message attachments about the files kept on the device: their size, Clear, how long and how much is kept.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get attachmentsSettings_Heading_storage;

  /// A row of the settings of message attachments: after how long without use a downloaded file is removed from the device. The value is shown under it.
  ///
  /// In en, this message translates to:
  /// **'Remove files not opened for'**
  String get attachmentsSettings_Tile_keepDays;

  /// A row of the settings of message attachments: the largest file of a received message downloaded ahead while on mobile data. The value is shown under it.
  ///
  /// In en, this message translates to:
  /// **'Download automatically on mobile data'**
  String get attachmentsSettings_Tile_mobileLimit;

  /// A row of the settings of message attachments: the size the cache is kept under by removing the files used longest ago. The value is shown under it.
  ///
  /// In en, this message translates to:
  /// **'Cache size limit'**
  String get attachmentsSettings_Tile_sizeLimit;

  /// A row of the settings of message attachments: the largest file of a received message downloaded ahead while on Wi-Fi. The value is shown under it.
  ///
  /// In en, this message translates to:
  /// **'Download automatically on Wi-Fi'**
  String get attachmentsSettings_Tile_wifiLimit;

  /// A period of the setting how long an unused attachment is kept, in days, where it is not a week, months or a year.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, one{{days} day} other{{days} days}}'**
  String attachmentsSettings_Value_days(int days);

  /// A period of the setting how long an unused attachment is kept, in months.
  ///
  /// In en, this message translates to:
  /// **'{months, plural, one{{months} month} other{{months} months}}'**
  String attachmentsSettings_Value_months(int months);

  /// The value of the size limit of the cache of attachments that sets no limit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get attachmentsSettings_Value_noLimit;

  /// The value of an automatic download row that downloads nothing ahead.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get attachmentsSettings_Value_off;

  /// The value of an automatic download row: files up to this size are downloaded ahead. The size is already formatted, such as 25 MB.
  ///
  /// In en, this message translates to:
  /// **'Files up to {size}'**
  String attachmentsSettings_Value_upTo(String size);

  /// A period of the setting how long an unused attachment is kept: one week.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get attachmentsSettings_Value_week;

  /// A period of the setting how long an unused attachment is kept: one year.
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get attachmentsSettings_Value_year;

  /// Toggle under the audio player that plays the clip on the loudspeaker; off plays it on the earpiece.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get audioClip_Label_speaker;

  /// The playback speed shown on the speed button of the audio player, e.g. 1.5×.
  ///
  /// In en, this message translates to:
  /// **'{speed}×'**
  String audioClip_Label_speed(String speed);

  /// Accessibility name of the bar under the toolbar that shows the clip that plays or is paused.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get audioClip_SemanticsLabel_nowPlaying;

  /// Accessibility name of the close button of that bar: stops the clip and hides the bar.
  ///
  /// In en, this message translates to:
  /// **'Stop and close'**
  String get audioClip_SemanticsLabel_stopAndClose;

  /// Accessibility name of the speed button of the audio player; its value is the speed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get audioClip_SemanticsLabel_speed;

  /// In place of the times of a clip that could not be played - a call recording that did not load.
  ///
  /// In en, this message translates to:
  /// **'Playback failed'**
  String get audioClip_Label_playbackError;

  /// What the button of a clip that failed does when pressed.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get audioClip_Label_retry;

  /// What a screen reader says while a clip is loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get audioClip_SemanticsLabel_loading;

  /// What the button of a playing clip does when pressed, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get audioClip_SemanticsLabel_pause;

  /// What the button of a clip that is not playing does when pressed, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get audioClip_SemanticsLabel_play;

  /// What the button of a clip that played to its end does when pressed, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Play again'**
  String get audioClip_SemanticsLabel_playAgain;

  /// What a screen reader says for the playback slider of a clip: how far into it, of how long. Both arrive already worded, e.g. '5 seconds' and '10 seconds'.
  ///
  /// In en, this message translates to:
  /// **'{position} of {duration}'**
  String audioClip_SemanticsValue_position(String position, String duration);

  /// Shown when a user opens an autoprovisioning link that contains an invalid or expired token. The server rejects the credentials and the user must request a new configuration link.
  ///
  /// In en, this message translates to:
  /// **'The autoconfiguration credentials were rejected by the server. Please request a new configuration link'**
  String get autoprovision_errorSnackBar_invalidToken;

  /// No description provided for @autoprovision_ReloginDialog_confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get autoprovision_ReloginDialog_confirm;

  /// No description provided for @autoprovision_ReloginDialog_decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get autoprovision_ReloginDialog_decline;

  /// No description provided for @autoprovision_ReloginDialog_text.
  ///
  /// In en, this message translates to:
  /// **'Do you want to use the new authentication credentials provided in the link? You will be logged out from the current session.'**
  String get autoprovision_ReloginDialog_text;

  /// No description provided for @autoprovision_ReloginDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Relogin Confirmation'**
  String get autoprovision_ReloginDialog_title;

  /// No description provided for @autoprovision_successSnackBar_used.
  ///
  /// In en, this message translates to:
  /// **'Successfully retrieved your settings, your app is ready to use'**
  String get autoprovision_successSnackBar_used;

  /// Title of the call center screen listing the agent queues.
  ///
  /// In en, this message translates to:
  /// **'My queues'**
  String get callCenter_AppBarTitle;

  /// Asks for the queue list again after a failed read.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get callCenter_Button_retry;

  /// Shown when logging in to or out of a queue failed.
  ///
  /// In en, this message translates to:
  /// **'Could not change your status in the queue. Please try again.'**
  String get callCenter_Snackbar_changeFailed;

  /// Shown when the queue the agent acted on is not theirs any more.
  ///
  /// In en, this message translates to:
  /// **'That queue is no longer yours. The list has been refreshed.'**
  String get callCenter_Snackbar_queueGone;

  /// Shown while the PBX site is read-only: queues can be read but not changed.
  ///
  /// In en, this message translates to:
  /// **'The server is read-only right now, so queue status cannot be changed.'**
  String get callCenter_Snackbar_readOnly;

  /// Caption of the control that logs the agent in to or out of every queue at once.
  ///
  /// In en, this message translates to:
  /// **'All queues'**
  String get callCenter_Switch_allQueues;

  /// How many of a queue agents are logged in.
  ///
  /// In en, this message translates to:
  /// **'{loggedIn} of {total} agents'**
  String callCenter_Text_agentsOfTotal(int loggedIn, int total);

  /// Shown when the queue list could not be read at all.
  ///
  /// In en, this message translates to:
  /// **'Could not load your queues.'**
  String get callCenter_Text_loadFailed;

  /// How many callers are queued.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting'**
  String callCenter_Text_callersWaiting(int count);

  /// Shown instead of the number of waiting callers when the PBX does not report it.
  ///
  /// In en, this message translates to:
  /// **'— waiting'**
  String get callCenter_Text_callersWaitingUnknown;

  /// How many of their queues the agent is taking calls from.
  ///
  /// In en, this message translates to:
  /// **'Taking calls from {loggedIn} of {total} queues'**
  String callCenter_Text_loggedInOfTotal(int loggedIn, int total);

  /// Shown when the user serves no call queues at all.
  ///
  /// In en, this message translates to:
  /// **'You are not an agent of any call queue.'**
  String get callCenter_Text_noQueues;

  /// Queue state when the agent is not taking its calls.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get callCenter_Text_offline;

  /// Queue state when the agent is taking its calls.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get callCenter_Text_online;

  /// Label of the expanded call tile action that opens the contact details screen.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get callTileActions_contact;

  /// Label of the expanded call tile action that opens the call history for the number.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get callTileActions_history;

  /// Label of the expanded call tile action that opens a chat with the contact.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get callTileActions_message;

  /// On a watch, asked before a store is cleared: a tap on its row clears it, so it asks first.
  ///
  /// In en, this message translates to:
  /// **'Clear {name}?'**
  String cacheManagement_Watch_clearQuestion(String name);

  /// No description provided for @cacheManagement_Button_clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get cacheManagement_Button_clear;

  /// No description provided for @cacheManagement_Label_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing is cached on this device'**
  String get cacheManagement_Label_empty;

  /// No description provided for @cacheManagement_Label_itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 record} other{{count} records}}'**
  String cacheManagement_Label_itemsCount(int count);

  /// A size under a kilobyte, in bytes.
  ///
  /// In en, this message translates to:
  /// **'{size} B'**
  String cacheManagement_Label_sizeBytes(String size);

  /// A size in gigabytes, the number already formatted for the language.
  ///
  /// In en, this message translates to:
  /// **'{size} GB'**
  String cacheManagement_Label_sizeGigabytes(String size);

  /// A size in kilobytes, the number already formatted for the language.
  ///
  /// In en, this message translates to:
  /// **'{size} KB'**
  String cacheManagement_Label_sizeKilobytes(String size);

  /// A size in megabytes, the number already formatted for the language.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String cacheManagement_Label_sizeMegabytes(String size);

  /// No description provided for @cacheManagement_Label_unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get cacheManagement_Label_unknown;

  /// No description provided for @cacheManagement_Widget_screenTitle.
  ///
  /// In en, this message translates to:
  /// **'Storage & cache'**
  String get cacheManagement_Widget_screenTitle;

  /// Label of the expanded call tile action that opens the full actions menu.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get callTileActions_more;

  /// Accessibility name of the whole-screen tap during a video call while the controls are on screen; pressing it puts them away so the picture is not covered.
  ///
  /// In en, this message translates to:
  /// **'Hide call controls'**
  String get call_SemanticsLabel_hideControls;

  /// Accessibility name of the whole-screen tap during a video call while the controls are hidden; pressing it brings them back.
  ///
  /// In en, this message translates to:
  /// **'Show call controls'**
  String get call_SemanticsLabel_showControls;

  /// Accessibility name of the call screen toolbar button that opens the caller's record in the CRM page configured for the brand, when the brand gives the button no name of its own.
  ///
  /// In en, this message translates to:
  /// **'Open CRM'**
  String get call_SemanticsLabel_openCrm;

  /// Accessibility name of the field on the keypad that holds the number being dialled; it looks like plain text on the screen and needs a name of its own.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get keypad_SemanticsLabel_number;

  /// Accessibility action on the keypad number field that puts the copied number into it; for everyone else the same thing happens on a long press.
  ///
  /// In en, this message translates to:
  /// **'Paste a number'**
  String get keypad_SemanticsAction_paste;

  /// Accessibility name of the self-view floating over the call screen; pressing it switches between the front and the rear camera.
  ///
  /// In en, this message translates to:
  /// **'Switch camera'**
  String get callCameraPreview_SemanticsLabel_switchCamera;

  /// Accessibility action of the small window that floats over the app during a call: moves it to the top left corner.
  ///
  /// In en, this message translates to:
  /// **'Move to the top left'**
  String get callThumbnail_SemanticsAction_moveTopLeft;

  /// Accessibility action of the floating call window: moves it to the top right corner.
  ///
  /// In en, this message translates to:
  /// **'Move to the top right'**
  String get callThumbnail_SemanticsAction_moveTopRight;

  /// Accessibility action of the floating call window: moves it to the left edge, halfway down.
  ///
  /// In en, this message translates to:
  /// **'Move to the middle left'**
  String get callThumbnail_SemanticsAction_moveMiddleLeft;

  /// Accessibility action of the floating call window: moves it to the right edge, halfway down.
  ///
  /// In en, this message translates to:
  /// **'Move to the middle right'**
  String get callThumbnail_SemanticsAction_moveMiddleRight;

  /// Accessibility action of the floating call window: moves it to the bottom left corner.
  ///
  /// In en, this message translates to:
  /// **'Move to the bottom left'**
  String get callThumbnail_SemanticsAction_moveBottomLeft;

  /// Accessibility action of the floating call window: moves it to the bottom right corner.
  ///
  /// In en, this message translates to:
  /// **'Move to the bottom right'**
  String get callThumbnail_SemanticsAction_moveBottomRight;

  /// Accessibility name of the small window that floats over the app during a call and leads back to the call screen.
  ///
  /// In en, this message translates to:
  /// **'Return to the call'**
  String get callThumbnail_SemanticsLabel_returnToCall;

  /// Accessibility name of the call button in a call history or contact row.
  ///
  /// In en, this message translates to:
  /// **'Call {name}'**
  String callTile_SemanticsLabel_call(String name);

  /// Accessibility name of the video call button in a call history or contact row.
  ///
  /// In en, this message translates to:
  /// **'Video call {name}'**
  String callTile_SemanticsLabel_videoCall(String name);

  /// Accessibility name of the button that opens the form for a new dial code match on the caller ID screen.
  ///
  /// In en, this message translates to:
  /// **'Add a dial code match'**
  String get callerId_SemanticsLabel_addMatch;

  /// Accessibility name of the number chooser in the form that adds a dial code rule; its hint disappears once a number is picked.
  ///
  /// In en, this message translates to:
  /// **'Number to show for this dial code'**
  String get callerId_SemanticsLabel_matchNumber;

  /// Accessibility name of the chooser of the number outgoing calls show; the caption beside it is a node of its own.
  ///
  /// In en, this message translates to:
  /// **'Number to call from by default'**
  String get callerId_SemanticsLabel_defaultNumber;

  /// Accessibility name of the country chooser in the form that adds a dial code rule; on its own it announces only the dial code, never which country was picked.
  ///
  /// In en, this message translates to:
  /// **'Dial code to match, currently {country}'**
  String callerId_SemanticsLabel_matchPrefix(String country);

  /// Accessibility name of the button that deletes one dial code match on the caller ID screen.
  ///
  /// In en, this message translates to:
  /// **'Remove the match for {dialCode}'**
  String callerId_SemanticsLabel_removeMatch(String dialCode);

  /// The whole caller id rule read as one sentence: which dial code it matches and which number is shown for it.
  ///
  /// In en, this message translates to:
  /// **'Calls to {dialCode} show {number}'**
  String callerId_SemanticsLabel_matchRule(String dialCode, String number);

  /// The whole caller id rule read as one sentence when the rule keeps the country picked for its dial code: the dial code, the country's name and the number shown for it.
  ///
  /// In en, this message translates to:
  /// **'Calls to {dialCode}, {country}, show {number}'**
  String callerId_SemanticsLabel_matchRuleWithCountry(String dialCode, String country, String number);

  /// No description provided for @call_CallActionsTooltip_accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get call_CallActionsTooltip_accept;

  /// No description provided for @call_CallActionsTooltip_accept_inviteToAttendedTransfer.
  ///
  /// In en, this message translates to:
  /// **'Accept transfer'**
  String get call_CallActionsTooltip_accept_inviteToAttendedTransfer;

  /// No description provided for @call_CallActionsTooltip_attended_transfer.
  ///
  /// In en, this message translates to:
  /// **'Attended transfer'**
  String get call_CallActionsTooltip_attended_transfer;

  /// Second line of the unattended transfer entry of the call screen's transfer menu, saying what it does.
  ///
  /// In en, this message translates to:
  /// **'Hand the call over without talking first'**
  String get call_CallActionsTooltip_unattendedTransferHint;

  /// Second line of the attended transfer entry of the call screen's transfer menu, saying what it does.
  ///
  /// In en, this message translates to:
  /// **'Talk to them first, then hand the call over'**
  String get call_CallActionsTooltip_attendedTransferHint;

  /// Second line of a transfer menu entry named after another call on the screen: transferring connects that call with this one.
  ///
  /// In en, this message translates to:
  /// **'Connect them with this call'**
  String get call_CallActionsTooltip_transferToCallHint;

  /// Second line of the transfer menu entry that sends the person to the lists to choose where the call goes.
  ///
  /// In en, this message translates to:
  /// **'Transfer the call to another number'**
  String get call_CallActionsTooltip_transferChooseHint;

  /// Second line of the Add participant entry of the call screen's transfer menu, when the conversation is one call.
  ///
  /// In en, this message translates to:
  /// **'Call someone and bring them into this call'**
  String get call_CallActionsTooltip_addParticipantHint;

  /// Second line of the Add participant entry of the call screen's transfer menu, when the conversation is a conference.
  ///
  /// In en, this message translates to:
  /// **'Call someone and bring them into the conference'**
  String get call_CallActionsTooltip_addParticipantHint_conference;

  /// Second line of the Cancel invite entry of the call screen's transfer menu, when the invite is into a call.
  ///
  /// In en, this message translates to:
  /// **'Stop calling and go back to the call'**
  String get call_CallActionsTooltip_cancelInviteHint;

  /// Second line of the Cancel invite entry of the call screen's transfer menu, when the invite is into a conference.
  ///
  /// In en, this message translates to:
  /// **'Stop calling and go back to the conference'**
  String get call_CallActionsTooltip_cancelInviteHint_conference;

  /// Name of the call screen button that opens the menu for transferring the call or calling somebody into it, where the deployment offers conferences.
  ///
  /// In en, this message translates to:
  /// **'Add or transfer'**
  String get call_CallActionsTooltip_addOrTransfer;

  /// Entry of the call screen's transfer menu that calls somebody and brings them into the call or the conference once they answer.
  ///
  /// In en, this message translates to:
  /// **'Add participant'**
  String get call_CallActionsTooltip_addParticipant;

  /// Entry of the call screen's transfer menu that ends the call placed to bring somebody into the call or the conference, while it is still ringing; the name is who is being called.
  ///
  /// In en, this message translates to:
  /// **'Cancel invite to {name}'**
  String call_CallActionsTooltip_cancelInvite(String name);

  /// No description provided for @call_CallActionsTooltip_changeAudioDevice.
  ///
  /// In en, this message translates to:
  /// **'Change audio device'**
  String get call_CallActionsTooltip_changeAudioDevice;

  /// No description provided for @call_CallActionsTooltip_decline_inviteToAttendedTransfer.
  ///
  /// In en, this message translates to:
  /// **'Decline transfer'**
  String get call_CallActionsTooltip_decline_inviteToAttendedTransfer;

  /// No description provided for @call_CallActionsTooltip_device_bluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get call_CallActionsTooltip_device_bluetooth;

  /// No description provided for @call_CallActionsTooltip_device_earpiece.
  ///
  /// In en, this message translates to:
  /// **'Earpiece'**
  String get call_CallActionsTooltip_device_earpiece;

  /// No description provided for @call_CallActionsTooltip_device_speaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get call_CallActionsTooltip_device_speaker;

  /// No description provided for @call_CallActionsTooltip_device_streaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get call_CallActionsTooltip_device_streaming;

  /// No description provided for @call_CallActionsTooltip_device_unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get call_CallActionsTooltip_device_unknown;

  /// No description provided for @call_CallActionsTooltip_device_wiredHeadset.
  ///
  /// In en, this message translates to:
  /// **'Wired Headset'**
  String get call_CallActionsTooltip_device_wiredHeadset;

  /// No description provided for @call_CallActionsTooltip_disableCamera.
  ///
  /// In en, this message translates to:
  /// **'Disable camera'**
  String get call_CallActionsTooltip_disableCamera;

  /// No description provided for @call_CallActionsTooltip_disableSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Disable speakerphone'**
  String get call_CallActionsTooltip_disableSpeaker;

  /// No description provided for @call_CallActionsTooltip_enableCamera.
  ///
  /// In en, this message translates to:
  /// **'Enable camera'**
  String get call_CallActionsTooltip_enableCamera;

  /// No description provided for @call_CallActionsTooltip_cameraPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission denied. Tap to open settings'**
  String get call_CallActionsTooltip_cameraPermissionDenied;

  /// No description provided for @call_CallActionsTooltip_enableSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Enable speakerphone'**
  String get call_CallActionsTooltip_enableSpeaker;

  /// No description provided for @call_CallActionsTooltip_hangup.
  ///
  /// In en, this message translates to:
  /// **'Hangup'**
  String get call_CallActionsTooltip_hangup;

  /// No description provided for @call_CallActionsTooltip_hideKeypad.
  ///
  /// In en, this message translates to:
  /// **'Hide keypad'**
  String get call_CallActionsTooltip_hideKeypad;

  /// No description provided for @call_CallActionsTooltip_hold.
  ///
  /// In en, this message translates to:
  /// **'Hold call'**
  String get call_CallActionsTooltip_hold;

  /// No description provided for @call_CallActionsTooltip_mute.
  ///
  /// In en, this message translates to:
  /// **'Mute microphone'**
  String get call_CallActionsTooltip_mute;

  /// No description provided for @call_CallActionsTooltip_showKeypad.
  ///
  /// In en, this message translates to:
  /// **'Show keypad'**
  String get call_CallActionsTooltip_showKeypad;

  /// No description provided for @call_CallActionsTooltip_transfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get call_CallActionsTooltip_transfer;

  /// No description provided for @call_CallActionsTooltip_transfer_choose.
  ///
  /// In en, this message translates to:
  /// **'Choose number'**
  String get call_CallActionsTooltip_transfer_choose;

  /// No description provided for @call_CallActionsTooltip_unattended_transfer.
  ///
  /// In en, this message translates to:
  /// **'Unattended transfer'**
  String get call_CallActionsTooltip_unattended_transfer;

  /// No description provided for @call_CallActionsTooltip_unhold.
  ///
  /// In en, this message translates to:
  /// **'Unhold call'**
  String get call_CallActionsTooltip_unhold;

  /// No description provided for @call_CallActionsTooltip_unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute microphone'**
  String get call_CallActionsTooltip_unmute;

  /// Trailing label on a ringing incoming row in the call list.
  ///
  /// In en, this message translates to:
  /// **'Incoming'**
  String get call_CallList_incoming;

  /// Trailing label on a ringing outgoing row in the call list.
  ///
  /// In en, this message translates to:
  /// **'Outgoing'**
  String get call_CallList_outgoing;

  /// Shown when the deployment does not offer conferences and the server refuses a merge.
  ///
  /// In en, this message translates to:
  /// **'Conferences are not available on this account'**
  String get conferenceRefusal_conferenceDisabled;

  /// Shown when a merge is refused because this session already hosts a conference.
  ///
  /// In en, this message translates to:
  /// **'A conference is already running'**
  String get conferenceRefusal_conferenceAlreadyActive;

  /// Shown when a call the user asked to add is already part of the conference.
  ///
  /// In en, this message translates to:
  /// **'That call is already in the conference'**
  String get conferenceRefusal_lineAlreadyInConference;

  /// Shown when a merge is refused because the calls it named are no longer there to merge.
  ///
  /// In en, this message translates to:
  /// **'Those calls are no longer available to merge'**
  String get conferenceRefusal_callsAreGone;

  /// Shown when the server refuses to mute a participant it has not finished adding.
  ///
  /// In en, this message translates to:
  /// **'That participant is still joining'**
  String get conferenceRefusal_lineNotReady;

  /// Shown when a merge is refused for a reason the user can do nothing about.
  ///
  /// In en, this message translates to:
  /// **'The calls could not be merged'**
  String get conferenceRefusal_unavailable;

  /// Label of the button above the calls standing outside a conference that brings them into it.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get call_CallList_add;

  /// Accessibility name of the button that brings the calls outside a conference into it.
  ///
  /// In en, this message translates to:
  /// **'Add the calls to the conference'**
  String get call_SemanticsLabel_add;

  /// Shown under the disabled Add participant button when every line is taken by a call, so there is no line to call somebody on.
  ///
  /// In en, this message translates to:
  /// **'All lines are busy'**
  String get call_Text_addParticipantNoFreeLine;

  /// Header above the calls that are up while a conference is running but are not part of it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} call outside the conference} other{{count} calls outside the conference}}'**
  String call_CallList_outsideHeader(int count);

  /// Header above the conference panel on the call screen; the count is the number of participants, the host not included.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Conference - {count} participant} other{Conference - {count} participants}}'**
  String call_ConferencePanel_header(int count);

  /// Name of the host's own item in the watch's conference menu.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get call_ConferencePanel_you;

  /// Status line of the host's own item in the watch's conference menu.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get call_ConferencePanel_hostStatus;

  /// Status of the host's own item in the watch's conference menu while the host is on a call outside the room, so the room neither hears him nor is heard
  ///
  /// In en, this message translates to:
  /// **'On another call'**
  String get call_ConferencePanel_hostStatusAside;

  /// Line under the conference panel header while the host is on a call outside the room, so the room neither hears him nor is heard.
  ///
  /// In en, this message translates to:
  /// **'You are on another call'**
  String get call_ConferencePanel_parkedNote;

  /// Status line of a participant row in the conference panel.
  ///
  /// In en, this message translates to:
  /// **'In the conference'**
  String get call_ConferencePanel_participantStatus;

  /// Status line of a participant the host muted for everyone in the room.
  ///
  /// In en, this message translates to:
  /// **'Muted for everyone'**
  String get call_ConferencePanel_participantMuted;

  /// Label of the button that ends the conference and every call in it.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get call_ConferencePanel_end;

  /// Entry of the More menu of the conference full screen that switches the front and the rear camera.
  ///
  /// In en, this message translates to:
  /// **'Switch camera'**
  String get call_ConferenceFullScreen_switchCamera;

  /// Short notice on the conference full screen when a participant leaves the room.
  ///
  /// In en, this message translates to:
  /// **'{name} left the conference'**
  String call_ConferenceFullScreen_participantLeft(String name);

  /// Title of the conference full screen; the count is everyone in the room, this client included.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Conference · {count} participant} other{Conference · {count} participants}}'**
  String call_ConferenceFullScreen_title(int count);

  /// Above the shared screen on the conference full screen: who shares it.
  ///
  /// In en, this message translates to:
  /// **'{name} is sharing the screen'**
  String call_ConferenceFullScreen_sharing(String name);

  /// The camera control and the screen share item of a call the far end put into a conference without video: in place, disabled; the long-press hint and the spoken label of the camera, the text of the menu item.
  ///
  /// In en, this message translates to:
  /// **'This call is in a conference without video'**
  String get call_conferenceWithoutVideo_hint;

  /// Hint on a long press of Hold in the conference full screen menu: a leg of the room cannot be held.
  ///
  /// In en, this message translates to:
  /// **'Hold is not available in a conference'**
  String get call_ConferenceFullScreen_holdUnavailable;

  /// Line under a participant's picture on a conference tile when his video comes in a format this device cannot decode.
  ///
  /// In en, this message translates to:
  /// **'Video not supported'**
  String get call_ConferenceFullScreen_videoNotSupported;

  /// Entry of a participant's menu on the conference full screen: shows the participant alone, large.
  ///
  /// In en, this message translates to:
  /// **'Show large'**
  String get call_ConferenceFullScreen_showLarge;

  /// Name of the menu of one conference participant that holds ending their call.
  ///
  /// In en, this message translates to:
  /// **'More for {name}'**
  String call_SemanticsLabel_conferenceParticipantMenu(String name);

  /// Name of the round control at the right of the conference panel header that opens the room as video tiles.
  ///
  /// In en, this message translates to:
  /// **'Show the conference in full screen'**
  String get call_SemanticsLabel_conferenceFullScreen;

  /// Accessibility name of the control that mutes one conference participant for everyone; the name identifies which participant.
  ///
  /// In en, this message translates to:
  /// **'Mute {name} for everyone'**
  String call_SemanticsLabel_conferenceParticipantMute(String name);

  /// Accessibility name of the control that unmutes one conference participant for everyone; the name identifies which participant.
  ///
  /// In en, this message translates to:
  /// **'Unmute {name} for everyone'**
  String call_SemanticsLabel_conferenceParticipantUnmute(String name);

  /// Accessibility name of the control that ends one conference participant's call; the name identifies which participant.
  ///
  /// In en, this message translates to:
  /// **'End the call with {name}'**
  String call_SemanticsLabel_conferenceParticipantHangup(String name);

  /// Accessibility name of the control that ends the conference and every call in it.
  ///
  /// In en, this message translates to:
  /// **'End the conference and every call in it'**
  String get call_SemanticsLabel_conferenceEnd;

  /// Label of the button above the call list that merges the calls into a conference.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get call_CallList_merge;

  /// Accessibility name of the button that merges the calls into a conference.
  ///
  /// In en, this message translates to:
  /// **'Merge the calls into a conference'**
  String get call_SemanticsLabel_merge;

  /// Header above the call list on the call screen when more than one call is in progress.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} call - tap to choose} other{{count} calls - tap to choose}}'**
  String call_CallList_header(int count);

  /// Status badge in the call list for an answered, not held call.
  ///
  /// In en, this message translates to:
  /// **'On call'**
  String get call_CallList_statusOnCall;

  /// Hint above the call action buttons naming the focused call the actions apply to.
  ///
  /// In en, this message translates to:
  /// **'Acting on: {name}'**
  String call_FocusedActionHint_actingOn(String name);

  /// Side-effect line under the acting-on hint: the named call will be ended on answer.
  ///
  /// In en, this message translates to:
  /// **'{name} will be ended'**
  String call_FocusedActionHint_willBeEnded(String name);

  /// Side-effect line under the acting-on hint: the named call will be put on hold on answer.
  ///
  /// In en, this message translates to:
  /// **'{name} will be put on hold'**
  String call_FocusedActionHint_willBeHeld(String name);

  /// Toolbar status line while the very first signaling connection is being established (turns into Reconnecting once a connection has existed).
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get call_ToolbarStatus_connecting;

  /// Name of the microphone control while the extra noise reduction did not start: the control's action, then the same words as the toolbar
  ///
  /// In en, this message translates to:
  /// **'{action}. Noise reduction is off'**
  String call_SemanticsLabel_noiseReductionOff(String action);

  /// Call screen toolbar status line when extra noise reduction was on in media settings and did not start. Also added to the name of the mute control.
  ///
  /// In en, this message translates to:
  /// **'Noise reduction is off'**
  String get call_ToolbarStatus_noiseReductionOff;

  /// Suffix on the call screen toolbar status line while the signaling connection is being re-established.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting...'**
  String get call_ToolbarStatus_reconnecting;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get call_Watch_more;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get call_Watch_mute;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get call_Watch_speaker;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get call_Watch_audio;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Keypad'**
  String get call_Watch_keypad;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Hold'**
  String get call_Watch_hold;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get call_Watch_resume;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get call_Watch_transfer;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get call_Watch_camera;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get call_Watch_switchCamera;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get call_Watch_blur;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Calls'**
  String get call_Watch_calls;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get call_Watch_conference;

  /// On a watch, the caption under a round call button: one short word.
  ///
  /// In en, this message translates to:
  /// **'Drop'**
  String get call_Watch_drop;

  /// No description provided for @call_description_held.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get call_description_held;

  /// No description provided for @call_description_peerReportsMuted.
  ///
  /// In en, this message translates to:
  /// **'The other side says you are muted'**
  String get call_description_peerReportsMuted;

  /// Status of a call whose other party hosts a conference and reports having stepped aside from it for a call of their own, so the room neither carries nor plays their audio
  ///
  /// In en, this message translates to:
  /// **'The other side says they are on another call'**
  String get call_description_peerReportsHostAway;

  /// No description provided for @call_description_incoming.
  ///
  /// In en, this message translates to:
  /// **'Incoming call'**
  String get call_description_incoming;

  /// No description provided for @call_description_inviteToAttendedTransfer.
  ///
  /// In en, this message translates to:
  /// **'You\'ve been invited to join an attended transfer call'**
  String get call_description_inviteToAttendedTransfer;

  /// No description provided for @call_description_outgoing.
  ///
  /// In en, this message translates to:
  /// **'Outgoing call'**
  String get call_description_outgoing;

  /// No description provided for @call_description_requestToAttendedTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer request'**
  String get call_description_requestToAttendedTransfer;

  /// No description provided for @call_description_transferProcessing.
  ///
  /// In en, this message translates to:
  /// **'Transfer processing'**
  String get call_description_transferProcessing;

  /// Shown when the app fails to register a self-managed phone account with the system.
  ///
  /// In en, this message translates to:
  /// **'There was a problem registering the self-managed phone account.'**
  String get call_errorRegisteringSelfManagedPhoneAccount;

  /// No description provided for @call_FailureAcknowledgeDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Failure'**
  String get call_FailureAcknowledgeDialog_title;

  /// No description provided for @callProcessingStatus_answering.
  ///
  /// In en, this message translates to:
  /// **'Answering the call, please hold on…'**
  String get callProcessingStatus_answering;

  /// No description provided for @callProcessingStatus_disconnecting.
  ///
  /// In en, this message translates to:
  /// **'Disconnecting the call, please hold on…'**
  String get callProcessingStatus_disconnecting;

  /// No description provided for @callProcessingStatus_init_media.
  ///
  /// In en, this message translates to:
  /// **'Initializing media devices'**
  String get callProcessingStatus_init_media;

  /// No description provided for @callProcessingStatus_invite.
  ///
  /// In en, this message translates to:
  /// **'Establishing the SIP session'**
  String get callProcessingStatus_invite;

  /// No description provided for @callProcessingStatus_preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get callProcessingStatus_preparing;

  /// No description provided for @callProcessingStatus_ringing.
  ///
  /// In en, this message translates to:
  /// **'Ringing'**
  String get callProcessingStatus_ringing;

  /// No description provided for @callProcessingStatus_routing.
  ///
  /// In en, this message translates to:
  /// **'Routing the call'**
  String get callProcessingStatus_routing;

  /// No description provided for @callProcessingStatus_signaling_connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the remote server'**
  String get callProcessingStatus_signaling_connecting;

  /// No description provided for @iceConnectionIssue_iceFail.
  ///
  /// In en, this message translates to:
  /// **'Media connection failed. Check your network'**
  String get iceConnectionIssue_iceFail;

  /// No description provided for @iceConnectionIssue_iceFailNoIcePath.
  ///
  /// In en, this message translates to:
  /// **'Media connection failed. Try switching to another network'**
  String get iceConnectionIssue_iceFailNoIcePath;

  /// No description provided for @iceConnectionIssue_iceFailNoIcePathViaVpn.
  ///
  /// In en, this message translates to:
  /// **'VPN may be blocking the call. Try disabling it'**
  String get iceConnectionIssue_iceFailNoIcePathViaVpn;

  /// No description provided for @callNetworkQuality_yourAudioWeak.
  ///
  /// In en, this message translates to:
  /// **'Your audio is weak'**
  String get callNetworkQuality_yourAudioWeak;

  /// No description provided for @callNetworkQuality_yourVideoWeak.
  ///
  /// In en, this message translates to:
  /// **'Your video is weak'**
  String get callNetworkQuality_yourVideoWeak;

  /// No description provided for @callNetworkQuality_theirAudioWeak.
  ///
  /// In en, this message translates to:
  /// **'Their audio is weak'**
  String get callNetworkQuality_theirAudioWeak;

  /// No description provided for @callNetworkQuality_theirVideoWeak.
  ///
  /// In en, this message translates to:
  /// **'Their video is weak'**
  String get callNetworkQuality_theirVideoWeak;

  /// No description provided for @callPullBadge_dialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Pullable Calls'**
  String get callPullBadge_dialogTitle;

  /// No description provided for @callPullBadge_pickupButtonTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick up'**
  String get callPullBadge_pickupButtonTitle;

  /// No description provided for @callRecordings_Cache_description.
  ///
  /// In en, this message translates to:
  /// **'Playing a call recording keeps a local copy of it for instant replays. Clearing frees up space; a recording is downloaded again the next time it is played.'**
  String get callRecordings_Cache_description;

  /// No description provided for @callRecordings_Cache_title.
  ///
  /// In en, this message translates to:
  /// **'Call recordings'**
  String get callRecordings_Cache_title;

  /// No description provided for @call_settings_additional_options.
  ///
  /// In en, this message translates to:
  /// **'Additional options'**
  String get call_settings_additional_options;

  /// Shown when the application is not registered with the signaling/core servers (for example due to network connectivity problems, session/authentication issues, or server-side unavailability). Suggest the user check their internet connection, retry the action, toggle the app's online status in settings, restart the app, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Unregistered'**
  String get callStatus_appUnregistered;

  /// Shown when the app cannot establish or maintain a connection to the signaling/core servers (for example network connectivity problems, server downtime, or transient transport errors). Suggest the user check their internet connection, retry the action, toggle the app's online status in settings, restart the app, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Connection error'**
  String get callStatus_connectError;

  /// Shown when the app detects an intermittent or degraded connection to the signaling/core servers (for example transient network issues, high latency, or packet loss). Suggest the user check their internet connection, retry the action, toggle the app's online status in settings, restart the app, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Connection issue'**
  String get callStatus_connectIssue;

  /// Shown when the device has no internet connectivity. Suggest the user check Wi‑Fi or mobile data, try switching networks or toggling airplane mode, restart the app or device, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'No internet connection'**
  String get callStatus_connectivityNone;

  /// No description provided for @callStatus_inProgress.
  ///
  /// In en, this message translates to:
  /// **'Connection in progress'**
  String get callStatus_inProgress;

  /// No description provided for @callStatus_ready.
  ///
  /// In en, this message translates to:
  /// **'Connection established'**
  String get callStatus_ready;

  /// No description provided for @call_SystemErrorDialog_description.
  ///
  /// In en, this message translates to:
  /// **'To resume making calls, a phone restart is required. This will resolve a temporary system error.'**
  String get call_SystemErrorDialog_description;

  /// Shown when the phone system answered the registration attempt and refused to serve it, so the device and its network are working correctly and only the calling service is unavailable. Tell the user the outage is on the service side and expected to be temporary, and that no action on their device will speed it up.
  ///
  /// In en, this message translates to:
  /// **'Service temporarily unavailable'**
  String get callStatus_serviceUnavailable;

  /// No description provided for @call_SystemErrorDialog_title.
  ///
  /// In en, this message translates to:
  /// **'System Error'**
  String get call_SystemErrorDialog_title;

  /// On the small tile that replaces the own camera preview while the phone's screen is shown to the other side of the call.
  ///
  /// In en, this message translates to:
  /// **'Sharing screen'**
  String get call_ScreenShareTile_title;

  /// Button on the screen sharing tile of the call screen; stops showing the phone's screen to the other side.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get call_ScreenShareTile_stop;

  /// In the main place of the conference full screen while a participant shares their screen and no picture of it has arrived yet: the phone of the participant sends a new picture only when their screen changes.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the screen'**
  String get call_ConferenceFullScreen_screenWaiting;

  /// Entry of the call screen's options menu: shows the phone's screen to the other side of the call instead of the camera.
  ///
  /// In en, this message translates to:
  /// **'Share screen'**
  String get call_screenShare_actionLabel_share;

  /// Entry of the call screen's options menu while the phone's screen is shown: stops showing it and gives the call its camera back if it was on.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get call_screenShare_actionLabel_stop;

  /// No description provided for @call_ThumbnailAvatar_currentlyNoActiveCall.
  ///
  /// In en, this message translates to:
  /// **'Currently, there is no active call'**
  String get call_ThumbnailAvatar_currentlyNoActiveCall;

  /// Button label shown when the video background is currently blurred. Clicking this will turn off the blur effect.
  ///
  /// In en, this message translates to:
  /// **'Disable Blur'**
  String get call_videoBackground_actionLabel_disableBlur;

  /// Button label shown when the video background is normal (no blur). Clicking this will turn on the blur effect.
  ///
  /// In en, this message translates to:
  /// **'Enable Blur'**
  String get call_videoBackground_actionLabel_enableBlur;

  /// Button label to switch the video view mode to 'Cover' (fills the entire area, potentially cropping edges). Shown when the video is currently in 'Fit' mode.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get call_videoView_actionLabel_cover;

  /// Button label to switch the video view mode to 'Fit' (shows the full video without cropping, potentially adding black bars). Shown when the video is currently in 'Cover' mode.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get call_videoView_actionLabel_fit;

  /// No description provided for @cdrs_noMissedCalls_message.
  ///
  /// In en, this message translates to:
  /// **'No missed calls'**
  String get cdrs_noMissedCalls_message;

  /// No description provided for @cdrs_noRecentCalls_message.
  ///
  /// In en, this message translates to:
  /// **'No recent calls'**
  String get cdrs_noRecentCalls_message;

  /// What the Recorded filter of Recents says when none of the calls it has were recorded.
  ///
  /// In en, this message translates to:
  /// **'No recorded calls'**
  String get cdrs_noRecordedCalls_message;

  /// What a screen reader says for the mark beside the length of a call that was recorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get cdrs_SemanticsLabel_recorded;

  /// What a recording of a call is, under the other side's name in the mini player.
  ///
  /// In en, this message translates to:
  /// **'Call recording'**
  String get cdrs_Text_recording;

  /// No description provided for @cdrs_refreshFailed_message.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh call history - please try again'**
  String get cdrs_refreshFailed_message;

  /// On a watch, a page it cannot show (a watch has no web view): it opens on the paired phone.
  ///
  /// In en, this message translates to:
  /// **'Opens on your phone'**
  String get common_Watch_openOnPhone_message;

  /// On a watch, under 'Opens on your phone'.
  ///
  /// In en, this message translates to:
  /// **'Read it on the paired phone'**
  String get common_Watch_openOnPhone_hint;

  /// On a watch, the edge button that sends the page to the paired phone.
  ///
  /// In en, this message translates to:
  /// **'Open on phone'**
  String get common_Watch_openOnPhone_action;

  /// On a watch, once the paired phone has taken the page.
  ///
  /// In en, this message translates to:
  /// **'Check your phone'**
  String get common_Watch_openOnPhone_sent;

  /// On a watch, under 'Check your phone'.
  ///
  /// In en, this message translates to:
  /// **'The page is open there'**
  String get common_Watch_openOnPhone_sentHint;

  /// On a watch, when no paired phone could take the page.
  ///
  /// In en, this message translates to:
  /// **'No phone connected'**
  String get common_Watch_openOnPhone_failed;

  /// On a watch, under 'No phone connected'.
  ///
  /// In en, this message translates to:
  /// **'Connect the phone and try again'**
  String get common_Watch_openOnPhone_failedHint;

  /// On a watch, the edge button under 'No phone connected': sends the page to the phone again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get common_Watch_openOnPhone_retry;

  /// On a watch, a page built into the app that cannot be sent to the phone as a link: it is read in the app on the phone.
  ///
  /// In en, this message translates to:
  /// **'Open it in the app on your phone'**
  String get common_Watch_phoneOnly;

  /// Accessibility name announced while a screen waits for a request to finish.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get common_SemanticsLabel_loading;

  /// No description provided for @common_noInternetConnection_message.
  ///
  /// In en, this message translates to:
  /// **'It seems you are not connected to the internet. Please check your connection and try again.'**
  String get common_noInternetConnection_message;

  /// No description provided for @common_noInternetConnection_retryButton.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get common_noInternetConnection_retryButton;

  /// No description provided for @common_noInternetConnection_title.
  ///
  /// In en, this message translates to:
  /// **'No Internet Connection'**
  String get common_noInternetConnection_title;

  /// No description provided for @common_problemWithLoadingPage.
  ///
  /// In en, this message translates to:
  /// **'There was an issue loading the page.'**
  String get common_problemWithLoadingPage;

  /// Accessibility name of the star that adds a number of the contact card to favorites.
  ///
  /// In en, this message translates to:
  /// **'Add {number} to favorites'**
  String contact_SemanticsLabel_addFavorite(String number);

  /// Accessibility name of the button that explains an option of the contact card; the caption of the option keeps the two buttons apart.
  ///
  /// In en, this message translates to:
  /// **'What {option} means'**
  String contact_SemanticsLabel_optionInfo(String option);

  /// Accessibility name of the star that removes a number of the contact card from favorites.
  ///
  /// In en, this message translates to:
  /// **'Remove {number} from favorites'**
  String contact_SemanticsLabel_removeFavorite(String number);

  /// Accessibility name of the button that opens the mail app on the address of the contact card.
  ///
  /// In en, this message translates to:
  /// **'Send an email to {address}'**
  String contact_SemanticsLabel_sendEmail(String address);

  /// Accessibility name of the transfer shortcut on a number of the contact card; the number is what the call is transferred to.
  ///
  /// In en, this message translates to:
  /// **'Transfer current call to {number}'**
  String contact_SemanticsLabel_transfer(String number);

  /// Accessibility name of the control on a number in the lists that calls that number and brings them into the current call; the number is who is called.
  ///
  /// In en, this message translates to:
  /// **'Add {number} to the call'**
  String contact_SemanticsLabel_addParticipant(String number);

  /// Accessibility name of the control on a number in the lists that calls that number as the second call of an attended transfer, to talk to them before handing the current call over; the number is who is called.
  ///
  /// In en, this message translates to:
  /// **'Consult {number} before transferring the call'**
  String contact_SemanticsLabel_attendedTransfer(String number);

  /// No description provided for @contacts_ContactsScreen_emptyFavorites.
  ///
  /// In en, this message translates to:
  /// **'No favorites among your contacts yet.\nAdd one from a contact card using the star icon'**
  String get contacts_ContactsScreen_emptyFavorites;

  /// No description provided for @contacts_ContactsScreen_searchSemanticsLabel.
  ///
  /// In en, this message translates to:
  /// **'Search contacts'**
  String get contacts_ContactsScreen_searchSemanticsLabel;

  /// No description provided for @contacts_ContactsScreen_sourceSemanticsLabel.
  ///
  /// In en, this message translates to:
  /// **'Contact source'**
  String get contacts_ContactsScreen_sourceSemanticsLabel;

  /// No description provided for @contacts_agreement_button_text.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get contacts_agreement_button_text;

  /// No description provided for @contacts_agreement_checkbox_text.
  ///
  /// In en, this message translates to:
  /// **'I agree to allow the app to access my contacts to enhance my user experience.'**
  String get contacts_agreement_checkbox_text;

  /// The contacts consent where only a short label fits (a watch face); the full sentence is the checkbox text on a phone.
  ///
  /// In en, this message translates to:
  /// **'Allow access to contacts'**
  String get contacts_agreement_toggle_text;

  /// No description provided for @contacts_agreement_description.
  ///
  /// In en, this message translates to:
  /// **'With your permission, the app shows the contacts from your phone in its Contacts tab. You can share all of them or only the ones you choose. \n\nThe contact data is temporarily stored locally on your device to enable features like making calls directly from the app. \n\nThis data is not collected, transmitted, or shared outside the app.'**
  String get contacts_agreement_description;

  /// No description provided for @contacts_agreement_title.
  ///
  /// In en, this message translates to:
  /// **'Data collection'**
  String get contacts_agreement_title;

  /// No description provided for @contacts_DestinationNumberPicker_title.
  ///
  /// In en, this message translates to:
  /// **'Choose a number to call'**
  String get contacts_DestinationNumberPicker_title;

  /// No description provided for @contacts_ExternalTabButton_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get contacts_ExternalTabButton_refresh;

  /// No description provided for @contacts_ExternalTabSnackBar_requestFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server - please try again'**
  String get contacts_ExternalTabSnackBar_requestFailed;

  /// No description provided for @contacts_ExternalTabText_empty.
  ///
  /// In en, this message translates to:
  /// **'No contacts'**
  String get contacts_ExternalTabText_empty;

  /// No description provided for @contacts_ExternalTabText_emptyOnSearching.
  ///
  /// In en, this message translates to:
  /// **'No contacts found'**
  String get contacts_ExternalTabText_emptyOnSearching;

  /// Shown when loading cloud PBX contacts fails (e.g. invalid/expired token, no network connection, or other API errors).
  ///
  /// In en, this message translates to:
  /// **'Failed to get cloud PBX contacts'**
  String get contacts_ExternalTabText_failure;

  /// No description provided for @contacts_LocalTabButton_changeSelection.
  ///
  /// In en, this message translates to:
  /// **'Change selection'**
  String get contacts_LocalTabButton_changeSelection;

  /// No description provided for @contacts_LocalTabButton_contactsAgreement.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get contacts_LocalTabButton_contactsAgreement;

  /// No description provided for @contacts_LocalTabButton_openAppSettings.
  ///
  /// In en, this message translates to:
  /// **'Grant access to your phone contacts'**
  String get contacts_LocalTabButton_openAppSettings;

  /// No description provided for @contacts_LocalTabButton_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get contacts_LocalTabButton_refresh;

  /// No description provided for @contacts_LocalTabText_contactsAgreementFailure.
  ///
  /// In en, this message translates to:
  /// **'To sync your local contacts, you must accept the agreement in Settings.'**
  String get contacts_LocalTabText_contactsAgreementFailure;

  /// No description provided for @contacts_LocalTabText_empty.
  ///
  /// In en, this message translates to:
  /// **'No contacts'**
  String get contacts_LocalTabText_empty;

  /// No description provided for @contacts_LocalTabText_emptyOnSearching.
  ///
  /// In en, this message translates to:
  /// **'No contacts found'**
  String get contacts_LocalTabText_emptyOnSearching;

  /// Shown when the app cannot load contacts from the device. Common reasons: user denied contacts permission, the feature is disabled or required agreement not accepted, no network (if a refresh requires it), or a general sync/read error from the OS or storage.
  ///
  /// In en, this message translates to:
  /// **'Failed to get your phone contacts'**
  String get contacts_LocalTabText_failure;

  /// Shown when the app cannot access local phone contacts because the user has not granted the required permission (e.g. Contacts permission denied in system settings).
  ///
  /// In en, this message translates to:
  /// **'There are no permissions to get your phone contacts'**
  String get contacts_LocalTabText_permissionFailure;

  /// No description provided for @contactsSourceFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get contactsSourceFavorites;

  /// No description provided for @contactsSourceExternal.
  ///
  /// In en, this message translates to:
  /// **'Cloud PBX'**
  String get contactsSourceExternal;

  /// No description provided for @contactsSourceLocal.
  ///
  /// In en, this message translates to:
  /// **'Your phone'**
  String get contactsSourceLocal;

  /// No description provided for @contacts_LocalTabText_selectionOnly.
  ///
  /// In en, this message translates to:
  /// **'Only the contacts you selected are shown'**
  String get contacts_LocalTabText_selectionOnly;

  /// No description provided for @contacts_LocalTabText_selectionOnlyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Only contacts you select are shown, and none is selected yet'**
  String get contacts_LocalTabText_selectionOnlyEmpty;

  /// No description provided for @contacts_DialogsInfoView_title.
  ///
  /// In en, this message translates to:
  /// **'Calls information (BLF):'**
  String get contacts_DialogsInfoView_title;

  /// No description provided for @contacts_ContactTile_inCall.
  ///
  /// In en, this message translates to:
  /// **'In call: {destination}'**
  String contacts_ContactTile_inCall(Object destination);

  /// No description provided for @contacts_ContactScreen_options.
  ///
  /// In en, this message translates to:
  /// **'Options:'**
  String get contacts_ContactScreen_options;

  /// No description provided for @contacts_ContactScreen_presenceViaSip.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to user status via SIP (Presence)'**
  String get contacts_ContactScreen_presenceViaSip;

  /// No description provided for @contacts_ContactScreen_presenceViaSip_tooltip.
  ///
  /// In en, this message translates to:
  /// **'In addition to direct(app to app) data exchange, subscribe via SIP-Presence feature allows gathering presence information from other user agents (desktop phones, standalone softphones, etc.). Recommended to enable only if your contact prefers to use legacy user agents and you want to see their presence status across all devices.'**
  String get contacts_ContactScreen_presenceViaSip_tooltip;

  /// No description provided for @contacts_ContactScreen_dialogsViaSipBlf.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to active calls via SIP (BLF/Dialogs)'**
  String get contacts_ContactScreen_dialogsViaSipBlf;

  /// No description provided for @contacts_ContactScreen_dialogsViaSipBlf_tooltip.
  ///
  /// In en, this message translates to:
  /// **'In addition to direct(app to app) data exchange, subscribe via SIP-Dialogs feature allows gathering call state information from other user agents (desktop phones, standalone softphones, etc.). Recommended to enable only if your contact prefers to use legacy user agents and you want to see their call status across all devices.'**
  String get contacts_ContactScreen_dialogsViaSipBlf_tooltip;

  /// No description provided for @copyToClipboard_floatingSnackBar.
  ///
  /// In en, this message translates to:
  /// **'Text copied'**
  String get copyToClipboard_floatingSnackBar;

  /// No description provided for @copyToClipboard_popupMenuItem.
  ///
  /// In en, this message translates to:
  /// **'Copy to clipboard'**
  String get copyToClipboard_popupMenuItem;

  /// No description provided for @database_Cache_description.
  ///
  /// In en, this message translates to:
  /// **'Locally stored copy of the data fetched from the server: call history, voicemail list, chats and contacts. Clearing removes all local records; every feature downloads its data again on the next sync.'**
  String get database_Cache_description;

  /// No description provided for @database_Cache_title.
  ///
  /// In en, this message translates to:
  /// **'Local database'**
  String get database_Cache_title;

  /// Shown when a user tries to remove the owner from a chat or group. The system does not allow removing the owner.
  ///
  /// In en, this message translates to:
  /// **'Cannot remove owner'**
  String get default_CannotRemoveOwnerMessagingSocketException;

  /// Shown when an action is attempted on a chat member who does not exist in the current chat or group.
  ///
  /// In en, this message translates to:
  /// **'Chat member not found'**
  String get default_ChatMemberNotFoundMessagingSocketException;

  /// Shown when an action is attempted on a chat that does not exist or has been deleted.
  ///
  /// In en, this message translates to:
  /// **'Chat not found'**
  String get default_ChatNotFoundMessagingSocketException;

  /// Shown when an HTTP client error occurs during a network request, such as connection failure, timeout, or unexpected server response.
  ///
  /// In en, this message translates to:
  /// **'A HTTP client issue occurred'**
  String get default_ClientExceptionError;

  /// Label for a section or field displaying detailed error information in error dialogs or screens.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get default_ErrorDetails;

  /// Label or heading for displaying a generic error message in dialogs, alerts, or error screens.
  ///
  /// In en, this message translates to:
  /// **'Error message'**
  String get default_ErrorMessage;

  /// Label for displaying the path associated with an error in error dialogs or screens.
  ///
  /// In en, this message translates to:
  /// **'Error path'**
  String get default_ErrorPath;

  /// Label for displaying the transaction ID associated with an error in error dialogs or screens.
  ///
  /// In en, this message translates to:
  /// **'Transaction ID'**
  String get default_ErrorTransactionId;

  /// Label for displaying a forbidden request error when a messaging socket operation is not permitted due to access restrictions or insufficient permissions.
  ///
  /// In en, this message translates to:
  /// **'Forbidden request'**
  String get default_ForbiddenMessagingSocketException;

  /// Label for displaying an error when a response format issue occurs, such as invalid or unexpected data format in network responses.
  ///
  /// In en, this message translates to:
  /// **'A response format issue occurred'**
  String get default_FormatExceptionError;

  /// Label for displaying an internal server error when a messaging socket operation fails due to a server-side issue.
  ///
  /// In en, this message translates to:
  /// **'Internal server error'**
  String get default_InternalErrorMessagingSocketException;

  /// Label for displaying an error when an invalid chat type is encountered during a messaging socket operation.
  ///
  /// In en, this message translates to:
  /// **'Invalid chat type'**
  String get default_InvalidChatTypeMessagingSocketException;

  /// Label for displaying an error when a messaging socket operation fails while joining a conversation.
  ///
  /// In en, this message translates to:
  /// **'Error occurred while joining the conversation'**
  String get default_JoinCrashedMessagingSocketException;

  /// Label for displaying a generic error when a messaging socket operation fails for an unspecified reason.
  ///
  /// In en, this message translates to:
  /// **'An error occurred while processing the request'**
  String get default_MessagingSocketException;

  /// Label for displaying an error when a server failure occurs during a network request.
  ///
  /// In en, this message translates to:
  /// **'A server failure occurred'**
  String get default_RequestFailureError;

  /// Label for displaying an error when a user attempts to assign authority to themselves in a chat or group, which is not permitted.
  ///
  /// In en, this message translates to:
  /// **'Self authority assignment is forbidden'**
  String get default_SelfAuthorityAssignmentForbiddenMessagingSocketException;

  /// Label for displaying an error when a user attempts to remove themselves from a chat or group, which is not permitted.
  ///
  /// In en, this message translates to:
  /// **'Self removal is forbidden'**
  String get default_SelfRemovalForbiddenMessagingSocketException;

  /// Label for displaying an error when an SMS conversation cannot be found, such as when the requested conversation does not exist or has been deleted.
  ///
  /// In en, this message translates to:
  /// **'SMS conversation not found'**
  String get default_SmsConversationNotFoundMessagingSocketException;

  /// Label for displaying an error when a server timeout occurs during a network request.
  ///
  /// In en, this message translates to:
  /// **'A server timeout occurred'**
  String get default_TimeoutExceptionError;

  /// Label for displaying an error when a messaging socket request times out, indicating that the operation did not complete within the expected time frame.
  ///
  /// In en, this message translates to:
  /// **'The request has timed out'**
  String get default_TimeoutMessagingSocketException;

  /// Label for displaying an error when a secure network protocol (TLS/SSL) issue occurs during a network request.
  ///
  /// In en, this message translates to:
  /// **'A secure network protocol (TLS/SSL) issue occurred'**
  String get default_TlsExceptionError;

  /// Label for displaying an error when a type issue occurs in a response, such as receiving unexpected or mismatched data types during a network request.
  ///
  /// In en, this message translates to:
  /// **'A response issue occurred'**
  String get default_TypeErrorError;

  /// Label for displaying an error when a messaging socket operation fails due to unauthorized access or insufficient permissions.
  ///
  /// In en, this message translates to:
  /// **'Unauthorized request'**
  String get default_UnauthorizedMessagingSocketException;

  /// Displayed to users when a network request fails due to unauthorized access (e.g., missing/invalid credentials, insufficient permissions). Typically shown after login attempts or when accessing restricted features.
  ///
  /// In en, this message translates to:
  /// **'An unauthorized request failure occurred'**
  String get default_UnauthorizedRequestFailureError;

  /// Displayed to users when an unexpected error occurs that does not fit into predefined categories. The placeholder {error} can be used to provide additional context or details about the unknown issue.
  ///
  /// In en, this message translates to:
  /// **'An unknown issue occurred: {error}'**
  String default_UnknownExceptionError(String error);

  /// Shown in messaging screens when a user tries to join a chat but is already a member. Condition: join request for a chat where the user is already present.
  ///
  /// In en, this message translates to:
  /// **'User is already in chat'**
  String get default_UserAlreadyInChatMessagingSocketException;

  /// No description provided for @diagnostic_AppBar_title.
  ///
  /// In en, this message translates to:
  /// **'Diagnostic'**
  String get diagnostic_AppBar_title;

  /// No description provided for @diagnostic_battery_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get diagnostic_battery_groupTitle;

  /// No description provided for @diagnostic_batteryMode_optimized_description.
  ///
  /// In en, this message translates to:
  /// **'The app\'s background activity is managed by the system to save the battery. It may not work correctly with incoming calls triggered by push notifications.'**
  String get diagnostic_batteryMode_optimized_description;

  /// No description provided for @diagnostic_batteryMode_optimized_title.
  ///
  /// In en, this message translates to:
  /// **'Optimized'**
  String get diagnostic_batteryMode_optimized_title;

  /// No description provided for @diagnostic_batteryMode_restricted_description.
  ///
  /// In en, this message translates to:
  /// **'The app\'s background activity is heavily restricted to conserve the battery. Incoming calls may be missed.'**
  String get diagnostic_batteryMode_restricted_description;

  /// No description provided for @diagnostic_batteryMode_restricted_title.
  ///
  /// In en, this message translates to:
  /// **'Restricted'**
  String get diagnostic_batteryMode_restricted_title;

  /// Shown in the Diagnostics > Battery section when the app cannot determine the current battery mode. Condition: system does not provide battery mode info, which may lead to unpredictable app behavior.
  ///
  /// In en, this message translates to:
  /// **'The battery mode status is unknown. The app might have unpredictable behavior.'**
  String get diagnostic_batteryMode_unknown_description;

  /// No description provided for @diagnostic_batteryMode_unknown_title.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get diagnostic_batteryMode_unknown_title;

  /// No description provided for @diagnostic_batteryMode_unrestricted_description.
  ///
  /// In en, this message translates to:
  /// **'The app has full access to run in the background without restrictions.'**
  String get diagnostic_batteryMode_unrestricted_description;

  /// No description provided for @diagnostic_batteryMode_unrestricted_title.
  ///
  /// In en, this message translates to:
  /// **'Unrestricted'**
  String get diagnostic_batteryMode_unrestricted_title;

  /// No description provided for @diagnostic_battery_navigate_section.
  ///
  /// In en, this message translates to:
  /// **'Navigate to the Battery section'**
  String get diagnostic_battery_navigate_section;

  /// No description provided for @diagnostic_battery_tile_title.
  ///
  /// In en, this message translates to:
  /// **'Battery mode'**
  String get diagnostic_battery_tile_title;

  /// No description provided for @diagnostic_callingMode_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Calling mode'**
  String get diagnostic_callingMode_groupTitle;

  /// No description provided for @diagnostic_callingMode_tile_title.
  ///
  /// In en, this message translates to:
  /// **'Calling mode'**
  String get diagnostic_callingMode_tile_title;

  /// No description provided for @diagnostic_callingMode_standalone_title.
  ///
  /// In en, this message translates to:
  /// **'Limited call mode'**
  String get diagnostic_callingMode_standalone_title;

  /// No description provided for @diagnostic_callingMode_standalone_caption.
  ///
  /// In en, this message translates to:
  /// **'Standalone - ringing and headset selection may be limited'**
  String get diagnostic_callingMode_standalone_caption;

  /// No description provided for @diagnostic_callingMode_standalone_description.
  ///
  /// In en, this message translates to:
  /// **'This device does not support the system call framework (Telecom), so incoming calls use a limited background service. Calls may be delayed or missed when the system restricts background apps. Bluetooth and wired headset selection is not available in this mode.'**
  String get diagnostic_callingMode_standalone_description;

  /// No description provided for @diagnostic_fullScreenIntent_tile_title.
  ///
  /// In en, this message translates to:
  /// **'Full-screen calls'**
  String get diagnostic_fullScreenIntent_tile_title;

  /// No description provided for @diagnostic_fullScreenIntent_navigate_section.
  ///
  /// In en, this message translates to:
  /// **'Navigate to the Full-screen notifications section'**
  String get diagnostic_fullScreenIntent_navigate_section;

  /// No description provided for @diagnostic_fullScreenIntent_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock screen calls'**
  String get diagnostic_fullScreenIntent_groupTitle;

  /// No description provided for @diagnostic_fullScreenIntent_caption.
  ///
  /// In en, this message translates to:
  /// **'Calls arrive as a notification, not full screen'**
  String get diagnostic_fullScreenIntent_caption;

  /// No description provided for @diagnostic_fullScreenIntent_description.
  ///
  /// In en, this message translates to:
  /// **'Lets an incoming call open full screen over the lock screen and be answered right there. Without it the call arrives as a notification, and answering from a locked screen protected by a PIN, pattern or fingerprint asks to unlock the phone first.'**
  String get diagnostic_fullScreenIntent_description;

  /// No description provided for @diagnostic_permission_camera_description.
  ///
  /// In en, this message translates to:
  /// **'This app requires permission to access the camera to make video calls.'**
  String get diagnostic_permission_camera_description;

  /// No description provided for @diagnostic_permission_camera_title.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get diagnostic_permission_camera_title;

  /// No description provided for @diagnostic_permission_contacts_description.
  ///
  /// In en, this message translates to:
  /// **'Contacts you share are shown in the app, so you can call them and see who is calling. Sharing a selection of contacts is enough.'**
  String get diagnostic_permission_contacts_description;

  /// No description provided for @diagnostic_permission_contacts_title.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get diagnostic_permission_contacts_title;

  /// On a watch, the edge button of a diagnostic check that opens the watch's settings for the app (the phone's Manage Permission, shortened to fit the edge).
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get diagnostic_Watch_openSettings;

  /// On a watch, the edge button of a denied permission that asks the system for it (the phone's Request Permission, shortened to fit the edge).
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get diagnostic_Watch_allow;

  /// On a watch, the edge button of the network check's page: runs the check again.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get diagnostic_Watch_runAgain;

  /// No description provided for @diagnosticPermissionDetails_button_managePermission.
  ///
  /// In en, this message translates to:
  /// **'Manage Permission'**
  String get diagnosticPermissionDetails_button_managePermission;

  /// No description provided for @diagnosticPermissionDetails_button_requestPermission.
  ///
  /// In en, this message translates to:
  /// **'Request Permission'**
  String get diagnosticPermissionDetails_button_requestPermission;

  /// No description provided for @diagnosticPermissionDetails_title_statusPermission.
  ///
  /// In en, this message translates to:
  /// **'Status permission'**
  String get diagnosticPermissionDetails_title_statusPermission;

  /// No description provided for @diagnostic_permission_microphone_description.
  ///
  /// In en, this message translates to:
  /// **'This app requires permission to access the microphone to make audio calls.'**
  String get diagnostic_permission_microphone_description;

  /// No description provided for @diagnostic_permission_microphone_title.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get diagnostic_permission_microphone_title;

  /// No description provided for @diagnostic_permission_notification_description.
  ///
  /// In en, this message translates to:
  /// **'Enables the app to trigger incoming call.'**
  String get diagnostic_permission_notification_description;

  /// No description provided for @diagnostic_permission_notification_title.
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get diagnostic_permission_notification_title;

  /// No description provided for @diagnostic_permissionStatus_denied.
  ///
  /// In en, this message translates to:
  /// **'Access Denied'**
  String get diagnostic_permissionStatus_denied;

  /// No description provided for @diagnostic_permissionStatus_granted.
  ///
  /// In en, this message translates to:
  /// **'Access Granted'**
  String get diagnostic_permissionStatus_granted;

  /// No description provided for @diagnostic_permissionStatus_limited.
  ///
  /// In en, this message translates to:
  /// **'Limited Access'**
  String get diagnostic_permissionStatus_limited;

  /// No description provided for @diagnostic_permissionStatus_permanentlyDenied.
  ///
  /// In en, this message translates to:
  /// **'Access Permanently Denied'**
  String get diagnostic_permissionStatus_permanentlyDenied;

  /// No description provided for @diagnostic_permissionStatus_provisional.
  ///
  /// In en, this message translates to:
  /// **'Provisional Access'**
  String get diagnostic_permissionStatus_provisional;

  /// No description provided for @diagnostic_permissionStatus_restricted.
  ///
  /// In en, this message translates to:
  /// **'Restricted Access'**
  String get diagnostic_permissionStatus_restricted;

  /// No description provided for @diagnostic_specialPermissionStatus_denied.
  ///
  /// In en, this message translates to:
  /// **'Access Denied'**
  String get diagnostic_specialPermissionStatus_denied;

  /// No description provided for @diagnostic_specialPermissionStatus_granted.
  ///
  /// In en, this message translates to:
  /// **'Access Granted'**
  String get diagnostic_specialPermissionStatus_granted;

  /// No description provided for @diagnostic_specialPermissionStatus_unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get diagnostic_specialPermissionStatus_unknown;

  /// No description provided for @diagnostic_xiaomi_backgroundActivityStart_description.
  ///
  /// In en, this message translates to:
  /// **'MIUI/HyperOS restricts showing the incoming-call screen while the app runs in the background unless the \"Display pop-up windows while running in background\" permission is granted for this app.'**
  String get diagnostic_xiaomi_backgroundActivityStart_description;

  /// No description provided for @diagnostic_xiaomi_backgroundActivityStart_tile_title.
  ///
  /// In en, this message translates to:
  /// **'Display pop-up windows while running in background'**
  String get diagnostic_xiaomi_backgroundActivityStart_tile_title;

  /// No description provided for @diagnostic_xiaomi_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Xiaomi permissions'**
  String get diagnostic_xiaomi_groupTitle;

  /// No description provided for @diagnostic_xiaomi_navigate_section.
  ///
  /// In en, this message translates to:
  /// **'Navigate to the lock screen permissions section'**
  String get diagnostic_xiaomi_navigate_section;

  /// No description provided for @diagnostic_xiaomi_showWhenLocked_description.
  ///
  /// In en, this message translates to:
  /// **'MIUI/HyperOS restricts showing the incoming-call screen over the lock screen unless the \"Show on Lock screen\" permission is granted for this app.'**
  String get diagnostic_xiaomi_showWhenLocked_description;

  /// No description provided for @diagnostic_xiaomi_showWhenLocked_tile_title.
  ///
  /// In en, this message translates to:
  /// **'Show on lock screen'**
  String get diagnostic_xiaomi_showWhenLocked_tile_title;

  /// No description provided for @diagnosticPushDetails_configuration_title.
  ///
  /// In en, this message translates to:
  /// **'Push Notification service configuration'**
  String get diagnosticPushDetails_configuration_title;

  /// No description provided for @diagnosticPushDetails_errorMessage_intro.
  ///
  /// In en, this message translates to:
  /// **'Some steps to try:\n'**
  String get diagnosticPushDetails_errorMessage_intro;

  /// No description provided for @diagnosticPushDetails_errorMessage_step1.
  ///
  /// In en, this message translates to:
  /// **'1. Ensure your phone is connected to the internet.\n'**
  String get diagnosticPushDetails_errorMessage_step1;

  /// No description provided for @diagnosticPushDetails_errorMessage_step2.
  ///
  /// In en, this message translates to:
  /// **'2. If connected, check that your phone can access Google services by visiting a website.\n'**
  String get diagnosticPushDetails_errorMessage_step2;

  /// No description provided for @diagnosticPushDetails_errorMessage_step3.
  ///
  /// In en, this message translates to:
  /// **'3. Wait a few minutes and try again – Firebase messaging servers may be temporarily down.\n'**
  String get diagnosticPushDetails_errorMessage_step3;

  /// No description provided for @diagnosticPushDetails_errorMessage_step4.
  ///
  /// In en, this message translates to:
  /// **'4. Restart Google Play services to ensure they are functioning correctly.\n'**
  String get diagnosticPushDetails_errorMessage_step4;

  /// No description provided for @diagnosticPushDetails_errorMessage_step5.
  ///
  /// In en, this message translates to:
  /// **'5. Verify that Google Play services are installed on your device.\n'**
  String get diagnosticPushDetails_errorMessage_step5;

  /// No description provided for @diagnosticPushDetails_successMessage.
  ///
  /// In en, this message translates to:
  /// **'The notification service is successfully configured and ready for use to receive messages and handle incoming calls.'**
  String get diagnosticPushDetails_successMessage;

  /// No description provided for @diagnostic_pushTokenStatusType_progress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get diagnostic_pushTokenStatusType_progress;

  /// No description provided for @diagnostic_pushTokenStatusType_success.
  ///
  /// In en, this message translates to:
  /// **'Service successfully configured'**
  String get diagnostic_pushTokenStatusType_success;

  /// Title for the expandable section where users can add manual comments.
  ///
  /// In en, this message translates to:
  /// **'Add a note (Optional)'**
  String get diagnosticReportDialogAddNoteExpansionTileTitle;

  /// Label for the button that closes the dialog without action.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get diagnosticReportDialogCancelButtonLabel;

  /// Placeholder hint text displayed inside the comment text field.
  ///
  /// In en, this message translates to:
  /// **'Describe what happened...'**
  String get diagnosticReportDialogCommentTextFieldHintText;

  /// The main body text explaining what the diagnostic report is for.
  ///
  /// In en, this message translates to:
  /// **'This report contains technical details to help us identify connection issues.'**
  String get diagnosticReportDialogContent;

  /// Subtitle text under the system logs switch indicating permission requirements.
  ///
  /// In en, this message translates to:
  /// **'Requires extra permissions.'**
  String get diagnosticReportDialogIncludeSystemLogsSwitchTileSubtitle;

  /// The label for the switch toggle that allows the user to attach system logs.
  ///
  /// In en, this message translates to:
  /// **'Include System Logs'**
  String get diagnosticReportDialogIncludeSystemLogsSwitchTileTitle;

  /// Label for the button that submits the diagnostic report.
  ///
  /// In en, this message translates to:
  /// **'Send Report'**
  String get diagnosticReportDialogSendReportButtonLabel;

  /// The title shown at the top of the diagnostic report dialog.
  ///
  /// In en, this message translates to:
  /// **'Send Diagnostic Report'**
  String get diagnosticReportDialogTitle;

  /// No description provided for @diagnosticScreen_contacts_agreement_description.
  ///
  /// In en, this message translates to:
  /// **'Allow the app to access my contacts to enhance my user experience.'**
  String get diagnosticScreen_contacts_agreement_description;

  /// No description provided for @diagnosticScreen_contacts_agreement_group_title.
  ///
  /// In en, this message translates to:
  /// **'Agreement'**
  String get diagnosticScreen_contacts_agreement_group_title;

  /// No description provided for @diagnosticScreen_contacts_agreement_title.
  ///
  /// In en, this message translates to:
  /// **'Contacts Agreement'**
  String get diagnosticScreen_contacts_agreement_title;

  /// No description provided for @diagnosticScreen_permissionsGroup_title.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get diagnosticScreen_permissionsGroup_title;

  /// No description provided for @diagnosticScreen_pushNotificationService_title.
  ///
  /// In en, this message translates to:
  /// **'Push notification service'**
  String get diagnosticScreen_pushNotificationService_title;

  /// No description provided for @diagnostic_network_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get diagnostic_network_groupTitle;

  /// No description provided for @diagnosticNetworkTest_status_offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get diagnosticNetworkTest_status_offline;

  /// No description provided for @diagnosticNetworkTest_status_reachable.
  ///
  /// In en, this message translates to:
  /// **'Reachable'**
  String get diagnosticNetworkTest_status_reachable;

  /// No description provided for @diagnosticNetworkTest_status_restricted.
  ///
  /// In en, this message translates to:
  /// **'Restricted'**
  String get diagnosticNetworkTest_status_restricted;

  /// No description provided for @diagnosticNetworkTest_status_checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get diagnosticNetworkTest_status_checking;

  /// No description provided for @diagnosticNetworkTest_status_unreachable.
  ///
  /// In en, this message translates to:
  /// **'Unreachable'**
  String get diagnosticNetworkTest_status_unreachable;

  /// No description provided for @diagnosticNetworkTestItem_subtitle_noNetwork.
  ///
  /// In en, this message translates to:
  /// **'No network connection'**
  String get diagnosticNetworkTestItem_subtitle_noNetwork;

  /// No description provided for @diagnosticNetworkTestItem_subtitle_publicIps.
  ///
  /// In en, this message translates to:
  /// **'Public: {ips}'**
  String diagnosticNetworkTestItem_subtitle_publicIps(String ips);

  /// No description provided for @diagnosticNetworkTestItem_subtitle_stunBlocked.
  ///
  /// In en, this message translates to:
  /// **'STUN blocked · relay available'**
  String get diagnosticNetworkTestItem_subtitle_stunBlocked;

  /// No description provided for @diagnosticNetworkTestItem_subtitle_stunUnreachable.
  ///
  /// In en, this message translates to:
  /// **'STUN unreachable · local only'**
  String get diagnosticNetworkTestItem_subtitle_stunUnreachable;

  /// No description provided for @diagnosticNetworkTestItem_subtitle_noCandidates.
  ///
  /// In en, this message translates to:
  /// **'No ICE candidates gathered'**
  String get diagnosticNetworkTestItem_subtitle_noCandidates;

  /// No description provided for @diagnosticNetworkTestItem_network_wifi.
  ///
  /// In en, this message translates to:
  /// **'WiFi'**
  String get diagnosticNetworkTestItem_network_wifi;

  /// No description provided for @diagnosticNetworkTestItem_network_mobile.
  ///
  /// In en, this message translates to:
  /// **'Mobile'**
  String get diagnosticNetworkTestItem_network_mobile;

  /// No description provided for @diagnosticNetworkTestItem_network_ethernet.
  ///
  /// In en, this message translates to:
  /// **'Ethernet'**
  String get diagnosticNetworkTestItem_network_ethernet;

  /// No description provided for @diagnosticNetworkTestItem_network_vpn.
  ///
  /// In en, this message translates to:
  /// **'VPN'**
  String get diagnosticNetworkTestItem_network_vpn;

  /// No description provided for @diagnosticNetworkTestDetails_title.
  ///
  /// In en, this message translates to:
  /// **'Network reachability'**
  String get diagnosticNetworkTestDetails_title;

  /// No description provided for @diagnosticNetworkTestDetails_description.
  ///
  /// In en, this message translates to:
  /// **'Checks if your device can make and receive calls over the internet by probing network connectivity.\nServer-reflexive (srflx) candidates confirm a public IP is reachable via STUN. Relay candidates mean direct access is blocked and a TURN server is required. Host-only means STUN is unreachable and only local connections are possible.'**
  String get diagnosticNetworkTestDetails_description;

  /// No description provided for @diagnosticNetworkTestDetails_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get diagnosticNetworkTestDetails_status;

  /// No description provided for @diagnosticNetworkTestDetails_candidates.
  ///
  /// In en, this message translates to:
  /// **'Candidates'**
  String get diagnosticNetworkTestDetails_candidates;

  /// No description provided for @diagnosticNetworkTestDetails_noNetwork.
  ///
  /// In en, this message translates to:
  /// **'No network connection'**
  String get diagnosticNetworkTestDetails_noNetwork;

  /// No description provided for @diagnosticNetworkTestDetails_noCandidates.
  ///
  /// In en, this message translates to:
  /// **'No ICE candidates gathered'**
  String get diagnosticNetworkTestDetails_noCandidates;

  /// No description provided for @favorites_BodyCenter_empty.
  ///
  /// In en, this message translates to:
  /// **'Currently, you have no favorite numbers.\nAdd favorites from Contacts using the star icon'**
  String get favorites_BodyCenter_empty;

  /// No description provided for @favorites_DeleteConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete the current favorite number?'**
  String get favorites_DeleteConfirmDialog_content;

  /// No description provided for @favorites_DeleteConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Confirm deleting'**
  String get favorites_DeleteConfirmDialog_title;

  /// Accessibility name of the same button once rearranging is under way.
  ///
  /// In en, this message translates to:
  /// **'Finish reordering'**
  String get favorites_SemanticsLabel_reorderDone;

  /// Accessibility name of the button that starts rearranging the favorites.
  ///
  /// In en, this message translates to:
  /// **'Reorder favorites'**
  String get favorites_SemanticsLabel_reorder;

  /// No description provided for @favorites_SnackBar_deleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String favorites_SnackBar_deleted(String name);

  /// On a watch, the one line of an empty favorites list.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get favorites_Watch_empty;

  /// On a watch, the short hint under the empty favorites line: how a favorite is added.
  ///
  /// In en, this message translates to:
  /// **'Star a contact to add it'**
  String get favorites_Watch_emptyHint;

  /// On a watch, the line in place of the favorites a search found none of.
  ///
  /// In en, this message translates to:
  /// **'No favorites found'**
  String get favorites_Watch_notFound;

  /// On a watch, what a long press on a favorite does, read by a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get favorites_Watch_remove;

  /// On a watch, the question asked before a favorite is removed.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites?'**
  String get favorites_Watch_removeQuestion;

  /// Formats phone number based on presence of main number and extension, covering four scenarios: both, main only, extension only, and neither.
  ///
  /// In en, this message translates to:
  /// **'{style, select, full{{main} (ext: {ext})} simple{{main}} only_ext{ext: {ext}} empty{No phone number} other{{main}}}'**
  String formatPhone(String style, String main, String ext);

  /// No description provided for @locale_default.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get locale_default;

  /// No description provided for @locale_en.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get locale_en;

  /// No description provided for @locale_it.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get locale_it;

  /// No description provided for @locale_uk.
  ///
  /// In en, this message translates to:
  /// **'Ukrainian'**
  String get locale_uk;

  /// No description provided for @locale_th.
  ///
  /// In en, this message translates to:
  /// **'Thai'**
  String get locale_th;

  /// No description provided for @locale_fr.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get locale_fr;

  /// No description provided for @locale_pt.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get locale_pt;

  /// No description provided for @login_Button_coreUrlAssignProceed.
  ///
  /// In en, this message translates to:
  /// **'Proceed'**
  String get login_Button_coreUrlAssignProceed;

  /// No description provided for @login_Button_otpSigninRequestProceed.
  ///
  /// In en, this message translates to:
  /// **'Proceed'**
  String get login_Button_otpSigninRequestProceed;

  /// No description provided for @login_Button_otpSigninVerifyProceed.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get login_Button_otpSigninVerifyProceed;

  /// No description provided for @login_Button_otpSigninVerifyRepeat.
  ///
  /// In en, this message translates to:
  /// **'Resend the code'**
  String get login_Button_otpSigninVerifyRepeat;

  /// No description provided for @login_Button_otpSigninVerifyRepeatInterval.
  ///
  /// In en, this message translates to:
  /// **'Resend the code ({seconds} s)'**
  String login_Button_otpSigninVerifyRepeatInterval(int seconds);

  /// No description provided for @login_Button_passwordSigninProceed.
  ///
  /// In en, this message translates to:
  /// **'Proceed'**
  String get login_Button_passwordSigninProceed;

  /// No description provided for @login_Button_signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get login_Button_signIn;

  /// No description provided for @login_Button_signupRequestProceed.
  ///
  /// In en, this message translates to:
  /// **'Proceed'**
  String get login_Button_signupRequestProceed;

  /// Button that allows the user to sign up or sign in to a demo environment. Note: for non-demo installations, use the 'loginType_signup' key instead.
  ///
  /// In en, this message translates to:
  /// **'Sign up / sign in'**
  String get login_Button_signUpToDemoInstance;

  /// No description provided for @login_Button_signupVerifyProceed.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get login_Button_signupVerifyProceed;

  /// No description provided for @login_Button_signupVerifyRepeat.
  ///
  /// In en, this message translates to:
  /// **'Resend the code'**
  String get login_Button_signupVerifyRepeat;

  /// No description provided for @login_Button_signupVerifyRepeatInterval.
  ///
  /// In en, this message translates to:
  /// **'Resend the code ({seconds} s)'**
  String login_Button_signupVerifyRepeatInterval(int seconds);

  /// No description provided for @login_ButtonTooltip_signInToYourInstance.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your Cloud Backend'**
  String get login_ButtonTooltip_signInToYourInstance;

  /// The custom-core sign-in where only one short line fits (a watch face). The product name, kept in English like the full phrase.
  ///
  /// In en, this message translates to:
  /// **'Cloud Backend'**
  String get login_Button_customCoreShort;

  /// Shown during login when the app detects that the backend instance version is incompatible. Context: user tries to sign in. Condition: provided backend version does not match the supported version range (actual: {actual}, supported: {supportedConstraint}).
  ///
  /// In en, this message translates to:
  /// **'An incompatible instance version provided, please contact the administrator of your system (actual: {actual}, supported: {supportedConstraint})'**
  String login_CoreVersionUnsupportedExceptionError(String actual, String supportedConstraint);

  /// Shown during login when the backend declares a minimum supported app version that is newer than this build. Context: user tries to sign in. Condition: app version is older than min_supported_app_version (current: {actual}, minimum required: {minSupported}).
  ///
  /// In en, this message translates to:
  /// **'Your app version is no longer supported, please update the application to continue (current: {actual}, minimum required: {minSupported})'**
  String login_AppVersionUnsupportedExceptionError(String actual, String minSupported);

  /// Shown during sign-in when the server refuses the account because it lacks the add-on the installation requires for this app. Condition: the session request is rejected with HTTP 403 and the error code addon_required.
  ///
  /// In en, this message translates to:
  /// **'Your account does not include access to this app. Contact your service provider'**
  String get login_RequestFailureAddonRequiredError;

  /// Shown during OTP sign-in when the requested account has no configured delivery channel to receive the one-time verification code and the advertised sign-in identifiers do not allow a more specific wording. Condition: the server rejects the OTP request because no delivery channel is set up for the account.
  ///
  /// In en, this message translates to:
  /// **'This account has no contact method configured to receive the verification code'**
  String get login_RequestFailureDeliveryChannelUnspecifiedError;

  /// Shown during OTP sign-in on deployments where users sign in with a phone number, when the matched account has no configured delivery channel to receive the one-time verification code. Condition: the server rejects the OTP request because no delivery channel is set up for the account.
  ///
  /// In en, this message translates to:
  /// **'The account with this phone number has no contact method configured to receive the verification code'**
  String get login_RequestFailureDeliveryChannelUnspecifiedPhoneError;

  /// Shown during OTP sign-in on deployments where users sign in with an email address, when the matched account has no configured delivery channel to receive the one-time verification code. Condition: the server rejects the OTP request because no delivery channel is set up for the account.
  ///
  /// In en, this message translates to:
  /// **'The account with this email address has no contact method configured to receive the verification code'**
  String get login_RequestFailureDeliveryChannelUnspecifiedEmailError;

  /// Shown when a sign-in is refused because the device limit is reached and this account has no device of its own to sign out. Condition: the backend returns device_limit_reached without a pending_login_token.
  ///
  /// In en, this message translates to:
  /// **'Device limit reached. Contact your administrator.'**
  String get login_RequestFailureDeviceLimitReachedError;

  /// Shown on the device limit screen when a device was signed out and the account is still over its limit. Condition: the backend returns device_limit_reached in response to POST /session/complete.
  ///
  /// In en, this message translates to:
  /// **'The device limit is still reached. Sign out another device.'**
  String get login_RequestFailureDeviceLimitStillReachedError;

  /// Shown when a sign-in on a new device is refused because the account has started using too many new devices within the period. Condition: the backend returns device_switch_limit_reached.
  ///
  /// In en, this message translates to:
  /// **'Device switch limit reached. Contact your administrator.'**
  String get login_RequestFailureDeviceSwitchLimitReachedError;

  /// Shown when the sign-in left waiting on the device limit screen can no longer be finished. Condition: the backend returns pending_login_not_found in response to POST /session/complete.
  ///
  /// In en, this message translates to:
  /// **'The sign-in was not finished in time. Sign in again.'**
  String get login_RequestFailurePendingLoginNotFoundError;

  /// Shown on the device limit screen when the device picked to be signed out is not signed in any more. Condition: the backend returns session_not_found in response to POST /session/complete.
  ///
  /// In en, this message translates to:
  /// **'That device is already signed out. Choose another one.'**
  String get login_RequestFailurePendingLoginSessionNotFoundError;

  /// Shown during login or signup when the user tries to request a verification code but has not entered an email address. Condition: email field is empty.
  ///
  /// In en, this message translates to:
  /// **'Cannot send the verification code'**
  String get login_RequestFailureEmptyEmailError;

  /// Shown during login or signup when the user provides an identifier (such as email or phone number) that is invalid or does not exist in the system. Condition: identifier is not recognized or fails validation.
  ///
  /// In en, this message translates to:
  /// **'The identifier is invalid or does not exist'**
  String get login_RequestFailureIdentifierIsNotValid;

  /// Shown during login or signup when the user enters an incorrect one-time password (OTP) verification code. Condition: the provided OTP does not match the expected value.
  ///
  /// In en, this message translates to:
  /// **'Incorrect verification code'**
  String get login_RequestFailureIncorrectOtpCodeError;

  /// Shown during login or signup when the user tries to verify an OTP code that has already been successfully verified. Condition: the OTP verification process was already completed for this code.
  ///
  /// In en, this message translates to:
  /// **'Verification already verified'**
  String get login_RequestFailureOtpAlreadyVerifiedError;

  /// Shown during login or signup when the user tries to verify an OTP code that has expired. Condition: the OTP verification code is no longer valid due to time expiration.
  ///
  /// In en, this message translates to:
  /// **'Verification expired'**
  String get login_RequestFailureOtpExpiredError;

  /// Shown during login or signup when the user tries to verify an OTP code that cannot be found. Condition: the provided OTP does not exist or is not recognized by the system.
  ///
  /// In en, this message translates to:
  /// **'Verification not found'**
  String get login_RequestFailureOtpNotFoundError;

  /// Shown during login or signup when the user has exceeded the maximum number of allowed OTP verification attempts. Condition: too many incorrect OTP entries, further attempts are blocked for security reasons.
  ///
  /// In en, this message translates to:
  /// **'Verification attempts exceeded'**
  String get login_RequestFailureOtpVerificationAttemptsExceededError;

  /// Shown during login or signup when the provided data cannot be processed by the server. Condition: input parameters are invalid, incomplete, or do not meet the required format for the operation.
  ///
  /// In en, this message translates to:
  /// **'Provided data can\'t be processed'**
  String get login_RequestFailureParametersApplyIssueError;

  /// Shown during login or signup when the user provides a phone number that cannot be found in the system. Condition: the entered phone number does not exist or is not recognized by the backend.
  ///
  /// In en, this message translates to:
  /// **'Phone number not found'**
  String get login_RequestFailurePhoneNotFoundError;

  /// Shown on the sign-in screen after a verification code was requested by email. Condition: several accounts share the entered email, so no code was sent and the user has to sign in with the account ID (phone number).
  ///
  /// In en, this message translates to:
  /// **'Several accounts use this email. Sign in with your account ID (phone number) instead.'**
  String get login_RequestFailureAmbiguousUserRefError;

  /// Shown during password login when the provided username or password is incorrect. Condition: the backend returns incorrect_credentials in response to POST /session.
  ///
  /// In en, this message translates to:
  /// **'Incorrect username or password'**
  String get login_RequestFailureIncorrectCredentialsError;

  /// Shown during password login when the provided user reference does not exist. Condition: the backend returns user_not_found in response to POST /session.
  ///
  /// In en, this message translates to:
  /// **'User not found'**
  String get login_RequestFailureUserNotFoundError;

  /// Shown during login or signup when the app's bundle identifier is not configured or supported by the Cloud Backend. Condition: the backend does not recognize the app, typically due to missing or incorrect bundle ID setup.
  ///
  /// In en, this message translates to:
  /// **'The app is not supported by your Cloud Backend'**
  String get login_RequestFailureUnconfiguredBundleIdError;

  /// Accessibility name of the button that hides the typed password again.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get login_SemanticsLabel_hidePassword;

  /// Accessibility name of the button that reveals the typed password.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get login_SemanticsLabel_showPassword;

  /// Shown during login or signup when the Cloud Backend does not support any login types compatible with the app. Condition: the backend instance is missing required configuration for supported authentication methods.
  ///
  /// In en, this message translates to:
  /// **'The current Cloud Backend does not support any login types compatible with this app'**
  String get login_SupportedLoginTypeMissedExceptionError;

  /// No description provided for @login_Text_coreUrlAssignPostDescription.
  ///
  /// In en, this message translates to:
  /// **'If you do not yet have your own Cloud Backend - contact sales team {email}.'**
  String login_Text_coreUrlAssignPostDescription(Object email);

  /// No description provided for @login_Text_coreUrlAssignPreDescription.
  ///
  /// In en, this message translates to:
  /// **'In order to make calls via your own VoIP system please enter the URL of your Cloud Backend (as it was provided to you by your account manager) below.'**
  String get login_Text_coreUrlAssignPreDescription;

  /// No description provided for @login_TextFieldLabelText_coreUrlAssign.
  ///
  /// In en, this message translates to:
  /// **'Enter your Cloud Backend URL'**
  String get login_TextFieldLabelText_coreUrlAssign;

  /// The label of the core URL field where only a short word fits (a watch face); the full prompt is shown above the field there.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get login_TextFieldLabelText_coreUrlAssignShort;

  /// No description provided for @login_TextFieldLabelText_otpSigninCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get login_TextFieldLabelText_otpSigninCode;

  /// No description provided for @login_TextFieldLabelText_otpSigninUserRef.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number or email'**
  String get login_TextFieldLabelText_otpSigninUserRef;

  /// No description provided for @login_TextFieldLabelText_otpSigninUserRefPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number'**
  String get login_TextFieldLabelText_otpSigninUserRefPhone;

  /// No description provided for @login_TextFieldLabelText_otpSigninUserRefEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get login_TextFieldLabelText_otpSigninUserRefEmail;

  /// No description provided for @login_TextFieldLabelText_passwordSigninPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get login_TextFieldLabelText_passwordSigninPassword;

  /// No description provided for @login_TextFieldLabelText_passwordSigninUserRef.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number or email'**
  String get login_TextFieldLabelText_passwordSigninUserRef;

  /// No description provided for @login_TextFieldLabelText_signupCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get login_TextFieldLabelText_signupCode;

  /// No description provided for @login_TextFieldLabelText_signupEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get login_TextFieldLabelText_signupEmail;

  /// Explains the list on the device limit screen, shown instead of signing in when the account is on as many devices as it is allowed.
  ///
  /// In en, this message translates to:
  /// **'This account is signed in on as many devices as it is allowed. Sign out one of them to continue on this device.'**
  String get login_Text_deviceLimitDescription;

  /// Title of the device limit screen, shown instead of signing in when the account is on as many devices as it is allowed.
  ///
  /// In en, this message translates to:
  /// **'Device limit reached'**
  String get login_Text_deviceLimitTitle;

  /// No description provided for @login_Text_otpSigninRequestPostDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_otpSigninRequestPostDescription;

  /// No description provided for @login_Text_otpSigninRequestPreDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_otpSigninRequestPreDescription;

  /// No description provided for @login_Text_otpSigninVerifyPostDescriptionFromEmail.
  ///
  /// In en, this message translates to:
  /// **'If you do not see an email with the verification code from {email} in your inbox, please check your spam folder.'**
  String login_Text_otpSigninVerifyPostDescriptionFromEmail(String email);

  /// No description provided for @login_Text_otpSigninVerifyPostDescriptionGeneral.
  ///
  /// In en, this message translates to:
  /// **'If you do not see an email with the verification code in your inbox, please check your spam folder.'**
  String get login_Text_otpSigninVerifyPostDescriptionGeneral;

  /// Shown above the code field of OTP sign-in when the code was sent by SMS. The SMS goes to the mobile number kept in the account, which need not be the number the user typed.
  ///
  /// In en, this message translates to:
  /// **'A one-time verification code was sent by SMS to the mobile phone number linked to your account.'**
  String get login_Text_otpSigninVerifyPreDescriptionSms;

  /// No description provided for @login_Text_otpSigninVerifyPreDescriptionUserRef.
  ///
  /// In en, this message translates to:
  /// **'A one-time verification code was sent to the email assigned to provided phone number or email.'**
  String login_Text_otpSigninVerifyPreDescriptionUserRef(String userRef);

  /// No description provided for @login_Text_passwordSigninPostDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_passwordSigninPostDescription;

  /// No description provided for @login_Text_passwordSigninPreDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_passwordSigninPreDescription;

  /// No description provided for @login_Text_signupRequestPostDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_signupRequestPostDescription;

  /// No description provided for @login_Text_signupRequestPostDescriptionDemo.
  ///
  /// In en, this message translates to:
  /// **'If you do not have an account yet, it will be automatically created for you'**
  String get login_Text_signupRequestPostDescriptionDemo;

  /// No description provided for @login_Text_signupRequestPreDescription.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_signupRequestPreDescription;

  /// No description provided for @login_Text_signupRequestPreDescriptionDemo.
  ///
  /// In en, this message translates to:
  /// **''**
  String get login_Text_signupRequestPreDescriptionDemo;

  /// No description provided for @login_Text_signupVerifyPostDescriptionFromEmail.
  ///
  /// In en, this message translates to:
  /// **'If you do not see an email with the verification code from {email} in your inbox, please check your spam folder.'**
  String login_Text_signupVerifyPostDescriptionFromEmail(String email);

  /// No description provided for @login_Text_signupVerifyPostDescriptionGeneral.
  ///
  /// In en, this message translates to:
  /// **'If you do not see an email with the verification code in your inbox, please check your spam folder.'**
  String get login_Text_signupVerifyPostDescriptionGeneral;

  /// No description provided for @login_Text_signupVerifyPreDescriptionEmail.
  ///
  /// In en, this message translates to:
  /// **'A one-time verification code was sent to {email}.'**
  String login_Text_signupVerifyPreDescriptionEmail(String email);

  /// No description provided for @login_Text_qrSigninScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code to log in.'**
  String get login_Text_qrSigninScanHint;

  /// No description provided for @login_Text_qrSigninVerifyingTitle.
  ///
  /// In en, this message translates to:
  /// **'Signing you in...'**
  String get login_Text_qrSigninVerifyingTitle;

  /// No description provided for @login_Text_qrSigninVerifyingDescription.
  ///
  /// In en, this message translates to:
  /// **'QR code scanned. Verifying with the server.'**
  String get login_Text_qrSigninVerifyingDescription;

  /// No description provided for @login_Text_qrSigninCameraPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off'**
  String get login_Text_qrSigninCameraPermissionTitle;

  /// No description provided for @login_Text_qrSigninCameraPermissionDescription.
  ///
  /// In en, this message translates to:
  /// **'Camera access is needed to scan a QR code. Enable it to continue.'**
  String get login_Text_qrSigninCameraPermissionDescription;

  /// No description provided for @login_Button_qrSigninAllowCameraAccess.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get login_Button_qrSigninAllowCameraAccess;

  /// No description provided for @login_Button_qrSigninOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get login_Button_qrSigninOpenSettings;

  /// No description provided for @login_Text_qrSigninInvalidCodeError.
  ///
  /// In en, this message translates to:
  /// **'This QR code cannot be used to sign in.'**
  String get login_Text_qrSigninInvalidCodeError;

  /// The way in on a watch, under its round button: a word or two.
  ///
  /// In en, this message translates to:
  /// **'OTP'**
  String get loginType_otpSigninShort;

  /// The way in on a watch, under its round button: a word or two.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginType_passwordSigninShort;

  /// The way in on a watch, under its round button: a word or two.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get loginType_signupShort;

  /// No description provided for @loginType_otpSignin.
  ///
  /// In en, this message translates to:
  /// **'OTP sign in'**
  String get loginType_otpSignin;

  /// No description provided for @loginType_passwordSignin.
  ///
  /// In en, this message translates to:
  /// **'Password sign in'**
  String get loginType_passwordSignin;

  /// No description provided for @loginType_qrSignin.
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get loginType_qrSignin;

  /// No description provided for @loginType_signup.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get loginType_signup;

  /// Shown when the user enters an invalid URL in the Cloud Backend URL field during login or setup. Condition: the input does not match the required URL format.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid URL'**
  String get login_validationCoreUrlError;

  /// Shown inline under the Cloud Backend URL field after submit. Condition: the entered address cannot be reached or does not respond like a service (connection failure, non-JSON response, or an HTTP error without an error payload).
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the service at this address'**
  String get login_validationCoreUrlUnreachableError;

  /// Shown when the user enters an invalid email address in the email field during login or signup. Condition: the input does not match the required email format.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get login_validationEmailError;

  /// Shown when the user enters an invalid phone number in the phone number field during login or signup. Condition: the input does not match the required phone number format.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid phone number'**
  String get login_validationPhoneError;

  /// Shown when the user enters an invalid value in the phone number or email field during login or signup. Condition: the input does not match the required format for either phone number or email.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid phone number or email'**
  String get login_validationUserRefError;

  /// No description provided for @logRecordsConsole_AppBarTitle.
  ///
  /// In en, this message translates to:
  /// **'Log Console'**
  String get logRecordsConsole_AppBarTitle;

  /// No description provided for @logRecordsConsole_Button_failureRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get logRecordsConsole_Button_failureRefresh;

  /// Shown in the Log Console screen when an unexpected error occurs while loading or displaying log records.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred'**
  String get logRecordsConsole_Text_failure;

  /// Shown in the info dialog to inform the user that only the most recent records are displayed and the share button exports the complete log.
  ///
  /// In en, this message translates to:
  /// **'Showing last {count, plural, one{{count} record} other{{count} records}}. Use Share to export the full log.'**
  String logRecordsConsole_Text_recordsCountHint(int count);

  /// No description provided for @logRecordsConsole_Button_infoClose.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get logRecordsConsole_Button_infoClose;

  /// No description provided for @logRecordsConsole_PopupMenuItem_info.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get logRecordsConsole_PopupMenuItem_info;

  /// No description provided for @logRecordsConsole_PopupMenuItem_clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get logRecordsConsole_PopupMenuItem_clear;

  /// Leaves the banner asking the person to choose somebody, giving up on whatever asked for one.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get main_Button_cancelPicking;

  /// Caption of the bottom menu section that opens the call center queues.
  ///
  /// In en, this message translates to:
  /// **'Call center'**
  String get main_BottomNavigationBarItemLabel_callCenter;

  /// No description provided for @main_BottomNavigationBarItemLabel_chats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get main_BottomNavigationBarItemLabel_chats;

  /// No description provided for @main_Text_blindTransferInitiated.
  ///
  /// In en, this message translates to:
  /// **'Performing blind transfer'**
  String get main_Text_blindTransferInitiated;

  /// Shown above the contact, recent call and keypad lists while the person is choosing who to bring into the call.
  ///
  /// In en, this message translates to:
  /// **'Choose who to add to the call'**
  String get main_Text_addParticipantInitiated;

  /// Shown above the contact, recent call and keypad lists while the person is choosing whom to call as the second call of an attended transfer.
  ///
  /// In en, this message translates to:
  /// **'Choose who to consult before transferring'**
  String get main_Text_attendedTransferInitiated;

  /// No description provided for @main_BottomNavigationBarItemLabel_contacts.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get main_BottomNavigationBarItemLabel_contacts;

  /// No description provided for @main_BottomNavigationBarItemLabel_favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get main_BottomNavigationBarItemLabel_favorites;

  /// No description provided for @main_BottomNavigationBarItemLabel_keypad.
  ///
  /// In en, this message translates to:
  /// **'Keypad'**
  String get main_BottomNavigationBarItemLabel_keypad;

  /// No description provided for @main_BottomNavigationBarItemLabel_recents.
  ///
  /// In en, this message translates to:
  /// **'Recents'**
  String get main_BottomNavigationBarItemLabel_recents;

  /// No description provided for @main_BottomNavigationBarItemLabel_voicemail.
  ///
  /// In en, this message translates to:
  /// **'Voicemail'**
  String get main_BottomNavigationBarItemLabel_voicemail;

  /// The caption of the settings button on the watch hub, where the full account name does not fit.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get main_Button_settings;

  /// No description provided for @main_CompatibilityIssueDialogActions_logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get main_CompatibilityIssueDialogActions_logout;

  /// No description provided for @main_CompatibilityIssueDialogActions_update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get main_CompatibilityIssueDialogActions_update;

  /// Shown in the compatibility issue dialog when the app detects that the Cloud Backend version is incompatible. Condition: the actual backend version does not match the supported version range. Placeholders: {actual} for the current instance version, {supportedConstraint} for the supported version range.
  ///
  /// In en, this message translates to:
  /// **'Incompatible Cloud Backend version, please contact the administrator of your system.\n\nInstance version:\n{actual}\n\nSupported version:\n{supportedConstraint}'**
  String main_CompatibilityIssueDialog_contentCoreVersionUnsupportedExceptionError(
    String actual,
    String supportedConstraint,
  );

  /// No description provided for @main_CompatibilityIssueDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Compatibility issue'**
  String get main_CompatibilityIssueDialog_title;

  /// No description provided for @main_AppUpdateRequiredDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Update required'**
  String get main_AppUpdateRequiredDialog_title;

  /// Body text of the full-screen update-required prompt, shown when the running app is older than the backend-declared minimum supported app version.
  ///
  /// In en, this message translates to:
  /// **'Your app version is no longer supported. Please update the application to continue.'**
  String get main_AppUpdateRequiredDialog_description;

  /// Label above the running app's internal app_version on the update-required prompt.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get main_AppUpdateRequiredDialog_currentVersionLabel;

  /// Label above the per-client build version+code (native versionName+versionCode) on the update-required prompt.
  ///
  /// In en, this message translates to:
  /// **'Build version'**
  String get main_AppUpdateRequiredDialog_buildVersionLabel;

  /// Composed current-version value on version-gate surfaces: the internal app_version leads, the per-client build (store distribution) version follows in parentheses.
  ///
  /// In en, this message translates to:
  /// **'{appVersion} (build {storeVersion})'**
  String main_AppUpdateRequiredDialog_currentVersionValue(String storeVersion, String appVersion);

  /// Label above the minimum supported app version on the update-required prompt.
  ///
  /// In en, this message translates to:
  /// **'Minimum required version'**
  String get main_AppUpdateRequiredDialog_minimumVersionLabel;

  /// No description provided for @messaging_ActionBtn_retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get messaging_ActionBtn_retry;

  /// No description provided for @messaging_ChooseContact_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get messaging_ChooseContact_cancel;

  /// No description provided for @messaging_ChooseContact_empty.
  ///
  /// In en, this message translates to:
  /// **'No contacts found'**
  String get messaging_ChooseContact_empty;

  /// No description provided for @messaging_ChooseContact_title.
  ///
  /// In en, this message translates to:
  /// **'Choose contact:'**
  String get messaging_ChooseContact_title;

  /// Button of the new SMS sheet that adds the typed number to the recipients.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get messaging_ConversationBuilders_add;

  /// No description provided for @messaging_ConversationBuilders_back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get messaging_ConversationBuilders_back;

  /// No description provided for @messaging_ConversationBuilders_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get messaging_ConversationBuilders_cancel;

  /// Label for a contact's extension number in the contact list.
  ///
  /// In en, this message translates to:
  /// **'Ext: {extension}'**
  String messaging_ConversationBuilders_contactExtension(String extension);

  /// No description provided for @messaging_ConversationBuilders_contactOrNumberSearch_hint.
  ///
  /// In en, this message translates to:
  /// **'Enter name or phone number'**
  String get messaging_ConversationBuilders_contactOrNumberSearch_hint;

  /// No description provided for @messaging_ConversationBuilders_contactSearch_hint.
  ///
  /// In en, this message translates to:
  /// **'Search contacts'**
  String get messaging_ConversationBuilders_contactSearch_hint;

  /// No description provided for @messaging_ConversationBuilders_create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get messaging_ConversationBuilders_create;

  /// No description provided for @messaging_ConversationBuilders_createGroup.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get messaging_ConversationBuilders_createGroup;

  /// Under the disabled "Create group" of a new SMS when none of the user's own numbers may start a group: the server does not let toll-free numbers send group messages.
  ///
  /// In en, this message translates to:
  /// **'Group messages cannot be sent from toll-free numbers'**
  String get messaging_ConversationBuilders_createGroupTollFree;

  /// No description provided for @messaging_ConversationBuilders_externalContacts_heading.
  ///
  /// In en, this message translates to:
  /// **'Cloud PBX contacts'**
  String get messaging_ConversationBuilders_externalContacts_heading;

  /// No description provided for @messaging_ConversationBuilders_invalidNumber_message1.
  ///
  /// In en, this message translates to:
  /// **'The contact has an invalid phone number. It should be in the format '**
  String get messaging_ConversationBuilders_invalidNumber_message1;

  /// No description provided for @messaging_ConversationBuilders_invalidNumber_message2.
  ///
  /// In en, this message translates to:
  /// **'. Please fix it in your phone book.'**
  String get messaging_ConversationBuilders_invalidNumber_message2;

  /// No description provided for @messaging_ConversationBuilders_invalidNumber_ok.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get messaging_ConversationBuilders_invalidNumber_ok;

  /// Shown as the title of a dialog or message when a contact has an invalid phone number. Condition: the phone number does not match the required format during contact selection or group creation.
  ///
  /// In en, this message translates to:
  /// **'Invalid phone number'**
  String get messaging_ConversationBuilders_invalidNumber_title;

  /// Shown as the heading for the section where users can invite other participants to a conversation or group during the creation or editing process.
  ///
  /// In en, this message translates to:
  /// **'Invite users:'**
  String get messaging_ConversationBuilders_invite_heading;

  /// No description provided for @messaging_ConversationBuilders_localContacts_heading.
  ///
  /// In en, this message translates to:
  /// **'Local contacts'**
  String get messaging_ConversationBuilders_localContacts_heading;

  /// No description provided for @messaging_ConversationBuilders_membersHeadline.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get messaging_ConversationBuilders_membersHeadline;

  /// Shown when the user tries to create a group but leaves the group name field empty. Condition: group name input is required but not provided.
  ///
  /// In en, this message translates to:
  /// **'Please enter a group name'**
  String get messaging_ConversationBuilders_nameFieldEmpty;

  /// No description provided for @messaging_ConversationBuilders_nameFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Group Name'**
  String get messaging_ConversationBuilders_nameFieldLabel;

  /// No description provided for @messaging_ConversationBuilders_nameFieldShort.
  ///
  /// In en, this message translates to:
  /// **'Group name must be at least 3 characters'**
  String get messaging_ConversationBuilders_nameFieldShort;

  /// No description provided for @messaging_ConversationBuilders_next_action.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get messaging_ConversationBuilders_next_action;

  /// Shown when the user searches for contacts in the conversation builder and no contacts match the search result. Condition: the search query returns an empty list.
  ///
  /// In en, this message translates to:
  /// **'There are no contacts matching the search result'**
  String get messaging_ConversationBuilders_noContacts;

  /// No description provided for @messaging_ConversationBuilders_numberFormatExample.
  ///
  /// In en, this message translates to:
  /// **'+ [country code] [area/operator code] [subscriber number]'**
  String get messaging_ConversationBuilders_numberFormatExample;

  /// Shown when the user enters an invalid phone number in the conversation builder's number search field. Condition: the input does not match the required phone number format.
  ///
  /// In en, this message translates to:
  /// **'The entered phone number is invalid. It should be entered in the format: '**
  String get messaging_ConversationBuilders_numberSearch_errorError;

  /// No description provided for @messaging_ConversationBuilders_numberSearch_errorHint.
  ///
  /// In en, this message translates to:
  /// **'Phone number format: '**
  String get messaging_ConversationBuilders_numberSearch_errorHint;

  /// Under the number field of a new group SMS: adds the typed number to the recipients.
  ///
  /// In en, this message translates to:
  /// **'Add {number}'**
  String messaging_ConversationBuilders_addNumber(String number);

  /// Under the number field of a new group SMS, in place of the add button, once the group has the most recipients it may have.
  ///
  /// In en, this message translates to:
  /// **'The group is full'**
  String get messaging_ConversationBuilders_groupFull;

  /// Heading before the picked recipient numbers of a new group SMS.
  ///
  /// In en, this message translates to:
  /// **'Numbers:'**
  String get messaging_ConversationBuilders_numbers_heading;

  /// Under the recipient chips of the new SMS sheet: how many are picked and the most a group may have.
  ///
  /// In en, this message translates to:
  /// **'{count} of {max} recipients'**
  String messaging_ConversationBuilders_recipientsLimit(int count, int max);

  /// Spoken name of a recipient chip of the new SMS sheet; a tap takes the recipient back. {number} is the phone number.
  ///
  /// In en, this message translates to:
  /// **'Remove {number}'**
  String messaging_ConversationBuilders_removeRecipient(String number);

  /// Under the number field of a new SMS: opens the conversation with the typed number.
  ///
  /// In en, this message translates to:
  /// **'Write to {number}'**
  String messaging_ConversationBuilders_writeToNumber(String number);

  /// No description provided for @messaging_ConversationBuilders_title_group.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get messaging_ConversationBuilders_title_group;

  /// No description provided for @messaging_ConversationBuilders_title_new.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get messaging_ConversationBuilders_title_new;

  /// The entry in a conversation's menu or info that opens the screen of all pictures, videos and files sent in the conversation, and the title of that screen.
  ///
  /// In en, this message translates to:
  /// **'Media and files'**
  String get messaging_ConversationMedia_title;

  /// The tab of the media screen of a conversation that shows its pictures and videos as a grid.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get messaging_ConversationMedia_tabMedia;

  /// The tab of the media screen of a conversation that lists its documents, audio files, contacts and other files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get messaging_ConversationMedia_tabFiles;

  /// Shown in the Media tab of a conversation's media screen when no picture or video was sent in the conversation.
  ///
  /// In en, this message translates to:
  /// **'No photos or videos in this conversation yet'**
  String get messaging_ConversationMedia_emptyMedia;

  /// Shown in the Files tab of a conversation's media screen when no document, audio file, contact or other file was sent in the conversation.
  ///
  /// In en, this message translates to:
  /// **'No files in this conversation yet'**
  String get messaging_ConversationMedia_emptyFiles;

  /// Shown in a tab of a conversation's media screen in place of the list when the attachments could not be loaded from the server, mostly for want of a connection; a Retry button follows.
  ///
  /// In en, this message translates to:
  /// **'Could not load the attachments. Check the connection and try again.'**
  String get messaging_ConversationMedia_failure;

  /// Shown at the end of a tab of a conversation's media screen when the next, older page of attachments could not be loaded; a Retry button follows.
  ///
  /// In en, this message translates to:
  /// **'Could not load more'**
  String get messaging_ConversationMedia_moreFailed;

  /// Shown when a conversation fails to load in the messaging screen. Condition: an error occurs while retrieving or displaying conversation data.
  ///
  /// In en, this message translates to:
  /// **'Conversation load error'**
  String get messaging_Conversation_failure;

  /// No description provided for @messaging_ConversationScreen_titleAvailable.
  ///
  /// In en, this message translates to:
  /// **'available'**
  String get messaging_ConversationScreen_titleAvailable;

  /// No description provided for @messaging_ConversationScreen_titlePrefix.
  ///
  /// In en, this message translates to:
  /// **'Dialog:'**
  String get messaging_ConversationScreen_titlePrefix;

  /// No description provided for @messaging_ConversationsScreen_chatsSearch_hint.
  ///
  /// In en, this message translates to:
  /// **'Enter chat or user name'**
  String get messaging_ConversationsScreen_chatsSearch_hint;

  /// No description provided for @messaging_ConversationsScreen_empty.
  ///
  /// In en, this message translates to:
  /// **'No conversations started yet'**
  String get messaging_ConversationsScreen_empty;

  /// No description provided for @messaging_ConversationsScreen_messages_title.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get messaging_ConversationsScreen_messages_title;

  /// No description provided for @messaging_ConversationsScreen_noNumberAlert_text.
  ///
  /// In en, this message translates to:
  /// **'You need to have a phone number linked to your account to send SMS messages'**
  String get messaging_ConversationsScreen_noNumberAlert_text;

  /// No description provided for @messaging_ConversationsScreen_noNumberAlert_title.
  ///
  /// In en, this message translates to:
  /// **'No phone number'**
  String get messaging_ConversationsScreen_noNumberAlert_title;

  /// No description provided for @messaging_ConversationsScreen_selectNumberSheet_title.
  ///
  /// In en, this message translates to:
  /// **'Select a number'**
  String get messaging_ConversationsScreen_selectNumberSheet_title;

  /// No description provided for @messaging_ConversationsScreen_smses_title.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get messaging_ConversationsScreen_smses_title;

  /// No description provided for @messaging_ConversationsScreen_smssSearch_hint.
  ///
  /// In en, this message translates to:
  /// **'Enter phone number'**
  String get messaging_ConversationsScreen_smssSearch_hint;

  /// No description provided for @messaging_ConversationsScreen_unsupported.
  ///
  /// In en, this message translates to:
  /// **'Messaging is not supported by remote system, please contact your administrator to enable it'**
  String get messaging_ConversationsScreen_unsupported;

  /// No description provided for @messaging_Conversations_tile_empty.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get messaging_Conversations_tile_empty;

  /// No description provided for @messaging_Conversations_tile_you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get messaging_Conversations_tile_you;

  /// What deleting a conversation from the list actually does, shown under the title.
  ///
  /// In en, this message translates to:
  /// **'It will be removed from this device and from the account.'**
  String get messaging_DeleteConversationDialog_content;

  /// Title of the confirmation shown when a conversation is swiped away in the list.
  ///
  /// In en, this message translates to:
  /// **'Delete this conversation?'**
  String get messaging_DeleteConversationDialog_title;

  /// No description provided for @messaging_DialogInfo_deleteAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this dialog?'**
  String get messaging_DialogInfo_deleteAsk;

  /// No description provided for @messaging_DialogInfo_deleteBtn.
  ///
  /// In en, this message translates to:
  /// **'Delete dialog'**
  String get messaging_DialogInfo_deleteBtn;

  /// No description provided for @messaging_DialogInfo_title.
  ///
  /// In en, this message translates to:
  /// **'Contact info'**
  String get messaging_DialogInfo_title;

  /// No description provided for @messaging_GroupAuthorities_moderator.
  ///
  /// In en, this message translates to:
  /// **'moderator'**
  String get messaging_GroupAuthorities_moderator;

  /// No description provided for @messaging_GroupAuthorities_noauthorities.
  ///
  /// In en, this message translates to:
  /// **'member'**
  String get messaging_GroupAuthorities_noauthorities;

  /// No description provided for @messaging_GroupAuthorities_owner.
  ///
  /// In en, this message translates to:
  /// **'owner'**
  String get messaging_GroupAuthorities_owner;

  /// No description provided for @messaging_GroupInfo_addUserBtnText.
  ///
  /// In en, this message translates to:
  /// **'Add user'**
  String get messaging_GroupInfo_addUserBtnText;

  /// No description provided for @messaging_GroupInfo_deleteLeaveBtnText.
  ///
  /// In en, this message translates to:
  /// **'Delete and leave'**
  String get messaging_GroupInfo_deleteLeaveBtnText;

  /// No description provided for @messaging_GroupInfo_groupMembersHeadline.
  ///
  /// In en, this message translates to:
  /// **'Group members'**
  String get messaging_GroupInfo_groupMembersHeadline;

  /// What leaving a group actually does, as opposed to deleting the conversation.
  ///
  /// In en, this message translates to:
  /// **'You will stop receiving its messages. The conversation stays for everyone else.'**
  String get messaging_LeaveGroupDialog_content;

  /// Title of the confirmation shown when a group conversation is swiped away by someone who does not own it.
  ///
  /// In en, this message translates to:
  /// **'Leave this group?'**
  String get messaging_LeaveGroupDialog_title;

  /// No description provided for @messaging_GroupInfo_leaveAndDeleteAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want leave and delete this group?'**
  String get messaging_GroupInfo_leaveAndDeleteAsk;

  /// No description provided for @messaging_GroupInfo_leaveAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave this group?'**
  String get messaging_GroupInfo_leaveAsk;

  /// No description provided for @messaging_GroupInfo_leaveBtnText.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get messaging_GroupInfo_leaveBtnText;

  /// No description provided for @messaging_GroupInfo_makeModeratorAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to make this user a moderator?'**
  String get messaging_GroupInfo_makeModeratorAsk;

  /// No description provided for @messaging_GroupInfo_makeModeratorBtnText.
  ///
  /// In en, this message translates to:
  /// **'Make moderator'**
  String get messaging_GroupInfo_makeModeratorBtnText;

  /// No description provided for @messaging_GroupInfo_removeModeratorAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove this user from moderators?'**
  String get messaging_GroupInfo_removeModeratorAsk;

  /// No description provided for @messaging_GroupInfo_removeUserAsk.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove this user from the group?'**
  String get messaging_GroupInfo_removeUserAsk;

  /// No description provided for @messaging_GroupInfo_removeUserBtnText.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get messaging_GroupInfo_removeUserBtnText;

  /// No description provided for @messaging_GroupInfo_title.
  ///
  /// In en, this message translates to:
  /// **'Group info'**
  String get messaging_GroupInfo_title;

  /// Name shown for a group chat that has no name of its own: in the chat list, in the chat title and in Group info. {id} is the chat's number.
  ///
  /// In en, this message translates to:
  /// **'Group {id}'**
  String messaging_GroupInfo_titlePrefix(int id);

  /// Button text shown when removing moderator status from a user in a group chat. Condition: user is currently a moderator and can be demoted to a regular member.
  ///
  /// In en, this message translates to:
  /// **'Unmake moderator'**
  String get messaging_GroupInfo_unmakeModeratorBtnText;

  /// Snack bar when an action on a conversation - muting or unmuting a chat, an SMS or a group MMS conversation - did not go through: no messaging connection, or the server did not answer.
  ///
  /// In en, this message translates to:
  /// **'This could not be done now. Try again when you are connected.'**
  String get messaging_Conversation_actionFailed;

  /// Title of the confirmation before deleting a group MMS conversation for the user.
  ///
  /// In en, this message translates to:
  /// **'Delete this group conversation?'**
  String get messaging_GroupMmsInfo_deleteAsk;

  /// Body of the confirmation before deleting a group MMS conversation: the delete is for this user alone.
  ///
  /// In en, this message translates to:
  /// **'Its messages are deleted for you only; the other participants keep theirs. A new message brings the conversation back.'**
  String get messaging_GroupMmsInfo_deleteAskContent;

  /// Button of the group MMS info that deletes the conversation for this user only.
  ///
  /// In en, this message translates to:
  /// **'Delete for me'**
  String get messaging_GroupMmsInfo_deleteForMe;

  /// Shown in place of the message field of a group MMS conversation when the user holds none of its numbers any more.
  ///
  /// In en, this message translates to:
  /// **'You are not in this group any more'**
  String get messaging_MessageListView_groupMmsNotMember;

  /// Under "Not sent" on a group message when the server no longer offers group messages.
  ///
  /// In en, this message translates to:
  /// **'Group messages are not available'**
  String get messaging_MessageView_notSentGroupMmsNotSupported;

  /// Under "Not sent" on a message with files when one of its files could not be prepared or uploaded.
  ///
  /// In en, this message translates to:
  /// **'A file could not be sent'**
  String get messaging_MessageView_notSentAttachmentFailed;

  /// Under "Not sent" on a forwarded message whose attached file is no longer on the server, or may no longer be read by the user.
  ///
  /// In en, this message translates to:
  /// **'The attachment is no longer available'**
  String get messaging_MessageView_notSentAttachmentGone;

  /// Under "Not sent" on an SMS or a group message whose files together are larger than one multimedia message may be; the user can take a file off with Edit and send again.
  ///
  /// In en, this message translates to:
  /// **'The files are too large for one message'**
  String get messaging_MessageView_notSentMmsMediaTooLarge;

  /// Under "Not sent" on an SMS or a group message with files when the server no longer takes files in such messages; the user can take the files off with Edit and send the text.
  ///
  /// In en, this message translates to:
  /// **'Files cannot be sent in this conversation'**
  String get messaging_MessageView_notSentMmsNotSupported;

  /// Under "Not sent" on a message with more files than one message may carry; the user can take files off with Edit and send again.
  ///
  /// In en, this message translates to:
  /// **'Too many files for one message'**
  String get messaging_MessageView_notSentTooManyAttachments;

  /// Under "Not sent" on a message with a file of a kind the conversation does not take; the user can take that file off with Edit and send again.
  ///
  /// In en, this message translates to:
  /// **'A file of this kind cannot be sent here'**
  String get messaging_MessageView_notSentAttachmentKindNotAllowed;

  /// Under "Not sent" on a message with a file larger than one file of a message may be; the user can take that file off with Edit and send again.
  ///
  /// In en, this message translates to:
  /// **'A file is too large to send'**
  String get messaging_MessageView_notSentAttachmentTooLarge;

  /// Under "Not sent" on a message with a file the server did not take because the files this user has uploaded and not sent yet are too large together; sending again later can pass.
  ///
  /// In en, this message translates to:
  /// **'Files waiting to be sent are too large together, try again later'**
  String get messaging_MessageView_notSentPendingUploadsTooLarge;

  /// Entry of the menu of a message with attached files: hand the files to another app through the share sheet of the device.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get messaging_MessageView_share;

  /// Notice shown when the user picks a file of a kind this conversation does not take.
  ///
  /// In en, this message translates to:
  /// **'This kind of file cannot be sent here'**
  String get messaging_MessageListView_attachmentKindNotAllowed;

  /// Notice shown when the user picks a file larger than one file of a message may be.
  ///
  /// In en, this message translates to:
  /// **'The file is too large to send'**
  String get messaging_MessageListView_attachmentTooLarge;

  /// Notice shown when a voice message the user has just recorded lasts longer than a message may carry; it is not sent.
  ///
  /// In en, this message translates to:
  /// **'The recording is too long to send'**
  String get messaging_MessageListView_attachmentTooLong;

  /// Notice shown when the user picks a video or an audio file that lasts longer than a message may carry; the file is not taken.
  ///
  /// In en, this message translates to:
  /// **'The file is too long to send'**
  String get messaging_MessageListView_attachmentFileTooLong;

  /// Notice shown when the user picks an audio file for an SMS or a group message and the device cannot convert it to the form such a message carries sound in; the file is not taken.
  ///
  /// In en, this message translates to:
  /// **'This audio format is not supported here'**
  String get messaging_MessageListView_attachmentFormatNotSupported;

  /// Title of the question asked when the user sends an SMS or a group message whose files do not fit one multimedia message: the files would go as several messages, each charged for, so the user agrees first. count is the number of messages, always two or more.
  ///
  /// In en, this message translates to:
  /// **'Send as {count} messages?'**
  String messaging_MessageListView_splitConfirmTitle(int count);

  /// Text of the question asked when the files picked for an SMS or a group message do not fit one multimedia message, under the title that says how many messages they would go as.
  ///
  /// In en, this message translates to:
  /// **'These files do not fit in one message.'**
  String get messaging_MessageListView_splitConfirmContent;

  /// Button of the question asked when the files of an SMS or a group message do not fit one multimedia message: agrees to send them as several messages.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get messaging_MessageListView_splitConfirmSend;

  /// Button of the question asked when the files of an SMS or a group message do not fit one multimedia message: sends nothing and leaves the text and the files in the bar.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get messaging_MessageListView_splitConfirmCancel;

  /// Notice shown when a file the user picked could not be read by the device, or the picker or the camera could not be opened.
  ///
  /// In en, this message translates to:
  /// **'The file could not be read'**
  String get messaging_MessageListView_attachmentUnreadable;

  /// Entry of the menu of the attach button of a conversation: pick photos and videos from the gallery of the device.
  ///
  /// In en, this message translates to:
  /// **'Photos and videos'**
  String get messaging_AttachMenu_gallery;

  /// Entry of the menu of the attach button of a conversation: take a photo with the camera and attach it.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get messaging_AttachMenu_cameraPhoto;

  /// Entry of the menu of the attach button of a conversation: record a video with the camera and attach it.
  ///
  /// In en, this message translates to:
  /// **'Record a video'**
  String get messaging_AttachMenu_cameraVideo;

  /// Entry of the menu of the attach button of a conversation: pick any file with the file picker of the device; it is sent as it is.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get messaging_AttachMenu_file;

  /// Entry of the menu of the attach button of a conversation: choose a contact and send it.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get messaging_AttachMenu_contact;

  /// Name of a picture attached to a message, where the file has no name of its own; also its accessibility name.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get messaging_Attachment_photo;

  /// Mark on an animated picture (a GIF) attached to a message while it is shown still; also the accessibility name of such a picture. The name of the format, not translated.
  ///
  /// In en, this message translates to:
  /// **'GIF'**
  String get messaging_Attachment_gif;

  /// Name of a video attached to a message, where the file has no name of its own; also its accessibility name.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get messaging_Attachment_video;

  /// Name of a voice message recorded in the app and sent in a conversation.
  ///
  /// In en, this message translates to:
  /// **'Voice message'**
  String get messaging_Attachment_voice;

  /// Name of an audio file attached to a message, where the file has no name of its own.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get messaging_Attachment_audio;

  /// Name of a document attached to a message, where the file has no name of its own.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get messaging_Attachment_document;

  /// Name of a contact sent in a message, shown until the name of the contact itself is read from the file.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get messaging_Attachment_contact;

  /// Name of a file attached to a message, where the file has no name of its own.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get messaging_Attachment_file;

  /// What a message with several attached files is shown as where the files themselves are not drawn: in the list of conversations, in a quote, on a watch. Always two or more.
  ///
  /// In en, this message translates to:
  /// **'{count} attachments'**
  String messaging_Attachment_several(int count);

  /// Shown under the name of a file in a message after a tap, when the device has no app that opens files of this type.
  ///
  /// In en, this message translates to:
  /// **'No app can open this file'**
  String get messaging_Attachment_noAppToOpen;

  /// Shown under the name of a file in a message after a tap, when the file could not be downloaded; another tap tries again.
  ///
  /// In en, this message translates to:
  /// **'The file could not be downloaded'**
  String get messaging_Attachment_downloadFailed;

  /// Shown in a received message in place of a file the server is still fetching from the mobile operator.
  ///
  /// In en, this message translates to:
  /// **'Getting the attachment'**
  String get messaging_Attachment_importing;

  /// Shown in a received message in place of a file the server could not fetch from the mobile operator.
  ///
  /// In en, this message translates to:
  /// **'The attachment was not received'**
  String get messaging_Attachment_importFailed;

  /// Shown under the name of a file in the user's own message when that file could not be prepared or uploaded.
  ///
  /// In en, this message translates to:
  /// **'Could not be sent'**
  String get messaging_Attachment_notSent;

  /// Notice shown when the user presses the button that records a voice message and the app may not use the microphone.
  ///
  /// In en, this message translates to:
  /// **'Allow the microphone to record a voice message'**
  String get messaging_MessageListView_microphoneDenied;

  /// Notice shown when the user chooses to take a photo or record a video for a message and the app may not use the camera.
  ///
  /// In en, this message translates to:
  /// **'Allow the camera to take a photo or record a video'**
  String get messaging_MessageListView_cameraDenied;

  /// Notice shown when the recording of a voice message could not be started or was not kept.
  ///
  /// In en, this message translates to:
  /// **'The voice message could not be recorded'**
  String get messaging_MessageListView_voiceFailed;

  /// Accessibility name of the button of the voice message panel that throws the recording away and brings the message field back.
  ///
  /// In en, this message translates to:
  /// **'Cancel the recording'**
  String get messaging_VoicePanel_cancel;

  /// Accessibility name of the button of the voice message panel that ends the recording and sends it as a voice message.
  ///
  /// In en, this message translates to:
  /// **'Send the voice message'**
  String get messaging_VoicePanel_send;

  /// What a screen reader says for the timer of the voice message panel while the recording runs; duration arrives already worded, e.g. '12 seconds'.
  ///
  /// In en, this message translates to:
  /// **'Recording, {duration}'**
  String messaging_VoicePanel_recording(String duration);

  /// What a screen reader says for the timer of the voice message panel once the recording has stopped, at its limit or because a call came, and waits to be sent; duration arrives already worded, e.g. '2 minutes'.
  ///
  /// In en, this message translates to:
  /// **'Recorded, {duration}'**
  String messaging_VoicePanel_recorded(String duration);

  /// Shown under a voice message or an audio file in a message after a tap on play, when it could not be downloaded or played; another tap tries again.
  ///
  /// In en, this message translates to:
  /// **'The recording could not be played'**
  String get messaging_Attachment_playFailed;

  /// Accessibility name of the button that closes the full-screen view of a picture of a message.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get messaging_AttachmentViewer_close;

  /// Header of the full-screen viewer of the pictures and videos of a message or a conversation: which item is shown, of how many, e.g. '2 of 4'.
  ///
  /// In en, this message translates to:
  /// **'{position} of {count}'**
  String messaging_AttachmentViewer_position(int position, int count);

  /// Shown in the full-screen view of a picture of a message when the picture could not be downloaded; a retry button follows.
  ///
  /// In en, this message translates to:
  /// **'The picture could not be loaded'**
  String get messaging_AttachmentViewer_failure;

  /// Shown in the full-screen view of a video of a message when the video could not be played; a retry button follows.
  ///
  /// In en, this message translates to:
  /// **'The video could not be played'**
  String get messaging_AttachmentViewer_videoFailure;

  /// Accessibility name and tooltip of the menu button in the full-screen view of a picture or a video of a message; the menu holds download, save to gallery and share.
  ///
  /// In en, this message translates to:
  /// **'File actions'**
  String get messaging_AttachmentViewer_menu;

  /// Menu entry in the full-screen view of a picture or a video of a message: download the file and keep it on the device, inside the app.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get messaging_AttachmentViewer_download;

  /// Menu entry in the full-screen view of a picture or a video of a message: save the file into the photo gallery of the device.
  ///
  /// In en, this message translates to:
  /// **'Save to gallery'**
  String get messaging_AttachmentViewer_saveToGallery;

  /// Menu entry in the full-screen view of a picture or a video of a message: hand the file to another app through the share sheet of the system.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get messaging_AttachmentViewer_share;

  /// Notice shown in the full-screen view of a picture or a video of a message after its file was downloaded to the device.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get messaging_AttachmentViewer_downloaded;

  /// Notice shown in the full-screen view of a picture or a video of a message after the file was saved into the photo gallery of the device.
  ///
  /// In en, this message translates to:
  /// **'Saved to gallery'**
  String get messaging_AttachmentViewer_savedToGallery;

  /// Notice shown in the full-screen view of a picture or a video of a message when downloading, saving to the gallery or sharing the file did not work.
  ///
  /// In en, this message translates to:
  /// **'That could not be done. Try again'**
  String get messaging_AttachmentViewer_actionFailed;

  /// Under "Not sent" on a group message the SMS provider refused from this sender number (toll-free numbers cannot send group messages).
  ///
  /// In en, this message translates to:
  /// **'This number cannot send group messages'**
  String get messaging_MessageView_notSentGroupMmsTollFree;

  /// Under a number the user cannot send a new SMS from, in the choice of the sender number, and under "Not sent" on an SMS the server refused from this sender number (toll-free numbers cannot send texts).
  ///
  /// In en, this message translates to:
  /// **'This number cannot send texts'**
  String get messaging_MessageView_notSentSmsTollFree;

  /// Under one of the user's own group messages when it did not reach some recipients; tap the message for details.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{not delivered to {count}} other{not delivered to {count}}}'**
  String messaging_MessageView_notDeliveredTo(int count);

  /// Menu item of the user's own group message: who got it and who did not.
  ///
  /// In en, this message translates to:
  /// **'Delivery details'**
  String get messaging_MessageView_deliveryDetails;

  /// Title of the sheet listing each recipient of a group message with its delivery status.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get messaging_GroupMmsDeliverySheet_title;

  /// Why an SMS was not delivered: the number is a landline, invalid or deactivated.
  ///
  /// In en, this message translates to:
  /// **'This number cannot receive texts'**
  String get messaging_MessageView_failureCannotReceiveSms;

  /// Why a group message did not reach a recipient: the number cannot get group messages (a landline, a phone without MMS).
  ///
  /// In en, this message translates to:
  /// **'Cannot receive group messages'**
  String get messaging_MessageView_failureCannotReceiveGroup;

  /// Why a message was not delivered: the recipient asked not to get messages from the user's number.
  ///
  /// In en, this message translates to:
  /// **'Unsubscribed from your number'**
  String get messaging_MessageView_failureOptedOut;

  /// Why a message was not delivered: a spam filter or block list of the carrier.
  ///
  /// In en, this message translates to:
  /// **'Blocked by the carrier'**
  String get messaging_MessageView_failureBlocked;

  /// Why a message was not delivered: the user's number is not registered or allowed to send texts; only the administrator can fix it.
  ///
  /// In en, this message translates to:
  /// **'Your number is not allowed to send texts. Contact your administrator.'**
  String get messaging_MessageView_failureSenderNotAllowed;

  /// Note on the group MMS info: a reply from a phone without group messaging lands in the one-to-one conversation with that number.
  ///
  /// In en, this message translates to:
  /// **'Participants whose phones have group messaging off reply to you one-to-one.'**
  String get messaging_GroupMmsInfo_oneToOneRepliesNote;

  /// Heading of the list of numbers on the group MMS info.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get messaging_GroupMmsInfo_participantsHeadline;

  /// Shown in place of the message field of a group MMS conversation with more recipients than the SMS provider takes.
  ///
  /// In en, this message translates to:
  /// **'This group is too big to reply to.'**
  String get messaging_MessageListView_groupMmsReadOnly;

  /// Shown in place of the message field of a group MMS conversation whose number of the user's is toll-free and may not send group messages.
  ///
  /// In en, this message translates to:
  /// **'Group messages cannot be sent from your toll-free number.'**
  String get messaging_MessageListView_groupMmsTollFree;

  /// Shown in place of the message field of an SMS conversation whose number of the user's is toll-free and may not send texts.
  ///
  /// In en, this message translates to:
  /// **'Texts cannot be sent from your toll-free number.'**
  String get messaging_MessageListView_smsTollFree;

  /// Under the user's own number in the list of a group MMS info.
  ///
  /// In en, this message translates to:
  /// **'Your number'**
  String get messaging_GroupMmsInfo_yourNumber;

  /// No description provided for @messaging_MessageField_hint.
  ///
  /// In en, this message translates to:
  /// **'Type a message'**
  String get messaging_MessageField_hint;

  /// No description provided for @messaging_MessageListView_typingTrail.
  ///
  /// In en, this message translates to:
  /// **'is typing...'**
  String get messaging_MessageListView_typingTrail;

  /// Screen reader hint on a message bubble, spoken as 'double-tap and hold to <hint>': what a long press on the message opens.
  ///
  /// In en, this message translates to:
  /// **'open the message actions'**
  String get messaging_MessageView_actionsHint;

  /// No description provided for @messaging_MessageView_delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get messaging_MessageView_delete;

  /// Shown in red under the user's own message when deleting it failed after every automatic attempt. The message is still there; the user can retry or discard the deletion.
  ///
  /// In en, this message translates to:
  /// **'Not deleted'**
  String get messaging_MessageView_deleteNotSent;

  /// No description provided for @messaging_MessageView_deleted.
  ///
  /// In en, this message translates to:
  /// **'[deleted]'**
  String get messaging_MessageView_deleted;

  /// Menu item on a failed edit or deletion of the user's own message: drops the change, and the message stays as it is on the server.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get messaging_MessageView_discard;

  /// No description provided for @messaging_MessageView_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get messaging_MessageView_edit;

  /// Shown in red under the user's own message when saving an edit of it failed after every automatic attempt. The user can retry or discard the edit.
  ///
  /// In en, this message translates to:
  /// **'Edit not saved'**
  String get messaging_MessageView_editNotSent;

  /// No description provided for @messaging_MessageView_edited.
  ///
  /// In en, this message translates to:
  /// **'[edited]'**
  String get messaging_MessageView_edited;

  /// No description provided for @messaging_MessageView_forward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get messaging_MessageView_forward;

  /// Shown in red under the user's own message when sending it failed after every automatic attempt. The user can retry or delete it.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get messaging_MessageView_notSent;

  /// No description provided for @messaging_MessageView_reply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get messaging_MessageView_reply;

  /// Menu item on the user's own message that failed to send, to be edited or to be deleted: tries once more.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get messaging_MessageView_retry;

  /// No description provided for @messaging_MessageView_textcopy.
  ///
  /// In en, this message translates to:
  /// **'Copy to clipboard'**
  String get messaging_MessageView_textcopy;

  /// No description provided for @messaging_MessageView_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get messaging_MessageView_today;

  /// No description provided for @messaging_MessageView_yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get messaging_MessageView_yesterday;

  /// No description provided for @messaging_NotificationMute_title.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get messaging_NotificationMute_title;

  /// Shown under the Notifications row while nothing is muted.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get messaging_NotificationMute_on;

  /// Shown under the Notifications row while the conversation is muted with no end.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get messaging_NotificationMute_muted;

  /// Shown under the Notifications row while a timed mute is in force; {time} is the moment it ends, as a clock time today or as a day and a time otherwise.
  ///
  /// In en, this message translates to:
  /// **'Muted until {time}'**
  String messaging_NotificationMute_mutedUntil(String time);

  /// No description provided for @messaging_NotificationMute_sheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Mute notifications'**
  String get messaging_NotificationMute_sheetTitle;

  /// No description provided for @messaging_NotificationMute_forOneHour.
  ///
  /// In en, this message translates to:
  /// **'For 1 hour'**
  String get messaging_NotificationMute_forOneHour;

  /// No description provided for @messaging_NotificationMute_forEightHours.
  ///
  /// In en, this message translates to:
  /// **'For 8 hours'**
  String get messaging_NotificationMute_forEightHours;

  /// No description provided for @messaging_NotificationMute_forTwoDays.
  ///
  /// In en, this message translates to:
  /// **'For 2 days'**
  String get messaging_NotificationMute_forTwoDays;

  /// No description provided for @messaging_NotificationMute_forever.
  ///
  /// In en, this message translates to:
  /// **'Forever'**
  String get messaging_NotificationMute_forever;

  /// No description provided for @messaging_NotificationMute_unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get messaging_NotificationMute_unmute;

  /// Shown when a participant in a conversation does not have a known or available name. Condition: the user's name is missing or cannot be retrieved.
  ///
  /// In en, this message translates to:
  /// **'Unknown user'**
  String get messaging_ParticipantName_unknown;

  /// No description provided for @messaging_ParticipantName_you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get messaging_ParticipantName_you;

  /// No description provided for @messaging_SendingStatus_delivered.
  ///
  /// In en, this message translates to:
  /// **'delivered'**
  String get messaging_SendingStatus_delivered;

  /// Status of the user's own SMS or group message the server sent but the SMS provider or the carrier did not deliver. Not the same as "Not sent", which means the message never reached the server.
  ///
  /// In en, this message translates to:
  /// **'not delivered'**
  String get messaging_SendingStatus_failed;

  /// No description provided for @messaging_SendingStatus_sent.
  ///
  /// In en, this message translates to:
  /// **'sent'**
  String get messaging_SendingStatus_sent;

  /// No description provided for @messaging_SendingStatus_waiting.
  ///
  /// In en, this message translates to:
  /// **'waiting'**
  String get messaging_SendingStatus_waiting;

  /// No description provided for @messaging_StateBar_connecting.
  ///
  /// In en, this message translates to:
  /// **'CONNECTING'**
  String get messaging_StateBar_connecting;

  /// On a watch, the name of the round search button over the conversations.
  ///
  /// In en, this message translates to:
  /// **'Search chats'**
  String get messaging_Watch_search;

  /// Watch: the search button over the SMS conversations, read by a screen reader
  ///
  /// In en, this message translates to:
  /// **'Search SMS'**
  String get messaging_Watch_searchSms;

  /// Watch: what the pill that switches between Messages and SMS is, read before its value by a screen reader ("List: SMS")
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get messaging_Watch_list;

  /// Watch: the line under the chats while the chat connection is starting
  ///
  /// In en, this message translates to:
  /// **'Starting chats'**
  String get messaging_Watch_statusInitializing;

  /// Watch: the line under the chats while the chat connection is being made
  ///
  /// In en, this message translates to:
  /// **'Connecting to chats'**
  String get messaging_Watch_statusConnecting;

  /// Watch: the line under the chats when the chat connection is down
  ///
  /// In en, this message translates to:
  /// **'Chats are offline'**
  String get messaging_Watch_statusDisconnected;

  /// Watch: the edge button that goes on from picking a group's members, with how many are picked
  ///
  /// In en, this message translates to:
  /// **'Next ({count})'**
  String messaging_Watch_nextMembers(int count);

  /// On a watch, the line in place of the conversations a search found none of.
  ///
  /// In en, this message translates to:
  /// **'No conversations found'**
  String get messaging_Watch_notFound;

  /// On a watch, the short label of the button that starts a chat; a screen reader says the full name.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get messaging_Watch_newChat;

  /// On a watch, the short label of the button that starts an SMS conversation; a screen reader says the full name.
  ///
  /// In en, this message translates to:
  /// **'New SMS'**
  String get messaging_Watch_newSms;

  /// On a watch, said by a screen reader before a message the user wrote.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get messaging_Watch_mine;

  /// Watch: said after one of the user's own SMS once the network has delivered it
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get messaging_Watch_markDelivered;

  /// On a watch, said by a screen reader after a message of the user still on its way out.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get messaging_Watch_markPending;

  /// On a watch, said by a screen reader after a message of the user that has been sent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get messaging_Watch_markSent;

  /// On a watch, said by a screen reader after a message of the user that has been read or delivered.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get messaging_Watch_markRead;

  /// Shown in the messaging state bar when the app is disconnected from the messaging server. Condition: connection lost or unable to establish a connection.
  ///
  /// In en, this message translates to:
  /// **'DISCONNECTED'**
  String get messaging_StateBar_error;

  /// No description provided for @messaging_StateBar_initializing.
  ///
  /// In en, this message translates to:
  /// **'INITIALIZING'**
  String get messaging_StateBar_initializing;

  /// Shown in a notification or snackbar when a call fails due to an invalid SDP (Session Description Protocol) configuration. Condition: the app encounters an SDP error during call setup or media negotiation.
  ///
  /// In en, this message translates to:
  /// **'Invalid SDP configuration'**
  String get notifications_errorSnackBarAction_callSdpConfiguration;

  /// No description provided for @notifications_errorSnackBarAction_callUserMedia.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get notifications_errorSnackBarAction_callUserMedia;

  /// Shown when an incoming video call is answered audio-only because camera permission was denied. Offers a shortcut to app settings.
  ///
  /// In en, this message translates to:
  /// **'Answered with camera off - camera permission not granted'**
  String get notifications_messageSnackBar_callVideoDowngraded;

  /// No description provided for @notifications_messageSnackBarAction_callVideoDowngraded.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get notifications_messageSnackBarAction_callVideoDowngraded;

  /// Shown when sharing the phone's screen in a call did not start (the system refused it or the capture failed); the call goes on as before.
  ///
  /// In en, this message translates to:
  /// **'Screen sharing could not start'**
  String get notifications_messageSnackBar_screenShareFailed;

  /// Shown when the other side of an audio call did not accept video, so sharing the phone's screen stopped; the call goes on as an audio call.
  ///
  /// In en, this message translates to:
  /// **'The other side does not accept video - screen sharing stopped'**
  String get notifications_messageSnackBar_screenShareVideoRefused;

  /// Shown when a conference that was being set up failed; the merged calls go on as separate calls.
  ///
  /// In en, this message translates to:
  /// **'The conference could not be set up'**
  String get notifications_messageSnackBar_conferenceFailed;

  /// Shown when a conference failed because one of the merged calls is a video call, which the audio mixer cannot take.
  ///
  /// In en, this message translates to:
  /// **'A video call cannot join a conference'**
  String get notifications_messageSnackBar_conferenceVideoLeg;

  /// Shown when a conference failed because one of the merged calls is a video call and the video room of this conference could not be created; the server supports conference video, so merging again may work.
  ///
  /// In en, this message translates to:
  /// **'Video is not available for this conference right now - please try again'**
  String get notifications_messageSnackBar_conferenceVideoUnavailable;

  /// Shown when the server ends a conference while its calls are still up; they go on as separate calls.
  ///
  /// In en, this message translates to:
  /// **'The conference has ended, the calls continue'**
  String get notifications_messageSnackBar_conferenceEnded;

  /// Shown when the conference's video room has reached its camera limit and the user's camera or shared screen could not join it; the user stays in the conference by voice. Used when the server does not say how many the room takes.
  ///
  /// In en, this message translates to:
  /// **'Video unavailable: the conference has reached its camera limit'**
  String get notifications_messageSnackBar_conferenceCameraLimit;

  /// Shown when the conference's video room has reached its camera limit and the user's camera or shared screen could not join it; the user stays in the conference by voice. {limit} is how many cameras the room takes.
  ///
  /// In en, this message translates to:
  /// **'Video unavailable: the conference has reached its camera limit ({limit})'**
  String notifications_messageSnackBar_conferenceCameraLimitCount(int limit);

  /// Shown in a notification or snackbar when a user tries to perform a blind transfer to a recipient they are already on the line with. Condition: the active call is with the same recipient as the blind transfer target.
  ///
  /// In en, this message translates to:
  /// **'You are already on the line with the recipient you are trying to blind transfer to'**
  String get notifications_errorSnackBar_activeLineBlindTransferWarning;

  /// Shown when a blind transfer fails because the transfer target declined. The original call is restored and the user is returned to the active call screen.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed, returning to active call'**
  String get notifications_errorSnackBar_blindTransferFailed;

  /// Shown when the person called as the second call of an attended transfer declines. The call being transferred is resumed.
  ///
  /// In en, this message translates to:
  /// **'They declined, returning to the call'**
  String get notifications_errorSnackBar_attendedTransferDeclined;

  /// Shown when the person called as the second call of an attended transfer does not answer. The call being transferred is resumed.
  ///
  /// In en, this message translates to:
  /// **'No answer, returning to the call'**
  String get notifications_errorSnackBar_attendedTransferUnanswered;

  /// Shown in a notification or snackbar when the application is offline. Condition: the app loses connection to the server or network and cannot perform online actions.
  ///
  /// In en, this message translates to:
  /// **'Your application is currently offline'**
  String get notifications_errorSnackBar_appOffline;

  /// Shown in a notification or snackbar when the application successfully reconnects and is online. Condition: the app transitions from offline/disconnected to an online state.
  ///
  /// In en, this message translates to:
  /// **'Your application is online'**
  String get notifications_errorSnackBar_appOnline;

  /// Shown in a notification or snackbar (call screen or global) when the app is disconnected from the core servers and cannot place calls. Condition: registration with the core is lost due to network/connectivity issues, authentication failure (e.g. SIP 401 Unauthorized), signaling timeout (e.g. SIP 408 Request Timeout) or server-side errors (e.g. SIP 503 Service Unavailable); user may need to reauthenticate or toggle the online status in settings.
  ///
  /// In en, this message translates to:
  /// **'Sorry, your application is currently disconnected from the core servers and hence can\'t call right now. Please go to the settings page, and slide the online status toggle switch off and on again to reestablish the connection'**
  String get notifications_errorSnackBar_appUnregistered;

  /// Shown in a notification or snackbar (call screen or global) when the app fails to connect to the core and is attempting automatic reconnection. Condition: signaling connection to the core could not be established due to network issues, server unreachability, or transient backend problems; user may need to check network or backend availability.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the core failed, trying to reconnect'**
  String get notifications_errorSnackBar_callConnect;

  /// Shown in a notification or snackbar when call setup fails because media/signaling negotiation timed out. Context: occurs during SDP/ICE or signaling exchange when negotiation does not complete in time; typical causes include network connectivity problems, ICE or DTLS failures, incompatible SDP codecs, or an unresponsive remote endpoint or signaling server.
  ///
  /// In en, this message translates to:
  /// **'Cannot establish the call, please try again later'**
  String get notifications_errorSnackBar_callNegotiationTimeout;

  /// Shown in a notification or snackbar when call setup fails because media/signaling negotiation timed out. Context: occurs during SDP/ICE or signaling exchange when negotiation does not complete in time; typical causes include network connectivity problems, ICE or DTLS failures, incompatible SDP codecs, or an unresponsive remote endpoint or signaling server.
  ///
  /// In en, this message translates to:
  /// **'Cannot establish the call, please try again later'**
  String get notifications_errorSnackBar_generalUnableToCall;

  /// Shown in a notification or snackbar when the user tries to start a call but the selected line is already busy. Context: occurs at call initiation when no free channel is available on the current line or account; advise the user to wait and retry.
  ///
  /// In en, this message translates to:
  /// **'Cannot make the call right now because the line is busy. Please try again later.'**
  String get notifications_errorSnackBar_callServiceBusyLine;

  /// Shown in a notification or snackbar when the app cannot initiate a call because the signaling client is not connected to the core. Context: occurs at call start when the signaling/WebSocket connection is absent or closed; typical causes include network connectivity issues, connection refused/timeouts, TLS/socket handshake failures, authentication/token errors (e.g. 401), or core server unavailability.
  ///
  /// In en, this message translates to:
  /// **'Cannot initiate the call, please check the connection status'**
  String get notifications_errorSnackBar_callSignalingClientNotConnect;

  /// Shown in a notification or snackbar when the app's signaling session for the signed-in user is lost or rejected and re-authentication is required. Typical causes: expired or revoked access/refresh tokens, failed token refresh, authentication rejected by the core (e.g. SIP 401 Unauthorized), or the signaling server closed the session.
  ///
  /// In en, this message translates to:
  /// **'Authentication error, please re-login'**
  String get notifications_errorSnackBar_callSignalingClientSessionMissed;

  /// Shown in a snackbar when the user attempts to start a call but there is no outbound line available. Context: occurs at call initiation when no SIP/VoIP line is assigned or registered, all lines are disabled or busy, or the line was removed/disabled by an administrator; typical causes: unassigned or unregistered SIP line, account/line disabled, or concurrent channel limits.
  ///
  /// In en, this message translates to:
  /// **'No idle lines to initiate the call'**
  String get notifications_errorSnackBar_callUndefinedLine;

  /// Shown when a call fails due to an internal media track error, not a permission denial. Typical cause: a native audio/video track reference was invalidated after a previous call was cleaned up. No action to open Settings.
  ///
  /// In en, this message translates to:
  /// **'Call setup failed, please try again'**
  String get notifications_errorSnackBar_callMediaTrackSetup;

  /// Shown in a notification or snackbar when the app cannot access camera or microphone required for a call. Context: occurs when getUserMedia or platform permission check fails; typical causes include the user denying camera/microphone permission, OS-level restriction or revoked permission, missing runtime permission (Android), or the device hardware being busy or unavailable.
  ///
  /// In en, this message translates to:
  /// **'The call cannot use the microphone or camera. Check the app\'s permissions'**
  String get notifications_errorSnackBar_callUserMedia;

  /// Shown in a notification or snackbar when the user attempts to start a call while the app or device is offline. Context: occurs at call initiation when there is no network connectivity (airplane mode, Wi‑Fi or cellular disabled, weak signal, or captive portal) or when network restrictions/firewall/VPN prevent reaching the signaling/core server. Typical causes: no internet, temporary carrier/Wi‑Fi outage, or network policies blocking signaling; suggest the user check their connection and retry.
  ///
  /// In en, this message translates to:
  /// **'Cannot initiate the call, please check the connection status'**
  String get notifications_errorSnackBar_callWhileOffline;

  /// Shown in a notification or snackbar when the user attempts to place a call but their account is not registered or allowed to make outbound calls. Context: appears at call initiation or dialing when the backend reports the account is unregistered, suspended, or lacks outbound permissions. Typical causes: account disabled or suspended by an administrator, missing/expired subscription or license, provisioning or routing issues on the backend, or temporary account-related server errors; advise the user to check account status in settings or contact support.
  ///
  /// In en, this message translates to:
  /// **'You\'re currently unable to place calls. Please check your account status or contact support.'**
  String get notifications_errorSnackBar_callWhileUnregistered;

  /// Shown in a notification or snackbar when the user's authentication session has expired and re-authentication is required. Typical causes: access or refresh token expiration/revocation, failed token refresh, or the backend invalidating the session. Advise the user to sign in again to restore full functionality.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please log in again.'**
  String get notifications_errorSnackBar_sessionExpired;

  /// Shown in a notification or snackbar when the backend returns 404 (user not found) for the current account, e.g. it was deactivated or removed on the server. The user is logged out; advise them to contact their administrator.
  ///
  /// In en, this message translates to:
  /// **'Your account was not found. It may have been deactivated or removed. Please contact your administrator.'**
  String get notifications_errorSnackBar_accountNotFound;

  /// Shown in a notification or snackbar when the app fails to connect to the core and is attempting automatic reconnection. Context: occurs when the signaling/WebSocket connection cannot be established due to network outages, server unreachability, TLS/handshake failures, authentication errors (expired/invalid tokens), or firewall/VPN restrictions. Suggest the user check their network, retry, or reauthenticate if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the core failed, trying to reconnect'**
  String get notifications_errorSnackBar_SignalingConnectFailed;

  /// Shown in a notification or snackbar when the app is disconnected from the core and a disconnect code is available. Context: occurs when the signaling/WebSocket connection is closed with a known reason (e.g. protocol error, auth failure, server-initiated disconnect). Suggest the user check their network or reauthenticate if the issue persists.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from the core with the code: {codeName}'**
  String notifications_errorSnackBar_signalingDisconnectWithCodeName(String codeName);

  /// Shown in a notification or snackbar when the app is disconnected from the core and a system-provided reason string is available. Context: occurs when the signaling/WebSocket connection is closed with a system-level reason (e.g. network error, TLS/handshake failure, server-initiated disconnect). Advise the user to check their network, retry, or reauthenticate if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from the core due to the following reason: {reason}'**
  String notifications_errorSnackBar_signalingDisconnectWithSystemReason(String reason);

  /// Shown in a snackbar when the user tries to call a number the device recognizes as an emergency number (e.g. 999, 112, 911). The app cannot place emergency calls itself, so it offers to open the system phone dialer instead. The action button label is notifications_errorSnackBarAction_emergencyNumber.
  ///
  /// In en, this message translates to:
  /// **'{number} is an emergency number and cannot be dialed from the app'**
  String notifications_errorSnackBar_emergencyNumber(String number);

  /// Action button on the emergency-number snackbar. Tapping it opens the system phone dialer pre-filled with the emergency number so the user can place the call there.
  ///
  /// In en, this message translates to:
  /// **'Open dialer'**
  String get notifications_errorSnackBarAction_emergencyNumber;

  /// Shown in a notification or snackbar when the app's signaling session for the signed-in user is lost or rejected and re-authentication is required. Typical causes: expired or revoked access/refresh tokens, failed token refresh, authentication rejected by the core (e.g. SIP 401 Unauthorized), or the signaling server closing the session. Advise the user to sign in again to restore full functionality.
  ///
  /// In en, this message translates to:
  /// **'Authentication error, please re-login'**
  String get notifications_errorSnackBar_SignalingSessionMissed;

  /// Shown in a notification or snackbar when registration with the remote VoIP/SIP system fails because the service is unavailable (e.g. SIP 503, maintenance, or backend outage). Typical causes: remote service maintenance, server-side outage, or transient network issues. Suggest the user retry later or contact their administrator if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Registration with the remote VoIP system failed, the service is unavailable'**
  String get notifications_errorSnackBar_sipRegistrationFailed_Unavailable;

  /// Shown in a notification or snackbar when registration with the remote VoIP/SIP system fails due to an unexpected error. Context: occurs during SIP/VoIP registration when the server returns an unexpected response, a protocol error occurs, or a transient backend/network failure happens. Suggest the user retry, check network connectivity, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Registration with the remote VoIP system failed due to an unexpected error'**
  String get notifications_errorSnackBar_sipRegistrationFailed_Unexpected;

  /// No description provided for @notifications_errorSnackBar_sipRegistrationFailed_WithSystemReason.
  ///
  /// In en, this message translates to:
  /// **'Registration with the remote VoIP system failed due to the following reason: {reason}'**
  String notifications_errorSnackBar_sipRegistrationFailed_WithSystemReason(String reason);

  /// Shown in a notification or snackbar when authentication with the remote VoIP/SIP system fails or the service is unavailable. Typical causes: authentication rejection (invalid/expired credentials), remote service maintenance or outage, or transient network/TLS issues. Advise the user to verify account credentials, retry later, and contact their administrator or support if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'Authentication error with the remote VoIP system'**
  String get notifications_errorSnackBar_sipServiceUnavailable;

  /// Shown in a non-error informational snackbar when the app transitions to offline. Typical causes: loss of network connectivity (airplane mode, Wi‑Fi or cellular drop), captive portal, or temporary carrier/Wi‑Fi outage. Suggest the user check their connection and retry.
  ///
  /// In en, this message translates to:
  /// **'Your application is currently offline'**
  String get notifications_messageSnackBar_appOffline;

  /// No description provided for @notifications_successSnackBar_appOnline.
  ///
  /// In en, this message translates to:
  /// **'Your application is online'**
  String get notifications_successSnackBar_appOnline;

  /// Body of the Android notification of a ringing audio call. {callerName} is the caller's name or number.
  ///
  /// In en, this message translates to:
  /// **'You have an incoming call from {callerName}'**
  String notifications_call_incomingDescription(String callerName);

  /// Title of the Android notification of a ringing video call.
  ///
  /// In en, this message translates to:
  /// **'Incoming video call'**
  String get notifications_call_incomingVideoTitle;

  /// Body of the Android notification of a ringing video call. {callerName} is the caller's name or number.
  ///
  /// In en, this message translates to:
  /// **'You have an incoming video call from {callerName}'**
  String notifications_call_incomingVideoDescription(String callerName);

  /// Button of an Android call notification that answers a ringing or a waiting call.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get notifications_call_answerButton;

  /// Button of an Android call notification that declines a ringing call.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get notifications_call_declineButton;

  /// Button of the Android notification of a call in progress that ends the call.
  ///
  /// In en, this message translates to:
  /// **'Hang up'**
  String get notifications_call_hangUpButton;

  /// Shown in an Android call notification in place of a caller without a name or number.
  ///
  /// In en, this message translates to:
  /// **'Unknown caller'**
  String get notifications_call_unknownCaller;

  /// Title of the Android notification of one call in progress.
  ///
  /// In en, this message translates to:
  /// **'Active call'**
  String get notifications_call_activeTitle;

  /// Title of the Android notification of several calls in progress.
  ///
  /// In en, this message translates to:
  /// **'Active calls'**
  String get notifications_call_activeSeveralTitle;

  /// Title of the Android notification of a call that waits while another incoming call rings.
  ///
  /// In en, this message translates to:
  /// **'Call waiting'**
  String get notifications_call_queuedTitle;

  /// Body of the Android notification of a call that waits while another incoming call rings. {callerName} is the waiting caller's name or number.
  ///
  /// In en, this message translates to:
  /// **'{callerName} is waiting while another call rings'**
  String notifications_call_queuedDescription(String callerName);

  /// Button of the notification of a waiting call: declines the call ringing now, so the waiting one rings.
  ///
  /// In en, this message translates to:
  /// **'Decline current'**
  String get notifications_call_declineRingingButton;

  /// Title of the Android notification shown while the screen is shared in a call.
  ///
  /// In en, this message translates to:
  /// **'Sharing your screen'**
  String get notifications_call_screenShareTitle;

  /// Body of the Android notification shown while the screen is shared in a call.
  ///
  /// In en, this message translates to:
  /// **'The other side of the call sees your screen'**
  String get notifications_call_screenShareDescription;

  /// Title of the Android notification of an outgoing call the other side has not answered yet.
  ///
  /// In en, this message translates to:
  /// **'Outgoing call'**
  String get notifications_call_outgoingTitle;

  /// Title of the Android notification shown while the app keeps its connection open to receive calls (persistent incoming-call mode).
  ///
  /// In en, this message translates to:
  /// **'Call service'**
  String get notifications_signaling_title;

  /// Body of the Android notification shown while the app keeps its connection open to receive calls (persistent incoming-call mode).
  ///
  /// In en, this message translates to:
  /// **'Waiting for incoming calls'**
  String get notifications_signaling_description;

  /// No description provided for @notifications_missedCall_title.
  ///
  /// In en, this message translates to:
  /// **'Missed Call'**
  String get notifications_missedCall_title;

  /// No description provided for @notifications_missedCall_unknownCaller.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get notifications_missedCall_unknownCaller;

  /// No description provided for @numberActions_audioCall.
  ///
  /// In en, this message translates to:
  /// **'Audio call'**
  String get numberActions_audioCall;

  /// No description provided for @numberActions_callFrom.
  ///
  /// In en, this message translates to:
  /// **'Call from {number}'**
  String numberActions_callFrom(String number);

  /// No description provided for @numberActions_callLog.
  ///
  /// In en, this message translates to:
  /// **'View call history'**
  String get numberActions_callLog;

  /// No description provided for @numberActions_chat.
  ///
  /// In en, this message translates to:
  /// **'Send chat message'**
  String get numberActions_chat;

  /// No description provided for @numberActions_copyCallId.
  ///
  /// In en, this message translates to:
  /// **'Copy call ID'**
  String get numberActions_copyCallId;

  /// No description provided for @numberActions_copyNumber.
  ///
  /// In en, this message translates to:
  /// **'Copy number'**
  String get numberActions_copyNumber;

  /// No description provided for @numberActions_delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get numberActions_delete;

  /// No description provided for @numberActions_sendSms.
  ///
  /// In en, this message translates to:
  /// **'Send sms message'**
  String get numberActions_sendSms;

  /// No description provided for @numberActions_transfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer current call'**
  String get numberActions_transfer;

  /// No description provided for @numberActions_videoCall.
  ///
  /// In en, this message translates to:
  /// **'Video call'**
  String get numberActions_videoCall;

  /// No description provided for @numberActions_viewContact.
  ///
  /// In en, this message translates to:
  /// **'View Contact'**
  String get numberActions_viewContact;

  /// No description provided for @permission_Button_notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get permission_Button_notNow;

  /// No description provided for @permission_Button_request.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get permission_Button_request;

  /// No description provided for @permission_fullScreenNotification_Text_optional.
  ///
  /// In en, this message translates to:
  /// **'You can continue without this. Incoming calls will arrive as a notification instead of opening full screen, and if your phone is locked with a PIN, pattern or fingerprint, you will have to unlock it to answer from the lock screen.'**
  String get permission_fullScreenNotification_Text_optional;

  /// No description provided for @permission_manageFullScreenNotificationInstructions_step1.
  ///
  /// In en, this message translates to:
  /// **'Go to your phone\'s Settings.'**
  String get permission_manageFullScreenNotificationInstructions_step1;

  /// No description provided for @permission_manageFullScreenNotificationInstructions_step2.
  ///
  /// In en, this message translates to:
  /// **'Navigate to \'Special App Access\' under the \'Apps & notifications\' section.'**
  String get permission_manageFullScreenNotificationInstructions_step2;

  /// No description provided for @permission_manageFullScreenNotificationInstructions_step3.
  ///
  /// In en, this message translates to:
  /// **'Find and tap on \'Manage full screen intents\'.'**
  String get permission_manageFullScreenNotificationInstructions_step3;

  /// No description provided for @permission_manageFullScreenNotificationInstructions_step4.
  ///
  /// In en, this message translates to:
  /// **'Select the app for which you want to manage full-screen notifications.'**
  String get permission_manageFullScreenNotificationInstructions_step4;

  /// No description provided for @permission_manageFullScreenNotificationInstructions_step5.
  ///
  /// In en, this message translates to:
  /// **'Toggle the permission to enable or disable full-screen notifications for that app.'**
  String get permission_manageFullScreenNotificationInstructions_step5;

  /// No description provided for @permission_manageFullScreenNotificationPermissions.
  ///
  /// In en, this message translates to:
  /// **'Manage Full-Screen Notification Permissions'**
  String get permission_manageFullScreenNotificationPermissions;

  /// No description provided for @permission_manufacturer_Button_gotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get permission_manufacturer_Button_gotIt;

  /// No description provided for @permission_manufacturer_Button_toSettings.
  ///
  /// In en, this message translates to:
  /// **'Open app Settings'**
  String get permission_manufacturer_Button_toSettings;

  /// No description provided for @permission_manufacturer_Text_heading.
  ///
  /// In en, this message translates to:
  /// **'To ensure the best user experience, the app needs to be granted the following permissions manually:'**
  String get permission_manufacturer_Text_heading;

  /// No description provided for @permission_manufacturer_Text_trailing.
  ///
  /// In en, this message translates to:
  /// **'Permissions could be changed at any time in the future.'**
  String get permission_manufacturer_Text_trailing;

  /// No description provided for @permission_manufacturer_Text_xiaomi_tip1.
  ///
  /// In en, this message translates to:
  /// **'Open this app\'s \"Other permissions\" screen using the button below.'**
  String get permission_manufacturer_Text_xiaomi_tip1;

  /// No description provided for @permission_manufacturer_Text_xiaomi_tip2.
  ///
  /// In en, this message translates to:
  /// **'Turn on \"Display pop-up windows while running in background\" so incoming calls can appear while the app is in the background.'**
  String get permission_manufacturer_Text_xiaomi_tip2;

  /// No description provided for @permission_manufacturer_Text_xiaomi_tip3.
  ///
  /// In en, this message translates to:
  /// **'Turn on \"Show on lock screen\" so incoming calls can appear over the lock screen.'**
  String get permission_manufacturer_Text_xiaomi_tip3;

  /// No description provided for @permission_Text_description.
  ///
  /// In en, this message translates to:
  /// **'To ensure the best user experience, the app needs to be granted the following permissions: microphone for audio calls, camera for video calls, and contacts to simplify reaching them from the app.\n\nPermissions could be changed at any time in the future.'**
  String get permission_Text_description;

  /// The title of the permissions screen where its icon does not fit (a watch face).
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permission_Text_title;

  /// Title of a dialog shown when the user selects persistent connection on Android 14+
  ///
  /// In en, this message translates to:
  /// **'Important Reminder'**
  String get persistentConnectionReminderTitle;

  /// Title of dialog warning the user about battery optimization being active when persistent connection is selected
  ///
  /// In en, this message translates to:
  /// **'Battery Optimization Active'**
  String get batteryOptimizationWarningTitle;

  /// Content of dialog warning the user about battery optimization when persistent connection is selected
  ///
  /// In en, this message translates to:
  /// **'Battery optimization is active on this device. This may cause missed calls when the screen turns off. Disable it to keep the persistent connection alive.'**
  String get batteryOptimizationWarningContent;

  /// Button label to open battery settings from the battery optimization warning dialog
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get batteryOptimizationWarningOpenSettings;

  /// No description provided for @presence_activity_appointment_name.
  ///
  /// In en, this message translates to:
  /// **'At an appointment'**
  String get presence_activity_appointment_name;

  /// No description provided for @presence_activity_away_name.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get presence_activity_away_name;

  /// No description provided for @presence_activity_busy_name.
  ///
  /// In en, this message translates to:
  /// **'Busy'**
  String get presence_activity_busy_name;

  /// No description provided for @presence_activity_doNotDisturb_name.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb'**
  String get presence_activity_doNotDisturb_name;

  /// No description provided for @presence_activity_inTransit_name.
  ///
  /// In en, this message translates to:
  /// **'In transit'**
  String get presence_activity_inTransit_name;

  /// No description provided for @presence_activity_meal_name.
  ///
  /// In en, this message translates to:
  /// **'At meal'**
  String get presence_activity_meal_name;

  /// No description provided for @presence_activity_meeting_name.
  ///
  /// In en, this message translates to:
  /// **'In a meeting'**
  String get presence_activity_meeting_name;

  /// No description provided for @presence_activity_none_name.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get presence_activity_none_name;

  /// No description provided for @presence_activity_onThePhone_name.
  ///
  /// In en, this message translates to:
  /// **'On the phone'**
  String get presence_activity_onThePhone_name;

  /// No description provided for @presence_activity_permanentAbsence_name.
  ///
  /// In en, this message translates to:
  /// **'Permanent absence'**
  String get presence_activity_permanentAbsence_name;

  /// No description provided for @presence_activity_sleeping_name.
  ///
  /// In en, this message translates to:
  /// **'Sleeping'**
  String get presence_activity_sleeping_name;

  /// No description provided for @presence_activity_travel_name.
  ///
  /// In en, this message translates to:
  /// **'Traveling'**
  String get presence_activity_travel_name;

  /// No description provided for @presence_activity_vacation_name.
  ///
  /// In en, this message translates to:
  /// **'On vacation'**
  String get presence_activity_vacation_name;

  /// No description provided for @presence_badge_state_available.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get presence_badge_state_available;

  /// No description provided for @presence_badge_state_onCall.
  ///
  /// In en, this message translates to:
  /// **'On a call'**
  String get presence_badge_state_onCall;

  /// No description provided for @presence_badge_state_registered.
  ///
  /// In en, this message translates to:
  /// **'Registered'**
  String get presence_badge_state_registered;

  /// No description provided for @presence_badge_state_unavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get presence_badge_state_unavailable;

  /// No description provided for @presence_badge_state_unregistered.
  ///
  /// In en, this message translates to:
  /// **'Not registered'**
  String get presence_badge_state_unregistered;

  /// No description provided for @presence_infoView_activity.
  ///
  /// In en, this message translates to:
  /// **'Activity:'**
  String get presence_infoView_activity;

  /// No description provided for @presence_infoView_available.
  ///
  /// In en, this message translates to:
  /// **'Available:'**
  String get presence_infoView_available;

  /// No description provided for @presence_infoView_available_false.
  ///
  /// In en, this message translates to:
  /// **'Unreachable'**
  String get presence_infoView_available_false;

  /// No description provided for @presence_infoView_available_true.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get presence_infoView_available_true;

  /// No description provided for @presence_infoView_client.
  ///
  /// In en, this message translates to:
  /// **'Client:'**
  String get presence_infoView_client;

  /// No description provided for @presence_infoView_device.
  ///
  /// In en, this message translates to:
  /// **'Device:'**
  String get presence_infoView_device;

  /// No description provided for @presence_infoView_localTime.
  ///
  /// In en, this message translates to:
  /// **'Local Time:'**
  String get presence_infoView_localTime;

  /// No description provided for @presence_infoView_note.
  ///
  /// In en, this message translates to:
  /// **'Note:'**
  String get presence_infoView_note;

  /// No description provided for @presence_infoView_statusIcon.
  ///
  /// In en, this message translates to:
  /// **'Status Icon:'**
  String get presence_infoView_statusIcon;

  /// No description provided for @presence_infoView_timeZone.
  ///
  /// In en, this message translates to:
  /// **'Time Zone:'**
  String get presence_infoView_timeZone;

  /// No description provided for @presence_infoView_title.
  ///
  /// In en, this message translates to:
  /// **'Presence Information:'**
  String get presence_infoView_title;

  /// No description provided for @presence_infoView_updated.
  ///
  /// In en, this message translates to:
  /// **'Updated:'**
  String get presence_infoView_updated;

  /// No description provided for @presence_infoView_source.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String presence_infoView_source(Object source);

  /// No description provided for @presence_infoView_source_direct.
  ///
  /// In en, this message translates to:
  /// **'app to app (direct)'**
  String get presence_infoView_source_direct;

  /// No description provided for @presence_infoView_source_registration.
  ///
  /// In en, this message translates to:
  /// **'PBX registration'**
  String get presence_infoView_source_registration;

  /// No description provided for @presence_infoView_source_sip.
  ///
  /// In en, this message translates to:
  /// **'SIP presence'**
  String get presence_infoView_source_sip;

  /// No description provided for @presence_infoView_source_sipAndDirect.
  ///
  /// In en, this message translates to:
  /// **'SIP presence and app to app'**
  String get presence_infoView_source_sipAndDirect;

  /// No description provided for @presence_infoView_legendButton.
  ///
  /// In en, this message translates to:
  /// **'What the status marks mean'**
  String get presence_infoView_legendButton;

  /// No description provided for @presence_legendDialog_title.
  ///
  /// In en, this message translates to:
  /// **'How to read the status'**
  String get presence_legendDialog_title;

  /// No description provided for @presence_legendDialog_sourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'Where the status comes from'**
  String get presence_legendDialog_sourcesTitle;

  /// No description provided for @presence_legendDialog_sourceDirect.
  ///
  /// In en, this message translates to:
  /// **'App to app (direct): what the contact set in this app or in its web version.'**
  String get presence_legendDialog_sourceDirect;

  /// No description provided for @presence_legendDialog_sourceSip.
  ///
  /// In en, this message translates to:
  /// **'SIP presence: what a desk phone or another SIP app publishes. Shown for contacts you are subscribed to.'**
  String get presence_legendDialog_sourceSip;

  /// No description provided for @presence_legendDialog_sourceRegistration.
  ///
  /// In en, this message translates to:
  /// **'PBX registration: whether the contact\'s phone is connected. Used when no status was published.'**
  String get presence_legendDialog_sourceRegistration;

  /// No description provided for @presence_legendDialog_sourcesNote.
  ///
  /// In en, this message translates to:
  /// **'The first source that knows something is shown. With several devices, the status set last wins.'**
  String get presence_legendDialog_sourcesNote;

  /// No description provided for @presence_legendDialog_marksTitle.
  ///
  /// In en, this message translates to:
  /// **'What the marks mean'**
  String get presence_legendDialog_marksTitle;

  /// No description provided for @presence_legendDialog_markAvailable.
  ///
  /// In en, this message translates to:
  /// **'Published status: available'**
  String get presence_legendDialog_markAvailable;

  /// No description provided for @presence_legendDialog_markUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Published status: unavailable'**
  String get presence_legendDialog_markUnavailable;

  /// No description provided for @presence_legendDialog_markActivity.
  ///
  /// In en, this message translates to:
  /// **'Published status with an activity, such as away'**
  String get presence_legendDialog_markActivity;

  /// No description provided for @presence_legendDialog_markDoNotDisturb.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb or busy'**
  String get presence_legendDialog_markDoNotDisturb;

  /// No description provided for @presence_legendDialog_markOnCall.
  ///
  /// In en, this message translates to:
  /// **'On a call'**
  String get presence_legendDialog_markOnCall;

  /// No description provided for @presence_legendDialog_markRegistered.
  ///
  /// In en, this message translates to:
  /// **'No status published, the phone is registered'**
  String get presence_legendDialog_markRegistered;

  /// No description provided for @presence_legendDialog_markUnregistered.
  ///
  /// In en, this message translates to:
  /// **'No status published, the phone is not registered'**
  String get presence_legendDialog_markUnregistered;

  /// No description provided for @presence_preset_absent_name.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get presence_preset_absent_name;

  /// No description provided for @presence_preset_absent_note.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get presence_preset_absent_note;

  /// No description provided for @presence_preset_appointment_name.
  ///
  /// In en, this message translates to:
  /// **'Appointment'**
  String get presence_preset_appointment_name;

  /// No description provided for @presence_preset_appointment_note.
  ///
  /// In en, this message translates to:
  /// **'On appointment'**
  String get presence_preset_appointment_note;

  /// No description provided for @presence_preset_available_name.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get presence_preset_available_name;

  /// No description provided for @presence_preset_away_name.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get presence_preset_away_name;

  /// No description provided for @presence_preset_away_note.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get presence_preset_away_note;

  /// No description provided for @presence_preset_dnd_name.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb'**
  String get presence_preset_dnd_name;

  /// No description provided for @presence_preset_dnd_note.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb'**
  String get presence_preset_dnd_note;

  /// No description provided for @presence_preset_inTransit_name.
  ///
  /// In en, this message translates to:
  /// **'Transit'**
  String get presence_preset_inTransit_name;

  /// No description provided for @presence_preset_inTransit_note.
  ///
  /// In en, this message translates to:
  /// **'In transit'**
  String get presence_preset_inTransit_note;

  /// No description provided for @presence_preset_meal_name.
  ///
  /// In en, this message translates to:
  /// **'Meal'**
  String get presence_preset_meal_name;

  /// No description provided for @presence_preset_meal_note.
  ///
  /// In en, this message translates to:
  /// **'At meal'**
  String get presence_preset_meal_note;

  /// No description provided for @presence_preset_meeting_name.
  ///
  /// In en, this message translates to:
  /// **'Meeting'**
  String get presence_preset_meeting_name;

  /// No description provided for @presence_preset_meeting_note.
  ///
  /// In en, this message translates to:
  /// **'In a meeting'**
  String get presence_preset_meeting_note;

  /// No description provided for @presence_preset_sleeping_name.
  ///
  /// In en, this message translates to:
  /// **'Sleeping'**
  String get presence_preset_sleeping_name;

  /// No description provided for @presence_preset_sleeping_note.
  ///
  /// In en, this message translates to:
  /// **'Sleeping'**
  String get presence_preset_sleeping_note;

  /// No description provided for @presence_preset_travel_name.
  ///
  /// In en, this message translates to:
  /// **'Traveling'**
  String get presence_preset_travel_name;

  /// No description provided for @presence_preset_travel_note.
  ///
  /// In en, this message translates to:
  /// **'Traveling'**
  String get presence_preset_travel_note;

  /// No description provided for @presence_preset_unavailable_name.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get presence_preset_unavailable_name;

  /// No description provided for @presence_preset_vacation_name.
  ///
  /// In en, this message translates to:
  /// **'Vacation'**
  String get presence_preset_vacation_name;

  /// No description provided for @presence_preset_vacation_note.
  ///
  /// In en, this message translates to:
  /// **'On vacation'**
  String get presence_preset_vacation_note;

  /// No description provided for @presence_settings_activity_label.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get presence_settings_activity_label;

  /// No description provided for @presence_settings_activity_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Describes current activity in more details. Uses SIP \"RPID\" extension \"activities\" element in pidf content (see RFC 4480)'**
  String get presence_settings_activity_tooltip;

  /// No description provided for @presence_settings_availability_title.
  ///
  /// In en, this message translates to:
  /// **'Availability:'**
  String get presence_settings_availability_title;

  /// No description provided for @presence_settings_availability_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Represents general availability for communications within SIP service. Uses  SIP \"Status\" element in pidf content with \"open/closed\" values (see RFC 3863)'**
  String get presence_settings_availability_tooltip;

  /// On a watch, under the presence presets: the rest of the presence configuration is not offered there.
  ///
  /// In en, this message translates to:
  /// **'Availability, note, activity and status icon: on the phone'**
  String get presence_Watch_configOnPhone;

  /// No description provided for @presence_settings_config_title.
  ///
  /// In en, this message translates to:
  /// **'Configuration:'**
  String get presence_settings_config_title;

  /// No description provided for @presence_settings_dnd_title.
  ///
  /// In en, this message translates to:
  /// **'Reject calls (DND)'**
  String get presence_settings_dnd_title;

  /// No description provided for @presence_settings_dnd_tooltip.
  ///
  /// In en, this message translates to:
  /// **'When enabled, all incoming calls will be automatically rejected by the server with \"603 Declined\" response.'**
  String get presence_settings_dnd_tooltip;

  /// No description provided for @presence_settings_note_label.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get presence_settings_note_label;

  /// No description provided for @presence_settings_note_tooltip.
  ///
  /// In en, this message translates to:
  /// **'A short text note describing current status in details. Uses SIP \"note\" element in pidf content (see RFC 3863)'**
  String get presence_settings_note_tooltip;

  /// No description provided for @presence_settings_presets_label.
  ///
  /// In en, this message translates to:
  /// **'Choose preset'**
  String get presence_settings_presets_label;

  /// No description provided for @presence_settings_presets_label_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get presence_settings_presets_label_custom;

  /// No description provided for @presence_settings_presets_title.
  ///
  /// In en, this message translates to:
  /// **'Presets:'**
  String get presence_settings_presets_title;

  /// No description provided for @presence_settings_statusIcon_none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get presence_settings_statusIcon_none;

  /// No description provided for @presence_settings_statusIcon_title.
  ///
  /// In en, this message translates to:
  /// **'Status Icon:'**
  String get presence_settings_statusIcon_title;

  /// No description provided for @recents_ActionsButton_label.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get recents_ActionsButton_label;

  /// No description provided for @recents_BodyCenter_empty.
  ///
  /// In en, this message translates to:
  /// **'Currently you have no {filter}recent calls.'**
  String recents_BodyCenter_empty(Object filter);

  /// No description provided for @recents_ClearHistoryAction_label.
  ///
  /// In en, this message translates to:
  /// **'Clear call history'**
  String get recents_ClearHistoryAction_label;

  /// No description provided for @recents_ClearHistoryDialog_contentAccount.
  ///
  /// In en, this message translates to:
  /// **'All calls will be removed from Recents on every device signed in to this account. New calls will appear as usual.'**
  String get recents_ClearHistoryDialog_contentAccount;

  /// No description provided for @recents_ClearHistoryDialog_contentDevice.
  ///
  /// In en, this message translates to:
  /// **'All calls will be removed from Recents on this device. New calls will appear as usual.'**
  String get recents_ClearHistoryDialog_contentDevice;

  /// No description provided for @recents_ClearHistoryDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Clear call history?'**
  String get recents_ClearHistoryDialog_title;

  /// No description provided for @recents_DeleteConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete the current call log?'**
  String get recents_DeleteConfirmDialog_content;

  /// No description provided for @recents_DeleteConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Confirm deleting'**
  String get recents_DeleteConfirmDialog_title;

  /// No description provided for @recents_FilterPicker_label.
  ///
  /// In en, this message translates to:
  /// **'Show calls'**
  String get recents_FilterPicker_label;

  /// No description provided for @recents_HistoryTile_missedCallText.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get recents_HistoryTile_missedCallText;

  /// No description provided for @recents_snackBar_deleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String recents_snackBar_deleted(String name);

  /// No description provided for @recents_snackBar_historyClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clear call history. Check the connection and try again.'**
  String get recents_snackBar_historyClearFailed;

  /// No description provided for @recents_snackBar_historyClearUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This server does not support clearing call history.'**
  String get recents_snackBar_historyClearUnsupported;

  /// No description provided for @recents_snackBar_historyCleared.
  ///
  /// In en, this message translates to:
  /// **'Call history cleared'**
  String get recents_snackBar_historyCleared;

  /// No description provided for @recentsVisibilityFilter_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get recentsVisibilityFilter_all;

  /// No description provided for @recentsVisibilityFilter_all_preposit.
  ///
  /// In en, this message translates to:
  /// **'all'**
  String get recentsVisibilityFilter_all_preposit;

  /// No description provided for @recentsVisibilityFilter_incoming.
  ///
  /// In en, this message translates to:
  /// **'Incoming'**
  String get recentsVisibilityFilter_incoming;

  /// No description provided for @recentsVisibilityFilter_incoming_preposit.
  ///
  /// In en, this message translates to:
  /// **'incoming'**
  String get recentsVisibilityFilter_incoming_preposit;

  /// No description provided for @recentsVisibilityFilter_missed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get recentsVisibilityFilter_missed;

  /// No description provided for @recentsVisibilityFilter_missed_preposit.
  ///
  /// In en, this message translates to:
  /// **'missed'**
  String get recentsVisibilityFilter_missed_preposit;

  /// No description provided for @recentsVisibilityFilter_outgoing.
  ///
  /// In en, this message translates to:
  /// **'Outgoing'**
  String get recentsVisibilityFilter_outgoing;

  /// No description provided for @recentsVisibilityFilter_outgoing_preposit.
  ///
  /// In en, this message translates to:
  /// **'outgoing'**
  String get recentsVisibilityFilter_outgoing_preposit;

  /// The Recents filter that shows only the calls that were recorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get recentsVisibilityFilter_recorded;

  /// The recorded filter as it stands before 'calls' inside a sentence, e.g. 'no recorded recent calls'.
  ///
  /// In en, this message translates to:
  /// **'recorded'**
  String get recentsVisibilityFilter_recorded_preposit;

  /// No description provided for @recentTimeAfterMidnight.
  ///
  /// In en, this message translates to:
  /// **'{time}'**
  String recentTimeAfterMidnight(DateTime time);

  /// No description provided for @recentTimeBeforeMidnight.
  ///
  /// In en, this message translates to:
  /// **'{time}'**
  String recentTimeBeforeMidnight(DateTime time);

  /// No description provided for @request_Id.
  ///
  /// In en, this message translates to:
  /// **'Request id'**
  String get request_Id;

  /// No description provided for @request_StatusCode.
  ///
  /// In en, this message translates to:
  /// **'Status code'**
  String get request_StatusCode;

  /// No description provided for @request_StatusName.
  ///
  /// In en, this message translates to:
  /// **'Status name'**
  String get request_StatusName;

  /// No description provided for @pushDelivery_action_check.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get pushDelivery_action_check;

  /// No description provided for @pushDelivery_action_dismiss.
  ///
  /// In en, this message translates to:
  /// **'Don\'t warn on this network'**
  String get pushDelivery_action_dismiss;

  /// No description provided for @pushDelivery_action_openDiagnostic.
  ///
  /// In en, this message translates to:
  /// **'Open Diagnostic'**
  String get pushDelivery_action_openDiagnostic;

  /// No description provided for @pushDelivery_stepStatus_failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pushDelivery_stepStatus_failed;

  /// No description provided for @pushDelivery_stepStatus_passed.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get pushDelivery_stepStatus_passed;

  /// No description provided for @pushDelivery_stepStatus_pending.
  ///
  /// In en, this message translates to:
  /// **'Not checked'**
  String get pushDelivery_stepStatus_pending;

  /// No description provided for @pushDelivery_stepStatus_running.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get pushDelivery_stepStatus_running;

  /// No description provided for @pushDelivery_stepStatus_skipped.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get pushDelivery_stepStatus_skipped;

  /// No description provided for @pushDelivery_step_deliveryChannel.
  ///
  /// In en, this message translates to:
  /// **'Connection to the push server'**
  String get pushDelivery_step_deliveryChannel;

  /// No description provided for @pushDelivery_step_pushService.
  ///
  /// In en, this message translates to:
  /// **'Google Play services'**
  String get pushDelivery_step_pushService;

  /// No description provided for @pushDelivery_step_pushToken.
  ///
  /// In en, this message translates to:
  /// **'Push registration'**
  String get pushDelivery_step_pushToken;

  /// No description provided for @pushDelivery_step_testPush.
  ///
  /// In en, this message translates to:
  /// **'Test push'**
  String get pushDelivery_step_testPush;

  /// No description provided for @pushDelivery_step_pushService_failed.
  ///
  /// In en, this message translates to:
  /// **'They are missing, turned off or need an update, so no push notification can arrive.'**
  String get pushDelivery_step_pushService_failed;

  /// No description provided for @pushDelivery_step_pushToken_failed.
  ///
  /// In en, this message translates to:
  /// **'The registration did not complete, so the server has nowhere to send a call.'**
  String get pushDelivery_step_pushToken_failed;

  /// No description provided for @pushDelivery_step_deliveryChannel_failed.
  ///
  /// In en, this message translates to:
  /// **'This network does not let the phone reach the push server.'**
  String get pushDelivery_step_deliveryChannel_failed;

  /// No description provided for @pushDelivery_step_testPush_failed.
  ///
  /// In en, this message translates to:
  /// **'The test push did not arrive in time.'**
  String get pushDelivery_step_testPush_failed;

  /// No description provided for @pushDelivery_step_testPush_skipped.
  ///
  /// In en, this message translates to:
  /// **'The server cannot send a test push yet, so the result rests on the steps above.'**
  String get pushDelivery_step_testPush_skipped;

  /// No description provided for @pushDelivery_verdict_delivered.
  ///
  /// In en, this message translates to:
  /// **'Push notifications reach this phone on this network.'**
  String get pushDelivery_verdict_delivered;

  /// No description provided for @pushDelivery_verdict_notDelivered.
  ///
  /// In en, this message translates to:
  /// **'Push notifications do not reach this phone on this network. Incoming calls may be missed while the app is closed.'**
  String get pushDelivery_verdict_notDelivered;

  /// No description provided for @pushDelivery_verdict_offline.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server. The check runs once the phone is online.'**
  String get pushDelivery_verdict_offline;

  /// No description provided for @pushDelivery_verdict_running.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get pushDelivery_verdict_running;

  /// No description provided for @pushDelivery_verdict_unknown.
  ///
  /// In en, this message translates to:
  /// **'Not checked on this network yet.'**
  String get pushDelivery_verdict_unknown;

  /// No description provided for @sessionIssue_pushDelivery_caption.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are not delivered on this network'**
  String get sessionIssue_pushDelivery_caption;

  /// No description provided for @sessionIssue_pushDelivery_title.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get sessionIssue_pushDelivery_title;

  /// Shown in the main app bar when the device has no internet connectivity and the app is waiting for network access.
  ///
  /// In en, this message translates to:
  /// **'Waiting for network...'**
  String get sessionStatus_AppBar_waitingForNetwork;

  /// Shown in the main app bar when the app is trying to establish or restore a connection to backend services.
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection...'**
  String get sessionStatus_AppBar_waitingForConnection;

  /// Shown in the main app bar when the app is disconnected from backend services.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get sessionStatus_AppBar_disconnected;

  /// Shown in the main app bar while the app is actively connecting to backend services.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get sessionStatus_AppBar_connecting;

  /// App bar line shown while the phone system is refusing to register the account. Keep it short: it shares the bar with a progress indicator and is truncated on narrow screens.
  ///
  /// In en, this message translates to:
  /// **'Service temporarily unavailable'**
  String get sessionStatus_AppBar_serviceUnavailable;

  /// No description provided for @sessionStatus_pushNotificationServiceProblem.
  ///
  /// In en, this message translates to:
  /// **'Problem with configuration push notification service'**
  String get sessionStatus_pushNotificationServiceProblem;

  /// Subtitle of the connection status row on the account screen when the device has no internet access. Tells the user where to look for the cause.
  ///
  /// In en, this message translates to:
  /// **'Check Wi-Fi or mobile data'**
  String get sessionStatus_subtitle_connectivityNone;

  /// Subtitle of the connection status row when the cause is not obvious from the status itself (connection error, connection issue, push notification problem). Points the user to the diagnostic screen.
  ///
  /// In en, this message translates to:
  /// **'Tap for diagnostics'**
  String get sessionStatus_subtitle_diagnostic;

  /// Subtitle of the connection status row while the app is establishing a connection to the server.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the server...'**
  String get sessionStatus_subtitle_inProgress;

  /// Subtitle of the connection status row when the app is connected and the account can be called.
  ///
  /// In en, this message translates to:
  /// **'Calls can reach this account'**
  String get sessionStatus_subtitle_ready;

  /// Subtitle of the connection status row when the account is unregistered because the user turned the registration setting off, as opposed to a connection problem.
  ///
  /// In en, this message translates to:
  /// **'Registration is off'**
  String get sessionStatus_subtitle_registrationOff;

  /// One-line explanation under the service-unavailable status. Reassures the user that their internet connection is not the cause, and points to the diagnostics screen for details.
  ///
  /// In en, this message translates to:
  /// **'Your connection is fine, tap for details'**
  String get sessionStatus_subtitle_serviceUnavailable;

  /// Status message displayed while the application is performing cleanup during the logout process.
  ///
  /// In en, this message translates to:
  /// **'Signing out...'**
  String get session_Teardown_progressText;

  /// Shown under a progress indicator while the app restarts its session by itself, because the server changed which features are available. On screen for a few seconds.
  ///
  /// In en, this message translates to:
  /// **'Applying changes from the server...'**
  String get session_Restart_progressText;

  /// Shown under a progress indicator on the first start after an update when the app has no stored server details and loads them before opening the main screen. On screen for about a second.
  ///
  /// In en, this message translates to:
  /// **'Loading your settings from the server...'**
  String get session_Restart_loadingText;

  /// Shown instead of the progress indicator when the server details could not be loaded. Two buttons follow: try again, log out.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server to load your settings. Check your connection and try again.'**
  String get session_Restart_unreachableText;

  /// Button under session_Restart_unreachableText: loads the server details again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get session_Restart_retryButton;

  /// Button under session_Restart_unreachableText: ends the session and goes to the login screen, where another server can be entered.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get session_Restart_logoutButton;

  /// Title of the screen listing the devices the account is currently signed in on.
  ///
  /// In en, this message translates to:
  /// **'Active sessions'**
  String get sessions_AppBar_title;

  /// No description provided for @sessions_AppType_android.
  ///
  /// In en, this message translates to:
  /// **'Android app'**
  String get sessions_AppType_android;

  /// No description provided for @sessions_AppType_ios.
  ///
  /// In en, this message translates to:
  /// **'iOS app'**
  String get sessions_AppType_ios;

  /// No description provided for @sessions_AppType_linux.
  ///
  /// In en, this message translates to:
  /// **'Linux app'**
  String get sessions_AppType_linux;

  /// No description provided for @sessions_AppType_macos.
  ///
  /// In en, this message translates to:
  /// **'macOS app'**
  String get sessions_AppType_macos;

  /// No description provided for @sessions_AppType_smart.
  ///
  /// In en, this message translates to:
  /// **'Smart device'**
  String get sessions_AppType_smart;

  /// Session row title used when the backend did not report which kind of app the session belongs to.
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get sessions_AppType_unknown;

  /// No description provided for @sessions_AppType_web.
  ///
  /// In en, this message translates to:
  /// **'Web app'**
  String get sessions_AppType_web;

  /// No description provided for @sessions_AppType_windows.
  ///
  /// In en, this message translates to:
  /// **'Windows app'**
  String get sessions_AppType_windows;

  /// Row above the session list, and title of the sheet it opens: after how long idle sessions are ended automatically. The row shows the period under it.
  ///
  /// In en, this message translates to:
  /// **'End inactive sessions'**
  String get sessions_AutoTerminate_title;

  /// Period of the inactive-sessions setting when sessions are never ended.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get sessions_AutoTerminate_never;

  /// Preset period of the inactive-sessions setting.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get sessions_AutoTerminate_oneWeek;

  /// Preset period of the inactive-sessions setting: 30 days.
  ///
  /// In en, this message translates to:
  /// **'1 month'**
  String get sessions_AutoTerminate_oneMonth;

  /// Preset period of the inactive-sessions setting: 90 days.
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get sessions_AutoTerminate_threeMonths;

  /// A period of the inactive-sessions setting that is none of the presets.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, one{{days} day} other{{days} days}}'**
  String sessions_AutoTerminate_days(int days);

  /// Choice that returns to the period the administrator set; the placeholder is that period, e.g. '3 months' or 'Never'.
  ///
  /// In en, this message translates to:
  /// **'Default ({period})'**
  String sessions_AutoTerminate_default(String period);

  /// Choice that opens a field to enter a number of days of one's own.
  ///
  /// In en, this message translates to:
  /// **'Other…'**
  String get sessions_AutoTerminate_other;

  /// Note in the inactive-sessions sheet when the installation has a limit.
  ///
  /// In en, this message translates to:
  /// **'Sessions inactive for longer than {days, plural, one{{days} day} other{{days} days}} are ended automatically. This limit is set by your administrator.'**
  String sessions_AutoTerminate_adminLimitNote(int days);

  /// Shown above the session list where the user cannot choose the period: after how long idle sessions end.
  ///
  /// In en, this message translates to:
  /// **'Inactive sessions end after {days, plural, one{{days} day} other{{days} days}}'**
  String sessions_AutoTerminate_info(int days);

  /// Title of the page "Other..." opens in the inactive-sessions sheet: a number of days of the user's own.
  ///
  /// In en, this message translates to:
  /// **'Custom period'**
  String get sessions_AutoTerminateOther_title;

  /// Label of the number field on the page "Other..." opens in the inactive-sessions sheet.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get sessions_AutoTerminateOther_label;

  /// Helper and error text of the number field: the allowed range.
  ///
  /// In en, this message translates to:
  /// **'From 1 to {max}'**
  String sessions_AutoTerminateOther_range(int max);

  /// Saves the number of days typed on the page "Other..." opens in the inactive-sessions sheet.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get sessions_AutoTerminateOther_save;

  /// No description provided for @sessions_Button_retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get sessions_Button_retry;

  /// On a watch, the red edge button that signs out every other session (the phone's 'Sign out other sessions', shortened to fit the edge).
  ///
  /// In en, this message translates to:
  /// **'Sign out others'**
  String get sessions_Watch_revokeAllOthers;

  /// Action that revokes every session except the one on this device.
  ///
  /// In en, this message translates to:
  /// **'Sign out other sessions'**
  String get sessions_Button_revokeAllOthers;

  /// No description provided for @sessions_Placeholder_empty.
  ///
  /// In en, this message translates to:
  /// **'No active sessions'**
  String get sessions_Placeholder_empty;

  /// No description provided for @sessions_Placeholder_failure.
  ///
  /// In en, this message translates to:
  /// **'Could not load the active sessions'**
  String get sessions_Placeholder_failure;

  /// No description provided for @sessions_RevokeAllConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'The other devices signed in with this account will be signed out.'**
  String get sessions_RevokeAllConfirmDialog_content;

  /// No description provided for @sessions_RevokeAllConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Sign out other sessions?'**
  String get sessions_RevokeAllConfirmDialog_title;

  /// No description provided for @sessions_RevokeConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'This device will be signed out of the account.'**
  String get sessions_RevokeConfirmDialog_content;

  /// No description provided for @sessions_RevokeConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Sign out this session?'**
  String get sessions_RevokeConfirmDialog_title;

  /// The period for inactive sessions could not be saved; the old one stays.
  ///
  /// In en, this message translates to:
  /// **'Could not change when inactive sessions end'**
  String get sessions_SnackBar_autoTerminateFailed;

  /// The administrator's limit became shorter than the chosen period while the screen was open.
  ///
  /// In en, this message translates to:
  /// **'Your administrator has changed the limit. Choose the period again.'**
  String get sessions_SnackBar_autoTerminateLimitChanged;

  /// The backend stopped letting the user choose the period for inactive sessions.
  ///
  /// In en, this message translates to:
  /// **'Choosing when inactive sessions end is no longer available'**
  String get sessions_SnackBar_autoTerminateNotSupported;

  /// Heading over the devices other than this one on the Active sessions screen, with how many there are.
  ///
  /// In en, this message translates to:
  /// **'Other devices · {count}'**
  String sessions_Section_otherDevices(int count);

  /// No description provided for @sessions_SnackBar_revokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sign out the session'**
  String get sessions_SnackBar_revokeFailed;

  /// Session row detail for a device seen within the last few minutes, in place of how long ago.
  ///
  /// In en, this message translates to:
  /// **'Active now'**
  String get sessions_Tile_activeNow;

  /// Session row detail with the app version the session was created from; shown only when it is not the version of this app.
  ///
  /// In en, this message translates to:
  /// **'App {version}'**
  String sessions_Tile_appVersion(String version);

  /// Heading over the row of the session the app itself is signed in with, which cannot be revoked here; the other rows sit under sessions_Section_otherDevices.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get sessions_Tile_currentSession;

  /// No description provided for @sessions_Tile_revokeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get sessions_Tile_revokeTooltip;

  /// No description provided for @settings_AboutText_ApplicationEmbeddedLinks.
  ///
  /// In en, this message translates to:
  /// **'Application embedded links'**
  String get settings_AboutText_ApplicationEmbeddedLinks;

  /// Button on the About screen and title of the dialog it opens: the list of capability names the backend reported.
  ///
  /// In en, this message translates to:
  /// **'Backend capabilities'**
  String get settings_AboutText_BackendCapabilities;

  /// Shown in the backend capabilities dialog when the backend reported an empty list.
  ///
  /// In en, this message translates to:
  /// **'The backend names no capabilities.'**
  String get settings_AboutBackendCapabilities_none;

  /// Under a capability name: the server has turned it off, the running app still uses it.
  ///
  /// In en, this message translates to:
  /// **'Turned off on the server - still in use until the app is started again'**
  String get settings_AboutBackendCapabilities_removedOnServer;

  /// Under a capability name: the server has turned it on, the running app does not use it yet.
  ///
  /// In en, this message translates to:
  /// **'Turned on on the server - not in use until the app is started again'**
  String get settings_AboutBackendCapabilities_addedOnServer;

  /// No description provided for @settings_AboutText_ThirdPartyLicenses.
  ///
  /// In en, this message translates to:
  /// **'Third-party licenses'**
  String get settings_AboutText_ThirdPartyLicenses;

  /// No description provided for @settings_AboutText_AppSessionIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Application session identifier'**
  String get settings_AboutText_AppSessionIdentifier;

  /// No description provided for @settings_AboutText_AppVersion.
  ///
  /// In en, this message translates to:
  /// **'App Version'**
  String get settings_AboutText_AppVersion;

  /// No description provided for @settings_AboutText_BundleVersion.
  ///
  /// In en, this message translates to:
  /// **'Bundle version'**
  String get settings_AboutText_BundleVersion;

  /// No description provided for @settings_AboutText_CoreVersion.
  ///
  /// In en, this message translates to:
  /// **'Core version'**
  String get settings_AboutText_CoreVersion;

  /// No description provided for @settings_AboutText_CoreVersionUndefined.
  ///
  /// In en, this message translates to:
  /// **'?.?.?'**
  String get settings_AboutText_CoreVersionUndefined;

  /// No description provided for @settings_AboutText_FCMPushNotificationToken.
  ///
  /// In en, this message translates to:
  /// **'FCM Push Notification Token'**
  String get settings_AboutText_FCMPushNotificationToken;

  /// No description provided for @settings_AboutText_StoreVersion.
  ///
  /// In en, this message translates to:
  /// **'Build version in the Store'**
  String get settings_AboutText_StoreVersion;

  /// No description provided for @settings_AccountDeleteConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete account?'**
  String get settings_AccountDeleteConfirmDialog_content;

  /// No description provided for @settings_AccountDeleteConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Confirm delete account'**
  String get settings_AccountDeleteConfirmDialog_title;

  /// No description provided for @settings_AccountDeleteNotSupported_message.
  ///
  /// In en, this message translates to:
  /// **'Unfortunately, your product does not support account deletion.'**
  String get settings_AccountDeleteNotSupported_message;

  /// No description provided for @settings_AppBarTitle_myAccount.
  ///
  /// In en, this message translates to:
  /// **'My account'**
  String get settings_AppBarTitle_myAccount;

  /// Accessibility name of the pencil button next to the account details on the settings screen.
  ///
  /// In en, this message translates to:
  /// **'Edit account details'**
  String get settings_SemanticsLabel_editAccount;

  /// No description provided for @settings_audioProcessing_Section_AGC_title.
  ///
  /// In en, this message translates to:
  /// **'Auto gain control'**
  String get settings_audioProcessing_Section_AGC_title;

  /// No description provided for @settings_audioProcessing_Section_AM_title.
  ///
  /// In en, this message translates to:
  /// **'Audio mirroring'**
  String get settings_audioProcessing_Section_AM_title;

  /// No description provided for @settings_audioProcessing_Section_EC_title.
  ///
  /// In en, this message translates to:
  /// **'Echo cancellation'**
  String get settings_audioProcessing_Section_EC_title;

  /// No description provided for @settings_audioProcessing_Section_HPF_title.
  ///
  /// In en, this message translates to:
  /// **'High pass filter'**
  String get settings_audioProcessing_Section_HPF_title;

  /// No description provided for @settings_audioProcessing_Section_NS_title.
  ///
  /// In en, this message translates to:
  /// **'System noise suppression'**
  String get settings_audioProcessing_Section_NS_title;

  /// No description provided for @settings_audioProcessing_Section_title.
  ///
  /// In en, this message translates to:
  /// **'Audio pre-processing'**
  String get settings_audioProcessing_Section_title;

  /// No description provided for @settings_audioProcessing_Section_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Can be used to tune audio quality for specific needs or environments. Like studio recording, or external microphone. \n\nBypass voice processing - tells system to not apply hardware voice processing (Requires app restart).'**
  String get settings_audioProcessing_Section_tooltip;

  /// Opt-in switch for RNNoise on the outgoing voice, after the platform processing
  ///
  /// In en, this message translates to:
  /// **'Extra noise reduction (RNNoise)'**
  String get settings_audioProcessing_Section_VNR_title;

  /// No description provided for @settings_audioProcessing_Section_VP_title.
  ///
  /// In en, this message translates to:
  /// **'Bypass voice processing'**
  String get settings_audioProcessing_Section_VP_title;

  /// No description provided for @settings_call_codecs_preferred_audio_default.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settings_call_codecs_preferred_audio_default;

  /// No description provided for @settings_call_codecs_preferred_audio_tip.
  ///
  /// In en, this message translates to:
  /// **'The preferred audio codec is used for audio calls. If the codec is not supported by the device, the call will be established using the next available codec.'**
  String get settings_call_codecs_preferred_audio_tip;

  /// No description provided for @settings_call_codecs_preferred_audio_title.
  ///
  /// In en, this message translates to:
  /// **'Preferred audio codec'**
  String get settings_call_codecs_preferred_audio_title;

  /// No description provided for @settings_call_codecs_preferred_video_default.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settings_call_codecs_preferred_video_default;

  /// No description provided for @settings_call_codecs_preferred_video_tip.
  ///
  /// In en, this message translates to:
  /// **'The preferred video codec is used for video calls. If the codec is not supported by the device, the call will be established using the next available codec.'**
  String get settings_call_codecs_preferred_video_tip;

  /// No description provided for @settings_call_codecs_preferred_video_title.
  ///
  /// In en, this message translates to:
  /// **'Preferred video codec'**
  String get settings_call_codecs_preferred_video_title;

  /// No description provided for @settings_certificateVerification_Section_title.
  ///
  /// In en, this message translates to:
  /// **'TURN certificate verification'**
  String get settings_certificateVerification_Section_title;

  /// No description provided for @settings_certificateVerification_Section_tooltip.
  ///
  /// In en, this message translates to:
  /// **'How the relay server\'s certificate is checked. Change this only if calls will not connect and support asked you to.'**
  String get settings_certificateVerification_Section_tooltip;

  /// No description provided for @settings_certificateVerification_verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get settings_certificateVerification_verify;

  /// No description provided for @settings_certificateVerification_disabled.
  ///
  /// In en, this message translates to:
  /// **'Do not verify'**
  String get settings_certificateVerification_disabled;

  /// No description provided for @settings_certificateVerification_warning.
  ///
  /// In en, this message translates to:
  /// **'Without verification the connection to the relay server can be intercepted. Call audio and video stay encrypted either way. Turn it back on once the server is fixed.'**
  String get settings_certificateVerification_warning;

  /// No description provided for @settings_speakerOnMinimize_Section_title.
  ///
  /// In en, this message translates to:
  /// **'Speaker when leaving the call'**
  String get settings_speakerOnMinimize_Section_title;

  /// No description provided for @settings_speakerOnMinimize_Section_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Whether an audio call moves to the loudspeaker when you leave the call screen, and back to the earpiece when you return to it.'**
  String get settings_speakerOnMinimize_Section_tooltip;

  /// On a watch, at the end of the media settings: the settings not offered there.
  ///
  /// In en, this message translates to:
  /// **'Custom quality, audio processing, video, ICE and TURN: on the phone'**
  String get settings_media_Watch_onPhone;

  /// On a watch, asked before Reset to default clears every media setting, including the ones only the phone shows.
  ///
  /// In en, this message translates to:
  /// **'Reset all media settings to default?'**
  String get settings_media_Watch_resetQuestion;

  /// No description provided for @settings_speakerOnMinimize_switch.
  ///
  /// In en, this message translates to:
  /// **'Turn the speaker on when leaving the call screen'**
  String get settings_speakerOnMinimize_switch;

  /// On a watch, closes a settings page whose other parts are not offered there, naming the part that stays on the phone.
  ///
  /// In en, this message translates to:
  /// **'{setting}: on the phone'**
  String settings_Watch_onPhone(String setting);

  /// No description provided for @settings_callerId_cancel_button.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settings_callerId_cancel_button;

  /// No description provided for @settings_callerId_defaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Default Caller ID'**
  String get settings_callerId_defaultTitle;

  /// No description provided for @settings_callerId_dialcode.
  ///
  /// In en, this message translates to:
  /// **'Dial code:'**
  String get settings_callerId_dialcode;

  /// No description provided for @settings_callerId_dialCodeMatching_title.
  ///
  /// In en, this message translates to:
  /// **'Dial code matching'**
  String get settings_callerId_dialCodeMatching_title;

  /// No description provided for @settings_callerId_duplicate_dialcode_error.
  ///
  /// In en, this message translates to:
  /// **'Please choose a different dial code, this one is already in use.'**
  String get settings_callerId_duplicate_dialcode_error;

  /// No description provided for @settings_callerId_number.
  ///
  /// In en, this message translates to:
  /// **'Number:'**
  String get settings_callerId_number;

  /// No description provided for @settings_callerId_number_hint.
  ///
  /// In en, this message translates to:
  /// **'Select a number'**
  String get settings_callerId_number_hint;

  /// No description provided for @settings_callerId_save_button.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settings_callerId_save_button;

  /// No description provided for @settings_connectionSection_title.
  ///
  /// In en, this message translates to:
  /// **'Connection and call behavior'**
  String get settings_connectionSection_title;

  /// No description provided for @settings_connectionSection_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Configure how your device handles connection setup, media negotiation, and call updates during peer-to-peer communication.'**
  String get settings_connectionSection_tooltip;

  /// No description provided for @settings_encoding_AppBar_reset_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get settings_encoding_AppBar_reset_tooltip;

  /// No description provided for @settings_encoding_Section_audio_ptime.
  ///
  /// In en, this message translates to:
  /// **'Audio target ptime: '**
  String get settings_encoding_Section_audio_ptime;

  /// No description provided for @settings_encoding_Section_audio_ptime_limit.
  ///
  /// In en, this message translates to:
  /// **'Audio ptime limit: '**
  String get settings_encoding_Section_audio_ptime_limit;

  /// No description provided for @settings_encoding_Section_bandwidth_prefix.
  ///
  /// In en, this message translates to:
  /// **'Sampling rate: '**
  String get settings_encoding_Section_bandwidth_prefix;

  /// No description provided for @settings_encoding_Section_bitrate_prefix.
  ///
  /// In en, this message translates to:
  /// **'Bitrate: '**
  String get settings_encoding_Section_bitrate_prefix;

  /// No description provided for @settings_encoding_Section_bitrate_title.
  ///
  /// In en, this message translates to:
  /// **'Codec bitrate settings'**
  String get settings_encoding_Section_bitrate_title;

  /// No description provided for @settings_encoding_Section_bitrate_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Adjust the bitrate settings for audio and video codecs, lower values will reduce the bandwidth usage but affect the quality, higher values will increase the quality but also the bandwidth usage.'**
  String get settings_encoding_Section_bitrate_tooltip;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeREMBFeedback.
  ///
  /// In en, this message translates to:
  /// **'Remove REMB feedback'**
  String get settings_encoding_Section_extra_sdp_mod_removeREMBFeedback;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeREMBFeedback_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove goog-remb RTCP feedback lines from SDP. Disables receiver-side bandwidth estimation on some endpoints.'**
  String get settings_encoding_Section_extra_sdp_mod_removeREMBFeedback_tooltip;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback.
  ///
  /// In en, this message translates to:
  /// **'Remove TWCC feedback'**
  String get settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove transport-cc RTCP feedback and the transport-wide-cc extmap from SDP. Disables transport-wide congestion control.'**
  String get settings_encoding_Section_extra_sdp_mod_removeTWCCFeedback_tooltip;

  /// No description provided for @settings_encoding_Section_rtp_extensions_title.
  ///
  /// In en, this message translates to:
  /// **'RTP Extensions'**
  String get settings_encoding_Section_rtp_extensions_title;

  /// No description provided for @settings_encoding_Section_rtp_extensions_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Disable individual RTP header extensions from SDP negotiation.'**
  String get settings_encoding_Section_rtp_extensions_tooltip;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_twcc.
  ///
  /// In en, this message translates to:
  /// **'TWCC'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_twcc;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_absSendTime.
  ///
  /// In en, this message translates to:
  /// **'Abs-Send-Time'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_absSendTime;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_playoutDelay.
  ///
  /// In en, this message translates to:
  /// **'Playout-Delay'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_playoutDelay;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_videoContentType.
  ///
  /// In en, this message translates to:
  /// **'Video-Content-Type'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoContentType;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_videoTiming.
  ///
  /// In en, this message translates to:
  /// **'Video-Timing'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoTiming;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_colorSpace.
  ///
  /// In en, this message translates to:
  /// **'Color-Space'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_colorSpace;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_audioLevel.
  ///
  /// In en, this message translates to:
  /// **'Audio-Level'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_audioLevel;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_tOffset.
  ///
  /// In en, this message translates to:
  /// **'TOffset'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_tOffset;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_videoOrientation.
  ///
  /// In en, this message translates to:
  /// **'Video-Orientation'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_videoOrientation;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_rtpStreamId.
  ///
  /// In en, this message translates to:
  /// **'RTP-Stream-ID'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_rtpStreamId;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeExtmap_repairedRtpStreamId.
  ///
  /// In en, this message translates to:
  /// **'Repaired-RTP-Stream-ID'**
  String get settings_encoding_Section_extra_sdp_mod_removeExtmap_repairedRtpStreamId;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_remapTE8.
  ///
  /// In en, this message translates to:
  /// **'Remap TE_8k code to 101'**
  String get settings_encoding_Section_extra_sdp_mod_remapTE8;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_remapTE8_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Change TE8 payload type to 101 in SDP for better compatibility with some SIP endpoints.'**
  String get settings_encoding_Section_extra_sdp_mod_remapTE8_tooltip;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps.
  ///
  /// In en, this message translates to:
  /// **'Remove static rtpmap lines'**
  String get settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove static RTP map lines for audio codecs (e.g., PCMU, PCMA) from SDP, to reduce SDP size. May help with MTU fragmentation issues on some SIP endpoints.'**
  String get settings_encoding_Section_extra_sdp_mod_removeStaticRtpmaps_tooltip;

  /// No description provided for @settings_encoding_Section_extra_sdp_mod_title.
  ///
  /// In en, this message translates to:
  /// **'Extra SDP modifications'**
  String get settings_encoding_Section_extra_sdp_mod_title;

  /// No description provided for @settings_encoding_Section_measure_hz.
  ///
  /// In en, this message translates to:
  /// **'Hz'**
  String get settings_encoding_Section_measure_hz;

  /// No description provided for @settings_encoding_Section_measure_kbps.
  ///
  /// In en, this message translates to:
  /// **'Kbps'**
  String get settings_encoding_Section_measure_kbps;

  /// No description provided for @settings_encoding_Section_measure_ms.
  ///
  /// In en, this message translates to:
  /// **'ms'**
  String get settings_encoding_Section_measure_ms;

  /// No description provided for @settings_encoding_Section_opus_bandwidth.
  ///
  /// In en, this message translates to:
  /// **'Bandwidth override: '**
  String get settings_encoding_Section_opus_bandwidth;

  /// No description provided for @settings_encoding_Section_opus_bitrate.
  ///
  /// In en, this message translates to:
  /// **'Bitrate override: '**
  String get settings_encoding_Section_opus_bitrate;

  /// No description provided for @settings_encoding_Section_opus_channels.
  ///
  /// In en, this message translates to:
  /// **'Channels mode override: '**
  String get settings_encoding_Section_opus_channels;

  /// No description provided for @settings_encoding_Section_opus_dtx.
  ///
  /// In en, this message translates to:
  /// **'DTX mode override: '**
  String get settings_encoding_Section_opus_dtx;

  /// No description provided for @settings_encoding_Section_opus_samplingRate.
  ///
  /// In en, this message translates to:
  /// **'Sampling rate override: '**
  String get settings_encoding_Section_opus_samplingRate;

  /// No description provided for @settings_encoding_Section_opus_title.
  ///
  /// In en, this message translates to:
  /// **'Opus codec tuning'**
  String get settings_encoding_Section_opus_title;

  /// No description provided for @settings_encoding_Section_opus_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Adjust the opus specific codec settings. Can be used to reduce bandwidth usage or improve audio quality'**
  String get settings_encoding_Section_opus_tooltip;

  /// No description provided for @settings_encoding_Section_packetization_title.
  ///
  /// In en, this message translates to:
  /// **'Audio packetization'**
  String get settings_encoding_Section_packetization_title;

  /// No description provided for @settings_encoding_Section_packetization_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Adjust audio packetization-time in milliseconds, can be used to reduce audio latency or fix Network MTU size issues'**
  String get settings_encoding_Section_packetization_tooltip;

  /// No description provided for @settings_encoding_Section_packetization_warning_title.
  ///
  /// In en, this message translates to:
  /// **'Warning:'**
  String get settings_encoding_Section_packetization_warning_title;

  /// No description provided for @settings_encoding_Section_packetization_warning_message.
  ///
  /// In en, this message translates to:
  /// **'Some codecs may struggle with non-default ptime values, causing audible glitches or silence. Use only if you know what you are doing.'**
  String get settings_encoding_Section_packetization_warning_message;

  /// No description provided for @settings_encoding_Section_preset.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get settings_encoding_Section_preset;

  /// No description provided for @settings_encoding_Section_preset_balance.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get settings_encoding_Section_preset_balance;

  /// No description provided for @settings_encoding_Section_preset_balance_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Balances call quality with data usage.'**
  String get settings_encoding_Section_preset_balance_tooltip;

  /// No description provided for @settings_encoding_Section_preset_eco.
  ///
  /// In en, this message translates to:
  /// **'Low bandwidth'**
  String get settings_encoding_Section_preset_eco;

  /// No description provided for @settings_encoding_Section_preset_eco_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Uses less internet data and works better on slow or unstable connections.'**
  String get settings_encoding_Section_preset_eco_tooltip;

  /// No description provided for @settings_encoding_Section_preset_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get settings_encoding_Section_preset_custom;

  /// No description provided for @settings_encoding_Section_preset_custom_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Manually adjust call quality settings.'**
  String get settings_encoding_Section_preset_custom_tooltip;

  /// No description provided for @settings_encoding_Section_preset_default.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get settings_encoding_Section_preset_default;

  /// No description provided for @settings_encoding_Section_preset_default_tooltip.
  ///
  /// In en, this message translates to:
  /// **'The default media quality settings chosen for this application. Works well for most calls'**
  String get settings_encoding_Section_preset_default_tooltip;

  /// No description provided for @settings_encoding_Section_preset_bypass.
  ///
  /// In en, this message translates to:
  /// **'Compatibility mode'**
  String get settings_encoding_Section_preset_bypass;

  /// No description provided for @settings_encoding_Section_preset_bypass_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Skips applying media quality settings and uses an unmodified call setup. Helps resolve compatibility issues.'**
  String get settings_encoding_Section_preset_bypass_tooltip;

  /// No description provided for @settings_encoding_Section_preset_full_flex.
  ///
  /// In en, this message translates to:
  /// **'Full Flex'**
  String get settings_encoding_Section_preset_full_flex;

  /// No description provided for @settings_encoding_Section_preset_quality.
  ///
  /// In en, this message translates to:
  /// **'Best quality'**
  String get settings_encoding_Section_preset_quality;

  /// No description provided for @settings_encoding_Section_preset_quality_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Provides the best audio and video quality. Requires a fast and stable internet connection.'**
  String get settings_encoding_Section_preset_quality_tooltip;

  /// No description provided for @settings_encoding_Section_preset_title.
  ///
  /// In en, this message translates to:
  /// **'Media encoding configs'**
  String get settings_encoding_Section_preset_title;

  /// No description provided for @settings_encoding_Section_preset_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Adjustment presets for audio and video codecs: lower values reduce bandwidth usage but affect quality, higher values increase quality but also bandwidth usage. The default preset holds the settings your vendor recommends for its environment.'**
  String get settings_encoding_Section_preset_tooltip;

  /// No description provided for @settings_encoding_Section_ptime_prefix.
  ///
  /// In en, this message translates to:
  /// **'Ptime: '**
  String get settings_encoding_Section_ptime_prefix;

  /// No description provided for @settings_encoding_Section_rtp_override_audio.
  ///
  /// In en, this message translates to:
  /// **'Audio profiles override'**
  String get settings_encoding_Section_rtp_override_audio;

  /// No description provided for @settings_encoding_Section_rtp_override_conference.
  ///
  /// In en, this message translates to:
  /// **'Conference audio profiles override'**
  String get settings_encoding_Section_rtp_override_conference;

  /// No description provided for @settings_encoding_Section_rtp_override_title.
  ///
  /// In en, this message translates to:
  /// **'Enable/disable and reorder RTP profiles'**
  String get settings_encoding_Section_rtp_override_title;

  /// No description provided for @settings_encoding_Section_rtp_override_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Can be used to override the audio and video rtp profiles priority order or exclude some profiles from the SDP negotiation list. This can be used to force the usage of specific codecs or exclude some codecs if they are poorly supported by the device, the network or the remote system'**
  String get settings_encoding_Section_rtp_override_tooltip;

  /// No description provided for @settings_encoding_Section_rtp_override_video.
  ///
  /// In en, this message translates to:
  /// **'Video profiles override'**
  String get settings_encoding_Section_rtp_override_video;

  /// No description provided for @settings_encoding_Section_rtp_override_warning_message.
  ///
  /// In en, this message translates to:
  /// **'Overriding may affect the compatibility with other devices or media systems and cause call errors, use only if you know what you are doing.'**
  String get settings_encoding_Section_rtp_override_warning_message;

  /// No description provided for @settings_encoding_Section_rtp_override_warning_title.
  ///
  /// In en, this message translates to:
  /// **'Warning:'**
  String get settings_encoding_Section_rtp_override_warning_title;

  /// No description provided for @settings_encoding_Section_target_audio_bitrate.
  ///
  /// In en, this message translates to:
  /// **'Audio target bitrate: '**
  String get settings_encoding_Section_target_audio_bitrate;

  /// No description provided for @settings_encoding_Section_target_video_bitrate.
  ///
  /// In en, this message translates to:
  /// **'Video target bitrate: '**
  String get settings_encoding_Section_target_video_bitrate;

  /// No description provided for @settings_encoding_Section_value_auto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settings_encoding_Section_value_auto;

  /// No description provided for @settings_encoding_Section_value_disable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get settings_encoding_Section_value_disable;

  /// No description provided for @settings_encoding_Section_value_enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get settings_encoding_Section_value_enable;

  /// No description provided for @settings_encoding_Section_value_mono.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get settings_encoding_Section_value_mono;

  /// No description provided for @settings_encoding_Section_value_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settings_encoding_Section_value_off;

  /// No description provided for @settings_encoding_Section_value_on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get settings_encoding_Section_value_on;

  /// No description provided for @settings_encoding_Section_value_stereo.
  ///
  /// In en, this message translates to:
  /// **'Stereo'**
  String get settings_encoding_Section_value_stereo;

  /// No description provided for @settings_iceSettings_Section_netfilter_skipv4.
  ///
  /// In en, this message translates to:
  /// **'Skip IPv4 candidates'**
  String get settings_iceSettings_Section_netfilter_skipv4;

  /// No description provided for @settings_iceSettings_Section_netfilter_skipv6.
  ///
  /// In en, this message translates to:
  /// **'Skip IPv6 candidates'**
  String get settings_iceSettings_Section_netfilter_skipv6;

  /// No description provided for @settings_iceSettings_Section_netfilter_title.
  ///
  /// In en, this message translates to:
  /// **'Network protocol'**
  String get settings_iceSettings_Section_netfilter_title;

  /// No description provided for @settings_iceSettings_Section_noskip.
  ///
  /// In en, this message translates to:
  /// **'No filtering'**
  String get settings_iceSettings_Section_noskip;

  /// No description provided for @settings_iceSettings_Section_title.
  ///
  /// In en, this message translates to:
  /// **'ICE candidates filtering'**
  String get settings_iceSettings_Section_title;

  /// No description provided for @settings_iceSettings_Section_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter ICE candidates based on the network preferences may help to avoid network issues'**
  String get settings_iceSettings_Section_tooltip;

  /// No description provided for @settings_iceSettings_Section_trfilter_skipTcp.
  ///
  /// In en, this message translates to:
  /// **'Skip TCP candidates'**
  String get settings_iceSettings_Section_trfilter_skipTcp;

  /// No description provided for @settings_iceSettings_Section_trfilter_skipUdp.
  ///
  /// In en, this message translates to:
  /// **'Skip UDP candidates'**
  String get settings_iceSettings_Section_trfilter_skipUdp;

  /// No description provided for @settings_iceSettings_Section_trfilter_title.
  ///
  /// In en, this message translates to:
  /// **'Transport protocol'**
  String get settings_iceSettings_Section_trfilter_title;

  /// Subtitle of the account registration toggle while the server is out of reach, so the setting cannot be read or changed.
  ///
  /// In en, this message translates to:
  /// **'Needs connection'**
  String get settings_ListViewTileSubtitle_registeredNeedsConnection;

  /// Subtitle of the account registration toggle when it is switched off, explaining that incoming calls are rejected.
  ///
  /// In en, this message translates to:
  /// **'Incoming calls are rejected'**
  String get settings_ListViewTileSubtitle_registeredOff;

  /// Subtitle of the account registration toggle when it is switched on, explaining that the account can receive calls.
  ///
  /// In en, this message translates to:
  /// **'Account can receive calls'**
  String get settings_ListViewTileSubtitle_registeredOn;

  /// Subtitle of the account registration toggle while the change is being sent to the server.
  ///
  /// In en, this message translates to:
  /// **'Updating...'**
  String get settings_ListViewTileSubtitle_registeredUpdating;

  /// Subtitle of the account registration toggle while the app is still connecting, so the setting is not confirmed yet.
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection...'**
  String get settings_ListViewTileSubtitle_registeredWaitingForConnection;

  /// No description provided for @settings_ListViewTileTitle_about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settings_ListViewTileTitle_about;

  /// No description provided for @settings_ListViewTileTitle_accountDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settings_ListViewTileTitle_accountDelete;

  /// A row of the settings list that opens the settings of message attachments: automatic download and the files kept on the device.
  ///
  /// In en, this message translates to:
  /// **'Message attachments'**
  String get settings_ListViewTileTitle_attachments;

  /// No description provided for @settings_ListViewTileTitle_call_codecs.
  ///
  /// In en, this message translates to:
  /// **'Call codecs'**
  String get settings_ListViewTileTitle_call_codecs;

  /// No description provided for @settings_ListViewTileTitle_cacheManagement.
  ///
  /// In en, this message translates to:
  /// **'Storage & cache'**
  String get settings_ListViewTileTitle_cacheManagement;

  /// No description provided for @settings_ListViewTileTitle_callerId.
  ///
  /// In en, this message translates to:
  /// **'Caller ID'**
  String get settings_ListViewTileTitle_callerId;

  /// No description provided for @settings_ListViewTileTitle_encoding.
  ///
  /// In en, this message translates to:
  /// **'Media encoding'**
  String get settings_ListViewTileTitle_encoding;

  /// No description provided for @settings_ListViewTileTitle_features.
  ///
  /// In en, this message translates to:
  /// **'SERVICES'**
  String get settings_ListViewTileTitle_features;

  /// No description provided for @settings_ListViewTileTitle_help.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get settings_ListViewTileTitle_help;

  /// No description provided for @settings_ListViewTileTitle_language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settings_ListViewTileTitle_language;

  /// No description provided for @settings_ListViewTileTitle_logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get settings_ListViewTileTitle_logout;

  /// No description provided for @settings_ListViewTileTitle_logRecordsConsole.
  ///
  /// In en, this message translates to:
  /// **'Log records console'**
  String get settings_ListViewTileTitle_logRecordsConsole;

  /// No description provided for @settings_ListViewTileTitle_mediaSettings.
  ///
  /// In en, this message translates to:
  /// **'Media settings'**
  String get settings_ListViewTileTitle_mediaSettings;

  /// No description provided for @settings_ListViewTileTitle_network.
  ///
  /// In en, this message translates to:
  /// **'Network settings'**
  String get settings_ListViewTileTitle_network;

  /// No description provided for @settings_ListViewTileTitle_presence.
  ///
  /// In en, this message translates to:
  /// **'SIP Presence'**
  String get settings_ListViewTileTitle_presence;

  /// No description provided for @settings_ListViewTileTitle_registered.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get settings_ListViewTileTitle_registered;

  /// No description provided for @settings_ListViewTileTitle_self_config.
  ///
  /// In en, this message translates to:
  /// **'Self-config page'**
  String get settings_ListViewTileTitle_self_config;

  /// Title of the settings row that opens the call center queues.
  ///
  /// In en, this message translates to:
  /// **'Call center'**
  String get settings_ListViewTileTitle_callCenter;

  /// No description provided for @settings_ListViewTileTitle_sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get settings_ListViewTileTitle_sessions;

  /// No description provided for @settings_ListViewTileTitle_settings.
  ///
  /// In en, this message translates to:
  /// **'SETTINGS'**
  String get settings_ListViewTileTitle_settings;

  /// No description provided for @settings_ListViewTileTitle_termsConditions.
  ///
  /// In en, this message translates to:
  /// **'Terms and conditions'**
  String get settings_ListViewTileTitle_termsConditions;

  /// No description provided for @settings_ListViewTileTitle_themeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get settings_ListViewTileTitle_themeMode;

  /// No description provided for @settings_ListViewTileTitle_toolbox.
  ///
  /// In en, this message translates to:
  /// **'TOOLBOX'**
  String get settings_ListViewTileTitle_toolbox;

  /// No description provided for @settings_ListViewTileTitle_voicemail.
  ///
  /// In en, this message translates to:
  /// **'Voicemail'**
  String get settings_ListViewTileTitle_voicemail;

  /// No description provided for @settings_LogoutConfirmDialog_content.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to logout?'**
  String get settings_LogoutConfirmDialog_content;

  /// No description provided for @settings_LogoutConfirmDialog_title.
  ///
  /// In en, this message translates to:
  /// **'Confirm logout'**
  String get settings_LogoutConfirmDialog_title;

  /// No description provided for @settings_missingMicrophoneIndicator_title.
  ///
  /// In en, this message translates to:
  /// **'Missing microphone permission. Unable to make calls.'**
  String get settings_missingMicrophoneIndicator_title;

  /// On a watch, the row under the two ways incoming calls are delivered: opens both explanations as a page of text.
  ///
  /// In en, this message translates to:
  /// **'How they differ'**
  String get settings_network_Watch_howTheyDiffer;

  /// No description provided for @settings_network_incomingCallType_activate.
  ///
  /// In en, this message translates to:
  /// **'Use this method'**
  String get settings_network_incomingCallType_activate;

  /// No description provided for @settings_network_incomingCallType_active.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get settings_network_incomingCallType_active;

  /// No description provided for @settings_network_incomingCallType_inactive.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settings_network_incomingCallType_inactive;

  /// No description provided for @settings_network_incomingCallType_onThisNetwork.
  ///
  /// In en, this message translates to:
  /// **'On this network'**
  String get settings_network_incomingCallType_onThisNetwork;

  /// No description provided for @settings_network_incomingCallType_pushNotification_description.
  ///
  /// In en, this message translates to:
  /// **'When the app is not in use, it stops running and consumes minimal resources, which helps conserve battery life. During an incoming call, the server sends a push notification to the phone, prompting the mobile operating system to launch the app to handle the call. However, this method does not guarantee that all calls will be received. If the phone has been inactive for an extended period, some versions of Android may limit push notifications, potentially causing you to miss an incoming call.'**
  String get settings_network_incomingCallType_pushNotification_description;

  /// No description provided for @settings_network_incomingCallType_pushNotification_summary.
  ///
  /// In en, this message translates to:
  /// **'Wakes the app for a call.'**
  String get settings_network_incomingCallType_pushNotification_summary;

  /// No description provided for @settings_network_incomingCallType_pushNotification_title.
  ///
  /// In en, this message translates to:
  /// **'Push Notification'**
  String get settings_network_incomingCallType_pushNotification_title;

  /// No description provided for @settings_network_incomingCallType_socket_description.
  ///
  /// In en, this message translates to:
  /// **'The app continues running in the background and always maintains an active connection to the server. This increases the chances of receiving an incoming call but may drain the battery more quickly.'**
  String get settings_network_incomingCallType_socket_description;

  /// Content of the dialog shown when the user selects the persistent connection: the app reconnects after a restart by itself, unless the phone keeps apps from starting on their own.
  ///
  /// In en, this message translates to:
  /// **'The app reconnects on its own after your phone restarts. Some phones keep apps from starting on their own after a restart: if incoming calls stop arriving after a restart, allow the app to start automatically in your phone\'s battery or app launch settings, or open the app once.'**
  String get settings_network_incomingCallType_socket_reminder;

  /// No description provided for @settings_network_incomingCallType_socket_summary.
  ///
  /// In en, this message translates to:
  /// **'Keeps its own connection to the server.'**
  String get settings_network_incomingCallType_socket_summary;

  /// No description provided for @settings_network_incomingCallType_socket_title.
  ///
  /// In en, this message translates to:
  /// **'Persistent Connection to the Server'**
  String get settings_network_incomingCallType_socket_title;

  /// No description provided for @settings_network_incomingCallType_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get settings_network_incomingCallType_status;

  /// No description provided for @settings_network_incomingCallType_title.
  ///
  /// In en, this message translates to:
  /// **'Incoming Call Delivery'**
  String get settings_network_incomingCallType_title;

  /// Shown in an error snackbar when a register-status request fails: an explicit refresh of the account registration setting, or a change of it (in which case the switch also rolls back to its previous value).
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server - please try again'**
  String get settings_registerStatusSnackBar_requestFailed;

  /// Shown in a snackbar when the user taps the account registration toggle while the server is out of reach. Offers a shortcut to the diagnostic screen.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server - this setting can\'t be changed now'**
  String get settings_registerStatusSnackBar_unavailable;

  /// No description provided for @settings_videoCapturing_Section_framerate_prefix.
  ///
  /// In en, this message translates to:
  /// **'frames: '**
  String get settings_videoCapturing_Section_framerate_prefix;

  /// No description provided for @settings_videoCapturing_Section_framerate_title.
  ///
  /// In en, this message translates to:
  /// **'Image framerate'**
  String get settings_videoCapturing_Section_framerate_title;

  /// No description provided for @settings_videoCapturing_Section_resolution_prefix.
  ///
  /// In en, this message translates to:
  /// **'vertical points: '**
  String get settings_videoCapturing_Section_resolution_prefix;

  /// No description provided for @settings_videoCapturing_Section_resolution_title.
  ///
  /// In en, this message translates to:
  /// **'Image resolution'**
  String get settings_videoCapturing_Section_resolution_title;

  /// No description provided for @settings_videoCapturing_Section_title.
  ///
  /// In en, this message translates to:
  /// **'Video capturing'**
  String get settings_videoCapturing_Section_title;

  /// No description provided for @settings_videoCapturing_Section_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Can be used to tune video quality for specific needs or environments.'**
  String get settings_videoCapturing_Section_tooltip;

  /// No description provided for @settings_videoOffer_option_ignore.
  ///
  /// In en, this message translates to:
  /// **'Respond without video\nNo track will be added unless negotiated later.'**
  String get settings_videoOffer_option_ignore;

  /// No description provided for @settings_videoOffer_option_includeInactive.
  ///
  /// In en, this message translates to:
  /// **'Include inactive video track\nEnsures compatibility with video offers for future activation.'**
  String get settings_videoOffer_option_includeInactive;

  /// No description provided for @settings_videoOffer_title.
  ///
  /// In en, this message translates to:
  /// **'Determine how this device responds to an offer that includes video.'**
  String get settings_videoOffer_title;

  /// Shown when the signaling/core server cannot understand the client's request (e.g. malformed or ambiguous signaling payload, missing required fields, or protocol mismatch). Suggest the user retry the action, ensure the app is up to date, check network connectivity, and contact their administrator or support with details if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t understand your request.'**
  String get signalingResponseCode_ambiguousRequest;

  /// Shown when the remote user is busy on all devices (busy everywhere). Suggest the user try again later, call from a different line or device, leave a voicemail if available, and contact their administrator or the recipient if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'The user you\'re trying to reach is busy. Please try again later.'**
  String get signalingResponseCode_busyEverywhere;

  /// Shown when the signaling/core server receives a request referring to a call or transaction that does not exist (e.g. stale dialog ID, already finished call, or invalid reference). Suggest the user refresh the call list, retry the action, and contact their administrator or the recipient with details if the problem persists.
  ///
  /// In en, this message translates to:
  /// **'The call does not exist.'**
  String get signalingResponseCode_callNotExist;

  /// Shown when the remote party explicitly declined the call. Suggest the user try calling again later, use a different line or contact the recipient by other means; if the problem persists, contact the administrator.
  ///
  /// In en, this message translates to:
  /// **'The call was declined.'**
  String get signalingResponseCode_declineCall;

  /// Shown when Janus or the signaling server cannot attach a plugin (e.g. missing plugin, resource allocation failure, or protocol mismatch). Typical cause: misconfigured plugin, server error, or unsupported request.
  ///
  /// In en, this message translates to:
  /// **'We had trouble connecting a feature. Please try again later.'**
  String get signalingResponseCode_errorAttachingPlugin;

  /// Shown when Janus or the signaling server fails to detach a plugin. Typical causes: plugin not found, session already closed, or internal server error.
  ///
  /// In en, this message translates to:
  /// **'We had trouble disconnecting a feature. Please try again later.'**
  String get signalingResponseCode_errorDetachingPlugin;

  /// Shown when the app cannot send a signaling or media message via WebRTC/Janus. Conditions: network interruption, invalid session handle, or transport layer failure.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send your message. Check your network and try again.'**
  String get signalingResponseCode_errorSendingMessage;

  /// Shown when the signaling backend cannot determine a valid routing path for the call or message. Typical cause: no available trunk/route, misconfigured PBX, or backend reply without routes.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find a route to complete your request. Please try again later.'**
  String get signalingResponseCode_exchangeRoutingError;

  /// Shown when the referenced Janus handle or session does not exist (e.g. invalid handle ID, already destroyed session).
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find what you were looking for. Please try again.'**
  String get signalingResponseCode_handleNotFound;

  /// Shown when the remote endpoint cannot accept the session due to incompatible codecs, media types, or unsupported feature. SIP equivalent: 488 Not Acceptable Here.
  ///
  /// In en, this message translates to:
  /// **'The destination you\'re trying to reach is incompatible.'**
  String get signalingResponseCode_incompatibleDestination;

  /// Shown when a request contains an unsupported or invalid element type in signaling payload. Typical cause: malformed API request.
  ///
  /// In en, this message translates to:
  /// **'Something isn\'t quite right. Please try again.'**
  String get signalingResponseCode_invalidElementType;

  /// Shown when the signaling server cannot parse the JSON payload. Cause: malformed JSON or protocol violation.
  ///
  /// In en, this message translates to:
  /// **'There was an error processing your data. Please try again.'**
  String get signalingResponseCode_invalidJson;

  /// Shown when a JSON object in the request is syntactically valid but contains invalid fields or values (e.g. wrong types or missing mandatory keys).
  ///
  /// In en, this message translates to:
  /// **'Some of the information provided was not valid. Please double-check and try again.'**
  String get signalingResponseCode_invalidJsonObject;

  /// Shown when a dialed phone number is not in a valid format. Typical cause: non-numeric input, missing country code, or format not supported by SIP/PBX.
  ///
  /// In en, this message translates to:
  /// **'Invalid number format'**
  String get signalingResponseCode_invalidNumberFormat;

  /// Shown when the signaling request points to an invalid or unsupported path/endpoint in the server.
  ///
  /// In en, this message translates to:
  /// **'The requested action isn\'t available. Please try a different option.'**
  String get signalingResponseCode_invalidPath;

  /// Shown when the Session Description Protocol (SDP) in an offer/answer is invalid or not supported. Common in WebRTC/SIP interop failures.
  ///
  /// In en, this message translates to:
  /// **'We encountered a technical error. Please try again later.'**
  String get signalingResponseCode_invalidSdp;

  /// Shown when the specified media stream cannot be found or is not available (e.g. stream ID mismatch or closed track).
  ///
  /// In en, this message translates to:
  /// **'The requested stream isn\'t available. Please try again.'**
  String get signalingResponseCode_invalidStream;

  /// Shown when the signaling server detects a routing loop (call requests bouncing back). SIP equivalent: 482 Loop Detected.
  ///
  /// In en, this message translates to:
  /// **'We detected a loop in the call. Please try again.'**
  String get signalingResponseCode_loopDetected;

  /// Shown when a signaling request lacks a mandatory parameter or field. Typical cause: client bug or malformed request.
  ///
  /// In en, this message translates to:
  /// **'Required information is missing. Please fill in all required fields.'**
  String get signalingResponseCode_missingMandatoryElement;

  /// Shown when the server expects a request object but none is provided. Cause: client-side error or protocol violation.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong with your request. Please try again.'**
  String get signalingResponseCode_missingRequest;

  /// Generic error when no specific cause is indicated by signaling or hangup. FreeSWITCH cause: NORMAL_UNSPECIFIED.
  ///
  /// In en, this message translates to:
  /// **'An error occurred. Please try again later.'**
  String get signalingResponseCode_normalUnspecified;

  /// Shown when the remote endpoint or server refuses the session due to unsupported media or policy. SIP 488 Not Acceptable Here.
  ///
  /// In en, this message translates to:
  /// **'The call was marked as not acceptable. Please check your outbound routes!'**
  String get signalingResponseCode_notAcceptable;

  /// Shown when the signaling server temporarily rejects new sessions. Cause: server overload, maintenance, or resource limits.
  ///
  /// In en, this message translates to:
  /// **'We\'re not able to start new sessions at the moment. Please try later.'**
  String get signalingResponseCode_notAcceptingNewSessions;

  /// Shown when the backend does not return any routing information for the request. Condition: misconfigured routing tables or no available trunks.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find a route to complete your request. Please try again later.'**
  String get signalingResponseCode_notFoundRoutesInReplyFromBE;

  /// Shown when the requested Janus plugin is not found or unavailable. Cause: wrong plugin name, not loaded on server, or removed.
  ///
  /// In en, this message translates to:
  /// **'A required component is missing. Please try restarting the app.'**
  String get signalingResponseCode_pluginNotFound;

  /// Shown when the call request is rejected by an intermediary (e.g. proxy, SBC, or policy server) before reaching the recipient. SIP 603 Decline or similar.
  ///
  /// In en, this message translates to:
  /// **'Call rejected'**
  String get signalingResponseCode_rejected;

  /// Shown when a signaling request was terminated prematurely. SIP 487 Request Terminated, often due to caller cancelling before answer.
  ///
  /// In en, this message translates to:
  /// **'Your request was terminated. Please try again.'**
  String get signalingResponseCode_requestTerminated;

  /// Shown when trying to create or reuse a session ID that is already active. Condition: duplicate session identifiers.
  ///
  /// In en, this message translates to:
  /// **'This session is already active. Try using a different session.'**
  String get signalingResponseCode_sessionIdInUse;

  /// Shown when the server cannot locate the referenced session. Cause: expired session, invalid ID, or user logged out.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be found. Please sign in and try again.'**
  String get signalingResponseCode_sessionNotFound;

  /// Shown when the request is missing a valid authentication token. Cause: expired or invalid token.
  ///
  /// In en, this message translates to:
  /// **'Your access token is missing or invalid. Please sign in again.'**
  String get signalingResponseCode_tokenNotFound;

  /// Shown when a transport-level error occurs (e.g. WebSocket disconnect, DTLS failure, or ICE transport issue).
  ///
  /// In en, this message translates to:
  /// **'A connection issue occurred. Please check your network and try again.'**
  String get signalingResponseCode_transportSpecificError;

  /// Category for errors where the call is terminated. Causes include normal hangup, busy, declined, or signaling errors.
  ///
  /// In en, this message translates to:
  /// **'The call was ended.'**
  String get signalingResponseCodeType_callHangup;

  /// Category for errors related to Janus plugins (attach, detach, plugin not found).
  ///
  /// In en, this message translates to:
  /// **'A required feature isn\'t working properly. Try restarting the app.'**
  String get signalingResponseCodeType_plugin;

  /// Category for errors caused by malformed or unsupported requests in signaling.
  ///
  /// In en, this message translates to:
  /// **'There\'s an issue with your request. Please try again.'**
  String get signalingResponseCodeType_request;

  /// Category for errors related to sessions (session not found, session ID in use).
  ///
  /// In en, this message translates to:
  /// **'There\'s an issue with your session. Please sign in again or restart the app.'**
  String get signalingResponseCodeType_session;

  /// Category for authentication token errors (missing, expired, or invalid).
  ///
  /// In en, this message translates to:
  /// **'Your access token isn\'t valid. Please sign in again.'**
  String get signalingResponseCodeType_token;

  /// Category for transport-level errors (network, WebSocket, ICE, DTLS).
  ///
  /// In en, this message translates to:
  /// **'We\'re having trouble communicating with the server. Please check your connection and try again.'**
  String get signalingResponseCodeType_transport;

  /// Category for unauthorized requests. Cause: missing/invalid credentials or insufficient permissions.
  ///
  /// In en, this message translates to:
  /// **'You do not have the proper authorization. Please sign in or contact support.'**
  String get signalingResponseCodeType_unauthorized;

  /// Category for unknown or unspecified signaling errors.
  ///
  /// In en, this message translates to:
  /// **'An unexpected issue occurred. Please try again later.'**
  String get signalingResponseCodeType_unknown;

  /// Category for WebRTC-specific errors (SDP, ICE, DTLS, media negotiation).
  ///
  /// In en, this message translates to:
  /// **'There\'s an issue with the call connection. Please hang up and try again.'**
  String get signalingResponseCodeType_webrtc;

  /// Shown when user lacks permission for a specific feature or action. Equivalent to SIP 403 Forbidden.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to access this feature. Please contact support if you believe this is an error.'**
  String get signalingResponseCode_unauthorizedAccess;

  /// Shown when a request fails authorization. Cause: invalid token, expired session, or insufficient rights.
  ///
  /// In en, this message translates to:
  /// **'Your request could not be authorized. Please try signing in again.'**
  String get signalingResponseCode_unauthorizedRequest;

  /// Shown when the server receives a response it did not expect (e.g. wrong transaction state).
  ///
  /// In en, this message translates to:
  /// **'We got an unexpected response. Please try again.'**
  String get signalingResponseCode_unexpectedAnswer;

  /// Generic catch-all error for unexpected signaling issues with no specific classification.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred. Please try again later.'**
  String get signalingResponseCode_unknownError;

  /// Shown when the signaling server cannot recognize the request type. Cause: unsupported or unknown request.
  ///
  /// In en, this message translates to:
  /// **'We didn\'t recognize that request. Please try again or contact support.'**
  String get signalingResponseCode_unknownRequest;

  /// Shown when a JSEP (SDP offer/answer) type is not supported by the signaling/WebRTC stack. Cause: unsupported media action.
  ///
  /// In en, this message translates to:
  /// **'This action isn\'t supported by your current setup.'**
  String get signalingResponseCode_unsupportedJsepType;

  /// Shown when the call is flagged as unwanted by the recipient or network. SIP 607 Unwanted.
  ///
  /// In en, this message translates to:
  /// **'The recipient marked the call as unwanted.'**
  String get signalingResponseCode_unwanted;

  /// Shown when the callee is busy (SIP 486 Busy Here).
  ///
  /// In en, this message translates to:
  /// **'User busy'**
  String get signalingResponseCode_userBusy;

  /// Shown when the dialed user is not registered or does not exist in the PBX. SIP 404 Not Found.
  ///
  /// In en, this message translates to:
  /// **'User does not exist'**
  String get signalingResponseCode_userNotExist;

  /// Generic neutral fallback shown when an outgoing call fails for an unrecognized reason.
  ///
  /// In en, this message translates to:
  /// **'Unable to complete the call.'**
  String get signalingResponseCode_unableToComplete;

  /// Shown when the server refuses an outgoing call because the account has not enough funds (the hangup named the cause payment_required).
  ///
  /// In en, this message translates to:
  /// **'There are not enough funds on your account to make this call.'**
  String get signalingResponseCode_paymentRequired;

  /// Shown when the server refuses an outgoing call because the dialed destination is not covered by the account's tariff (the hangup named the cause destination_not_covered).
  ///
  /// In en, this message translates to:
  /// **'Calls to this number are not covered by your tariff plan.'**
  String get signalingResponseCode_destinationNotCovered;

  /// Shown when a WebRTC operation is attempted in an invalid state (e.g. sending media before offer/answer exchange).
  ///
  /// In en, this message translates to:
  /// **'A call-related error occurred. Please hang up and try again.'**
  String get signalingResponseCode_wrongWebrtcState;

  /// Shown when a socket connection attempt is explicitly refused by the server. Context: initial connection setup. Typical causes: server not running, port closed, or firewall rejecting the request.
  ///
  /// In en, this message translates to:
  /// **'Connection Refused'**
  String get socketError_connectionRefused;

  /// Extended explanation for Connection Refused. Helps user understand that the issue is likely on the server side (down, rejecting, or blocked).
  ///
  /// In en, this message translates to:
  /// **'The server refused the connection. The server may be down or rejecting requests. Please try again later.'**
  String get socketError_connectionRefusedDescription;

  /// Shown when an established connection is forcibly closed by the remote server. Typical causes: server restart, protocol mismatch, or network interruption.
  ///
  /// In en, this message translates to:
  /// **'Connection Reset'**
  String get socketError_connectionReset;

  /// Extended explanation for Connection Reset. Informs user that the session was dropped by the server or network mid-communication.
  ///
  /// In en, this message translates to:
  /// **'The connection was reset by the server. Please try again.'**
  String get socketError_connectionResetDescription;

  /// Shown when a connection attempt takes too long without response. Typical causes: unstable internet, blocked ports, or server overload.
  ///
  /// In en, this message translates to:
  /// **'Connection Timed Out'**
  String get socketError_connectionTimedOut;

  /// Extended explanation for Connection Timed Out. User-facing guidance to check internet connection and retry.
  ///
  /// In en, this message translates to:
  /// **'The connection has timed out. This might happen due to a slow or unstable internet connection. Please check your connection and try again.'**
  String get socketError_connectionTimedOutDescription;

  /// Generic socket/network error message shown when no specific error mapping is available.
  ///
  /// In en, this message translates to:
  /// **'Network Error'**
  String get socketError_default;

  /// Extended explanation for generic network error with an error code placeholder. Helps support/debugging.
  ///
  /// In en, this message translates to:
  /// **'An unexpected network error occurred (Error code: {errorCode}). This might be caused by network issues or server problems. Please try again later.'**
  String socketError_defaultDescription(int? errorCode);

  /// Shown when the device cannot reach any network. Typical causes: no active internet connection, airplane mode, firewall, or DNS misconfiguration.
  ///
  /// In en, this message translates to:
  /// **'Network Unreachable'**
  String get socketError_networkUnreachable;

  /// Extended explanation for Network Unreachable. User guidance for common scenarios (weak Wi-Fi, firewall, DNS issues).
  ///
  /// In en, this message translates to:
  /// **'The network is unreachable. This could be due to a weak internet connection, network restrictions such as firewalls, or incorrect DNS settings. If you\'re on a work or restricted network, please contact your network administrator or try using a different network.'**
  String get socketError_networkUnreachableDescription;

  /// Shown when the client can reach the internet but not the specific server. Typical causes: server downtime, incorrect server address, or blocked route.
  ///
  /// In en, this message translates to:
  /// **'The server is unreachable due to network issues'**
  String get socketError_serverUnreachable;

  /// Extended explanation for Server Unreachable. Suggests user verify internet connectivity and server status.
  ///
  /// In en, this message translates to:
  /// **'The server is unreachable. This could be due to no internet connection or server maintenance. Please check your internet connection and try again.'**
  String get socketError_serverUnreachableDescription;

  /// No description provided for @system_notifications_screen_list_empty.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get system_notifications_screen_list_empty;

  /// On a watch, asked before a notification is deleted by a long press on it.
  ///
  /// In en, this message translates to:
  /// **'Delete this notification?'**
  String get system_notifications_Watch_deleteQuestion;

  /// On a watch, under 'Delete this notification?': what deleting it means.
  ///
  /// In en, this message translates to:
  /// **'It is deleted from your account, not only from this watch.'**
  String get system_notifications_Watch_deleteContent;

  /// No description provided for @system_notifications_screen_title.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get system_notifications_screen_title;

  /// Body of the question asked before every notification stored on the device is deleted; says they go from the account, not just the device.
  ///
  /// In en, this message translates to:
  /// **'They will be deleted from your account, not only from this device. This cannot be undone.'**
  String get system_notifications_Dialog_deleteAllContent;

  /// Title of the question asked before deleting every notification stored on the device; carries how many.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Delete {count} notification?} other{Delete {count} notifications?}}'**
  String system_notifications_Dialog_deleteAllTitle(int count);

  /// Screen reader action on a notification row that deletes it, the same as swiping it away.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get system_notifications_SemanticsAction_delete;

  /// Name of the header button that deletes every notification stored on the device.
  ///
  /// In en, this message translates to:
  /// **'Delete all notifications'**
  String get system_notifications_SemanticsLabel_deleteAll;

  /// No description provided for @themeMode_dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeMode_dark;

  /// No description provided for @themeMode_light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeMode_light;

  /// No description provided for @themeMode_system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeMode_system;

  /// Shown during autoprovisioning when the provided configuration token is invalid or expired. The server rejects the request, and the user must obtain a new configuration link.
  ///
  /// In en, this message translates to:
  /// **'The autoconfiguration credentials were rejected by the server. Please request a new configuration link'**
  String get undefined_autoprovision_invalidToken;

  /// Dialog title displayed when autoprovisioning fails due to an invalid or expired configuration token.
  ///
  /// In en, this message translates to:
  /// **'Invalid configuration'**
  String get undefined_autoprovision_invalidToken_title;

  /// Shown when the app attempts to open a stack screen or feature that is not supported in the current build or environment. Suggests contacting the administrator for clarification.
  ///
  /// In en, this message translates to:
  /// **'Feature not supported. Please contact the administrator.'**
  String get undefined_stackScreenNotSupported;

  /// Dialog title displayed when a requested feature or stack screen is not supported in the current app configuration.
  ///
  /// In en, this message translates to:
  /// **'Feature not supported'**
  String get undefined_stackScreenNotSupported_title;

  /// Using in agreement checkbox as a mask for the URL
  ///
  /// In en, this message translates to:
  /// **'The terms and conditions of the agreement'**
  String get user_agreement_agrement_link;

  /// No description provided for @user_agreement_button_text.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get user_agreement_button_text;

  /// Opens the terms where the link cannot sit inside the consent sentence (a watch face).
  ///
  /// In en, this message translates to:
  /// **'Read the terms'**
  String get user_agreement_terms_button_text;

  /// The terms consent where only a short label fits (a watch face); the full sentence with the link is the checkbox text on a phone. It keeps the statement that the terms were read.
  ///
  /// In en, this message translates to:
  /// **'I have read and accept the terms'**
  String get user_agreement_toggle_text;

  /// No description provided for @user_agreement_checkbox_text.
  ///
  /// In en, this message translates to:
  /// **'I have read the {url} and consent to its terms.'**
  String user_agreement_checkbox_text(Object url);

  /// No description provided for @user_agreement_description.
  ///
  /// In en, this message translates to:
  /// **'Welcome to {appName}'**
  String user_agreement_description(Object appName);

  /// No description provided for @validationBlankError.
  ///
  /// In en, this message translates to:
  /// **'Please enter a value'**
  String get validationBlankError;

  /// No description provided for @voicemail_Cache_description.
  ///
  /// In en, this message translates to:
  /// **'Playing a voicemail keeps a local copy of its audio for instant replays. Clearing frees up space; the audio is downloaded again the next time a message is played.'**
  String get voicemail_Cache_description;

  /// No description provided for @voicemail_Cache_title.
  ///
  /// In en, this message translates to:
  /// **'Voicemail audio'**
  String get voicemail_Cache_title;

  /// No description provided for @voicemail_Description_notSupported.
  ///
  /// In en, this message translates to:
  /// **'The voicemail feature is not supported by your core. Please contact your administrator for more information.'**
  String get voicemail_Description_notSupported;

  /// Warns that deleting a voicemail for good cannot be undone.
  ///
  /// In en, this message translates to:
  /// **'This message will be removed from your mailbox and cannot be restored.'**
  String get voicemail_Dialog_deletePermanentlyContent;

  /// No description provided for @voicemail_Dialog_deletePermanentlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently?'**
  String get voicemail_Dialog_deletePermanentlyTitle;

  /// No description provided for @voicemail_Dialog_deleteSelectedContent.
  ///
  /// In en, this message translates to:
  /// **'Selected voicemails will be permanently deleted. Do you want to continue?'**
  String get voicemail_Dialog_deleteSelectedContent;

  /// Warns that deleting the picked voicemails for good cannot be undone.
  ///
  /// In en, this message translates to:
  /// **'The selected messages will be removed from your mailbox and cannot be restored.'**
  String get voicemail_Dialog_deleteSelectedPermanentlyContent;

  /// Asks before deleting the picked voicemails for good.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Delete the message permanently?} other{Delete {count} messages permanently?}}'**
  String voicemail_Dialog_deleteSelectedPermanentlyTitle(int count);

  /// No description provided for @voicemail_Dialog_deleteSelectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete selected voicemails?'**
  String get voicemail_Dialog_deleteSelectedTitle;

  /// No description provided for @voicemail_Dialog_deleteSingleContent.
  ///
  /// In en, this message translates to:
  /// **'This voicemail will be permanently deleted. Do you want to continue?'**
  String get voicemail_Dialog_deleteSingleContent;

  /// No description provided for @voicemail_Dialog_deleteSingleTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete voicemail?'**
  String get voicemail_Dialog_deleteSingleTitle;

  /// Voicemail filter showing every message in the mailbox.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get voicemail_Filter_all;

  /// Voicemail filter showing only the messages the user has saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get voicemail_Filter_saved;

  /// Voicemail filter showing the messages moved to the trash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get voicemail_Filter_trash;

  /// Voicemail filter showing only the messages not yet heard.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get voicemail_Filter_unheard;

  /// Warns how much emptying the trash removes and that it frees that space.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{The message in the trash will be removed and the space it uses will be freed.} other{All {count} messages in the trash will be removed and the space they use will be freed.}}'**
  String voicemail_Dialog_emptyTrashContent(int count);

  /// No description provided for @voicemail_Dialog_emptyTrashTitle.
  ///
  /// In en, this message translates to:
  /// **'Empty trash?'**
  String get voicemail_Dialog_emptyTrashTitle;

  /// No description provided for @voicemail_Label_call.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get voicemail_Label_call;

  /// Button under the opened text of a voicemail that copies the text.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get voicemail_Label_copyTranscription;

  /// No description provided for @voicemail_Label_delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get voicemail_Label_delete;

  /// No description provided for @voicemail_Label_deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all voicemails?'**
  String get voicemail_Label_deleteAll;

  /// No description provided for @voicemail_Label_deleteAllDescription.
  ///
  /// In en, this message translates to:
  /// **'This action will permanently delete all your voicemails. This cannot be undone.'**
  String get voicemail_Label_deleteAllDescription;

  /// Menu action that removes a trashed voicemail from the mailbox for good.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get voicemail_Label_deletePermanently;

  /// No description provided for @voicemail_Label_empty.
  ///
  /// In en, this message translates to:
  /// **'No voicemails'**
  String get voicemail_Label_empty;

  /// No description provided for @voicemail_Label_emptySaved.
  ///
  /// In en, this message translates to:
  /// **'No saved messages'**
  String get voicemail_Label_emptySaved;

  /// Tells the user how to put a message in the empty Saved list.
  ///
  /// In en, this message translates to:
  /// **'Open the menu on a message and choose Save to keep it here.'**
  String get voicemail_Label_emptySavedHint;

  /// No description provided for @voicemail_Label_emptyTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get voicemail_Label_emptyTrash;

  /// Toolbar action that deletes everything in the trash for good.
  ///
  /// In en, this message translates to:
  /// **'Empty trash'**
  String get voicemail_Label_emptyTrashAction;

  /// Explains, on an empty trash, what keeping messages there would cost.
  ///
  /// In en, this message translates to:
  /// **'Messages you move here still use mailbox space until the trash is emptied.'**
  String get voicemail_Label_emptyTrashHint;

  /// Menu action that passes a voicemail on to a colleague.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get voicemail_Label_forward;

  /// Menu entry on a voicemail whose forward did not go through: tries it again to the same colleague.
  ///
  /// In en, this message translates to:
  /// **'Forward again'**
  String get voicemail_Label_forwardAgain;

  /// Banner shown while the user is browsing the address book for somebody to forward a voicemail to.
  ///
  /// In en, this message translates to:
  /// **'Choose who to forward to'**
  String get voicemail_Label_forwardChoosing;

  /// Says who passed a voicemail along; the sender stays the original caller.
  ///
  /// In en, this message translates to:
  /// **'Forwarded by {name}'**
  String voicemail_Label_forwardedBy(String name);

  /// No description provided for @voicemail_Label_markAsHeard.
  ///
  /// In en, this message translates to:
  /// **'Mark as heard'**
  String get voicemail_Label_markAsHeard;

  /// No description provided for @voicemail_Label_markAsNew.
  ///
  /// In en, this message translates to:
  /// **'Mark as new'**
  String get voicemail_Label_markAsNew;

  /// Menu action that moves a voicemail to the trash, where it can be restored.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get voicemail_Label_moveToTrash;

  /// Marker on a voicemail whose forward to the named colleague did not go through.
  ///
  /// In en, this message translates to:
  /// **'Not forwarded · {name}'**
  String voicemail_Label_notForwarded(String name);

  /// Menu action that opens the card of whoever left the voicemail.
  ///
  /// In en, this message translates to:
  /// **'Open contact'**
  String get voicemail_Label_openContact;

  /// No description provided for @voicemail_Label_playbackError.
  ///
  /// In en, this message translates to:
  /// **'Playback failed'**
  String get voicemail_Label_playbackError;

  /// Menu action that puts a trashed voicemail back in the mailbox.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get voicemail_Label_restore;

  /// Toolbar action that puts the picked trashed voicemails back.
  ///
  /// In en, this message translates to:
  /// **'Restore selected'**
  String get voicemail_Label_restoreSelected;

  /// No description provided for @voicemail_Label_retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get voicemail_Label_retry;

  /// Menu action that keeps a voicemail.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get voicemail_Label_save;

  /// Button under the opened text of a voicemail that closes it to one line.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get voicemail_Label_showLess;

  /// Button under the first line of the text of a voicemail that opens the whole text.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get voicemail_Label_showMore;

  /// Shown under the trash list: a trashed message still occupies the mailbox.
  ///
  /// In en, this message translates to:
  /// **'Messages in the trash still use mailbox space until the trash is emptied.'**
  String get voicemail_Label_trashFootnote;

  /// Snackbar action that takes back the move to the trash.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get voicemail_Label_undo;

  /// How many messages in the mailbox are still unheard.
  ///
  /// In en, this message translates to:
  /// **'{count} new'**
  String voicemail_Label_unheardCount(int count);

  /// Menu action that stops keeping a voicemail.
  ///
  /// In en, this message translates to:
  /// **'Unsave'**
  String get voicemail_Label_unsave;

  /// Accessibility name of the voicemail filter control, naming the filter that is on.
  ///
  /// In en, this message translates to:
  /// **'Filter, currently {filter}'**
  String voicemail_SemanticsLabel_filter(String filter);

  /// A length of time in whole seconds, as a screen reader says it. Part of a longer phrase or said alone.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, one{{seconds} second} other{{seconds} seconds}}'**
  String common_SemanticsValue_durationSeconds(int seconds);

  /// A length of time in whole minutes, as a screen reader says it. Part of a longer phrase or said alone.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, one{{minutes} minute} other{{minutes} minutes}}'**
  String common_SemanticsValue_durationMinutes(int minutes);

  /// A length of time said as minutes and seconds; both parts arrive already worded, e.g. '1 minute' and '5 seconds'.
  ///
  /// In en, this message translates to:
  /// **'{minutes} {seconds}'**
  String common_SemanticsValue_durationMinutesSeconds(String minutes, String seconds);

  /// What a screen reader says for the playback slider of a voicemail: how far into the message, of how long. Both arrive already worded, e.g. '5 seconds' and '10 seconds'.
  ///
  /// In en, this message translates to:
  /// **'{position} of {duration}'**
  String voicemail_SemanticsValue_playbackPosition(String position, String duration);

  /// Accessibility name of a row in the forward picker.
  ///
  /// In en, this message translates to:
  /// **'Forward to {name}'**
  String voicemail_SemanticsLabel_forwardTo(String name);

  /// Announced by a screen reader, on its own, each time the number of picked voicemails changes. Stands alone: no control name is spoken before it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing selected} one{{count} message selected} other{{count} messages selected}}'**
  String voicemail_SemanticsAnnouncement_selectedCount(int count);

  /// Announced on a voicemail row while the message is being forwarded to a colleague.
  ///
  /// In en, this message translates to:
  /// **'Forwarding'**
  String get voicemail_SemanticsLabel_forwarding;

  /// Announced while a voicemail is being prepared for playback.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get voicemail_SemanticsLabel_loading;

  /// Accessibility name of the button that opens the actions menu of a voicemail.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get voicemail_SemanticsLabel_moreActions;

  /// Accessibility name of the button that pauses voicemail playback.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get voicemail_SemanticsLabel_pause;

  /// Accessibility name of the button that starts or resumes voicemail playback.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get voicemail_SemanticsLabel_play;

  /// Accessibility name of the mark that says a voicemail is kept.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get voicemail_SemanticsLabel_saved;

  /// Accessibility name of the icon beside the text of a voicemail.
  ///
  /// In en, this message translates to:
  /// **'Transcribed automatically, may contain errors'**
  String get voicemail_SemanticsLabel_transcription;

  /// Accessibility name of the snackbar action that takes back the move to the trash.
  ///
  /// In en, this message translates to:
  /// **'Undo move to trash'**
  String get voicemail_SemanticsLabel_undoMoveToTrash;

  /// Shown when a delete was refused for a reason that says nothing about the message.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{The message could not be deleted} other{The messages could not be deleted}}'**
  String voicemail_Snackbar_deleteFailed(int count);

  /// Shown when restoring from the trash was refused.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{The message could not be restored} other{The messages could not be restored}}'**
  String voicemail_Snackbar_restoreFailed(int count);

  /// Shown when marking a message read or kept was refused.
  ///
  /// In en, this message translates to:
  /// **'The message could not be updated'**
  String get voicemail_Snackbar_updateFailed;

  /// Shown when emptying the trash was refused.
  ///
  /// In en, this message translates to:
  /// **'The trash could not be emptied'**
  String get voicemail_Snackbar_emptyTrashFailed;

  /// Shown when a read failed while a list was still on screen and so stayed out of date.
  ///
  /// In en, this message translates to:
  /// **'The list could not be refreshed'**
  String get voicemail_Snackbar_refreshFailed;

  /// Shown when an action over one message finds that the backend no longer has it.
  ///
  /// In en, this message translates to:
  /// **'That message is no longer there'**
  String get voicemail_Snackbar_messageGone;

  /// Confirms that a voicemail was moved to the trash.
  ///
  /// In en, this message translates to:
  /// **'Moved to trash'**
  String get voicemail_Snackbar_movedToTrash;

  /// Shown when forwarding a voicemail to the named colleague failed for a reason the person cannot act on.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t forward to {name}'**
  String voicemail_Snackbar_forwardFailed(String name);

  /// Shown when the colleague has as many forwarded messages as they are allowed.
  ///
  /// In en, this message translates to:
  /// **'{name} cannot receive more forwarded messages'**
  String voicemail_Snackbar_forwardRecipientFull(String name);

  /// No description provided for @voicemail_Snackbar_forwardTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Message too large to forward'**
  String get voicemail_Snackbar_forwardTooLarge;

  /// No description provided for @voicemail_Snackbar_forwardUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Forwarding is not available'**
  String get voicemail_Snackbar_forwardUnavailable;

  /// Confirms that a copy of the voicemail reached a colleague.
  ///
  /// In en, this message translates to:
  /// **'Forwarded to {name}'**
  String voicemail_Snackbar_forwarded(String name);

  /// Shown when the caller is no longer in the address book by the time their card is asked for.
  ///
  /// In en, this message translates to:
  /// **'That contact is no longer in your address book'**
  String get voicemail_Snackbar_contactGone;

  /// No description provided for @voicemail_Snackbar_notConfigured.
  ///
  /// In en, this message translates to:
  /// **'Contact your administrator to activate voicemail'**
  String get voicemail_Snackbar_notConfigured;

  /// No description provided for @voicemail_Title_notSupported.
  ///
  /// In en, this message translates to:
  /// **'Feature not supported'**
  String get voicemail_Title_notSupported;

  /// No description provided for @voicemail_Widget_screenTitle.
  ///
  /// In en, this message translates to:
  /// **'Voicemail'**
  String get voicemail_Widget_screenTitle;

  /// Button label shown in the Web Registration error dialog to let the user attempt the registration or loading process again after a failure.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get webRegistration_ErrorAcknowledgeDialogActions_retry;

  /// Button label shown in the Web Registration error dialog to let the user skip the failed step and continue without retrying.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get webRegistration_ErrorAcknowledgeDialogActions_skip;

  /// Title of the dialog shown when an error occurs while loading or registering with a required web resource (e.g. invalid link, unreachable server, or failed provisioning).
  ///
  /// In en, this message translates to:
  /// **'Web resource error'**
  String get webRegistration_ErrorAcknowledgeDialog_title;

  /// Error description with numeric code for the generic WebView error screen.
  ///
  /// In en, this message translates to:
  /// **'{description} (code: {code})'**
  String webview_defaultError_details(String description, int code);

  /// Button label to reload the WebView after a generic error.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get webview_defaultError_reload;

  /// Title shown on the generic WebView error screen.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get webview_defaultError_title;

  /// Secondary action button label to open SSL details bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get webview_sslError_details;

  /// Label for SSL error type in the details sheet.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get webview_sslError_details_type;

  /// Label for failing URL in the details sheet.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get webview_sslError_details_url;

  /// Body message for SSL authentication error.
  ///
  /// In en, this message translates to:
  /// **'The certificate for this site isn\'t trusted. The page can\'t be shown.'**
  String get webview_sslError_message;

  /// Title for SSL authentication error screen.
  ///
  /// In en, this message translates to:
  /// **'Your connection is not private'**
  String get webview_sslError_title;

  /// Primary action button label on SSL error screen.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get webview_sslError_tryAgain;

  /// No description provided for @cdr_disconnectReason_unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get cdr_disconnectReason_unknown;

  /// No description provided for @cdr_disconnectReason_validCauseCodeNotYetReceived.
  ///
  /// In en, this message translates to:
  /// **'Valid cause code not yet received'**
  String get cdr_disconnectReason_validCauseCodeNotYetReceived;

  /// No description provided for @cdr_disconnectReason_unallocatedNumber.
  ///
  /// In en, this message translates to:
  /// **'Unallocated (unassigned) number'**
  String get cdr_disconnectReason_unallocatedNumber;

  /// No description provided for @cdr_disconnectReason_noRouteToSpecifiedTransitNetworkWan.
  ///
  /// In en, this message translates to:
  /// **'No route to specified transit network (WAN)'**
  String get cdr_disconnectReason_noRouteToSpecifiedTransitNetworkWan;

  /// No description provided for @cdr_disconnectReason_noRouteToDestination.
  ///
  /// In en, this message translates to:
  /// **'No route to destination'**
  String get cdr_disconnectReason_noRouteToDestination;

  /// No description provided for @cdr_disconnectReason_sendSpecialInformationTone.
  ///
  /// In en, this message translates to:
  /// **'send special information tone'**
  String get cdr_disconnectReason_sendSpecialInformationTone;

  /// No description provided for @cdr_disconnectReason_misdialledTrunkPrefix.
  ///
  /// In en, this message translates to:
  /// **'misdialled trunk prefix.'**
  String get cdr_disconnectReason_misdialledTrunkPrefix;

  /// No description provided for @cdr_disconnectReason_channelUnacceptable.
  ///
  /// In en, this message translates to:
  /// **'Channel unacceptable'**
  String get cdr_disconnectReason_channelUnacceptable;

  /// No description provided for @cdr_disconnectReason_callAwardedAndBeingDeliveredInAnEstablishedChannel.
  ///
  /// In en, this message translates to:
  /// **'Call awarded and being delivered in an established channel'**
  String get cdr_disconnectReason_callAwardedAndBeingDeliveredInAnEstablishedChannel;

  /// No description provided for @cdr_disconnectReason_prefix0DialedButNotAllowedPreemption.
  ///
  /// In en, this message translates to:
  /// **'Prefix 0 dialed but not allowed (Preemption)'**
  String get cdr_disconnectReason_prefix0DialedButNotAllowedPreemption;

  /// No description provided for @cdr_disconnectReason_prefix1DialedButNotAllowedPreemptionReserved.
  ///
  /// In en, this message translates to:
  /// **'Prefix 1 dialed but not allowed (Preemption reserved)'**
  String get cdr_disconnectReason_prefix1DialedButNotAllowedPreemptionReserved;

  /// No description provided for @cdr_disconnectReason_prefix1DialedButNotRequired.
  ///
  /// In en, this message translates to:
  /// **'Prefix 1 dialed but not required'**
  String get cdr_disconnectReason_prefix1DialedButNotRequired;

  /// No description provided for @cdr_disconnectReason_moreDigitsReceivedThanAllowedCallIsProceeding.
  ///
  /// In en, this message translates to:
  /// **'More digits received than allowed, call is proceeding'**
  String get cdr_disconnectReason_moreDigitsReceivedThanAllowedCallIsProceeding;

  /// No description provided for @cdr_disconnectReason_normalCallClearing.
  ///
  /// In en, this message translates to:
  /// **'Normal call clearing'**
  String get cdr_disconnectReason_normalCallClearing;

  /// No description provided for @cdr_disconnectReason_userBusy.
  ///
  /// In en, this message translates to:
  /// **'User busy'**
  String get cdr_disconnectReason_userBusy;

  /// No description provided for @cdr_disconnectReason_noUserResponding.
  ///
  /// In en, this message translates to:
  /// **'No user responding'**
  String get cdr_disconnectReason_noUserResponding;

  /// No description provided for @cdr_disconnectReason_noAnswerFromUser.
  ///
  /// In en, this message translates to:
  /// **'No answer from user'**
  String get cdr_disconnectReason_noAnswerFromUser;

  /// No description provided for @cdr_disconnectReason_subscriberIsAbsent.
  ///
  /// In en, this message translates to:
  /// **'Subscriber is absent'**
  String get cdr_disconnectReason_subscriberIsAbsent;

  /// No description provided for @cdr_disconnectReason_callRejected.
  ///
  /// In en, this message translates to:
  /// **'Call rejected'**
  String get cdr_disconnectReason_callRejected;

  /// No description provided for @cdr_disconnectReason_numberChanged.
  ///
  /// In en, this message translates to:
  /// **'Number changed'**
  String get cdr_disconnectReason_numberChanged;

  /// No description provided for @cdr_disconnectReason_reverseChargingRejected.
  ///
  /// In en, this message translates to:
  /// **'Reverse charging rejected'**
  String get cdr_disconnectReason_reverseChargingRejected;

  /// No description provided for @cdr_disconnectReason_callSuspended.
  ///
  /// In en, this message translates to:
  /// **'Call suspended'**
  String get cdr_disconnectReason_callSuspended;

  /// No description provided for @cdr_disconnectReason_callResumed.
  ///
  /// In en, this message translates to:
  /// **'Call resumed'**
  String get cdr_disconnectReason_callResumed;

  /// No description provided for @cdr_disconnectReason_nonSelectedUserClearing.
  ///
  /// In en, this message translates to:
  /// **'Non-selected user clearing'**
  String get cdr_disconnectReason_nonSelectedUserClearing;

  /// No description provided for @cdr_disconnectReason_destinationOutOfOrder.
  ///
  /// In en, this message translates to:
  /// **'Destination out of order'**
  String get cdr_disconnectReason_destinationOutOfOrder;

  /// No description provided for @cdr_disconnectReason_invalidNumberFormatIncompleteNumber.
  ///
  /// In en, this message translates to:
  /// **'Invalid number format (incomplete number)'**
  String get cdr_disconnectReason_invalidNumberFormatIncompleteNumber;

  /// No description provided for @cdr_disconnectReason_facilityRejected.
  ///
  /// In en, this message translates to:
  /// **'Facility rejected'**
  String get cdr_disconnectReason_facilityRejected;

  /// No description provided for @cdr_disconnectReason_responseToStatusEnquiry.
  ///
  /// In en, this message translates to:
  /// **'Response to STATUS ENQUIRY'**
  String get cdr_disconnectReason_responseToStatusEnquiry;

  /// No description provided for @cdr_disconnectReason_normalUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Normal, unspecified'**
  String get cdr_disconnectReason_normalUnspecified;

  /// No description provided for @cdr_disconnectReason_circuitOutOfOrder.
  ///
  /// In en, this message translates to:
  /// **'Circuit out of order'**
  String get cdr_disconnectReason_circuitOutOfOrder;

  /// No description provided for @cdr_disconnectReason_noCircuitChannelAvailable.
  ///
  /// In en, this message translates to:
  /// **'No circuit/channel available'**
  String get cdr_disconnectReason_noCircuitChannelAvailable;

  /// No description provided for @cdr_disconnectReason_destinationUnattainableRequireVpciVciIsNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Destination unattainable (Require VPCI VCI is not available)'**
  String get cdr_disconnectReason_destinationUnattainableRequireVpciVciIsNotAvailable;

  /// No description provided for @cdr_disconnectReason_vpciVciAssignmentFailure.
  ///
  /// In en, this message translates to:
  /// **'VPCI VCI assignment failure'**
  String get cdr_disconnectReason_vpciVciAssignmentFailure;

  /// No description provided for @cdr_disconnectReason_degradedServiceCallRateIsnNotValid.
  ///
  /// In en, this message translates to:
  /// **'Degraded service (call rate is not valid)'**
  String get cdr_disconnectReason_degradedServiceCallRateIsnNotValid;

  /// No description provided for @cdr_disconnectReason_networkWanOutOfOrder.
  ///
  /// In en, this message translates to:
  /// **'Network (WAN) out of order'**
  String get cdr_disconnectReason_networkWanOutOfOrder;

  /// No description provided for @cdr_disconnectReason_transitDelayRangeCannotBeAchievedPermanentFrameModeIsOutOfService.
  ///
  /// In en, this message translates to:
  /// **'Transit delay range cannot be achieved(Permanent frame mode is out of service)'**
  String get cdr_disconnectReason_transitDelayRangeCannotBeAchievedPermanentFrameModeIsOutOfService;

  /// No description provided for @cdr_disconnectReason_throughputRangeCannotBeAchievedPermanentFrameModeIsOperational.
  ///
  /// In en, this message translates to:
  /// **'Throughput range cannot be achieved (Permanent frame mode is operational)'**
  String get cdr_disconnectReason_throughputRangeCannotBeAchievedPermanentFrameModeIsOperational;

  /// No description provided for @cdr_disconnectReason_temporaryFailure.
  ///
  /// In en, this message translates to:
  /// **'Temporary failure'**
  String get cdr_disconnectReason_temporaryFailure;

  /// No description provided for @cdr_disconnectReason_switchingEquipmentCongestion.
  ///
  /// In en, this message translates to:
  /// **'Switching equipment congestion'**
  String get cdr_disconnectReason_switchingEquipmentCongestion;

  /// No description provided for @cdr_disconnectReason_accessInformationDiscarded.
  ///
  /// In en, this message translates to:
  /// **'Access information discarded'**
  String get cdr_disconnectReason_accessInformationDiscarded;

  /// No description provided for @cdr_disconnectReason_requestedCircuitChannelNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Requested circuit channel not available'**
  String get cdr_disconnectReason_requestedCircuitChannelNotAvailable;

  /// No description provided for @cdr_disconnectReason_preEmptedNoVpciVciIsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Pre-empted (No VPCI VCI is available)'**
  String get cdr_disconnectReason_preEmptedNoVpciVciIsAvailable;

  /// No description provided for @cdr_disconnectReason_precedenceCallBlocked.
  ///
  /// In en, this message translates to:
  /// **'Precedence call blocked'**
  String get cdr_disconnectReason_precedenceCallBlocked;

  /// No description provided for @cdr_disconnectReason_resourceUnavailableUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Resource unavailable - unspecified'**
  String get cdr_disconnectReason_resourceUnavailableUnspecified;

  /// No description provided for @cdr_disconnectReason_dspError.
  ///
  /// In en, this message translates to:
  /// **'DSP error'**
  String get cdr_disconnectReason_dspError;

  /// No description provided for @cdr_disconnectReason_qualityOfServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Quality of service unavailable'**
  String get cdr_disconnectReason_qualityOfServiceUnavailable;

  /// No description provided for @cdr_disconnectReason_requestedFacilityNotSubscribed.
  ///
  /// In en, this message translates to:
  /// **'Requested facility not subscribed'**
  String get cdr_disconnectReason_requestedFacilityNotSubscribed;

  /// No description provided for @cdr_disconnectReason_reverseChargingNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Reverse charging not allowed'**
  String get cdr_disconnectReason_reverseChargingNotAllowed;

  /// No description provided for @cdr_disconnectReason_outgoingCallsBarred.
  ///
  /// In en, this message translates to:
  /// **'Outgoing calls barred'**
  String get cdr_disconnectReason_outgoingCallsBarred;

  /// No description provided for @cdr_disconnectReason_outgoingCallsBarredWithinCug.
  ///
  /// In en, this message translates to:
  /// **'Outgoing calls barred within CUG'**
  String get cdr_disconnectReason_outgoingCallsBarredWithinCug;

  /// No description provided for @cdr_disconnectReason_incomingCallsBarred.
  ///
  /// In en, this message translates to:
  /// **'Incoming calls barred'**
  String get cdr_disconnectReason_incomingCallsBarred;

  /// No description provided for @cdr_disconnectReason_incomingCallsBarredWithinCug.
  ///
  /// In en, this message translates to:
  /// **'Incoming calls barred within CUG'**
  String get cdr_disconnectReason_incomingCallsBarredWithinCug;

  /// No description provided for @cdr_disconnectReason_callWaitingNotSubscribed.
  ///
  /// In en, this message translates to:
  /// **'Call waiting not subscribed'**
  String get cdr_disconnectReason_callWaitingNotSubscribed;

  /// No description provided for @cdr_disconnectReason_bearerCapabilityNotAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Bearer capability not authorized'**
  String get cdr_disconnectReason_bearerCapabilityNotAuthorized;

  /// No description provided for @cdr_disconnectReason_bearerCapabilityNotPresentlyAvailable.
  ///
  /// In en, this message translates to:
  /// **'Bearer capability not presently available'**
  String get cdr_disconnectReason_bearerCapabilityNotPresentlyAvailable;

  /// No description provided for @cdr_disconnectReason_inconsistancyInTheInformationAndClass.
  ///
  /// In en, this message translates to:
  /// **'Inconsistency in the information and class'**
  String get cdr_disconnectReason_inconsistancyInTheInformationAndClass;

  /// No description provided for @cdr_disconnectReason_serviceOrOptionNotAvailableUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Service or option not available, unspecified'**
  String get cdr_disconnectReason_serviceOrOptionNotAvailableUnspecified;

  /// No description provided for @cdr_disconnectReason_bearerServiceNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Bearer service not implemented'**
  String get cdr_disconnectReason_bearerServiceNotImplemented;

  /// No description provided for @cdr_disconnectReason_channelTypeNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Channel type not implemented'**
  String get cdr_disconnectReason_channelTypeNotImplemented;

  /// No description provided for @cdr_disconnectReason_transitNetworkSelectionNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Transit network selection not implemented'**
  String get cdr_disconnectReason_transitNetworkSelectionNotImplemented;

  /// No description provided for @cdr_disconnectReason_messageNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Message not implemented'**
  String get cdr_disconnectReason_messageNotImplemented;

  /// No description provided for @cdr_disconnectReason_requestedFacilityNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Requested facility not implemented'**
  String get cdr_disconnectReason_requestedFacilityNotImplemented;

  /// No description provided for @cdr_disconnectReason_onlyRestrictedDigitalInformationBearerCapabilityIsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Only restricted digital information bearer capability is available'**
  String get cdr_disconnectReason_onlyRestrictedDigitalInformationBearerCapabilityIsAvailable;

  /// No description provided for @cdr_disconnectReason_serviceOrOptionNotImplementedUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Service or option not implemented, unspecified'**
  String get cdr_disconnectReason_serviceOrOptionNotImplementedUnspecified;

  /// No description provided for @cdr_disconnectReason_invalidCallReferenceValue.
  ///
  /// In en, this message translates to:
  /// **'Invalid call reference value'**
  String get cdr_disconnectReason_invalidCallReferenceValue;

  /// No description provided for @cdr_disconnectReason_identifiedChannelDoesNotExist.
  ///
  /// In en, this message translates to:
  /// **'Identified channel does not exist'**
  String get cdr_disconnectReason_identifiedChannelDoesNotExist;

  /// No description provided for @cdr_disconnectReason_aSuspendedCallExistsButThisCallIdentityDoesNot.
  ///
  /// In en, this message translates to:
  /// **'A suspended call exists, but this call identity does not'**
  String get cdr_disconnectReason_aSuspendedCallExistsButThisCallIdentityDoesNot;

  /// No description provided for @cdr_disconnectReason_callIdentityInUse.
  ///
  /// In en, this message translates to:
  /// **'Call identity in use'**
  String get cdr_disconnectReason_callIdentityInUse;

  /// No description provided for @cdr_disconnectReason_noCallSuspended.
  ///
  /// In en, this message translates to:
  /// **'No call suspended'**
  String get cdr_disconnectReason_noCallSuspended;

  /// No description provided for @cdr_disconnectReason_callHavingTheRequestedCallIdentityHasBeenCleared.
  ///
  /// In en, this message translates to:
  /// **'Call having the requested call identity has been cleared'**
  String get cdr_disconnectReason_callHavingTheRequestedCallIdentityHasBeenCleared;

  /// No description provided for @cdr_disconnectReason_calledUserNotMemberOfCug.
  ///
  /// In en, this message translates to:
  /// **'Called user not member of CUG'**
  String get cdr_disconnectReason_calledUserNotMemberOfCug;

  /// No description provided for @cdr_disconnectReason_incompatibleDestination.
  ///
  /// In en, this message translates to:
  /// **'Incompatible destination'**
  String get cdr_disconnectReason_incompatibleDestination;

  /// No description provided for @cdr_disconnectReason_nonExistentAbbreviatedAddressEntry.
  ///
  /// In en, this message translates to:
  /// **'Non-existent abbreviated address entry'**
  String get cdr_disconnectReason_nonExistentAbbreviatedAddressEntry;

  /// No description provided for @cdr_disconnectReason_destinationAddressMissingAndDirectCallNotSubscribed.
  ///
  /// In en, this message translates to:
  /// **'Destination address missing, and direct call not subscribed'**
  String get cdr_disconnectReason_destinationAddressMissingAndDirectCallNotSubscribed;

  /// No description provided for @cdr_disconnectReason_invalidTransitNetworkSelectionNationalUse.
  ///
  /// In en, this message translates to:
  /// **'Invalid transit network selection (national use)'**
  String get cdr_disconnectReason_invalidTransitNetworkSelectionNationalUse;

  /// No description provided for @cdr_disconnectReason_invalidFacilityParameter.
  ///
  /// In en, this message translates to:
  /// **'Invalid facility parameter'**
  String get cdr_disconnectReason_invalidFacilityParameter;

  /// No description provided for @cdr_disconnectReason_mandatoryInformationElementIsMissingAalParameterIsNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Mandatory information element is missing(AAL parameter is not supported)'**
  String get cdr_disconnectReason_mandatoryInformationElementIsMissingAalParameterIsNotSupported;

  /// No description provided for @cdr_disconnectReason_invalidMessageUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Invalid message, unspecified'**
  String get cdr_disconnectReason_invalidMessageUnspecified;

  /// No description provided for @cdr_disconnectReason_mandatoryInformationElementIsMissing.
  ///
  /// In en, this message translates to:
  /// **'Mandatory information element is missing'**
  String get cdr_disconnectReason_mandatoryInformationElementIsMissing;

  /// No description provided for @cdr_disconnectReason_messageTypeNonExistentOrNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Message type non-existent or not implemented'**
  String get cdr_disconnectReason_messageTypeNonExistentOrNotImplemented;

  /// No description provided for @cdr_disconnectReason_messageNotCompatibleWithCallStateOrMessageTypeNonExistentOrNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Message not compatible with call state or message type non-existent or not implemented'**
  String get cdr_disconnectReason_messageNotCompatibleWithCallStateOrMessageTypeNonExistentOrNotImplemented;

  /// No description provided for @cdr_disconnectReason_informationElementNonexistantOrNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Information element non-existent or not implemented'**
  String get cdr_disconnectReason_informationElementNonexistantOrNotImplemented;

  /// No description provided for @cdr_disconnectReason_invalidInformationElementContents.
  ///
  /// In en, this message translates to:
  /// **'Invalid information element contents'**
  String get cdr_disconnectReason_invalidInformationElementContents;

  /// No description provided for @cdr_disconnectReason_messageNotCompatibleWithCallState.
  ///
  /// In en, this message translates to:
  /// **'Message not compatible with call state'**
  String get cdr_disconnectReason_messageNotCompatibleWithCallState;

  /// No description provided for @cdr_disconnectReason_recoveryOnTimerExpiry.
  ///
  /// In en, this message translates to:
  /// **'Recovery on timer expiry'**
  String get cdr_disconnectReason_recoveryOnTimerExpiry;

  /// No description provided for @cdr_disconnectReason_parameterNonExistentOrNotImplementedPassedOn.
  ///
  /// In en, this message translates to:
  /// **'parameter non-existent or not implemented - passed on'**
  String get cdr_disconnectReason_parameterNonExistentOrNotImplementedPassedOn;

  /// No description provided for @cdr_disconnectReason_urecognizedParameterMessageDiscarded.
  ///
  /// In en, this message translates to:
  /// **'Unrecognized parameter, message discarded'**
  String get cdr_disconnectReason_urecognizedParameterMessageDiscarded;

  /// No description provided for @cdr_disconnectReason_protocolErrorUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Protocol error unspecified'**
  String get cdr_disconnectReason_protocolErrorUnspecified;

  /// No description provided for @cdr_disconnectReason_internetworkingUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Internetworking, unspecified'**
  String get cdr_disconnectReason_internetworkingUnspecified;

  /// No description provided for @cdr_disconnectReason_nextNodeIsUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Next node is unreachable'**
  String get cdr_disconnectReason_nextNodeIsUnreachable;

  /// No description provided for @cdr_disconnectReason_holstTelephonyServiceProviderModuleHtspmIsOutOfService.
  ///
  /// In en, this message translates to:
  /// **'Host Telephony Service Provider Module (HTSPM) is out of service'**
  String get cdr_disconnectReason_holstTelephonyServiceProviderModuleHtspmIsOutOfService;

  /// No description provided for @cdr_disconnectReason_dtlTransitIsNotMyNodeId.
  ///
  /// In en, this message translates to:
  /// **'DTL transit is not my node ID'**
  String get cdr_disconnectReason_dtlTransitIsNotMyNodeId;

  /// No description provided for @devTools_AppBarTitle.
  ///
  /// In en, this message translates to:
  /// **'Dev Tools'**
  String get devTools_AppBarTitle;

  /// No description provided for @devTools_signalingService_groupTitle.
  ///
  /// In en, this message translates to:
  /// **'Signaling Service'**
  String get devTools_signalingService_groupTitle;

  /// No description provided for @devTools_signalingService_simulateKill_title.
  ///
  /// In en, this message translates to:
  /// **'Simulate service kill'**
  String get devTools_signalingService_simulateKill_title;

  /// No description provided for @devTools_signalingService_simulateKill_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Stops the foreground service without graceful disconnect'**
  String get devTools_signalingService_simulateKill_subtitle;

  /// No description provided for @devTools_signalingService_simulateKill_confirmMessage.
  ///
  /// In en, this message translates to:
  /// **'The signaling service will stop immediately. It will restart automatically if credentials are valid.'**
  String get devTools_signalingService_simulateKill_confirmMessage;

  /// No description provided for @devTools_signalingService_simulateKill_confirm.
  ///
  /// In en, this message translates to:
  /// **'Kill'**
  String get devTools_signalingService_simulateKill_confirm;

  /// No description provided for @devTools_signalingService_simulateKill_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get devTools_signalingService_simulateKill_cancel;

  /// Dev tools group: the server details (system info) the app keeps between starts.
  ///
  /// In en, this message translates to:
  /// **'Server details'**
  String get devTools_systemInfo_groupTitle;

  /// Dev tools item: removes the stored server details and closes the app, so the next start runs as the first start after an update.
  ///
  /// In en, this message translates to:
  /// **'Clear stored server details'**
  String get devTools_systemInfo_clear_title;

  /// Subtitle of devTools_systemInfo_clear_title.
  ///
  /// In en, this message translates to:
  /// **'Closes the app; the next start loads them first, as after an update'**
  String get devTools_systemInfo_clear_subtitle;

  /// Confirmation dialog of devTools_systemInfo_clear_title.
  ///
  /// In en, this message translates to:
  /// **'The stored server details are removed and the app closes. Open it again to start without them.'**
  String get devTools_systemInfo_clear_confirmMessage;

  /// Confirm button of the dialog: removes the details and closes the app.
  ///
  /// In en, this message translates to:
  /// **'Clear and close'**
  String get devTools_systemInfo_clear_confirm;

  /// Cancel button of the dialog.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get devTools_systemInfo_clear_cancel;

  /// Accessibility name of a button that reloads the content of the screen.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get common_SemanticsLabel_refresh;

  /// Accessibility name of the button that jumps to the end of a long list.
  ///
  /// In en, this message translates to:
  /// **'Scroll to bottom'**
  String get common_SemanticsLabel_scrollToBottom;

  /// Accessibility name of the button that jumps to the beginning of a long list.
  ///
  /// In en, this message translates to:
  /// **'Scroll to top'**
  String get common_SemanticsLabel_scrollToTop;

  /// Spoken after the name of whatever carries an unread counter - a tab, a settings row, a conversation. Names no noun on purpose: the name of that thing was just spoken.
  ///
  /// In en, this message translates to:
  /// **'{count} unread'**
  String common_SemanticsValue_unreadCount(int count);

  /// Spoken after the name of whatever carries a plain counter - active sessions, members of a group. Names no noun on purpose: the name of that thing was just spoken.
  ///
  /// In en, this message translates to:
  /// **'{count} total'**
  String common_SemanticsValue_totalCount(int count);

  /// Spoken after the name of a control that acts on a selection - how many items it would act on. Names no noun on purpose: the name of that control was just spoken.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String common_SemanticsValue_selectedCount(int count);

  /// Accessibility name of the button that empties the contact search field.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get contacts_SemanticsLabel_clearSearch;

  /// Accessibility name of the same button once the contact search field is empty, where pressing it leaves the search.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get contacts_SemanticsLabel_closeSearch;

  /// Accessibility name of the button that starts a new chat conversation.
  ///
  /// In en, this message translates to:
  /// **'Start a new chat'**
  String get messaging_SemanticsLabel_newChat;

  /// Accessibility name of the button that starts a new SMS conversation.
  ///
  /// In en, this message translates to:
  /// **'Write a new message'**
  String get messaging_SemanticsLabel_newSms;

  /// Accessibility name of the button that calls the person the chat is with.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get messaging_SemanticsLabel_call;

  /// Accessibility name of the button that starts a video call with the person the chat is with.
  ///
  /// In en, this message translates to:
  /// **'Video call'**
  String get messaging_SemanticsLabel_videoCall;

  /// Accessibility name of the field a message is written in; the hint disappears as soon as something is typed.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get messaging_SemanticsLabel_message;

  /// Accessibility name of the arrow that sends the written message.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get messaging_SemanticsLabel_send;

  /// Accessibility name of the button, beside the field a message is written in, that lets the user pick files to send with the message.
  ///
  /// In en, this message translates to:
  /// **'Attach a file'**
  String get messaging_SemanticsLabel_attach;

  /// Accessibility name of the button on a picked file, above the message field, that takes the file off the message before it is sent.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String messaging_SemanticsLabel_removeAttachment(String name);

  /// Accessibility name of a file in a message; pressing it downloads the file and opens it in another app.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String messaging_SemanticsLabel_attachmentOpen(String name);

  /// Accessibility name of a phone number in the list of numbers of a contact received in a message; pressing it calls the number.
  ///
  /// In en, this message translates to:
  /// **'Call {number}'**
  String messaging_SemanticsLabel_attachmentCall(String number);

  /// Accessibility name of a contact received in a message; pressing it opens the list of the contact's phone numbers, and a number chosen there is called.
  ///
  /// In en, this message translates to:
  /// **'Show numbers of {name}'**
  String messaging_SemanticsLabel_attachmentContactNumbers(String name);

  /// Accessibility name of the microphone button beside the message field; pressing it starts recording a voice message.
  ///
  /// In en, this message translates to:
  /// **'Record a voice message'**
  String get messaging_SemanticsLabel_recordVoice;

  /// Accessibility name of a voice message in a conversation; duration arrives already worded, e.g. '12 seconds'. The play button beside it has a name of its own.
  ///
  /// In en, this message translates to:
  /// **'Voice message, {duration}'**
  String messaging_SemanticsLabel_attachmentVoice(String duration);

  /// Accessibility name of the button that starts or resumes the playback of a voice message, an audio file or a video of a conversation.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get messaging_SemanticsLabel_attachmentPlay;

  /// Accessibility name of the button that pauses the playback of a voice message, an audio file or a video of a conversation.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get messaging_SemanticsLabel_attachmentPause;

  /// What a screen reader says for the playback slider of a voice message, an audio file or a video of a conversation: how far into it, of how long. Both arrive already worded, e.g. '5 seconds' and '10 seconds'.
  ///
  /// In en, this message translates to:
  /// **'{position} of {duration}'**
  String messaging_SemanticsValue_attachmentPlaybackPosition(String position, String duration);

  /// Accessibility name of the placeholder shown in a message for a file the server has not made available yet.
  ///
  /// In en, this message translates to:
  /// **'The attachment is not available yet'**
  String get messaging_SemanticsLabel_attachmentUnavailable;

  /// Accessibility name of a file in the user's own message that is still being prepared or uploaded; kind is the name of the kind of file, as "Photo" or "Video".
  ///
  /// In en, this message translates to:
  /// **'{kind}, being sent'**
  String messaging_SemanticsLabel_attachmentSending(String kind);

  /// Accessibility name of a file in the user's own message that could not be prepared or uploaded; the message was not sent because of it. Kind is the name of the kind of file, as "Photo" or "Video".
  ///
  /// In en, this message translates to:
  /// **'{kind}, could not be sent'**
  String messaging_SemanticsLabel_attachmentFailed(String kind);

  /// Accessibility name of the button that opens who the chat is with, or the members of a group.
  ///
  /// In en, this message translates to:
  /// **'Conversation details'**
  String get messaging_SemanticsLabel_conversationDetails;

  /// Accessibility name of the button that opens what can be done with a text conversation.
  ///
  /// In en, this message translates to:
  /// **'Conversation options'**
  String get messaging_SemanticsLabel_conversationOptions;

  /// Spoken after the name of a conversation in the list whose notifications are muted; the icon beside the name says nothing on its own.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get messaging_SemanticsLabel_muted;

  /// Read before the quoted message in the bar above the field, when a reply is being written.
  ///
  /// In en, this message translates to:
  /// **'Replying to'**
  String get messaging_SemanticsLabel_replying;

  /// Read before the quoted message in the bar above the field, when a sent message is being changed.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get messaging_SemanticsLabel_editing;

  /// Read before the quoted message in the bar above the field, when a message is being passed on to someone else.
  ///
  /// In en, this message translates to:
  /// **'Forwarding'**
  String get messaging_SemanticsLabel_forwarding;

  /// Spoken for the group icon of a group MMS conversation in the list, so it is told from a one-to-one conversation.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get messaging_SemanticsLabel_groupMms;

  /// Accessibility name of the cross that drops the message being replied to.
  ///
  /// In en, this message translates to:
  /// **'Stop replying'**
  String get messaging_SemanticsLabel_stopReplying;

  /// Accessibility name of the cross that leaves a sent message as it was.
  ///
  /// In en, this message translates to:
  /// **'Stop editing'**
  String get messaging_SemanticsLabel_stopEditing;

  /// Accessibility name of the cross that drops the message being passed on.
  ///
  /// In en, this message translates to:
  /// **'Stop forwarding'**
  String get messaging_SemanticsLabel_stopForwarding;

  /// Accessibility name of the tick that passes the message on to this conversation.
  ///
  /// In en, this message translates to:
  /// **'Forward the message'**
  String get messaging_SemanticsLabel_sendForward;

  /// Accessibility name of the badge in the top bar that opens the list of calls in progress elsewhere, when there is one such call.
  ///
  /// In en, this message translates to:
  /// **'Take over the call with {name}'**
  String callPull_SemanticsLabel_badge(String name);

  /// Accessibility name of the same badge when several calls are in progress elsewhere.
  ///
  /// In en, this message translates to:
  /// **'Take over one of {count} calls'**
  String callPull_SemanticsLabel_badgeSeveral(int count);

  /// Accessibility name of the button that takes over one call from the list; the name keeps the rows apart.
  ///
  /// In en, this message translates to:
  /// **'Pick up the call with {name}'**
  String callPull_SemanticsLabel_pickup(String name);

  /// Accessibility name of the button that repeats the network check on the diagnostics screen.
  ///
  /// In en, this message translates to:
  /// **'Run the network test again'**
  String get diagnosticNetworkTest_SemanticsLabel_refresh;

  /// Hint of the field that searches the icons in the status icon picker.
  ///
  /// In en, this message translates to:
  /// **'Search icons'**
  String get presence_settings_statusIcon_searchHint;

  /// Accessibility name of the button that explains one option of the presence status.
  ///
  /// In en, this message translates to:
  /// **'What {option} means'**
  String presenceSettings_SemanticsLabel_optionInfo(String option);

  /// Accessibility name of the control that picks a ready-made presence status.
  ///
  /// In en, this message translates to:
  /// **'Status preset'**
  String get presenceSettings_SemanticsLabel_preset;

  /// Accessibility name of the button that opens the icon picker of the presence status.
  ///
  /// In en, this message translates to:
  /// **'Choose a status icon'**
  String get presenceSettings_SemanticsLabel_pickStatusIcon;

  /// Accessibility name of the button that takes the icon off the presence status.
  ///
  /// In en, this message translates to:
  /// **'Remove the status icon'**
  String get presenceSettings_SemanticsLabel_clearStatusIcon;

  /// Accessibility name of the button that opens the search of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Search icons'**
  String get presenceSettings_SemanticsLabel_searchIcons;

  /// Accessibility name of the button that leaves the search of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Stop searching icons'**
  String get presenceSettings_SemanticsLabel_stopSearchingIcons;

  /// Accessibility name of the recently used category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Recently used'**
  String get presenceSettings_SemanticsLabel_iconCategoryRecent;

  /// Accessibility name of the smileys category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Smileys and people'**
  String get presenceSettings_SemanticsLabel_iconCategorySmileys;

  /// Accessibility name of the animals category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Animals and nature'**
  String get presenceSettings_SemanticsLabel_iconCategoryAnimals;

  /// Accessibility name of the food category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Food and drink'**
  String get presenceSettings_SemanticsLabel_iconCategoryFoods;

  /// Accessibility name of the activities category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get presenceSettings_SemanticsLabel_iconCategoryActivities;

  /// Accessibility name of the travel category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Travel and places'**
  String get presenceSettings_SemanticsLabel_iconCategoryTravel;

  /// Accessibility name of the objects category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get presenceSettings_SemanticsLabel_iconCategoryObjects;

  /// Accessibility name of the symbols category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get presenceSettings_SemanticsLabel_iconCategorySymbols;

  /// Accessibility name of the flags category of the icon picker.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get presenceSettings_SemanticsLabel_iconCategoryFlags;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'fr', 'it', 'pt', 'th', 'uk'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
    case 'it':
      return AppLocalizationsIt();
    case 'pt':
      return AppLocalizationsPt();
    case 'th':
      return AppLocalizationsTh();
    case 'uk':
      return AppLocalizationsUk();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
