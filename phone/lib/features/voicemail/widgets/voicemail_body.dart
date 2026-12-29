import 'dart:async';

import 'package:flutter/semantics.dart';

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/app_localizations.g.mapper.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/widgets/app_lifecycle_aware.dart';
import 'package:webtrit_phone/widgets/strip_scroll_anchor.dart';

import '../bloc/bloc.dart';
import '../cubits/cubits.dart';
import '../models/models.dart';
import '../utils/utils.dart';
import 'empty_mailbox_view.dart';
import 'failure_retry_view.dart';
import 'feature_not_supported_view.dart';
import 'voicemail_delete.dart';
import 'voicemail_tile.dart';
import 'voicemail_view_builder.dart';

/// The list of voicemails and everything it shows in place of one: the feature
/// being unavailable, the first load, an empty mailbox, a failed fetch.
///
/// Only the body, so a screen can put whatever header it belongs under above
/// it - the settings sub-screen its own, a section of the bottom menu the bar
/// every section carries.
class VoicemailBody extends StatelessWidget {
  const VoicemailBody({super.key, required this.origin});

  /// The route of the screen this body is shown on. Voicemail is offered from
  /// two places, and a forward has to bring the person back to the one they
  /// started it from.
  final PageRouteInfo origin;

  @override
  Widget build(BuildContext context) {
    return VoicemailListScope(
      child: VoicemailViewBuilder(
        builder: (context, view) => _VoicemailList(state: view, origin: origin),
      ),
    );
  }
}

/// What a voicemail list keeps up around it, on the phone and on a watch: the
/// playback stopped once its message leaves the list, the count of picked
/// messages said to a screen reader, and New let go of what was heard by
/// listening once nobody is looking.
class VoicemailListScope extends StatelessWidget {
  const VoicemailListScope({super.key, required this.child});

  /// The list, built under the listeners.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // What is on screen can change from either side - the mailbox or the
    // screen's own filter and trash - so both are listened to.
    return MultiBlocListener(
      listeners: [
        BlocListener<VoicemailSessionCubit, VoicemailSessionState>(
          listenWhen: (previous, current) => _leftMailbox(context, previous, current),
          listener: (context, _) => unawaited(context.read<AudioPlaybackService>().stop()),
        ),
        BlocListener<VoicemailCubit, VoicemailState>(
          listenWhen: (previous, current) => _leftList(context, previous, current),
          listener: (context, _) => unawaited(context.read<AudioPlaybackService>().stop()),
        ),
        BlocListener<VoicemailCubit, VoicemailState>(
          listenWhen: (previous, current) =>
              previous.selectedVoicemailsIds.length != current.selectedVoicemailsIds.length,
          listener: (context, state) => _announcePicked(context, state.selectedVoicemailsIds.length),
        ),
      ],
      child: _HeardByListeningRelease(child: child),
    );
  }

  /// Says how many messages are picked now, for a screen reader.
  ///
  /// A picked row is tinted, and tells a screen reader it is selected - but
  /// only when focus comes to it. At the moment of the press nothing on the
  /// screen is read out, so somebody who does not see the tint cannot tell the
  /// press took (TalkBack 17.1 on Android 15, 2026-10-07: silence, or the row's
  /// name again with no word of selection; a live region on the header's count
  /// was not read either).
  ///
  /// Listened for on the selection itself, not at the press: what is picked
  /// also changes without one - a message deleted elsewhere drops out of it,
  /// a bulk action or another filter clears it - and those are the changes a
  /// person has least reason to expect.
  ///
  /// Only where the platform takes announcements. It asks for that itself:
  /// Android has deprecated them, and where it reports no support nothing is
  /// said here - the rows still read as selected on focus.
  void _announcePicked(BuildContext context, int picked) {
    if (!MediaQuery.supportsAnnounceOf(context)) return;

    SemanticsService.sendAnnouncement(
      View.of(context),
      context.l10n.voicemail_SemanticsAnnouncement_selectedCount(picked),
      Directionality.of(context),
    ).ignore();
  }

  // The player is the session's and not the tiles', so these stop the active
  // message when it goes away under a list. Both lists, the tab and the one in
  // settings, listen, each with a filter of its own: a message one of them
  // does not show is not stopped by it, the mini player takes it.

  /// Whether the active message has left the mailbox: deleted on this device
  /// or remotely. Heard, saved or the like, it is still there.
  static bool _leftMailbox(BuildContext context, VoicemailSessionState previous, VoicemailSessionState current) {
    final id = context.read<AudioPlaybackService>().activeId;
    return id != null && previous.items.any((it) => it.id == id) && !current.items.any((it) => it.id == id);
  }

  /// Whether this list's own change - another filter, the trash emptied, New
  /// letting go of what was heard - took the active message out of it.
  static bool _leftList(BuildContext context, VoicemailState previous, VoicemailState current) {
    final id = context.read<AudioPlaybackService>().activeId;
    if (id == null) return false;
    final mailbox = context.read<VoicemailSessionCubit>().state;
    bool shows(VoicemailState screen) =>
        VoicemailView(mailbox: mailbox, screen: screen).visibleItems.any((it) => it.id == id);
    return shows(previous) && !shows(current);
  }
}

