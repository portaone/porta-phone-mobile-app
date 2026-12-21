import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:auto_route/auto_route.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call_routing/cubit/call_routing_cubit.dart';
import 'package:webtrit_phone/features/messaging/widgets/sms_sender_number_sheet.dart';
import 'package:webtrit_phone/features/messaging/widgets/user_sms_numbers_builder.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/features/messaging/extensions/contact.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../contact.dart';
import '../extensions/extensions.dart';

final _logger = Logger('ContactScreen');

class ContactScreen extends StatefulWidget {
  const ContactScreen({
    super.key,
    required this.enableAppBarChat,
    required this.enableTileFavorite,
    required this.enableTileVoiceCall,
    required this.enableTileVideoCall,
    required this.enableTileSms,
    required this.enableTileChat,
    required this.enableTileTransfer,
    required this.enableTileCallLog,
    required this.enableTileEmail,
    required this.useCdrsForHistory,
    this.smsSenderRules = SmsSenderRules.any,
  });

  final bool enableAppBarChat;
  final bool enableTileFavorite;
  final bool enableTileVoiceCall;
  final bool enableTileVideoCall;
  final bool enableTileSms;
  final bool enableTileChat;
  final bool enableTileTransfer;
  final bool enableTileCallLog;
  final bool enableTileEmail;
  final bool useCdrsForHistory;

  /// Which of the user's numbers a new SMS may go from; one that may not is
  /// offered disabled, never taken by itself.
  final SmsSenderRules smsSenderRules;

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  late final _callController = CallControllerScope.of(context);

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ContactBloc, ContactState>(
      builder: (context, state) {
        final contact = state.contact;
        if (contact == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

        final purpose = context.pickPurpose;

        return AdaptiveLayout(
          handset: (context) => _handset(context, contact),
          watch: (context) => ContactScreenWatch(
            contact: contact,
            onCall: widget.enableTileVoiceCall ? (number) => _call(number, contact, video: false) : null,
            pickLabel: purpose == null ? null : (phone) => purpose.pickLabel(_candidate(phone, contact)),
            pickIcon: purpose?.pickIcon,
            onPick: purpose == null ? null : (phone) => _pickCallback(purpose, phone, contact),
            onVideoCall: widget.enableTileVideoCall ? (number) => _call(number, contact, video: true) : null,
            onMessage: (widget.enableTileChat || widget.enableAppBarChat) && contact.canMessage
                ? () => _navigateToChatConversation(contact)
                : null,
            onCallLog: widget.enableTileCallLog ? _onCallLogPressed : null,
            onFavoriteChanged: widget.enableTileFavorite
                ? (phone, favorite) => _onFavoriteChanged(favorite, phone, contact)
                : null,
            onEmail: widget.enableTileEmail ? _onEmailPressed : null,
          ),
        );
      },
      listener: (BuildContext context, ContactState state) {
        if (state.deleted) _onContactDeleted();
      },
    );
  }

