import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_shell.dart';
import 'package:webtrit_phone/app/router/main_shell.dart';
import 'package:webtrit_phone/blocs/app/app_bloc.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/resolvers/resolvers.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'deeplinks.dart';

export 'package:auto_route/auto_route.dart' show ReevaluateListenable;
export 'package:auto_route/auto_route.dart' show ReevaluateListenable, AutoRouteObserver;

part 'app_router.gr.dart';

final _logger = Logger('AppRouter');

@AutoRouterConfig(replaceInRouteName: null)
class AppRouter extends RootStackRouter {
  AppRouter(
    this._appBloc,
    this._appPermissions,
    this._systemInfoRepository,
    EmbeddedData? launchEmbeddedData,
    BottomMenuConfig bottomMenuFeature,
    InitialTabResolver initialTabResolver,
    FeatureChecker featureChecker,
  ) {
    _launchEmbeddedData = launchEmbeddedData;
    _bottomMenuFeature = bottomMenuFeature;
    _initialTabResolver = initialTabResolver;
    _featureChecker = featureChecker;
  }

  final AppBloc _appBloc;
  final AppPermissions _appPermissions;
  final SystemInfoRepository _systemInfoRepository;

  late EmbeddedData? _launchEmbeddedData;
  late BottomMenuConfig _bottomMenuFeature;

  late InitialTabResolver _initialTabResolver;
  late FeatureChecker _featureChecker;

  /// Updates dependencies dynamically without recreating the router
  void updateConfiguration(
    EmbeddedData? launchEmbeddedData,
    BottomMenuConfig bottomMenuFeature,
    InitialTabResolver initialTabResolver,
    FeatureChecker featureChecker,
  ) {
    _launchEmbeddedData = launchEmbeddedData;
    _bottomMenuFeature = bottomMenuFeature;
    _initialTabResolver = initialTabResolver;
    _featureChecker = featureChecker;
  }

  Session get session => _appBloc.state.session;

  /// Whether a permission the app asks for is not granted yet.
  Future<bool> get appPermissionsNotGranted => _appPermissions.anyNotGranted;

  /// Indicates whether the user agreement is unaccepted.
  ///
  /// Navigates the user to the agreement screen if the agreement status
  /// is anything other than `accepted`.
  bool get appUserAgreementUnaccepted => !_appBloc.state.userAgreementStatus.isAccepted;

  /// Indicates whether the contacts agreement is unaccepted.
  ///
  /// Navigates the user to the contacts agreement screen only once.
  /// If the user views the agreement and does not accept it, the status
  /// is updated to `declined`, ensuring the user does not see the screen again automatically.
  bool get appContactsAgreementUnaccepted => _appBloc.state.contactsAgreementStatus.isPending;

  /// Whether the contacts agreement still has to be shown: pending, and the contacts tab
  /// shows the phone's own contacts.
  bool get _contactsAgreementPending {
    final contactsSourceTypes = _bottomMenuFeature.getTabEnabled<ContactsBottomMenuTab>()?.contactSourceTypes;
    final isLocalContactsEnabled = contactsSourceTypes?.contains(ContactSourceType.local) ?? false;
    return appContactsAgreementUnaccepted && isLocalContactsEnabled;
  }

  bool _leavingSignIn = false;

  /// Leaves the sign-in for where it leads ([_afterSignIn]), once. A sign-in brings more than
  /// one reevaluation of the routes (the session, then the status), and the permission
  /// queries in between give the second one time to arrive while the first still waits; it
  /// is dropped, so the next screen is built once.
  Future<void> _leaveSignIn(StackRouter router) async {
    if (_leavingSignIn) return;
    _leavingSignIn = true;
    try {
      router.replaceAll([await _afterSignIn()]);
    } finally {
      _leavingSignIn = false;
    }
  }