/// Ends what New keeps listed for having been heard by listening, once
/// nobody is looking at the list and nobody is in the middle of a message.
///
/// New keeps those messages so that going through what is new does not pull
/// the list from under the person. That has to end somewhere, and a section of
/// the bottom menu is never torn down: without this the rows would still be
/// there the next day, under a filter that says it shows what is new.
///
/// Not looking is the app in the background or, where the list is in a section
/// of the bottom menu, another section shown. Which of the two places the list
/// is in is asked of the router rather than told by the host, so a host cannot
/// forget to say.
///
/// A message that was started and has not played to the end holds the rows:
/// playing from another section, paused for a look at the keypad, or cut
/// short by the screen locking. The person comes back to it where they left
/// it. So the rows go when the last message has played out, or at once when
/// none was left part-way.
class _HeardByListeningRelease extends StatefulWidget {
  const _HeardByListeningRelease({required this.child});

  final Widget child;

  @override
  State<_HeardByListeningRelease> createState() => _HeardByListeningReleaseState();
}

class _HeardByListeningReleaseState extends State<_HeardByListeningRelease> with AppLifecycleAware {
  late final AudioPlaybackService _controller = context.read<AudioPlaybackService>();

  /// The bottom menu's router, or null on a screen of its own.
  late final TabsRouter? _sections = TabsRouterScope.of(context)?.controller;

