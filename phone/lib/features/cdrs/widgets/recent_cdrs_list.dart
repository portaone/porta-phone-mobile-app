import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/string_phone_utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'cdr_tile.dart';
import 'cdrs_history_scroll.dart';

/// One list of Recents from the history the server keeps, read from the cubit
/// [C] above it: every filter draws its calls the same way and differs only
/// in which calls the cubit holds.
class RecentCdrsList<C extends CdrsListCubit> extends StatefulWidget {
  const RecentCdrsList({
    this.title,
    required this.emptyMessage,
    required this.transferEnabled,
    required this.videoEnabled,
    required this.chatsEnabled,
    required this.smssEnabled,
    this.recordingsEnabled = false,
    this.smsSenderRules = SmsSenderRules.any,
    super.key,
  });

  /// What the list says when the cubit holds no calls.
  final String emptyMessage;

  final bool transferEnabled;
  final bool videoEnabled;
  final bool chatsEnabled;
  final bool smssEnabled;

  /// Whether recorded calls show that they were, with their player in the
  /// opened row.
  final bool recordingsEnabled;

  /// Which of the user's numbers a new SMS may go from; one that may not is
  /// offered disabled, never taken by itself.
  final SmsSenderRules smsSenderRules;

  final Widget? title;

  @override
  State<RecentCdrsList<C>> createState() => _RecentCdrsListState<C>();
}

class _RecentCdrsListState<C extends CdrsListCubit> extends State<RecentCdrsList<C>> {
  late final cubit = context.read<C>();
  late final _callController = CallControllerScope.of(context);
  late final scrollController = StripAnchoredScrollController();

  bool scrolledAway = false;
  String? _expandedCallId;