  /// Where a sign-in leads once its last step is done.
  ///
  /// The permissions are asked for here and only here - a step on the way from the sign-in
  /// to the main screen, never a gate of the main screen: a start of an app already signed
  /// in goes straight in, whatever was granted, and a permission refused later is reported
  /// where it is used. The agreements come first (the contacts one decides whether contacts
  /// are asked for), so while one is open this leads to the main screen, whose guard shows
  /// it, and the agreement's own exit comes back here.
  Future<PageRouteInfo> _afterSignIn() async {
    if (!session.isLoggedIn) return const MainShellRoute();
    if (appUserAgreementUnaccepted || _contactsAgreementPending) return const MainShellRoute();
    if (await appPermissionsNotGranted) return const PermissionsScreenPageRoute();
    return const MainShellRoute();
  }

  /// Retrieves the initial tab  for the main screen.
  ///
  /// This getter determines the initial tab to display on the main screen
  BottomMenuTab get _mainInitialTab => _initialTabResolver.resolve();

  @override
  List<AutoRoute> get routes => [
    // Over every other route, as a text can be opened from any screen.
    AutoRoute(page: WatchTextScreenPageRoute.page, path: '/watch-text'),
    AutoRoute(
      page: AppShellRoute.page,
      path: '/',
      children: [
        RedirectRoute(path: '', redirectTo: MainShellRoute.name),
        AutoRoute.guarded(
          page: LoginRouterPageRoute.page,
          onNavigation: onLoginScreenPageRouteGuardNavigation,
          path: 'login',
          children: [
            AutoRoute(page: LoginModeSelectScreenPageRoute.page),
            AutoRoute(page: LoginCoreUrlAssignScreenPageRoute.page),
            AutoRoute(page: LoginDeviceLimitScreenPageRoute.page),
            AutoRoute(
              page: LoginSwitchScreenPageRoute.page,
              children: [
                AutoRoute(page: LoginTypeSelectScreenPageRoute.page, maintainState: false),
                AutoRoute(
                  page: LoginOtpSigninRouterPageRoute.page,
                  maintainState: false,
                  children: [
                    AutoRoute(page: LoginOtpSigninRequestScreenPageRoute.page, maintainState: false),
                    AutoRoute(page: LoginOtpSigninVerifyScreenPageRoute.page, maintainState: false),
                  ],
                ),
                AutoRoute(page: LoginPasswordSigninScreenPageRoute.page, maintainState: false),
                AutoRoute(page: LoginQrSigninScreenPageRoute.page, maintainState: false),
                AutoRoute(
                  page: LoginSignupRouterPageRoute.page,
                  maintainState: false,
                  children: [
                    AutoRoute(page: LoginSignupRequestScreenPageRoute.page, maintainState: false),
                    AutoRoute(page: LoginSignupEmbeddedRequestScreenPageRoute.page, maintainState: false),
                    AutoRoute(page: LoginSignupVerifyScreenPageRoute.page, maintainState: false),
                  ],
                ),
              ],
            ),
          ],
        ),
        AutoRoute.guarded(
          page: PermissionsScreenPageRoute.page,
          onNavigation: onPermissionsScreenPageRouteGuardNavigation,
          path: 'permissions',
        ),
        AutoRoute.guarded(
          page: UpdateRequiredScreenPageRoute.page,
          onNavigation: onUpdateRequiredScreenGuardNavigation,
          path: 'update-required',
        ),
        AutoRoute.guarded(
          page: CompatibilityIssueScreenPageRoute.page,
          onNavigation: onCompatibilityIssueScreenGuardNavigation,
          path: 'compatibility-issue',
        ),
        AutoRoute.guarded(
          page: UserAgreementScreenPageRoute.page,
          onNavigation: onUserAgreementScreenPageRouteGuardNavigation,
          path: 'user-agreement',
        ),
        AutoRoute.guarded(
          page: ContactsAgreementScreenPageRoute.page,
          onNavigation: onContactsAgreementScreenPageRouteGuardNavigation,
          path: 'contacts-agreement',
        ),
        AutoRoute.guarded(
          page: AutoprovisionScreenPageRoute.page,
          onNavigation: onAutoprovisionScreenPageRouteGuardNavigation,
          path: 'autoprovision',
        ),
        AutoRoute.guarded(
          page: MainShellRoute.page,
          onNavigation: onMainShellRouteGuardNavigation,
          path: MainShellRoute.name,
          children: [
            AutoRoute(
              page: MainScreenPageRoute.page,
              path: '',
              children: [
                AutoRoute(page: MainHubScreenPageRoute.page, path: 'hub'),
                AutoRoute(
                  page: FavoritesRouterPageRoute.page,
                  path: MainFlavor.favorites.name,
                  children: [
                    AutoRoute(page: FavoritesScreenPageRoute.page, path: ''),
                    AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                    AutoRoute(page: CallLogScreenPageRoute.page, path: 'call_log'),
                    AutoRoute(page: NumberCdrsScreenPageRoute.page, path: 'number_cdrs'),
                  ],
                ),

                AutoRoute(
                  page: RecentsRouterPageRoute.page,
                  path: MainFlavor.recents.name,
                  children: [
                    AutoRoute(page: RecentsScreenPageRoute.page, path: ''),
                    AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                    AutoRoute(page: CallLogScreenPageRoute.page, path: 'call_log'),
                    AutoRoute(page: NumberCdrsScreenPageRoute.page, path: 'number_cdrs'),
                  ],
                ),
                AutoRoute(
                  page: RecentCdrsRouterPageRoute.page,
                  path: MainFlavor.recents.name,
                  children: [
                    AutoRoute(page: RecentCdrsScreenPageRoute.page, path: ''),
                    AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                    AutoRoute(page: CallLogScreenPageRoute.page, path: 'call_log'),
                    AutoRoute(page: NumberCdrsScreenPageRoute.page, path: 'number_cdrs'),
                  ],
                ),

                AutoRoute(
                  page: ContactsRouterPageRoute.page,
                  path: MainFlavor.contacts.name,
                  children: [
                    AutoRoute(
                      page: ContactsScreenPageRoute.page,
                      guards: [
                        // Redirects to the appropriate screen if required parameters are missing
                        // This ensures that necessary data is passed to the  screen when the initial route is loaded.
                        AutoRouteGuard.redirect(
                          (resolver) => ContactsScreenPage.getPageRouteInfo(
                            resolver.route,
                            () => _bottomMenuFeature.getTabEnabled<ContactsBottomMenuTab>()?.contactSourceTypes ?? [],
                          ),
                        ),
                      ],
                      path: '',
                    ),
                    // The same tab, arranged for a deployment that offers
                    // favourites as a filter. A sibling rather than a second
                    // router: everything a contact leads to - the card, the
                    // call log - is the same from either.
                    AutoRoute(
                      page: ContactsFilterScreenPageRoute.page,
                      guards: [
                        AutoRouteGuard.redirect(
                          (resolver) => ContactsFilterScreenPage.getPageRouteInfo(
                            resolver.route,
                            () => _bottomMenuFeature.getTabEnabled<ContactsBottomMenuTab>()?.listSelections ?? [],
                          ),
                        ),
                      ],
                      path: ContactsBottomMenuTab.unifiedSegment,
                    ),
                    AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                    AutoRoute(page: CallLogScreenPageRoute.page, path: 'call_log'),
                    AutoRoute(page: NumberCdrsScreenPageRoute.page, path: 'number_cdrs'),
                  ],
                ),
                AutoRoute(page: KeypadScreenPageRoute.page, path: MainFlavor.keypad.name),
                // Embedded flavors
                AutoRoute(page: EmbeddedTabPageRoute.page, path: 'embedded/:id', usesPathAsKey: true),
                AutoRoute(page: ConversationsScreenPageRoute.page, path: MainFlavor.messaging.name),
                AutoRoute(page: CallCenterTabPageRoute.page, path: MainFlavor.callCenter.name),
                AutoRoute(
                  page: VoicemailRouterPageRoute.page,
                  path: MainFlavor.voicemail.name,
                  guards: [
                    FeatureGuard(
                      shouldAllow: () => _featureChecker.isEnabled(FeatureFlag.voicemail),
                      onDenied: UndefinedScreenPageRoute(undefinedType: UndefinedType.stackScreenNotSupported),
                    ),
                  ],
                  children: [
                    AutoRoute(page: VoicemailTabPageRoute.page, path: ''),
                    AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                  ],
                ),
              ],
            ),
            AutoRoute(page: ChatConversationScreenPageRoute.page, path: 'chat_conversation'),
            AutoRoute(page: SmsConversationScreenPageRoute.page, path: 'sms_conversation'),
            AutoRoute(page: GroupMmsConversationScreenPageRoute.page, path: 'group_mms_conversation'),
            AutoRoute(page: ConversationMediaScreenPageRoute.page, path: 'conversation_media'),
            AutoRoute(page: CallToActionsWebPageRoute.page, path: 'demo'),
            CustomRoute(
              page: CallScreenPageRoute.page,
              path: 'call',
              fullscreenDialog: true,
              transitionsBuilder: TransitionsBuilders.fadeIn,
              children: callScreenRoutes,
            ),
            AutoRoute(page: SystemNotificationsPageRoute.page, path: 'system-notifications', fullscreenDialog: true),
            AutoRoute(
              page: SettingsRouterPageRoute.page,
              path: 'settings',
              fullscreenDialog: true,
              children: [
                AutoRoute(
                  page: SettingsScreenPageRoute.page,
                  path: '',
                  fullscreenDialog: true, // for AutoLeadingButton show correct CloseButton
                ),
                AutoRoute(page: AboutScreenPageRoute.page, path: 'about'),
                AutoRoute(page: HelpScreenPageRoute.page, path: 'help'),
                AutoRoute(page: LanguageScreenPageRoute.page, path: 'language'),
                AutoRoute(
                  page: NetworkRouterPageRoute.page,
                  path: 'network',
                  children: [
                    AutoRoute(page: NetworkScreenPageRoute.page, path: ''),
                    AutoRoute(page: IncomingCallTypeScreenPageRoute.page, path: 'type/:type'),
                  ],
                ),
                AutoRoute(page: MediaSettingsScreenPageRoute.page, path: 'media-settings'),
                AutoRoute(page: CacheManagementScreenPageRoute.page, path: 'cache-management'),
                AutoRoute(page: AttachmentsSettingsScreenPageRoute.page, path: 'attachments'),
                AutoRoute(page: SelfConfigScreenPageRoute.page, path: 'self_config'),
                AutoRoute(page: ThemeModeScreenPageRoute.page, path: 'theme-mode'),
                AutoRoute(page: DevToolsScreenPageRoute.page, path: 'dev-tools'),
                AutoRoute(page: DiagnosticScreenPageRoute.page, path: 'diagnostic'),
                // Declared whatever the deployment offers: the route table is
                // built once, before system-info is known, and a route left
                // out here can never be navigated to later. What decides
                // whether the call center is reachable is the settings row.
                AutoRoute(page: CallCenterScreenPageRoute.page, path: 'call-center'),
                AutoRoute(
                  page: VoicemailScreenPageRoute.page,
                  path: 'voicemail',
                  guards: [
                    FeatureGuard(
                      shouldAllow: () => _featureChecker.isEnabled(FeatureFlag.voicemail),
                      onDenied: UndefinedScreenPageRoute(undefinedType: UndefinedType.stackScreenNotSupported),
                    ),
                  ],
                ),
                // The settings stack reaches a contact from the voicemail screen
                // it hosts, so it declares the route the same way a tab does.
                AutoRoute(page: ContactScreenPageRoute.page, path: 'contact'),
                AutoRoute(page: PresenceSettingsScreenPageRoute.page, path: 'presence'),
                AutoRoute(page: CallerIdSettingsScreenPageRoute.page, path: 'caller-id'),
                AutoRoute(page: SessionsScreenPageRoute.page, path: 'sessions'),
              ],
            ),
          ],
        ),
        AutoRoute.guarded(
          page: TeardownScreenPageRoute.page,
          path: 'teardown',
          onNavigation: onTeardownScreenGuardNavigation,
        ),
        // Unguarded: it leaves for the main shell by itself, and that guard
        // decides where a session that ended meanwhile goes.
        AutoRoute(page: SessionRestartScreenPageRoute.page, path: 'session-restart'),
        AutoRoute(page: TermsConditionsScreenPageRoute.page, path: 'terms-conditions'),
        AutoRoute(page: ErrorDetailsScreenPageRoute.page, path: 'error-details'),
        AutoRoute(page: LogRecordsConsoleScreenPageRoute.page, path: 'log-records-console'),
        AutoRoute(page: UndefinedScreenPageRoute.page, path: 'undefined'),
        AutoRoute(page: EmbeddedScreenPageRoute.page, path: 'embedded'),
      ],
    ),
  ];

