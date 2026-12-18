import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/features/messaging/features/conversations/view/conversations_screen_styles.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

class SmsConversationScreen extends StatefulWidget {
  const SmsConversationScreen({super.key});

  @override
  State<SmsConversationScreen> createState() => _SmsConversationScreenState();
}

class _SmsConversationScreenState extends State<SmsConversationScreen> {
  late final messagingBloc = context.read<MessagingBloc>();
  late final conversationCubit = context.read<SmsConversationCubit>();
  late final contactsRepo = context.read<ContactsRepository>();
  late final userId = messagingBloc.state.userId;

  Future<void> onDeleteDialog() async {
    final askResult = await ConfirmDialog.showDangerous(context, title: context.l10n.messaging_DialogInfo_deleteAsk);

    if (!mounted) return;
    if (askResult != true) return;

    await conversationCubit.deleteConversation();
    if (!mounted) return;
    context.router.navigate(const MainScreenPageRoute(children: [ConversationsScreenPageRoute()]));
  }

  /// A text conversation has no info screen of its own, so the mute lives in
  /// the same menu as the delete; the sheet is the one the chat info opens.
  Future<void> onNotifications(NotificationMute mute) async {
    final choice = await NotificationMuteSheet.show(context, muted: mute.muted);
    if (!mounted || choice == null) return;

    choice.dispatch(mute: conversationCubit.muteFor, unmute: conversationCubit.unmute);
  }