  Widget _handset(BuildContext context, Contact contact) {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final themeData = Theme.of(context);
    final l10n = context.l10n;
    final presenceParams = PresenceViewParams.of(context);
    final purpose = context.pickPurpose;
    final registeredAsOf = context.select<ContactBloc, DateTime?>((bloc) => bloc.state.registeredAsOf);

    final contactSourceId = contact.sourceId;
    final contactSmsNumbers = contact.smsNumbers;
    final presenseInfo = contact.presenceInfo;
    final dialogInfo = contact.dialogInfo;
    final email = contact.emails.firstOrNull?.address;

    // Sending needs a number on both sides: without one of the user's
    // own the message has no sender, and the action would be offered
    // only to do nothing when pressed.
    bool canSendSmsTo(String number, List<String> userSmsNumbers) =>
        widget.enableTileSms && userSmsNumbers.isNotEmpty && contactSmsNumbers.contains(number);

    // Something to say about the contact: a published status, or, for the
    // many phones that never publish one, at least whether theirs is
    // registered - which is what their mark in the lists is drawn from.
    final showPresenceInfo =
        presenceParams.hybridPresenceSupport &&
        contact.sourceType == ContactSourceType.external &&
        (presenseInfo.isNotEmpty || contact.registered != null);

    final showDialogsInfo =
        presenceParams.hybridPresenceSupport &&
        presenceParams.blfViaSipSupport &&
        contact.sourceType == ContactSourceType.external &&
        dialogInfo.isNotEmpty;

    final bool dialogSipSubAvaliable =
        contact.sourceType == ContactSourceType.external &&
        presenceParams.hybridPresenceSupport &&
        presenceParams.blfViaSipSupport;

    final bool presenceSipSubAvaliable =
        contact.sourceType == ContactSourceType.external &&
        presenceParams.hybridPresenceSupport &&
        presenceParams.presenceViaSipSupport;

    final bool sipSubsAvailable = dialogSipSubAvaliable || presenceSipSubAvaliable;

    final bool showOptionsSection = sipSubsAvailable; // && yourNextOptionFeature

    return BlocBuilder<CallBloc, CallState>(
      buildWhen: (previous, current) => previous.activeCalls != current.activeCalls,
      builder: (context, callState) {
        final hasActiveCall = callState.activeCalls.isNotEmpty;

        return BlocBuilder<CallRoutingCubit, CallRoutingState?>(
          builder: (context, callRoutingState) => Scaffold(
            appBar: PageAppBar(
              actions: [
                if (widget.enableAppBarChat && contact.canMessage)
                  SemanticAction(
                    label: l10n.numberActions_chat,
                    identifier: contactChatId,
                    child: IconButton(
                      icon: const Icon(Icons.message),
                      onPressed: () => _navigateToChatConversation(contact),
                    ),
                  ),
              ],
            ),
            // Anchor of the screen: a flow can tell it is on a contact
            // card before it touches any of the controls.
            body: SemanticId(
              identifier: contactScreenId,
              child: ListView(
                children: [
                  Container(
                    padding: kAllPadding16,
                    alignment: Alignment.center,
                    child: LeadingAvatar(
                      username: contact.displayTitle,
                      thumbnail: contact.thumbnail,
                      thumbnailUrl: contact.thumbnailUrl ?? GravatarUrl.forEmail(email),
                      radius: 50,
                    ),
                  ),
                  Text(contact.displayTitle, style: themeData.textTheme.headlineMedium, textAlign: TextAlign.center),
                  const Divider(height: 16),
                  for (final (index, entry) in contact.displayPhoneEntries.indexed)
                    UserSmsNumbersBuilder(
                      builder: (context, userSmsNumbers, {required loading}) => ContactPhoneTileAdapter(
                        number: entry.phone.number,
                        index: index,
                        displayLabel: entry.displayLabel,
                        favorite: entry.displayFavorite,
                        callNumbers: callRoutingState?.allNumbers ?? [],
                        isSmsEnabled: canSendSmsTo(entry.phone.number, userSmsNumbers),
                        isMessageEnabled: widget.enableTileChat && contact.canMessage,
                        enableTileFavorite: widget.enableTileFavorite,
                        enableTileVoiceCall: widget.enableTileVoiceCall,
                        enableTileVideoCall: widget.enableTileVideoCall,
                        enableTileTransfer: widget.enableTileTransfer,
                        enableTileCallLog: widget.enableTileCallLog,
                        hasActiveCall: hasActiveCall,
                        isPickingDestination: purpose != null,
                        onPickPressed: _pickCallback(purpose, entry.phone, contact),
                        pickLabel: purpose?.pickLabel(_candidate(entry.phone, contact)),
                        pickIcon: purpose?.pickIcon,
                        onFavoriteChanged: (isFavorite) => _onFavoriteChanged(isFavorite, entry.phone, contact),
                        onAudioPressed: () => _call(entry.phone.number, contact, video: false),
                        onVideoPressed: () => _call(entry.phone.number, contact, video: true),
                        onTransferPressed: () => _onTransferPressed(entry.phone),
                        onSmsPressed: () => _onSendSmsPressed(entry.phone, contactSourceId, userSmsNumbers),
                        onCallLogPressed: () => _onCallLogPressed(entry.phone.number),
                        onMessagePressed: () => _navigateToChatConversation(contact),
                        onCallFromPressed: (fromNumber) => _onCallFromPressed(entry.phone, contact, fromNumber),
                      ),
                    ),
                  for (final (index, contactEmail) in contact.emails.indexed)
                    ContactEmailTile(
                      key: contactEmailTileKey,
                      index: index,
                      address: contactEmail.address,
                      label: contactEmail.label,
                      onEmailPressed: widget.enableTileEmail ? () => _onEmailPressed(contactEmail) : null,
                    ),
                  if (showPresenceInfo) ...[
                    const Divider(),
                    PresenceInfoView(
                      presenceInfo: presenseInfo,
                      registered: contact.registered,
                      registeredAsOf: registeredAsOf,
                      timeFormat: appTime.hourMinuteFormat(locale),
                    ),
                  ],
                  if (showDialogsInfo) ...[
                    const Divider(),
                    DialogsInfoView(dialogInfo: dialogInfo, timeFormat: appTime.hourMinuteFormat(locale)),
                  ],
                  if (showOptionsSection) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Column(
                        spacing: 12,
                        children: [
                          Text(
                            l10n.contacts_ContactScreen_options,
                            style: themeData.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          if (presenceSipSubAvaliable)
                            ContactSipSubscriptionOption(
                              text: l10n.contacts_ContactScreen_presenceViaSip,
                              info: l10n.contacts_ContactScreen_presenceViaSip_tooltip,
                              identifier: contactPresenceSubscriptionId,
                              infoIdentifier: contactPresenceSubscriptionInfoId,
                              subscribed: contact.hasSipSubscription(SipSubscriptionType.presence),
                              onChanged: (subscribed) =>
                                  _onSipSubscriptionChanged(subscribed, SipSubscriptionType.presence),
                            ),
                          if (dialogSipSubAvaliable)
                            ContactSipSubscriptionOption(
                              text: l10n.contacts_ContactScreen_dialogsViaSipBlf,
                              info: l10n.contacts_ContactScreen_dialogsViaSipBlf_tooltip,
                              identifier: contactDialogsSubscriptionId,
                              infoIdentifier: contactDialogsSubscriptionInfoId,
                              subscribed: contact.hasSipSubscription(SipSubscriptionType.blf),
                              onChanged: (subscribed) => _onSipSubscriptionChanged(subscribed, SipSubscriptionType.blf),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _call(String number, Contact contact, {required bool video}) {
    _callController.createCall(destination: number, displayName: contact.maybeName, video: video);
  }

  void _onFavoriteChanged(bool isFavorite, ContactPhone contactPhone, Contact contact) {
    if (isFavorite) {
      context.read<ContactBloc>().add(ContactAddedToFavorites(contactPhone, contact));
    } else {
      context.read<ContactBloc>().add(ContactRemovedFromFavorites(contactPhone, contact));
    }
  }

  void _onSipSubscriptionChanged(bool subscribed, SipSubscriptionType type) {
    context.read<ContactBloc>().add(ContactSipSubscriptionToggled(subscribed, type));
  }

  DestinationCandidate _candidate(ContactPhone phone, Contact contact) =>
      DestinationCandidate(number: phone.number, contact: contact);

  /// Offers this number as the answer, or nothing when the purpose refuses it.
  ///
  /// Built here rather than decided inside the row so that a refusal has one
  /// shape: no callback. A row that kept a callback and left the submission to
  /// refuse it is a row that looks pickable and is not.
  VoidCallback? _pickCallback(DestinationPickPurpose? purpose, ContactPhone phone, Contact contact) {
    if (purpose == null) return null;

    final candidate = _candidate(phone, contact);
    if (!purpose.accepts(candidate)) return null;

    return () => pickDestination(context, purpose, candidate);
  }

  /// Hands the current call over to this number outright, from the menu that
  /// offers it while a call is up. Nothing to do with choosing.
  void _onTransferPressed(ContactPhone phone) {
    _callController.submitTransfer(phone.number);
    context.router.maybePop();
  }

  void _onCallFromPressed(ContactPhone phone, Contact contact, String fromNumber) {
    _callController.createCall(destination: phone.number, displayName: contact.maybeName, fromNumber: fromNumber);
  }

  Future<void> _onSendSmsPressed(ContactPhone phone, String? contactSourceId, List<String> userSmsNumbers) async {
    if (userSmsNumbers.isEmpty) return;

    final firstNumber = await SmsSenderNumberSheet.pick(context, numbers: userSmsNumbers, rules: widget.smsSenderRules);
    if (firstNumber == null || !mounted) return;

    final route = SmsConversationScreenPageRoute(
      firstNumber: firstNumber,
      secondNumber: phone.number.e164Phone ?? phone.number,
      recipientId: contactSourceId,
    );
    context.router.navigate(route);
  }

  void _onCallLogPressed(String number) {
    if (widget.useCdrsForHistory) {
      context.router.navigate(NumberCdrsScreenPageRoute(number: number));
    } else {
      context.router.navigate(CallLogScreenPageRoute(number: number));
    }
  }

  void _navigateToChatConversation(Contact contact) {
    context.router.navigate(ChatConversationScreenPageRoute(participantId: contact.sourceId));
  }

  void _onEmailPressed(ContactEmail email) {
    context.read<ContactBloc>().add(ContactEmailSend(email));
  }

  void _onContactDeleted() {
    _logger.info('Contact was deleted, popping screen');
    context.router.maybePop();
  }
}