  Future<void> onLoginScreenPageRouteGuardNavigation(NavigationResolver resolver, StackRouter router) async {
    _logger.fine(_onNavigationLoggerMessage('onLoginScreenPageRouteGuardNavigation', resolver));

    if (session.isLoggedIn) {
      resolver.next(false);
      await _leaveSignIn(router);
    } else {
      resolver.next(true);
    }
  }

  Future<void> onPermissionsScreenPageRouteGuardNavigation(NavigationResolver resolver, StackRouter router) async {
    _logger.fine(_onNavigationLoggerMessage('onPermissionsScreenPageRouteGuardNavigation', resolver));

    if (await appPermissionsNotGranted) {
      resolver.next(true);
    } else {
      resolver.next(false);
      router.replaceAll([const MainShellRoute()]);
    }
  }

  Future<void> onUserAgreementScreenPageRouteGuardNavigation(NavigationResolver resolver, StackRouter router) async {
    _logger.fine(_onNavigationLoggerMessage('onUserAgreementScreenPageRouteGuardNavigation', resolver));

    if (appUserAgreementUnaccepted) {
      resolver.next(true);
    } else {
      resolver.next(false);
      await _leaveSignIn(router);
    }
  }

  Future<void> onContactsAgreementScreenPageRouteGuardNavigation(
    NavigationResolver resolver,
    StackRouter router,
  ) async {
    _logger.fine(_onNavigationLoggerMessage('onContactsAgreementScreenPageRouteGuardNavigation', resolver));

    if (appContactsAgreementUnaccepted) {
      resolver.next(true);
    } else {
      resolver.next(false);
      await _leaveSignIn(router);
    }
  }