  void _toggleExpanded(String callId) {
    setState(() => _expandedCallId = _expandedCallId == callId ? null : callId);
  }

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_handleScroll);
  }

  void _handleScroll() {
    final position = scrollController.position;
    final pixels = position.pixels;
    fetchCdrsHistoryNearEnd(position, cubit);

    const scrolledThreshold = 1000;
    final scrolledAway = pixels > scrolledThreshold;
    if (this.scrolledAway != scrolledAway) setState(() => this.scrolledAway = scrolledAway);
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  void scrollToTop() {
    scrollController.animateTo(0, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutExpo);
  }

  void submitTransfer({required String destination}) {
    final callBloc = context.read<CallBloc>();
    callBloc.add(CallControlEvent.blindTransferSubmitted(number: destination));
    context.router.maybePop();
  }

  void openChat(String userId) {
    final route = ChatConversationScreenPageRoute(participantId: userId);
    context.router.navigate(route);
  }

  Future<void> sendSms({
    required List<String> userSmsNumbers,
    required String contactPhoneNumber,
    required String? contactSourceId,
  }) async {
    final firstNumber = await SmsSenderNumberSheet.pick(context, numbers: userSmsNumbers, rules: widget.smsSenderRules);
    if (firstNumber == null || !mounted) return;

    final route = SmsConversationScreenPageRoute(
      firstNumber: firstNumber,
      secondNumber: contactPhoneNumber.e164Phone ?? contactPhoneNumber,
      recipientId: contactSourceId!,
    );
    context.router.navigate(route);
  }

  void openContact({required int contactId}) {
    context.router.navigate(ContactScreenPageRoute(contactId: contactId));
  }

  void openCallLog({required String number}) {
    context.router.navigate(NumberCdrsScreenPageRoute(number: number));
  }

  @override
  Widget build(BuildContext context) {
    final list = _list(context);
    if (!widget.recordingsEnabled) return list;
    // The mini player opens above the list when a recording starts: the row
    // that was pressed stays under the finger.
    return StripScrollAnchor(controller: scrollController, child: list);
  }

  Widget _list(BuildContext context) {
    final timeOrDateFormat = context.read<AppTime>().timeOrDateFormat(Localizations.localeOf(context));
    return BlocBuilder<C, CdrsListState>(
      builder: (context, state) {
        if (state.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.records.isEmpty) {
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [SliverFillRemaining(hasScrollBody: false, child: Center(child: Text(widget.emptyMessage)))],
          );
        }

        return BlocBuilder<CallBloc, CallState>(
          buildWhen: (previous, current) => previous.activeCalls != current.activeCalls,
          builder: (context, callState) {
            final hasActiveCall = callState.activeCalls.isNotEmpty;

            return BlocBuilder<CallRoutingCubit, CallRoutingState?>(
              buildWhen: (previous, current) => previous?.allNumbers != current?.allNumbers,
              builder: (context, callRoutingState) {
                final callNumbers = callRoutingState?.allNumbers ?? [];

                return ScrollToTopOverlay(
                  scrolledAway: scrolledAway,
                  onScrollToTop: scrollToTop,
                  child: ListView.builder(
                    controller: scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    // TODO: migrate to scrollCacheExtent (deprecated after Flutter 3.41.0-0.0.pre)
                    // ignore: deprecated_member_use
                    cacheExtent: 500,
                    shrinkWrap: true,
                    itemCount: state.records.length + 1,
                    itemBuilder: (context, index) {
                      final historyIndicatorPosition = state.records.length;
                      if (index == historyIndicatorPosition) {
                        return HistoryFetchIndicator(state.fetchingHistory);
                      }
                      final cdr = state.records[index];
                      final participant = cdr.participant;
                      final participantNumber = cdr.participantNumber;

                      return FadeIn(
                        child: SizedBox(
                          key: Key(cdr.callId.toString()),
                          child: ContactInfoBuilder(
                            source: ContactSourcePhone(participantNumber ?? participant),
                            builder: (context, contact) {
                              final contactSourceId = contact?.sourceId;
                              final contactSmsNumbers = contact?.smsNumbers ?? [];
                              final canSendSms = contactSmsNumbers.contains(participantNumber);
                              final pick = context.pickOfferFor(
                                DestinationCandidate(number: participantNumber, contact: contact),
                              );

                              return UserSmsNumbersBuilder(
                                builder: (context, userSmsNumbers, {required loading}) => CdrTile(
                                  identifier: numberedId(recentsCdrItemId, index),
                                  timeOrDateFormat: timeOrDateFormat,
                                  cdr: cdr,
                                  contact: contact,
                                  callNumbers: callNumbers,
                                  pick: pick,
                                  onTap: pick != null ? pick.onPressed : () => _toggleExpanded(cdr.callId),
                                  expanded: pick == null && _expandedCallId == cdr.callId,
                                  recordingsEnabled: widget.recordingsEnabled,
                                  onDialPressed: pick == null && participantNumber != null
                                      ? () => _callController.createCall(
                                          destination: participantNumber,
                                          displayName: contact?.maybeName,
                                        )
                                      : null,
                                  onAudioCallPressed: participantNumber != null
                                      ? () => _callController.createCall(
                                          destination: participantNumber,
                                          displayName: contact?.maybeName,
                                          video: false,
                                        )
                                      : null,
                                  onVideoCallPressed: participantNumber != null && widget.videoEnabled
                                      ? () => _callController.createCall(
                                          destination: participantNumber,
                                          displayName: contact?.maybeName,
                                          video: true,
                                        )
                                      : null,
                                  onTransferPressed:
                                      participantNumber != null && widget.transferEnabled && hasActiveCall
                                      ? () {
                                          submitTransfer(destination: participantNumber);
                                        }
                                      : null,
                                  onChatPressed: widget.chatsEnabled && (contact?.canMessage == true)
                                      ? () {
                                          openChat(contactSourceId!);
                                        }
                                      : null,
                                  onSendSmsPressed:
                                      participantNumber != null &&
                                          widget.smssEnabled &&
                                          userSmsNumbers.isNotEmpty &&
                                          canSendSms
                                      ? () {
                                          sendSms(
                                            userSmsNumbers: userSmsNumbers,
                                            contactPhoneNumber: participantNumber,
                                            contactSourceId: contactSourceId,
                                          );
                                        }
                                      : null,
                                  onViewContactPressed: contact != null
                                      ? () {
                                          openContact(contactId: contact.id);
                                        }
                                      : null,
                                  onCallLogPressed: participantNumber != null
                                      ? () => openCallLog(number: participantNumber)
                                      : null,
                                  onCallFrom: participantNumber != null
                                      ? (fromNumber) => _callController.createCall(
                                          destination: participantNumber,
                                          displayName: contact?.maybeName,
                                          fromNumber: fromNumber,
                                          video: false,
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
