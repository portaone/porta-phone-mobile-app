import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/features/conversation_media/widgets/conversation_media_entry_row.dart';
import 'package:webtrit_phone/features/messaging/widgets/notification_mute_sheet.dart';
import 'package:webtrit_phone/features/messaging/widgets/notification_mute_tile.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The info of a group MMS conversation: who is in it, its notifications, and
/// the user's delete. A group has no name and no members to manage - the
/// numbers are the group.
class GroupMmsInfoView extends StatelessWidget {
  const GroupMmsInfoView({
    required this.otherNumbers,
    required this.userNumber,
    required this.timeFormat,
    required this.dateFormat,
    required this.onDelete,
    this.mute,
    this.onMuteChoice,
    this.onOpenMedia,
    super.key,
  });

  /// The participants but the user.
  final List<String> otherNumbers;

  /// The user's own number in the group, if they still hold one.
  final String? userNumber;

  final DateFormat timeFormat;
  final DateFormat dateFormat;

  /// Called once the user confirmed deleting the group for themselves.
  final VoidCallback onDelete;

  /// The mute in force now; null where the core does not offer the mute, and
  /// then the row is absent rather than shown switched off.
  final NotificationMute? mute;
  final ValueChanged<MuteChoice>? onMuteChoice;

  /// Opens the group's media; null where a group's messages carry no files,
  /// and then the row is absent.
  final VoidCallback? onOpenMedia;

  Future<void> _onDelete(BuildContext context) async {
    final confirmed = await ConfirmDialog.showDangerous(
      context,
      title: context.l10n.messaging_GroupMmsInfo_deleteAsk,
      content: context.l10n.messaging_GroupMmsInfo_deleteAskContent,
    );
    if (confirmed == true) onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final mute = this.mute;
    final onMuteChoice = this.onMuteChoice;
    final userNumber = this.userNumber;
    final onOpenMedia = this.onOpenMedia;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.messaging_GroupInfo_title)),
      body: SemanticId(
        identifier: groupMmsInfoScreenId,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            const SizedBox(height: 24),
            const Center(child: CircleAvatar(radius: 40, child: Icon(Icons.group_outlined, size: 40))),
            const SizedBox(height: 24),
            if (mute != null && onMuteChoice != null) ...[
              NotificationMuteTile(mute: mute, onChoice: onMuteChoice, timeFormat: timeFormat, dateFormat: dateFormat),
              const SizedBox(height: 8),
            ],
            if (onOpenMedia != null) ...[ConversationMediaEntryRow(onTap: onOpenMedia), const SizedBox(height: 8)],
            Text(l10n.messaging_GroupMmsInfo_participantsHeadline, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final number in otherNumbers)
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline), title: Text(number)),
            if (userNumber != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person),
                title: Text(userNumber),
                subtitle: Text(l10n.messaging_GroupMmsInfo_yourNumber),
              ),
            const SizedBox(height: 16),
            // The carrier gives no link between such a reply and the group, so
            // it lands in the one-to-one conversation with that number.
            Text(l10n.messaging_GroupMmsInfo_oneToOneRepliesNote, style: theme.textTheme.bodySmall),
            const SizedBox(height: 24),
            SemanticAction(
              identifier: groupMmsInfoDeleteId,
              child: TextButton.icon(
                onPressed: () => _onDelete(context),
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.messaging_GroupMmsInfo_deleteForMe),
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
