import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call_routing/cubit/call_routing_cubit.dart';
import 'package:webtrit_phone/features/contact/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/extensions/contact.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'contact_tile.dart';

/// Wires a contacts-list [ContactTile] to the call/chat/history actions so the
/// local and external tabs share one behavior: tap expands the quick-actions
/// bar, the trailing phone icon dials, and while somebody is being chosen the
/// row stops doing either and becomes the choice itself (same semantics as the
/// recents and favorites lists).
class ContactTileAdapter extends StatelessWidget {
  const ContactTileAdapter({
    super.key,
    required this.contact,
    required this.expanded,
    required this.onToggleExpanded,
    this.tileKey,
    this.identifier,
    this.markFavorite = false,
  });

  final Contact contact;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final Key? tileKey;

  /// Stable automation id of the row; see [CallTile.identifier].
  final String? identifier;

  /// Whether a favourite among this contact's numbers is marked in the row.
  final bool markFavorite;

  @override
  Widget build(BuildContext context) {
    final callController = CallControllerScope.of(context);
    final featureAccess = context.read<FeatureAccess>();

    final transferEnabled = featureAccess.callConfig.capabilities.isBlindTransferEnabled;
    final videoEnabled = featureAccess.callConfig.capabilities.isVideoCallEnabled;
    final chatsEnabled = featureAccess.messagingConfig.chatsPresent;
    final cdrsEnabled = featureAccess.bottomMenuConfig.getTabEnabled<RecentsBottomMenuTab>()?.supportsCallHistory;

    final number = contactRowNumber(contact);

    void openCallLog(String number) {
      if (cdrsEnabled == true) {
        context.router.navigate(NumberCdrsScreenPageRoute(number: number));
      } else {
        context.router.navigate(CallLogScreenPageRoute(number: number));
      }
    }

    final pick = contactPickOffer(context, contact);

    return BlocBuilder<CallBloc, CallState>(
      buildWhen: (previous, current) => previous.activeCalls != current.activeCalls,
      builder: (context, callState) {
        final hasActiveCall = callState.activeCalls.isNotEmpty;

        return BlocBuilder<CallRoutingCubit, CallRoutingState?>(
          builder: (context, callRoutingState) {
            return ContactTile(
              key: tileKey,
              identifier: identifier,
              markFavorite: markFavorite,
              favorite: contact.isFavorite,
              displayName: contact.displayTitle,
              thumbnail: contact.thumbnail,
              thumbnailUrl: contact.thumbnailUrl,
              registered: contact.registered,
              presenceInfo: contact.presenceInfo,
              dialogInfo: contact.dialogInfo,
              pick: pick,
              onTap: pick != null ? pick.onPressed : onToggleExpanded,
              expanded: expanded && pick == null,
              onDialPressed: pick == null && number != null
                  ? () => callController.createCall(destination: number, displayName: contact.maybeName, video: false)
                  : null,
              callNumbers: callRoutingState?.allNumbers ?? [],
              onAudioCallPressed: number != null
                  ? () => callController.createCall(destination: number, displayName: contact.maybeName, video: false)
                  : null,
              onVideoCallPressed: number != null && videoEnabled
                  ? () => callController.createCall(destination: number, displayName: contact.maybeName, video: true)
                  : null,
              // Not part of choosing: this sits in the overflow menu whenever
              // a call is up, and starts the hand-off rather than finishing
              // one.
              onTransferPressed: number != null && transferEnabled && hasActiveCall
                  ? () {
                      callController.submitTransfer(number);
                      context.router.maybePop();
                    }
                  : null,
              onChatPressed: chatsEnabled && contact.canMessage
                  ? () => context.router.navigate(ChatConversationScreenPageRoute(participantId: contact.sourceId!))
                  : null,
              onViewContactPressed: () => context.router.navigate(ContactScreenPageRoute(contactId: contact.id)),
              onCallLogPressed: number != null ? () => openCallLog(number) : null,
              onCallFrom: number != null
                  ? (fromNumber) => callController.createCall(
                      destination: number,
                      displayName: contact.maybeName,
                      fromNumber: fromNumber,
                      video: false,
                    )
                  : null,
              copyNumber: number,
            );
          },
        );
      },
    );
  }
}

/// The number a contact's row calls and picks: the extension, else the
/// mobile, else the first.
String? contactRowNumber(Contact contact) =>
    contact.extension ?? contact.mobileNumber ?? (contact.phones.isNotEmpty ? contact.phones.first.number : null);

/// What a contact's row offers while somebody is being chosen, and null when
/// nobody is: the row itself as the choice, or - for a purpose that will not
/// take a contact with several numbers - a pick among them. Shared by the
/// phone's row and the watch's, so the two choose alike.
DestinationPickOffer? contactPickOffer(BuildContext context, Contact contact) {
  final number = contactRowNumber(contact);
  // Whoever is asking, and whether this row is an answer. Both are needed
  // and they are not the same: while a choice is being made no row does what
  // it normally does, but only a row the purpose accepts can be chosen.
  //
  // Every number the row stands for is counted only while somebody is being
  // chosen: it is what tells a contact with one number from one with
  // several, and nothing else asks.
  final candidate = DestinationCandidate(
    number: number,
    contact: contact,
    numbers: context.isPickingDestination ? {for (final phone in contact.phones) phone.number}.toList() : null,
  );
  return context.pickOfferFor(candidate, onFallbackPressed: (purpose) => _pickNumber(context, contact, purpose));
}

/// One of the contact's numbers, for a purpose that will not take the
/// contact as a whole because it has several.
void _pickNumber(BuildContext context, Contact contact, DestinationPickPurpose purpose) {
  final choices = [
    for (final entry in contact.displayPhoneEntries)
      NumberChoice(number: entry.phone.number, label: entry.displayLabel),
  ];
  final number = DestinationNumberPicker.show(context, purpose: purpose, choices: choices);

  pickDestinationLater(
    context,
    purpose,
    number.then((number) => number == null ? null : DestinationCandidate(number: number, contact: contact)),
  );
}
