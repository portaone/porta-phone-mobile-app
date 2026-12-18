import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/utils/vcard.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'attachment_row.dart';

/// A contact a message carries: the name and the numbers, and a tap on a
/// number calls it, as from the contact list. Saving it is not offered: the
/// app keeps no contacts of its own.
///
/// The message tells only that a contact is there. The name and the numbers
/// are in the file itself, a few kilobytes, fetched at once; until it is in,
/// the card says "Contact". A file of another phone may hold several
/// contacts: all are listed.
class ContactAttachmentCard extends StatefulWidget {
  const ContactAttachmentCard({required this.attachment, super.key});

  final MessageAttachment attachment;

  @override
  State<ContactAttachmentCard> createState() => _ContactAttachmentCardState();
}

class _ContactAttachmentCardState extends State<ContactAttachmentCard> {
  /// A card is a few kilobytes; a file far larger is not read whole into
  /// memory to look for one.
  static const _maxCardBytes = 1024 * 1024;

  late final _cache = context.read<AttachmentsRepository>();
  List<VCardContact>? _contacts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ContactAttachmentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A message update may make the attachment ready.
    if (oldWidget.attachment != widget.attachment && _contacts == null) _load();
  }

  Future<void> _load() async {
    final attachment = widget.attachment;
    if (attachment.status != AttachmentStatus.ready) return;
    try {
      final file = await _cache.fetchFile(attachment.id);
      if (await file.length() > _maxCardBytes) return;
      final contacts = VCard.read(await file.readAsBytes());
      if (mounted) setState(() => _contacts = contacts);
    } catch (_) {
      // The card goes on saying "Contact"; it asks again when built anew.
    }
  }

  void _call(VCardContact contact, String number) {
    CallControllerScope.of(context)
        .createCall(destination: number, displayName: contact.name.isEmpty ? null : contact.name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final contacts = _contacts;

    if (contacts == null || contacts.isEmpty) {
      return Semantics(
        identifier: messageAttachmentContactId,
        child: AttachmentRowFrame(leading: const Icon(Icons.person_outline), title: l10n.messaging_Attachment_contact),
      );
    }

    return SemanticId(
      identifier: messageAttachmentContactId,
      child: SizedBox(
        width: attachmentsWidthOf(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final contact in contacts) ...[
              AttachmentRowFrame(
                leading: const Icon(Icons.person_outline),
                title: contact.name.isEmpty ? l10n.messaging_Attachment_contact : contact.name,
                subtitle: contact.emails.isEmpty ? null : contact.emails.join(', '),
              ),
              for (final number in contact.numbers)
                Padding(
                  // Under the name, past the mark.
                  padding: const EdgeInsets.only(left: kAttachmentMarkSide + 8),
                  child: SemanticAction(
                    label: l10n.messaging_SemanticsLabel_attachmentCall(number),
                    identifier: messageAttachmentContactCallId,
                    child: TextButton.icon(
                      onPressed: () => _call(contact, number),
                      icon: const Icon(Icons.call, size: 18),
                      // The name of the button holds the number already.
                      label: ExcludeSemantics(child: Text(number)),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