  /// Keeps the user on the too-old-app gate while the app is still below the
  /// backend-declared minimum, and lets them back into the app automatically
  /// once the server lowers the requirement (reevaluation fires because
  /// [AppState.compareToReevaluate] now includes appCompatibility).
  void onUpdateRequiredScreenGuardNavigation(NavigationResolver resolver, StackRouter router) {
    _logger.fine(_onNavigationLoggerMessage('onUpdateRequiredScreenGuardNavigation', resolver));

    final state = _appBloc.state;
    // Stay on the gate only while an authenticated user is still too old. Once the
    // user logs out (or the server lowers the minimum), bounce to MainShell and let
    // its guard route to login/teardown/main as appropriate.
    if (state.status == AppLifecycleStatus.authenticated && state.appCompatibility is AppVersionTooOld) {
      resolver.next(true);
    } else {
      resolver.next(false);
      router.replaceAll([const MainShellRoute()]);
    }
  }

  /// Keeps the user on the unsupported-core gate while the backend core remains
  /// outside the supported constraint, and returns them to the app once it is
  /// back in range.
  void onCompatibilityIssueScreenGuardNavigation(NavigationResolver resolver, StackRouter router) {
    _logger.fine(_onNavigationLoggerMessage('onCompatibilityIssueScreenGuardNavigation', resolver));

    final state = _appBloc.state;
    // Stay on the gate only while an authenticated user still faces an unsupported
    // core. Once the user logs out (or the core returns to range), bounce to
    // MainShell and let its guard route to login/teardown/main as appropriate.
    if (state.status == AppLifecycleStatus.authenticated && state.appCompatibility is CoreVersionUnsupported) {
      resolver.next(true);
    } else {
      resolver.next(false);
      router.replaceAll([const MainShellRoute()]);
    }
  }