  @override
  Widget build(BuildContext context) {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final muteAvailable = context.read<FeatureAccess>().conversationMuteAvailable;
    final senderRules = messagingBloc.state.messagingConfig.senderRules;
    final mediaAvailable = messagingBloc.state.messagingConfig.smsAttachments != null;
    final userSettings =
        context.watch<ConversationUserSettingsCubit?>()?.state ?? const ConversationUserSettingsState();

    return BlocProvider(
      create: (context) => SmsTypingCubit(messagingBloc.state.client),
      child: BlocConsumer<SmsConversationCubit, SmsConversationState>(
        listener: (context, state) {
          if (state is SCSReady && state.conversation != null) {
            context.read<SmsTypingCubit>().initConversation(state.conversation!.id);
          }
          if (state is SCSLeft) {
            context.router.navigate(const MainScreenPageRoute(children: [ConversationsScreenPageRoute()]));
          }
        },
        builder: (context, state) {
          return UserSmsNumbersBuilder(
            builder: (context, List<String> numbers, {required loading}) {
              final firstNumber = state.creds.firstNumber;
              final secondNumber = state.creds.secondNumber;
              String? userNumber;
              userNumber = numbers.firstWhereOrNull((e) => e == firstNumber || e == secondNumber);
              String? recipientNumber;
              if (userNumber != null) recipientNumber = firstNumber == userNumber ? secondNumber : firstNumber;

              if (loading) return const SizedBox();

              // A number of the user's the core does not let send texts (a
              // toll-free one, where it says so) takes no reply; unknown, the
              // core decides on send.
              final senderAllowed = userNumber == null || senderRules.canSendSms(userNumber);

              // Nothing to mute until the conversation exists on the core.
              final conversationId = state is SCSReady ? state.conversation?.id : null;
              final mute = conversationId != null ? userSettings.activeSmsConversationMute(conversationId) : null;

              return AdaptiveLayout(
                handset: (context) => Scaffold(
                  extendBodyBehindAppBar: true,
                  appBar: AppBar(
                    centerTitle: true,
                    // A thread is part of the conversations section, so its bar is
                    // frosted the way the conversations list is.
                    flexibleSpace: BlurredSurface.fromStyle(
                      Theme.of(context).extension<ConversationsScreenStyles>()?.primary?.appBarBlurredSurface,
                    ),
                    // Themes that configure no bar color keep a translucent bar instead
                    // of the opaque framework default.
                    backgroundColor: Theme.of(context).appBarTheme.backgroundColor ?? Colors.transparent,
                    title: Builder(
                      builder: (context) {
                        if (recipientNumber != null) {
                          return FadeIn(
                            child: Text(
                              recipientNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 20),
                            ),
                          );
                        } else {
                          return FadeIn(
                            child: Column(
                              children: [
                                Text(
                                  firstNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 20),
                                ),
                                Text(
                                  secondNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 20),
                                ),
                              ],
                            ),
                          );
                        }
                      },
                    ),
                    actions: [
                      SemanticAction(
                        label: context.l10n.messaging_SemanticsLabel_conversationOptions,
                        identifier: conversationMenuId,
                        child: PopupMenuButton(
                          // Without this the built-in "Show menu" tooltip is
                          // merged in and spoken on top of the name.
                          tooltip: '',
                          itemBuilder: (context) {
                            return [
                              if (muteAvailable && mute != null)
                                // The id has to own the node the tap lives on -
                                // see MessagingPopupMenuItem for why a plain id
                                // around the tile would leave the entry unnamed.
                                MessagingPopupMenuItem(
                                  identifier: chatInfoNotificationsId,
                                  onTap: () => onNotifications(mute),
                                  child: ListTile(
                                    title: Text(context.l10n.messaging_NotificationMute_title),
                                    subtitle: Text(
                                      notificationMuteSubtitle(
                                        context.l10n,
                                        mute,
                                        timeFormat: appTime.hourMinuteFormat(locale),
                                        dateFormat: appTime.dayMonthFormat(locale),
                                      ),
                                    ),
                                    leading: Icon(
                                      mute.muted ? Icons.notifications_off_outlined : Icons.notifications_outlined,
                                    ),
                                    dense: true,
                                  ),
                                ),
                              if (mediaAvailable && conversationId != null)
                                MessagingPopupMenuItem(
                                  identifier: conversationMediaOpenId,
                                  onTap: () => openConversationMedia(context, ConversationKind.sms, conversationId),
                                  child: ListTile(
                                    title: Text(context.l10n.messaging_ConversationMedia_title),
                                    leading: const Icon(Icons.perm_media_outlined),
                                    dense: true,
                                  ),
                                ),
                              PopupMenuItem(
                                onTap: onDeleteDialog,
                                child: ListTile(
                                  title: Text(context.l10n.messaging_DialogInfo_deleteBtn),
                                  leading: const Icon(Icons.playlist_remove_rounded),
                                  dense: true,
                                ),
                              ),
                            ];
                          },
                          icon: const Icon(Icons.menu),
                        ),
                      ),
                    ],
                  ),
                  // Anchor of the screen: text conversations look like chats and
                  // a flow has to be able to tell the two apart.
                  body: SemanticId(
                    identifier: smsConversationScreenId,
                    child: Builder(
                      builder: (context) {
                        if (state is SCSReady) {
                          return SmsMessageListView(
                            userId: userId,
                            userNumber: userNumber,
                            senderAllowed: senderAllowed,
                            messages: state.messages,
                            outboxMessages: state.outboxMessages,
                            outboxMessageDeletes: state.outboxMessageDeletes,
                            readCursors: state.readCursors,
                            fetchingHistory: state.fetchingHistory,
                            historyEndReached: state.historyEndReached,
                            onSendMessage: (content, files) => conversationCubit.sendMessage(
                              content,
                              files: files,
                              limits: messagingBloc.state.messagingConfig.smsAttachments?.forSender(userNumber),
                            ),
                            onDelete: (refMessage) => conversationCubit.deleteMessage(refMessage),
                            onRetryFailed: conversationCubit.retryFailed,
                            onDiscardFailed: conversationCubit.discardFailed,
                            userReadedUntilUpdate: (date) => conversationCubit.userReadedUntilUpdate(date),
                            onFetchHistory: conversationCubit.fetchHistory,
                            onDiscardUnsent: conversationCubit.discardMessage,
                            onResendChanged: (entry, content, files) => conversationCubit.resendChanged(
                              entry,
                              content,
                              files: files,
                              limits: messagingBloc.state.messagingConfig.smsAttachments?.forSender(userNumber),
                            ),
                            attachments: messagingBloc.state.messagingConfig.smsAttachments?.forSender(userNumber),
                            onNotify: (notification) =>
                                context.read<NotificationsBloc>().add(NotificationsSubmitted(notification)),
                          );
                        }

                        if (state is SCSError) {
                          return NoDataPlaceholder(
                            content: Text(context.l10n.messaging_Conversation_failure),
                            actions: [
                              TextButton(
                                onPressed: conversationCubit.restart,
                                child: Text(context.l10n.messaging_ActionBtn_retry),
                              ),
                            ],
                          );
                        }

                        return const Center(child: CircularProgressIndicator());
                      },
                    ),
                  ),
                ),
                watch: (_) => SmsConversationScreenWatch(
                  state: state,
                  userId: userId,
                  userNumber: userNumber,
                  senderAllowed: senderAllowed,
                  title: recipientNumber ?? '$firstNumber, $secondNumber',
                ),
              );
            },
          );
        },
      ),
    );
  }
}
