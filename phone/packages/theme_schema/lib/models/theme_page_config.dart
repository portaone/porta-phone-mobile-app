import 'package:freezed_annotation/freezed_annotation.dart';

import 'common/common.dart';
import 'features_config/elevated_button_style_type.dart';
import 'features_config/metadata.dart';
import 'pages/pages.dart';
import 'resources/image_source.dart';
import 'theme_widget_config.dart';

part 'theme_page_config.freezed.dart';

part 'theme_page_config.g.dart';

// A key of this document is never renamed or moved. The new key is added and the
// old one stays beside it as a @Deprecated field for three releases, so every
// release finds the key it reads. AGENTS.md of this package, "Keys are never
// renamed", has the rule and the recipe.
@freezed
@JsonSerializable(explicitToJson: true)
class ThemePageConfig with _$ThemePageConfig {
  const ThemePageConfig({
    this.login = const LoginPageConfig(),
    this.about = const AboutPageConfig(),
    this.dialing = const CallPageConfig(),
    this.keypad = const KeypadPageConfig(),
    this.settings = const SettingsPageConfig(),
    this.contacts = const ContactsPageConfig(),
    this.embedded = const EmbeddedPageConfig(),
    this.favorites = const FavoritesPageConfig(),
    this.conversations = const ConversationsPageConfig(),
    this.recents = const RecentsPageConfig(),
    this.numberCdrs = const NumberCdrsPageConfig(),
    this.voicemail = const VoicemailPageConfig(),
    this.callCenter = const CallCenterPageConfig(),
    this.systemNotifications = const SystemNotificationsPageConfig(),
  });

  final LoginPageConfig login;

  final AboutPageConfig about;

  final CallPageConfig dialing;

  final KeypadPageConfig keypad;

  final SettingsPageConfig settings;

  final ContactsPageConfig contacts;

  final EmbeddedPageConfig embedded;

  final FavoritesPageConfig favorites;

  final ConversationsPageConfig conversations;

  final RecentsPageConfig recents;

  final NumberCdrsPageConfig numberCdrs;

  /// The voicemail tab. Only its app bar tint is applied so far.
  final VoicemailPageConfig voicemail;

  /// The call center tab. Only its app bar tint is applied so far.
  final CallCenterPageConfig callCenter;

  /// The system notifications screen. Only its app bar tint is applied so far.
  final SystemNotificationsPageConfig systemNotifications;

  factory ThemePageConfig.fromJson(Map<String, Object?> json) => _$ThemePageConfigFromJson(json);

  Map<String, Object?> toJson() => _$ThemePageConfigToJson(this);
}

/// Configuration for forcing a specific theme mode (Light/Dark) on a screen.
@freezed
@JsonSerializable(explicitToJson: true)
class ThemeOverrideConfig with _$ThemeOverrideConfig {
  const ThemeOverrideConfig({this.mode = ThemeModeConfig.system, this.applyToAppBar = true});

  /// The target mode to force (e.g., ensure screen is always Dark).
  final ThemeModeConfig mode;

  /// If true (default), the AppBar adopts the [mode].
  /// If false, the AppBar keeps the global theme.
  final bool applyToAppBar;

  factory ThemeOverrideConfig.fromJson(Map<String, Object?> json) => _$ThemeOverrideConfigFromJson(json);

  Map<String, Object?> toJson() => _$ThemeOverrideConfigToJson(this);
}

/// Declarative configuration for the **Login Page**.
///
/// Defines appearance, layout, and metadata options
/// for the login-related screens.
@freezed
@JsonSerializable(explicitToJson: true)
class LoginPageConfig with _$LoginPageConfig {
  const LoginPageConfig({
    this.modeSelect = const LoginModeSelectPageConfig(),
    this.switchPage = const LoginSwitchPageConfig(),
    this.otpSignin = const LoginOtpSigninPageConfig(),
    this.passwordSignin = const LoginPasswordSigninPageConfig(),
    this.otpSigninVerify = const LoginOtpSigninVerifyScreenPageConfig(),
    this.signupVerify = const LoginSignupVerifyScreenPageConfig(),
    this.coreUrlAssign = const LoginCoreUrlAssignPageConfig(),
  });

  final LoginModeSelectPageConfig modeSelect;

  final LoginSwitchPageConfig switchPage;

  final LoginOtpSigninPageConfig otpSignin;

  final LoginPasswordSigninPageConfig passwordSignin;

  final LoginOtpSigninVerifyScreenPageConfig otpSigninVerify;

  final LoginSignupVerifyScreenPageConfig signupVerify;

  final LoginCoreUrlAssignPageConfig coreUrlAssign;