  /// The section of the bottom menu this list is in: the route above this one
  /// that the bottom menu's router holds.
  late final RouteData? _section = _sectionOf(_sections);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_releaseWhenAway);
    _sections?.addListener(_releaseWhenAway);
  }

  @override
  void dispose() {
    _sections?.removeListener(_releaseWhenAway);
    _controller.removeListener(_releaseWhenAway);
    super.dispose();
  }

  @override
  void onAppLifecycleChanged(AppLifecycleState? state) => _releaseWhenAway();

  RouteData? _sectionOf(TabsRouter? sections) {
    if (sections == null) return null;

    final held = sections.stackData;
    RouteData? route = RouteData.of(context);
    while (route != null && !held.contains(route)) {
      route = route.parent;
    }
    return route;
  }

  bool get _isAway =>
      appLifecycleState == AppLifecycleState.paused || (_section != null && _sections?.currentChild != _section);

  void _releaseWhenAway() {
    if (!mounted || !_isAway || _controller.isMidMessage) return;

    context.read<VoicemailCubit>().forgetHeardByListening();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What stands where the list is: the list, or whatever is shown in place of
/// one.
class _VoicemailList extends StatelessWidget {
  const _VoicemailList({required this.state, required this.origin});

  final VoicemailView state;
  final PageRouteInfo origin;

  @override
  Widget build(BuildContext context) {
    if (state.isFeatureNotSupported) {
      return const FeatureNotSupportedView();
    }
    if (state.isInitializing) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (state.isLoadedWithError) {
      return FailureRetryView(onRetry: () => context.read<VoicemailCubit>().refresh());
    }

    return RefreshIndicator(
      // The bottom-menu section runs its body behind the bar, so without an
      // offset the spinner settles a bar's height out of sight and the pull
      // looks like it did nothing. A host that keeps its body below an app
      // bar hands this a top padding of zero, so the one figure serves both.
      edgeOffset: MediaQuery.of(context).padding.top,
      // A refresh means whichever list is on screen: the stored mailbox for
      // three of the filters, a fresh read of the trash for the fourth.
      onRefresh: () => context.read<VoicemailCubit>().refresh(),
      child: Stack(
        children: [
          if (state.isRefreshing) const LinearProgressIndicator(minHeight: 1),
          if (state.isVoicemailsExists)
            Column(
              children: [
                Expanded(
                  child: VoicemailListView(
                    items: state.visibleItems,
                    selectedVoicemailsIds: state.selectedVoicemailsIds,
                    isMultipleVoicemailsSelection: state.isMultipleVoicemailsSelection,
                    saveSupported: state.saveSupported,
                    trashSupported: state.trashSupported,
                    forwardSupported: state.forwardSupported,
                    inTrash: state.isShowingTrash,
                    forwarderOf: state.forwarderOf,
                    forwardOf: state.forwardOf,
                    isTranscriptionOpen: state.isTranscriptionOpen,
                    isTranscriptionLoading: state.isTranscriptionLoading,
                    origin: origin,
                  ),
                ),
                // The one thing about the trash a person cannot see by
                // looking at it: a message in here is still occupying the
                // mailbox, so leaving it here is not the same as deleting
                // it.
                if (state.filter == VoicemailFilter.trash) const _TrashFootnote(),
              ],
            )
          else
            EmptyMailboxView(filter: state.filter),
        ],
      ),
    );
  }
}

class _TrashFootnote extends StatelessWidget {
  const _TrashFootnote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Text(
        context.l10n.voicemail_Label_trashFootnote,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class VoicemailListView extends StatefulWidget {
  const VoicemailListView({
    super.key,
    required this.items,
    required this.selectedVoicemailsIds,
    required this.isMultipleVoicemailsSelection,
    required this.origin,
    required this.isTranscriptionOpen,
    required this.isTranscriptionLoading,
    this.forwardOf,
    this.saveSupported = false,
    this.trashSupported = false,
    this.forwardSupported = false,
    this.inTrash = false,
    this.forwarderOf,
  });

  final List<Voicemail> items;
  final List<String> selectedVoicemailsIds;
  final bool isMultipleVoicemailsSelection;
  final bool saveSupported;
  final bool trashSupported;
  final bool forwardSupported;
  final bool inTrash;

  /// Whether the text of a given message is open, and whether it is still to
  /// come.
  final bool Function(Voicemail) isTranscriptionOpen;
  final bool Function(Voicemail) isTranscriptionLoading;

  /// Who passed a given message along, or null when nobody did.
  final String? Function(Voicemail)? forwarderOf;

  /// Where passing a given message on stands, or null when there is nothing
  /// to show about it.
  final VoicemailForward? Function(Voicemail)? forwardOf;

  /// Where a forward brings the person back to: the screen this list is on.
  final PageRouteInfo origin;

  @override
  State<VoicemailListView> createState() => _VoicemailListViewState();
}

class _VoicemailListViewState extends State<VoicemailListView> {
  final _controller = StripAnchoredScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<VoicemailCubit>();
    final colorScheme = Theme.of(context).colorScheme;
    final items = widget.items;

    // A message played here brings the mini player in above the list.
    return StripScrollAnchor(
      controller: _controller,
      child: ListView.separated(
        controller: _controller,
        // A mailbox with a message or two has nothing to scroll, and a list that
        // cannot scroll swallows the drag instead of passing it to the refresh
        // indicator above it.
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, _) => Divider(color: colorScheme.surfaceContainerHigh, height: 1),
        itemBuilder: (_, index) {
          final item = items[index];
          return VoicemailTile(
            voicemail: item,
            displayName: item.displaySender,
            selected: widget.selectedVoicemailsIds.contains(item.id),
            onDeleted: (it) => deleteVoicemail(context, it, trashSupported: widget.trashSupported),
            saveSupported: widget.saveSupported,
            trashSupported: widget.trashSupported,
            forwardSupported: widget.forwardSupported,
            inTrash: widget.inTrash,
            forward: widget.forwardOf?.call(item),
            forwardedByName: widget.forwarderOf?.call(item),
            onToggleSeenStatus: (it) => cubit.toggleSeenStatus(it),
            onListened: (it) => cubit.markHeardByListening(it),
            onToggleSavedStatus: (it) => cubit.toggleSavedStatus(it),
            transcriptionOpen: widget.isTranscriptionOpen(item),
            transcriptionLoading: widget.isTranscriptionLoading(item),
            onTranscriptionNeeded: (it) => unawaited(cubit.loadTranscription(it)),
            onTranscriptionToggled: (it, open) =>
                open ? unawaited(cubit.openTranscription(it)) : cubit.closeTranscription(it),
            onForwarded: (it) => _onForwardVoicemail(context, it),
            onForwardRetried: (it, recipient) => _forwarding(context).send(it, recipient),
            onOpenContact: (it) => _onOpenContact(context, it),
            onRestored: (it) => cubit.restoreVoicemail(it.id),
            onDeletedPermanently: (it) => deleteVoicemailPermanently(context, it),
            onCall: (it) => cubit.startCall(it),
            selecting: widget.isMultipleVoicemailsSelection,
            onLongPress: (it) => cubit.toggleSelection(it),
            onTap: widget.isMultipleVoicemailsSelection ? (it) => cubit.toggleSelection(it) : null,
          );
        },
      ),
    );
  }

  /// Opens the card of whoever left the message.
  ///
  /// Who that is belongs to the mailbox, which knows the number and can ask
  /// the address book; this only decides where the person lands.
  void _onOpenContact(BuildContext context, Voicemail voicemail) async {
    final l10n = context.l10n;
    final contact = await context.read<VoicemailCubit>().callerOf(voicemail);
    if (!context.mounted) return;

    // The address book can have moved on since the list was drawn - a contact
    // deleted on another device, a sync that dropped them.
    if (contact == null) {
      context.showSnackBar(l10n.voicemail_Snackbar_contactGone);
      return;
    }

    context.router.navigate(ContactScreenPageRoute(contactId: contact.id));
  }

  /// Sends the person to the address book to choose a colleague.
  ///
  /// The request outlives this screen, which is the point: the colleague is
  /// chosen two sections away, and reached from settings this screen is torn
  /// down on the way there. The choice brings the person back to [widget.origin],
  /// where the message shows that it is being forwarded, and afterwards
  /// carries a mark if that did not go through. Refused where somebody is
  /// already choosing for a call in hand - then the person stays where they
  /// are rather than being sent to a list that would be picking for something
  /// else.
  void _onForwardVoicemail(BuildContext context, Voicemail voicemail) {
    final contacts = context.read<FeatureAccess>().bottomMenuConfig.getTabEnabled<ContactsBottomMenuTab>();
    if (contacts == null) return;

    final l10n = context.l10n;
    final picking = context.read<DestinationPickingCubit>();
    final forwarding = _forwarding(context);

    final asked = picking.ask(
      ForwardVoicemailPurpose(
        announcement: l10n.voicemail_Label_forwardChoosing,
        pickLabel: l10n.voicemail_SemanticsLabel_forwardTo,
        messageId: voicemail.id,
        origin: widget.origin,
        onPicked: (recipient) => forwarding.send(voicemail, recipient),
      ),
    );
    if (!asked) return;

    context.router.navigate(MainScreenPageRoute(children: [contactsRouteOf(contacts)]));
  }

  /// What sends a message on. Built where the person asks - for a first try or
  /// for another - because the sentences about how a forward went have to be
  /// resolved while there is still a context to resolve them against.
  VoicemailForwarding _forwarding(BuildContext context) => VoicemailForwarding(
    picking: context.read<DestinationPickingCubit>(),
    session: context.read<VoicemailSessionCubit>(),
    l10n: context.l10n,
  );
}