  /// Orchestrates navigation logic for the application's main shell.
  ///
  /// Evaluates the current [AppLifecycleStatus] and enforces access control based on
  /// authentication state and legal agreements. Permissions are not checked here: they are
  /// asked for on the way in from a sign-in ([_afterSignIn]), never as a gate.
  Future<void> onMainShellRouteGuardNavigation(NavigationResolver resolver, StackRouter router) async {
    _logger.fine(_onNavigationLoggerMessage('onMainShellRouteGuardNavigation', resolver));

    final state = _appBloc.state;

    // Intercept the navigation if a teardown sequence is active.
    // Replacing the route ensures MainShell is unmounted and its resources are released.
    if (state.status == AppLifecycleStatus.teardown) {
      resolver.next(false);
      router.replaceAll([const TeardownScreenPageRoute()]);
      return;
    }

    // Redirect to authentication flow if the user is not logged in.
    if (state.status != AppLifecycleStatus.authenticated) {
      resolver.next(false);
      router.replaceAll([LoginRouterPageRoute(launchEmbeddedData: _launchEmbeddedData)]);
      return;
    }

    // Ensure system info is in cache before MainShell builds.
    // Several provider create: callbacks call getLocalSystemInfo() synchronously;
    // without this guard the app crashes if system info was cleared (e.g. during
    // session cleanup after an FGS failure) or was never fetched in this session.
    //
    // A missing value is not fetched here: the configuration this guard and the
    // shell are about to use was built without it, and would stay so for the
    // whole session. The restart screen loads it and comes back once the
    // configuration carries it (see [SessionRestartScreen]).
    final systemInfo = await _systemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly);
    if (systemInfo == null) {
      _logger.info('onMainShellRouteGuardNavigation: no system info stored, loading it first');
      resolver.next(false);
      router.replaceAll([SessionRestartScreenPageRoute()]);
      return;
    }