  factory LoginPageConfig.fromJson(Map<String, Object?> json) => _$LoginPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginPageConfigToJson(this);

  /// A globally consistent metadata key used to associate additional resources,
  /// specifically for the login page picture.
  static const String metadataPictureUrl = 'pictureUrl';
}

/// Configuration for the **OTP Signin Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class LoginOtpSigninPageConfig with _$LoginOtpSigninPageConfig {
  const LoginOtpSigninPageConfig({this.refTextField});

  final TextFieldConfig? refTextField;

  factory LoginOtpSigninPageConfig.fromJson(Map<String, Object?> json) => _$LoginOtpSigninPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginOtpSigninPageConfigToJson(this);
}

/// Configuration for the **Password Signin Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class LoginPasswordSigninPageConfig with _$LoginPasswordSigninPageConfig {
  const LoginPasswordSigninPageConfig({this.refTextField, this.passwordTextField});

  final TextFieldConfig? refTextField;

  final TextFieldConfig? passwordTextField;

  factory LoginPasswordSigninPageConfig.fromJson(Map<String, Object?> json) =>
      _$LoginPasswordSigninPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginPasswordSigninPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class LoginOtpSigninVerifyScreenPageConfig with _$LoginOtpSigninVerifyScreenPageConfig {
  const LoginOtpSigninVerifyScreenPageConfig({this.countdownRepeatIntervalSeconds = 30});

  final int countdownRepeatIntervalSeconds;

  factory LoginOtpSigninVerifyScreenPageConfig.fromJson(Map<String, Object?> json) =>
      _$LoginOtpSigninVerifyScreenPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginOtpSigninVerifyScreenPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class LoginSignupVerifyScreenPageConfig with _$LoginSignupVerifyScreenPageConfig {
  const LoginSignupVerifyScreenPageConfig({this.countdownRepeatIntervalSeconds = 30});

  final int countdownRepeatIntervalSeconds;

  factory LoginSignupVerifyScreenPageConfig.fromJson(Map<String, Object?> json) =>
      _$LoginSignupVerifyScreenPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginSignupVerifyScreenPageConfigToJson(this);
}

/// How the sign-in landing is arranged on a watch face.
enum LoginModeSelectWatchLayout {
  /// The logo and the greeting in the middle of the face, the way in along
  /// its bottom edge.
  @JsonValue('brandFirst')
  brandFirst,

  /// A small logo on top, the ways in under it, and the greeting below
  /// them, one column that scrolls when the face does not hold it.
  @JsonValue('actionFirst')
  actionFirst,
}

/// Where the way in and the greeting sit on an action-first watch landing
/// that has room to spare.
enum LoginModeSelectWatchAlignment {
  /// Right under the logo, the spare room below them.
  @JsonValue('top')
  top,

  /// On the bottom of the face, the spare room between them and the logo.
  @JsonValue('bottom')
  bottom,
}

/// The landing on a watch face: everything here is read by the watch's
/// arrangement only, and a brand that says nothing keeps the arrangement it
/// has.
///
/// The enums are read leniently: a configurator may offer a value before an
/// installed app knows how to draw it, and such a build falls back to the
/// one it knows rather than fail to read its theme.
@freezed
@JsonSerializable(explicitToJson: true)
class LoginModeSelectWatchConfig with _$LoginModeSelectWatchConfig {
  const LoginModeSelectWatchConfig({
    this.layout = LoginModeSelectWatchLayout.brandFirst,
    this.actionAlignment = LoginModeSelectWatchAlignment.bottom,
    this.logoRender,
    this.greetingMaxLines,
  });

  /// How the landing is arranged.
  @JsonKey(unknownEnumValue: LoginModeSelectWatchLayout.brandFirst)
  final LoginModeSelectWatchLayout layout;

  /// Where the way in and the greeting sit when the face has room to spare,
  /// with [layout] set to [LoginModeSelectWatchLayout.actionFirst] and one
  /// way in; nothing else reads it.
  @JsonKey(unknownEnumValue: LoginModeSelectWatchAlignment.bottom)
  final LoginModeSelectWatchAlignment actionAlignment;

  /// The logo on the watch, as `mainLogo.render` is on the phone, in the
  /// watch's own terms: `scale` multiplies the height the arrangement gives
  /// the logo (kept within half and twice of it, so a logo never crowds out
  /// the way in), `padding` is room around it in points, and `alignment`
  /// places it across the face. `fit` is not read: the logo is fitted to its
  /// height. Null keeps the arrangement's own logo.
  final ImageRenderSpec? logoRender;

  /// The most lines of the greeting the landing shows: a longer one is cut
  /// there and opens whole on a page of its own. Null, or less than one,
  /// leaves it to the arrangement - whole where the face scrolls, as many
  /// lines as fit where it does not.
  final int? greetingMaxLines;

  factory LoginModeSelectWatchConfig.fromJson(Map<String, Object?> json) => _$LoginModeSelectWatchConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginModeSelectWatchConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class LoginModeSelectPageConfig with _$LoginModeSelectPageConfig implements BasePageConfig {
  const LoginModeSelectPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.systemUiOverlayStyle,
    this.mainLogo,
    this.buttonLoginStyleType = ElevatedButtonStyleType.primary,
    this.buttonSignupStyleType = ElevatedButtonStyleType.primary,
    this.background,
    this.greetingTextStyle,
    this.appBarBlurredSurface,
    this.appBarStyle,
    this.watch = const LoginModeSelectWatchConfig(),
  });

  final ThemeOverrideConfig themeOverride;

  final OverlayStyleModel? systemUiOverlayStyle;

  final ImageSource? mainLogo;

  final ElevatedButtonStyleType buttonLoginStyleType;

  final ElevatedButtonStyleType buttonSignupStyleType;

  @override
  final PageBackground? background;

  final TextStyleConfig? greetingTextStyle;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  /// How the landing is drawn on a watch face; the phone's landing does not
  /// read it.
  final LoginModeSelectWatchConfig watch;

  factory LoginModeSelectPageConfig.fromJson(Map<String, Object?> json) => _$LoginModeSelectPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginModeSelectPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class LoginSwitchPageConfig with _$LoginSwitchPageConfig implements BasePageConfig {
  const LoginSwitchPageConfig({
    this.mainLogo,
    this.background,
    this.themeOverride = const ThemeOverrideConfig(),
    this.segmentButtonStyle,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  final ThemeOverrideConfig themeOverride;

  final ImageSource? mainLogo;

  @override
  final PageBackground? background;

  final ButtonStyleConfig? segmentButtonStyle;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory LoginSwitchPageConfig.fromJson(Map<String, Object?> json) => _$LoginSwitchPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginSwitchPageConfigToJson(this);
}

/// Declarative configuration for the **About Page**.
@freezed
@JsonSerializable(explicitToJson: true)
class AboutPageConfig with _$AboutPageConfig implements BasePageConfig {
  const AboutPageConfig({
    this.mainLogo,
    this.metadata = const Metadata(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  final ImageSource? mainLogo;

  final Metadata metadata;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory AboutPageConfig.fromJson(Map<String, Object?> json) => _$AboutPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$AboutPageConfigToJson(this);

  /// A globally consistent metadata key used to associate additional resources,
  /// specifically for the About page picture.
  static const String metadataPictureUrl = 'pictureUrl';
}

/// Declarative configuration for the **Call Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class CallPageConfig with _$CallPageConfig implements BasePageConfig {
  const CallPageConfig({
    this.systemUiOverlayStyle,
    this.callInfo,
    this.callList,
    this.actingOnHint,
    this.actions,
    this.background,
    this.appBarStyle,
    this.appBarBlurredSurface,
  });

  final OverlayStyleModel? systemUiOverlayStyle;

  @override
  final AppBarConfig? appBarStyle;

  final CallPageInfoConfig? callInfo;

  final CallPageListConfig? callList;

  final CallPageHintConfig? actingOnHint;

  final CallPageActionsConfig? actions;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  factory CallPageConfig.fromJson(Map<String, Object?> json) => _$CallPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class CallPageActionsConfig with _$CallPageActionsConfig {
  const CallPageActionsConfig({
    this.callStart = const ButtonStyleConfig(),
    this.hangup = const ButtonStyleConfig(),
    this.transfer = const ButtonStyleConfig(),
    this.camera = const ButtonStyleConfig(),
    this.muted = const ButtonStyleConfig(),
    this.speaker = const ButtonStyleConfig(),
    this.held = const ButtonStyleConfig(),
    this.swap = const ButtonStyleConfig(),
    this.key = const ButtonStyleConfig(),
    this.keypadInputStyle,
  });

  final ButtonStyleConfig callStart;

  final ButtonStyleConfig hangup;

  final ButtonStyleConfig transfer;

  final ButtonStyleConfig camera;

  final ButtonStyleConfig muted;

  final ButtonStyleConfig speaker;

  final ButtonStyleConfig held;

  final ButtonStyleConfig swap;

  final ButtonStyleConfig key;

  /// Text style for the digits typed on the in-call DTMF keypad (the value shown
  /// above the keys). When unset the app falls back to its default display text
  /// style for the keypad input.
  final TextStyleConfig? keypadInputStyle;

  factory CallPageActionsConfig.fromJson(Map<String, Object?> json) => _$CallPageActionsConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallPageActionsConfigToJson(this);
}

/// Declarative configuration for the **Call Info section**.
@freezed
@JsonSerializable(explicitToJson: true)
class CallPageInfoConfig with _$CallPageInfoConfig {
  const CallPageInfoConfig({
    this.usernameTextStyle,
    this.numberTextStyle,
    this.callStatusTextStyle,
    this.processingStatusTextStyle,
  });

  final TextStyleConfig? usernameTextStyle;

  final TextStyleConfig? numberTextStyle;

  final TextStyleConfig? callStatusTextStyle;

  final TextStyleConfig? processingStatusTextStyle;

  factory CallPageInfoConfig.fromJson(Map<String, Object?> json) => _$CallPageInfoConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallPageInfoConfigToJson(this);
}

/// Colors of the call-list rows on the **Call Screen** (the list-based
/// multi-call layout): row overlays, the focused border and the per-state
/// status dots. CSS hex strings, alpha-first (#AARRGGBB) supported.
@freezed
@JsonSerializable(explicitToJson: true)
class CallPageListConfig with _$CallPageListConfig {
  const CallPageListConfig({
    this.rowBackgroundColor,
    this.rowFocusedBackgroundColor,
    this.rowFocusedBorderColor,
    this.dotRingingColor,
    this.dotOnCallColor,
    this.dotHeldColor,
  });

  final String? rowBackgroundColor;

  final String? rowFocusedBackgroundColor;

  final String? rowFocusedBorderColor;

  final String? dotRingingColor;

  final String? dotOnCallColor;

  final String? dotHeldColor;

  factory CallPageListConfig.fromJson(Map<String, Object?> json) => _$CallPageListConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallPageListConfigToJson(this);
}

/// Colors of the "Acting on" hint pill on the **Call Screen**: the pill
/// background and the highlighted affected-call names.
@freezed
@JsonSerializable(explicitToJson: true)
class CallPageHintConfig with _$CallPageHintConfig {
  const CallPageHintConfig({this.backgroundColor, this.affectedNameColor});

  final String? backgroundColor;

  final String? affectedNameColor;

  factory CallPageHintConfig.fromJson(Map<String, Object?> json) => _$CallPageHintConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallPageHintConfigToJson(this);
}

/// Declarative configuration for the **Keypad Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class KeypadPageConfig with _$KeypadPageConfig implements BasePageConfig {
  const KeypadPageConfig({
    this.systemUiOverlayStyle,
    this.textField,
    this.contactName,
    this.keypad,
    this.actionpad,
    this.background,
    this.themeOverride = const ThemeOverrideConfig(),
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  final OverlayStyleModel? systemUiOverlayStyle;

  final TextFieldConfig? textField;

  final TextFieldConfig? contactName;

  final KeypadStyleConfig? keypad;

  final ActionPadWidgetConfig? actionpad;

  @override
  final PageBackground? background;

  /// Configuration to force override the theme mode (e.g., force Dark mode).
  final ThemeOverrideConfig themeOverride;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory KeypadPageConfig.fromJson(Map<String, Object?> json) => _$KeypadPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$KeypadPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class ActionPadWidgetConfig with _$ActionPadWidgetConfig {
  const ActionPadWidgetConfig({
    this.callStart = const ButtonStyleConfig(),
    this.callTransfer = const ButtonStyleConfig(),
    this.backspace = const ButtonStyleConfig(),
  });

  final ButtonStyleConfig callStart;

  final ButtonStyleConfig callTransfer;

  /// Style of the backspace key under the dial pad.
  final ButtonStyleConfig backspace;

  /// The retired name of [backspace], read and written for as long as themes
  /// and app builds from before the rename are around.
  static const _legacyBackspaceKey = 'backspacePressed';

  // TODO(Serdun): Remove the two `_legacyBackspaceKey` blocks below, and the key
  // itself, once no stored theme carries it and every supported release line
  // reads `backspace`. Migrating the stored themes is what closes this out -
  // carrying both names forever is not the plan.
  factory ActionPadWidgetConfig.fromJson(Map<String, Object?> json) {
    // A theme saved before the rename only has the old name.
    if (json['backspace'] == null && json[_legacyBackspaceKey] != null) {
      json = {...json, 'backspace': json[_legacyBackspaceKey]};
    }
    return _$ActionPadWidgetConfigFromJson(json);
  }

  Map<String, Object?> toJson() {
    final json = _$ActionPadWidgetConfigToJson(this);
    // An app built from an older release line only looks for the old name, so a
    // theme saved here would otherwise lose this button's colors on it.
    return {...json, _legacyBackspaceKey: json['backspace']};
  }
}

@freezed
@JsonSerializable(explicitToJson: true)
class SettingsPageConfig with _$SettingsPageConfig implements BasePageConfig {
  const SettingsPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.leadingIconsColor,
    this.userIconColor,
    this.logoutIconColor,
    this.groupTitleListTile,
    this.separator,
    this.background,
    this.itemTextStyle,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  final String? leadingIconsColor;

  final String? userIconColor;

  final String? logoutIconColor;

  final GroupTitleListTileWidgetConfig? groupTitleListTile;

  /// Style of the divider lines between setting items (visibility + color).
  final SeparatorStyleConfig? separator;

  @override
  final PageBackground? background;

  final TextStyleConfig? itemTextStyle;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory SettingsPageConfig.fromJson(Map<String, Object?> json) => _$SettingsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$SettingsPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class ContactsPageConfig with _$ContactsPageConfig implements BasePageConfig {
  const ContactsPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory ContactsPageConfig.fromJson(Map<String, Object?> json) => _$ContactsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$ContactsPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class EmbeddedPageConfig with _$EmbeddedPageConfig implements BasePageConfig {
  const EmbeddedPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory EmbeddedPageConfig.fromJson(Map<String, Object?> json) => _$EmbeddedPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$EmbeddedPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class FavoritesPageConfig with _$FavoritesPageConfig implements BasePageConfig {
  const FavoritesPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory FavoritesPageConfig.fromJson(Map<String, Object?> json) => _$FavoritesPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$FavoritesPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class VoicemailPageConfig with _$VoicemailPageConfig implements BasePageConfig {
  const VoicemailPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory VoicemailPageConfig.fromJson(Map<String, Object?> json) => _$VoicemailPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$VoicemailPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class CallCenterPageConfig with _$CallCenterPageConfig implements BasePageConfig {
  const CallCenterPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory CallCenterPageConfig.fromJson(Map<String, Object?> json) => _$CallCenterPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$CallCenterPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class SystemNotificationsPageConfig with _$SystemNotificationsPageConfig implements BasePageConfig {
  const SystemNotificationsPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory SystemNotificationsPageConfig.fromJson(Map<String, Object?> json) =>
      _$SystemNotificationsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$SystemNotificationsPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class ConversationsPageConfig with _$ConversationsPageConfig implements BasePageConfig {
  const ConversationsPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory ConversationsPageConfig.fromJson(Map<String, Object?> json) => _$ConversationsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$ConversationsPageConfigToJson(this);
}

@freezed
@JsonSerializable(explicitToJson: true)
class RecentsPageConfig with _$RecentsPageConfig implements BasePageConfig {
  const RecentsPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  /// Configuration to force override the theme mode.
  final ThemeOverrideConfig themeOverride;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory RecentsPageConfig.fromJson(Map<String, Object?> json) => _$RecentsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$RecentsPageConfigToJson(this);
}

/// Configuration for the **Core URL assign (server address) Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class LoginCoreUrlAssignPageConfig with _$LoginCoreUrlAssignPageConfig implements BasePageConfig {
  const LoginCoreUrlAssignPageConfig({
    this.themeOverride = const ThemeOverrideConfig(),
    this.systemUiOverlayStyle,
    this.background,
    this.appBarBlurredSurface,
    this.appBarStyle,
  });

  final ThemeOverrideConfig themeOverride;

  final OverlayStyleModel? systemUiOverlayStyle;

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory LoginCoreUrlAssignPageConfig.fromJson(Map<String, Object?> json) =>
      _$LoginCoreUrlAssignPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$LoginCoreUrlAssignPageConfigToJson(this);
}

/// Configuration for the **per-number call log (CDR details) Screen**.
@freezed
@JsonSerializable(explicitToJson: true)
class NumberCdrsPageConfig with _$NumberCdrsPageConfig implements BasePageConfig {
  const NumberCdrsPageConfig({this.background, this.appBarBlurredSurface, this.appBarStyle});

  @override
  final PageBackground? background;

  @override
  final BlurredSurfaceConfig? appBarBlurredSurface;

  @override
  final AppBarConfig? appBarStyle;

  factory NumberCdrsPageConfig.fromJson(Map<String, Object?> json) => _$NumberCdrsPageConfigFromJson(json);

  Map<String, Object?> toJson() => _$NumberCdrsPageConfigToJson(this);
}
