import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../widgets/conversation_media_tab_view.dart';

/// The media of a conversation in two tabs: its pictures and videos as a
/// grid, its other files as a list, each read from the core page by page.
class ConversationMediaScreen extends StatelessWidget {
  const ConversationMediaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return DefaultTabController(
      length: ConversationAttachmentsTab.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.messaging_ConversationMedia_title),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(kTextTabBarHeight),
            child: ExtTabBar(
              tabs: [
                ExtTab(text: l10n.messaging_ConversationMedia_tabMedia, identifier: conversationMediaTabMediaId),
                ExtTab(text: l10n.messaging_ConversationMedia_tabFiles, identifier: conversationMediaTabFilesId),
              ],
            ),
          ),
        ),
        body: SemanticId(
          identifier: conversationMediaScreenId,
          child: const TabBarView(
            children: [
              ConversationMediaTabView(tab: ConversationAttachmentsTab.media),
              ConversationMediaTabView(tab: ConversationAttachmentsTab.files),
            ],
          ),
        ),
      ),
    );
  }
}