    // Enforce the force-update gate before agreements/permissions: a too-old app
    // or an unsupported backend core must update or log out, full-screen, with no
    // blink of the real main content behind a dialog. The decision lives in
    // [AppState.appCompatibility] (resolved by AppBloc from system-info);
    // reevaluation fires when it flips (see AppState.compareToReevaluate).
    switch (state.appCompatibility) {
      case AppVersionTooOld():
        resolver.next(false);
        router.replaceAll([const UpdateRequiredScreenPageRoute()]);
        return;
      case CoreVersionUnsupported():
        resolver.next(false);
        router.replaceAll([const CompatibilityIssueScreenPageRoute()]);
        return;
      case AppCompatible():
        break;
    }

    // Enforce mandatory legal agreements.
    if (appUserAgreementUnaccepted) {
      resolver.next(false);
      router.replaceAll([const UserAgreementScreenPageRoute()]);
      return;
    }

    if (_contactsAgreementPending) {
      resolver.next(false);
      router.replaceAll([const ContactsAgreementScreenPageRoute()]);
      return;
    }

    // Authorization and requirements finalized. Resolve to MainScreen with the designated initial tab.
    resolver.overrideNext(
      children: [
        MainScreenPageRoute(
          children: [
            switch (_mainInitialTab) {
              // Recents and contacts each come in more than one arrangement,
              // and which one a tab leads to is answered in one place - see
              // the helpers below - because it is also asked when the tab set
              // itself is built.
              final RecentsBottomMenuTab tab => recentsRouteOf(tab),
              final ContactsBottomMenuTab tab => contactsRouteOf(tab),
              // Embedded tab
              EmbeddedBottomMenuTab(id: final id) => EmbeddedTabPageRoute(id: id),
              // Other standard tabs
              CallCenterBottomMenuTab() => const CallCenterTabPageRoute(),
              FavoritesBottomMenuTab() => const FavoritesRouterPageRoute(),
              KeypadBottomMenuTab() => const KeypadScreenPageRoute(),
              MessagingBottomMenuTab() => const ConversationsScreenPageRoute(),
              VoicemailBottomMenuTab() => const VoicemailRouterPageRoute(),
            },
          ],
        ),
      ],
    );
  }

  /// Manages route stability during the teardown process.
  ///
  /// Allows access to the teardown screen only while the app is in the
  /// teardown lifecycle state. Otherwise, redirects to the appropriate
  /// route (e.g. MainShell when authenticated, Login when unauthenticated).
  void onTeardownScreenGuardNavigation(NavigationResolver resolver, StackRouter router) {
    _logger.fine(_onNavigationLoggerMessage('onTeardownScreenGuardNavigation', resolver));

    final state = _appBloc.state;

    if (state.status == AppLifecycleStatus.teardown) {
      // Actively tearing down: allow navigation to the teardown screen.
      resolver.next(true);
    } else if (state.status == AppLifecycleStatus.unauthenticated) {
      // Teardown finalized or user not authenticated: proceed to login.
      resolver.next(false);
      router.replaceAll([LoginRouterPageRoute(launchEmbeddedData: _launchEmbeddedData)]);
    } else {
      // For any other state (e.g. authenticated), prevent teardown access
      // and return the user to the main application shell.
      resolver.next(false);
      router.replaceAll([const MainShellRoute()]);
    }
  }

  Future<void> onAutoprovisionScreenPageRouteGuardNavigation(NavigationResolver resolver, StackRouter router) async {
    _logger.fine(_onNavigationLoggerMessage('onAutoprovisionScreenPageRouteGuardNavigation', resolver));

    final query = resolver.route.queryParams;
    final configToken = query.optString('config_token');

    // Protect from invalid token or redirect to the main shell in case
    // when new token is aplied by appbloc and provisioning screen is initial
    // so the reevaluation will be triggered
    if (configToken != null && configToken.isNotEmpty && !resolver.isReevaluating) {
      resolver.next(true);
    } else if (resolver.isReevaluating && session.isLoggedIn) {
      // The token was applied and signed the user in: the way in goes on from here.
      resolver.next(false);
      await _leaveSignIn(router);
    } else {
      resolver.next(false);
      router.replaceAll([const MainShellRoute()]);
    }
  }

  FutureOr<DeepLink> deepLinkBuilder(PlatformDeepLink deepLink) {
    final handlers = <DeepLinkHandler>[
      // Internal deep-links within the platform
      HandleReturnToMain(deepLink),
      // External deep-links from outside the application
      HandleCall(deepLink, this),
      HandleAutoprovision(deepLink),
      HandleNotDefinedPath(deepLink, this),
    ];

    for (final handler in handlers) {
      final deeplink = handler.handle();
      if (deeplink != null) return deeplink;
    }

    return DeepLink.defaultPath;
  }
}

