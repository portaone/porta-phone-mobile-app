import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'conversations_screen_style.dart';
import 'conversations_screen_styles.dart';

sealed class TabsState {
  const TabsState(this.groupChatsEnabled);

  final bool groupChatsEnabled;

  ConversationsTab get loogingAtTab;
}

final class SingleTabState extends TabsState {
  const SingleTabState(this.tab, super.groupChatsEnabled);

  final ConversationsTab tab;

  @override
  ConversationsTab get loogingAtTab => tab;
}

final class DualTabState extends TabsState {
  const DualTabState(this.selectedTab, super.groupChatsEnabled);

  final ConversationsTab selectedTab;

  @override
  ConversationsTab get loogingAtTab => selectedTab;

  DualTabState copyWith({ConversationsTab? selectedTab}) {
    return DualTabState(selectedTab ?? this.selectedTab, groupChatsEnabled);
  }
}

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({
    super.key,
    required this.title,
    required this.watchTitle,
    required this.initialTabsState,
    this.style,
  });

  /// The title of the bar outside a watch: the name of the app, the same in
  /// every section of the bottom menu.
  final Widget title;

  /// The heading of the screen on a watch, which has no bar: the section's own
  /// name, as the hub shows it.
  final String watchTitle;

  final TabsState initialTabsState;
  final ConversationsScreenStyle? style;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> with SingleTickerProviderStateMixin {
  late final messagingBloc = context.read<MessagingBloc>();
  late final chatsRepository = context.read<ChatsRepository>();
  late final smsRepository = context.read<SmsRepository>();
  late final contactsRepository = context.read<ContactsRepository>();
  late final notificationsBloc = context.read<NotificationsBloc>();

  late TabController _tabController;
  late final List<ConversationsTab> _tabs;
  late int _currentIndex;

  /// What the watch's search narrows the lists by; both lists take it, as on
  /// the phone.
  String _query = '';

  @override
  void initState() {
    super.initState();
    final initialTabsState = widget.initialTabsState;

    _tabs = switch (initialTabsState) {
      SingleTabState s => [s.tab],
      DualTabState _ => [ConversationsTab.chat, ConversationsTab.sms],
    };

    final initialIndex = _tabs.indexOf(initialTabsState.loogingAtTab);
    _currentIndex = initialIndex == -1 ? 0 : initialIndex;

    _tabController = TabController(initialIndex: _currentIndex, length: _tabs.length, vsync: this);
    _tabController.addListener(_tabControllerListener);
  }

  @override
  void dispose() {
    _tabController.removeListener(_tabControllerListener);
    _tabController.dispose();
    super.dispose();
  }

  void _tabControllerListener() {
    if (_tabController.index != _currentIndex) {
      setState(() {
        _currentIndex = _tabController.index;
      });
    }
  }

  /// The cubit of a new chat, for the phone's sheet and the watch's page.
  ChatConversationBuilderCubit _createChatBuilder(BuildContext context) {
    return ChatConversationBuilderCubit(
      messagingBloc.state.client,
      chatsRepository,
      contactsRepository,
      chatConversationBuilderConfig: ChatConversationBuilderConfig(
        enableGroupChats: widget.initialTabsState.groupChatsEnabled,
      ),
      openDialog: (contact) async {
        Navigator.of(context).pop();
        await Future.delayed(const Duration(milliseconds: 300));
        openDialog(contact);
      },
      openGroup: (id) async {
        Navigator.of(context).pop();
        await Future.delayed(const Duration(milliseconds: 300));
        openGroup(id);
      },
      submitNotification: (n) {
        notificationsBloc.add(NotificationsSubmitted(n));
      },
    );
  }

  /// The cubit of a new SMS, for the phone's sheet and the watch's page.
  ///
  /// With [groups], where the core offers them, it takes several recipients and
  /// more than one makes a group; the watch's page picks one, as before.
  SmsConversationBuilderCubit _createSmsBuilder(BuildContext context, {bool groups = false}) {
    final config = messagingBloc.state.messagingConfig;
    final withGroups = groups && config.groupMmsPresent;

    return SmsConversationBuilderCubit(
      smsRepository,
      contactsRepository,
      openSmsDialog: (userNumber, recipientNumber, recipientId) async {
        Navigator.of(context).pop();
        await Future.delayed(const Duration(milliseconds: 300));
        openSmsDialog(userNumber, recipientNumber, recipientId);
      },
      maxRecipients: withGroups ? config.groupMmsMaxRecipients : 1,
      openGroupDraft: withGroups ? (numbers) => _onGroupDraft(context, numbers) : null,
      senderRules: config.senderRules,
    );
  }

  Future<void> _onGroupDraft(BuildContext context, List<String> numbers) async {
    Navigator.of(context).pop();
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    this.context.router.navigate(GroupMmsConversationScreenPageRoute(numbers: numbers));
  }

  Future<void> onNewChatConversation() async {
    context.showModalBottomSheet(
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => BlocProvider(create: _createChatBuilder, child: const ChatConversationBuilderView()),
    );
  }

  Future<void> onNewSmsConversation() async {
    context.showModalBottomSheet(
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => BlocProvider(
        create: (context) => _createSmsBuilder(context, groups: true),
        child: const SmsConversationBuilderView(),
      ),
    );
  }

  void openDialog(Contact contact) {
    if (!mounted) return;
    context.router.navigate(ChatConversationScreenPageRoute(participantId: contact.sourceId));
  }

  void openGroup(int id) {
    if (!mounted) return;
    context.router.navigate(ChatConversationScreenPageRoute(chatId: id));
  }

  Future<void> openSmsDialog(String userNumber, String recipientNumber, String? recipientId) async {
    if (!mounted) return;
    context.router.navigate(
      SmsConversationScreenPageRoute(firstNumber: userNumber, secondNumber: recipientNumber, recipientId: recipientId),
    );
  }

  void _search(String value) {
    setState(() => _query = value);
    _narrow(value);
  }

  /// The phone's box holds its own text, so nothing is rebuilt; the query is
  /// kept for the watch's row all the same, should the window become a
  /// watch's - the lists stay narrowed by it.
  void _searchOnPhone(String value) {
    _query = value;
    _narrow(value);
  }

  void _narrow(String value) {
    context.read<ConversationsSearchCubit>().update(value);
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveLayout(
      handset: _handset,
      watch: (_) => ConversationsScreenWatch(
        section: WatchSection(
          title: widget.watchTitle,
          options: _tabs,
          selected: _tabs[_currentIndex],
          onSelected: (next) => _tabController.index = _tabs.indexOf(next),
        ),
        query: _query,
        onSearch: _search,
        createChatBuilder: _createChatBuilder,
        createSmsBuilder: _createSmsBuilder,
        style: widget.style,
      ),
    );
  }

  Widget _handset(BuildContext context) {
    final themeData = Theme.of(context);
    final effectiveStyle = widget.style ?? themeData.extension<ConversationsScreenStyles>()?.primary;
    final colorScheme = themeData.colorScheme;
    final mediaQueryData = MediaQuery.of(context);

    final tabBar = _tabs.length <= 1
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: kMainAppBarBottomPaddingGap),
            child: BlocBuilder<UnreadCountCubit, UnreadCountState>(
              builder: (context, unreadCountState) {
                return ExtTabBar(
                  controller: _tabController,
                  width: mediaQueryData.size.width * 0.75,
                  height: kMainAppBarBottomControlHeight,
                  tabs: _tabs.map((tab) {
                    final count = tab.unreadCount(unreadCountState);
                    final isActive = _currentIndex == _tabs.indexOf(tab);

                    return ExtTab.child(
                      key: tab.tabKey,
                      identifier: tab.tabId,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // The strip is a fixed share of the screen width, so
                          // a long caption next to a badge has to give way
                          // rather than overflow the tab it sits in.
                          Flexible(child: Text(tab.l10n(context.l10n), overflow: TextOverflow.ellipsis)),
                          if (count > 0) ...[
                            const SizedBox(width: 4),
                            // The badge says nothing of its own; what it counts
                            // is said here, on the node drawn after the caption,
                            // so the tab is named before its count is given.
                            Semantics(
                              label: context.l10n.common_SemanticsValue_unreadCount(count),
                              child: CountBadge(count: count, size: 14, onAccent: isActive),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          );

    final search = Padding(
      padding: const EdgeInsets.only(
        left: kMainAppBarBottomPaddingGap,
        right: kMainAppBarBottomPaddingGap,
        bottom: kMainAppBarBottomPaddingGap,
      ),
      child: IgnoreUnfocuser(
        child: ClearedTextField(
          key: conversationsSearchInputKey,
          identifier: conversationsSearchInputId,
          clearButtonKey: conversationsSearchInputClearKey,
          clearButtonIdentifier: conversationsSearchInputClearId,
          // The query typed on a watch, should the window have been a watch's.
          initialValue: _query,
          onChanged: _searchOnPhone,
          onSubmitted: (value) => {},
          iconConstraints: const BoxConstraints.expand(
            width: kMainAppBarBottomControlHeight,
            height: kMainAppBarBottomControlHeight,
          ),
        ),
      ),
    );

    return Unfocuser(
      child: ThemedScaffold(
        background: effectiveStyle?.background,
        contentThemeOverride: effectiveStyle?.contentThemeOverride ?? ThemeMode.system,
        applyToAppBar: effectiveStyle?.applyToAppBar ?? true,
        appBarTheme: effectiveStyle?.appBarTheme,
        extendBodyBehindAppBar: true,
        appBar: MainAppBar(
          title: widget.title,
          context: context,
          flexibleSpace: BlurredSurface.fromStyle(effectiveStyle?.appBarBlurredSurface),
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(
              (tabBar != null ? kMainAppBarBottomTabHeight : 0) + kMainAppBarBottomSearchHeight,
            ),
            child: Column(children: [?tabBar, search]),
          ),
        ),
        body: Stack(
          children: [
            MessagingStateWrapper(
              child: TabBarView(
                controller: _tabController,
                children: [for (final tab in _tabs) ConversationsList(selectedTab: tab)], // TODO: wtf
              ),
            ),
            Positioned(
              bottom: 16 + mediaQueryData.padding.bottom,
              right: 16,
              child: Builder(
                builder: (context) {
                  final tab = _tabs[_currentIndex];
                  final onPressed = switch (tab) {
                    ConversationsTab.chat => onNewChatConversation,
                    ConversationsTab.sms => onNewSmsConversation,
                  };
                  return ConversationsNewButton(tab: tab, onPressed: onPressed, backgroundColor: colorScheme.primary);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
