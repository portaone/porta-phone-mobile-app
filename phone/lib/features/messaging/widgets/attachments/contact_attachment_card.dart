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

/// A contact a message carries, one row for each: the name with its numbers
/// under it. A tap opens the list of its numbers, and a number chosen there
/// is called. A single number is listed too, not called at the first tap:
/// the name and the number are written by the sender, not taken from the
/// user's own contacts, so a call - which may be to a paid number or a
/// service code - takes a second, deliberate tap on the number itself.
/// Saving it is not offered: the app keeps no contacts of its own.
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
  late final _attachmentsRepository = context.read<AttachmentsRepository>();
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
    // Told by the message, so a file too long to hold a card is not fetched
    // for one either.
    if ((attachment.size ?? 0) > VCard.maxBytes) return;
    try {
      final file = await _attachmentsRepository.fetchFile(attachment.id);
      if (await file.length() > VCard.maxBytes) return;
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
            for (final contact in contacts) _ContactRow(contact: contact, onCall: (number) => _call(contact, number)),
          ],
        ),
      ),
    );
  }
}

/// One contact of a card: what it is, and the way to call it.
class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onCall});

  final VCardContact contact;
  final ValueChanged<String> onCall;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final numbers = contact.numbers;
    final name = contact.name.isEmpty ? l10n.messaging_Attachment_contact : contact.name;
    final details = numbers.isNotEmpty ? numbers : contact.emails;

    final row = AttachmentRowFrame(
      leading: const Icon(Icons.person_outline),
      title: name,
      subtitle: details.isEmpty ? null : details.join(', '),
    );
    if (numbers.isEmpty) return row;

    // The name of the control says it all; the texts of the row would only be read twice.
    final face = ExcludeSemantics(child: row);

    // Named for what the tap does: it opens the list, and only an entry of
    // the list calls.
    return SemanticAction.button(
      label: l10n.messaging_SemanticsLabel_attachmentContactNumbers(name),
      identifier: messageAttachmentContactCallId,
      child: PopupMenuButton<String>(
        // The stock tooltip would be spoken on top of the name above.
        tooltip: '',
        // Under the row, so that the name stays in sight over its numbers.
        position: PopupMenuPosition.under,
        onSelected: onCall,
        itemBuilder: (context) => [
          for (final number in numbers)
            PopupMenuItem(
              value: number,
              // The handset says what a tap on a bare number does.
              // Spoken as the call it places; a bare number would not say so.
              child: Semantics(
                label: l10n.messaging_SemanticsLabel_attachmentCall(number),
                excludeSemantics: true,
                child: Row(
                  children: [
                    const Icon(Icons.call_outlined, size: 20),
                    const SizedBox(width: 12),
                    // Whole, on as many lines as it takes: what is called is
                    // all of it, and it is the sender's.
                    Flexible(child: Text(number)),
                  ],
                ),
              ),
            ),
        ],
        child: face,
      ),
    );
  }
}