/// Where a configured bottom-menu tab leads.
///
/// Stated once per tab because each answer is asked in two places - when the
/// tab set is built and when the app opens straight onto one of them - and the
/// two disagreeing is invisible until someone runs the app and lands on the
/// wrong screen.
PageRouteInfo<dynamic> contactsRouteOf(ContactsBottomMenuTab tab) {
  // Naming the screen is what makes the answer an answer: this tab's router
  // has a default child, so a route built without children silently lands on
  // it - which is the wrong screen for half the deployments.
  return ContactsRouterPageRoute(
    children: [
      switch (tab.layout) {
        ContactsUnifiedLayout() => ContactsFilterScreenPageRoute(selections: tab.listSelections),
        ContactsTabbedLayout() => ContactsScreenPageRoute(sourceTypes: tab.contactSourceTypes),
      },
    ],
  );
}

/// Where a recents tab leads: the two arrangements are routers of their own,
/// so picking the router is the whole of it.
PageRouteInfo<dynamic> recentsRouteOf(RecentsBottomMenuTab tab) {
  return tab.supportsCallHistory ? const RecentCdrsRouterPageRoute() : const RecentsRouterPageRoute();
}

/// The mailbox as its own bottom-menu tab, named from the root.
const voicemailTabRoute = MainScreenPageRoute(children: [VoicemailRouterPageRoute()]);

