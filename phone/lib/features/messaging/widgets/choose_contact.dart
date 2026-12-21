import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/features/contacts/widgets/contacts_source_picker.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

bool _defaultFilter(Contact contact) => true;

class ChooseContact extends StatefulWidget {
  const ChooseContact({
    required this.contactsRepository,
    this.filter = _defaultFilter,
    this.sourceType = ContactSourceType.external,
    this.sourceTypes = const [],
    super.key,
  });

  final ContactsRepository contactsRepository;

  /// The address book whose contacts are listed; where [sourceTypes] gives a
  /// choice, the one the list opens on.
  final ContactSourceType sourceType;

  /// The address books to switch between, in the order they are offered. With
  /// fewer than two there is nothing to switch and no control for it: the
  /// list is of [sourceType] alone.
  final List<ContactSourceType> sourceTypes;
  final bool Function(Contact) filter;

  @override
  State<ChooseContact> createState() => _ChooseContactState();
}

class _ChooseContactState extends State<ChooseContact> {
  /// The address books on offer: more than one only where there is a choice.
  late final List<ContactSourceType> _sourceTypes;
  late ContactSourceType _shown;

  // Every book on offer is watched from the start and only one is drawn:
  // watched on the switch instead, the list would stand empty, or with the
  // people of the other book, until the first answer of the new one.
  final _subscriptions = <StreamSubscription<List<Contact>>>[];
  final _contacts = <ContactSourceType, List<Contact>>{};

  void onConfirm(Contact contact) {
    Navigator.of(context).pop(contact);
  }

  void onCancel() {
    Navigator.of(context).pop();
  }

  void _onSourceSelected(ContactsListSelection selection) {
    if (selection is! ContactsSourceSelection) return;
    setState(() => _shown = selection.sourceType);
  }

  @override
  void initState() {
    super.initState();
    final offered = widget.sourceTypes;
    _sourceTypes = offered.length > 1 ? offered : [widget.sourceType];
    // The rule of the contacts section: a book that is not on offer gives way
    // to the first that is.
    _shown = _sourceTypes.shown(widget.sourceType) ?? widget.sourceType;
    for (final sourceType in _sourceTypes) {
      _subscriptions.add(
        widget.contactsRepository.watchContacts('', sourceType).listen((contacts) {
          setState(() => _contacts[sourceType] = contacts.where(widget.filter).toList());
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contacts = _contacts[_shown] ?? const <Contact>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.l10n.messaging_ChooseContact_title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        // The control of the contacts section itself, so the two read as one
        // question asked in two places. It stands at the start of the line,
        // over the names it decides.
        if (_sourceTypes.length > 1)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ContactsSourcePicker(
              selections: [for (final sourceType in _sourceTypes) ContactsSourceSelection(sourceType)],
              selected: ContactsSourceSelection(_shown),
              onSelected: _onSourceSelected,
            ),
          ),
        if (contacts.isEmpty) Text(context.l10n.messaging_ChooseContact_empty),
        if (contacts.isNotEmpty)
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: contacts.map((Contact contact) {
                return ListTile(
                  onTap: () => onConfirm(contact),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 0),
                  leading: LeadingAvatar(
                    username: contact.displayTitle,
                    thumbnail: contact.thumbnail,
                    thumbnailUrl: contact.thumbnailUrl,
                    badge: AvatarStatusBadge.ofContact(contact),
                    radius: 24,
                  ),
                  title: Text(contact.displayTitle),
                  subtitle: Text(contact.phones.firstOrNull?.number ?? ''),
                );
              }).toList(),
            ),
          ),
        const SizedBox(height: 16),
        TextButton(onPressed: onCancel, child: Text(context.l10n.messaging_ChooseContact_cancel)),
      ],
    );
  }
}
