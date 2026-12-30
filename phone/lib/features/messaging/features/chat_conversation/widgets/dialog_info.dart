import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class DialogChatInfo extends StatefulWidget {
  const DialogChatInfo(
    this.userId,
    this.participantId, {
    required this.isAudioCallEnabled,
    required this.isVideoCallEnabled,
    required this.isMuteEnabled,
    this.isMediaEnabled = false,
    super.key,
  });

  final String userId;
  final String participantId;
  final bool isAudioCallEnabled;
  final bool isVideoCallEnabled;

  /// Whether the core can answer a mute at all. Decided by the screen that
  /// opens this sheet, like the call buttons: the sheet sits on its own route,
  /// above where the feature access lives.
  final bool isMuteEnabled;

  /// Whether files are offered in chats, and so the row of the chat's media;
  /// decided by the screen for the same reason as [isMuteEnabled].
  final bool isMediaEnabled;

  @override
  State<DialogChatInfo> createState() => _DialogChatInfoState();
}

class _DialogChatInfoState extends State<DialogChatInfo> {
  late final conversationCubit = context.read<ConversationCubit>();
  late final _callController = CallControllerScope.of(context);

  Future<void> onDeleteDialog() async {
    final askResult = await ConfirmDialog.showDangerous(context, title: context.l10n.messaging_DialogInfo_deleteAsk);

    if (!mounted) return;
    if (askResult != true) return;

    await conversationCubit.deleteChat();
  }

  void _onCall(ContactPhone phone, Contact contact, bool video) {
    _callController.createCall(destination: phone.number, displayName: contact.maybeName, video: video);
  }

  void onMuteChoice(MuteChoice choice) =>
      choice.dispatch(mute: conversationCubit.muteFor, unmute: conversationCubit.unmute);

  @override
  Widget build(BuildContext context) {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final theme = Theme.of(context);

    final participant = widget.participantId;

    // The row is absent, not shown switched off, on a core without the mute.
    // What it shows is the mute in force now, which lapses on its own clock.
    final muteAvailable = widget.isMuteEnabled;
    final userSettings =
        context.watch<ConversationUserSettingsCubit?>()?.state ?? const ConversationUserSettingsState();

    return BlocBuilder<ConversationCubit, ConversationState>(
      builder: (context, state) {
        if (state is CVSReady) {
          final chatId = state.chat?.id;

          return Stack(
            children: [
              Scaffold(
                appBar: PageAppBar(
                  title: Text(context.l10n.messaging_DialogInfo_title),
                  centerTitle: true,
                  actions: [
                    if (state.chat != null)
                      PopupMenuButton(
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            onTap: () => onDeleteDialog(),
                            child: ListTile(
                              title: Text(context.l10n.messaging_DialogInfo_deleteBtn),
                              leading: const Icon(Icons.output_sharp),
                              dense: true,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                body: ContactInfoBuilder(
                  source: ContactSourceId(ContactSourceType.external, participant),
                  builder: (context, contact) {
                    // Full width, whatever is in the column: a contact with no
                    // numbers to list has nothing wide below the name, and a
                    // column left to size itself would hug the avatar at the
                    // left edge instead of centering it.
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          const SizedBox(height: 32),
                          LeadingAvatar(
                            username: contact?.displayTitle,
                            thumbnail: contact?.thumbnail,
                            thumbnailUrl: contact?.thumbnailUrl,
                            badge: AvatarStatusBadge.maybe(
                              registered: contact?.registered,
                              presenceInfo: contact?.presenceInfo,
                              dialogInfo: contact?.dialogInfo,
                            ),
                            radius: 50,
                          ),
                          // The status mark straddles the avatar's edge, so it
                          // reaches below it; keep the name clear of it.
                          const SizedBox(height: 16),
                          Text(
                            contact?.displayTitle ?? context.l10n.messaging_ParticipantName_unknown,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              // color: theme.primaryColor,
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (muteAvailable && chatId != null) ...[
                            const Divider(),
                            NotificationMuteTile(
                              mute: userSettings.activeChatMute(chatId),
                              onChoice: onMuteChoice,
                              timeFormat: appTime.hourMinuteFormat(locale),
                              dateFormat: appTime.dayMonthFormat(locale),
                            ),
                          ],
                          if (widget.isMediaEnabled && chatId != null) ...[
                            const Divider(),
                            ConversationMediaEntryRow(
                              onTap: () => openConversationMedia(context, ConversationKind.chat, chatId),
                            ),
                          ],
                          if (contact != null && contact.kind == ContactKind.visible) ...[
                            const Divider(),
                            Expanded(
                              child: ListView(
                                children: [
                                  for (ContactPhone contactPhone in contact.phones)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(contactPhone.number),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: _buildCallActions(contactPhone, contact),
                                      ),
                                    ),
                                  for (ContactEmail contactEmail in contact.emails)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(contactEmail.address),
                                      trailing: IconButton(
                                        splashRadius: 24,
                                        icon: const Icon(Icons.email),
                                        onPressed: () => _onEmail(contactEmail),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ] else
                            const Spacer(),
                        ],
                      ),
                    );
                  },
                ),
              ),
              if (state.busy)
                Container(
                  color: Colors.black.withValues(alpha: 0.1),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          );
        }

        return const Center(child: CircularProgressIndicator());
      },
    );
  }

  /// Opens the mail app on the address shown next to the button.
  ///
  /// The button has been on this screen with an empty callback: it looked like
  /// a way to write to the contact and did nothing at all. Same route as the
  /// contact card takes.
  Future<void> _onEmail(ContactEmail contactEmail) => launchMailTo(contactEmail.address);

  /// Returns a list of call action buttons based on provided configuration.
  List<Widget> _buildCallActions(ContactPhone contactPhone, Contact contact) {
    return [
      if (widget.isAudioCallEnabled)
        SemanticAction(
          label: context.l10n.messaging_SemanticsLabel_call,
          identifier: chatInfoCallId,
          child: IconButton(
            splashRadius: 24,
            icon: const Icon(Icons.call),
            onPressed: () => _onCall(contactPhone, contact, false),
          ),
        ),
      if (widget.isVideoCallEnabled)
        SemanticAction(
          label: context.l10n.messaging_SemanticsLabel_videoCall,
          identifier: chatInfoVideoCallId,
          child: IconButton(
            splashRadius: 24,
            icon: const Icon(Icons.videocam),
            onPressed: () => _onCall(contactPhone, contact, true),
          ),
        ),
    ];
  }
}