/// The mailbox under settings, named with the settings list under it so the
/// page returns to that list when it is closed.
const voicemailSettingsRoute = SettingsRouterPageRoute(
  children: [SettingsScreenPageRoute(), VoicemailScreenPageRoute()],
);

/// Where the mailbox is in this deployment: its own tab when the bottom menu
/// has one, otherwise the screen under settings.
PageRouteInfo<dynamic> voicemailRouteOf(BottomMenuConfig config) {
  return config.getTabEnabled<VoicemailBottomMenuTab>() != null ? voicemailTabRoute : voicemailSettingsRoute;
}

Object _onNavigationLoggerMessage(String callbackName, NavigationResolver resolver) {
  return () =>
      '$callbackName: ${resolver.route.name} (${resolver.route.fullPath}) isReevaluating=${resolver.isReevaluating}';
}

class FeatureGuard implements AutoRouteGuard {
  FeatureGuard({required this.shouldAllow, this.onDenied});

  final bool Function() shouldAllow;
  final PageRouteInfo? onDenied;

  @override
  void onNavigation(NavigationResolver resolver, StackRouter router) {
    if (shouldAllow()) {
      resolver.next(true);
    } else {
      resolver.next(false);
      if (onDenied != null) {
        resolver.redirectUntil(onDenied!);
      }
    }
  }
}

/// The pages of the call screen: the call itself first - the default screen
/// on a phone, the face on a watch - each other page taking the place of the
/// controls, back returning to the one before. A phone opens the room in full
/// screen, one participant of it and the CRM page of the call, declaring its
/// stack itself (CallScreenHandset); a watch opens the rest.
final List<AutoRoute> callScreenRoutes = [
  AutoRoute(page: CallHomeScreenPageRoute.page, path: '', initial: true),
  AutoRoute(page: ConferenceFullScreenPageRoute.page, path: 'room'),
  AutoRoute(page: ConferenceParticipantPageRoute.page, path: 'room-participant'),
  AutoRoute(page: EmbeddedScreenPageRoute.page, path: 'crm'),
  AutoRoute(page: CallWatchMoreScreenPageRoute.page, path: 'more'),
  AutoRoute(page: CallWatchAudioScreenPageRoute.page, path: 'audio'),
  AutoRoute(page: CallWatchTransferScreenPageRoute.page, path: 'transfer'),
  AutoRoute(page: CallWatchCallsScreenPageRoute.page, path: 'calls'),
  AutoRoute(page: CallWatchConferenceScreenPageRoute.page, path: 'conference'),
  AutoRoute(page: CallWatchParticipantScreenPageRoute.page, path: 'participant'),
];
