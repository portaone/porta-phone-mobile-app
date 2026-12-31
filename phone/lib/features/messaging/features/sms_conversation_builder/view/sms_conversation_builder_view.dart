import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/widgets/sms_sender_number_sheet.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/string_phone_utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../cubit/sms_conversation_builder_cubit.dart';

class SmsConversationBuilderView extends StatefulWidget {
  const SmsConversationBuilderView({super.key});

  @override
  State<SmsConversationBuilderView> createState() => _SmsConversationBuilderViewState();
}

class _SmsConversationBuilderViewState extends State<SmsConversationBuilderView> {
  late final builderCubit = context.read<SmsConversationBuilderCubit>();

  /// Owned here so that the field can be emptied once what was typed in it
  /// became a recipient.
  late final searchController = TextEditingController();
  int _recipientCount = 0;

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  /// Asks which number to send from: the user has several, or the only one
  /// may not send this, and is then shown disabled with the reason.
  Future<void> onMultipleUserNumbers(SmsCBUserNumberConfirmationNeeded state) async {
    final l10n = context.l10n;
    final result = await SmsSenderNumberSheet.show(
      context,
      numbers: state.userNumbers,
      blocked: state.blockedUserNumbers,
      blockedNote: state.groupRecipients.isEmpty
          ? l10n.messaging_MessageView_notSentSmsTollFree
          : l10n.messaging_MessageView_notSentGroupMmsTollFree,
    );

    result != null ? builderCubit.onConfirmUserNumber(result) : builderCubit.onBackToCommon();
  }

  Future<void> onEmptyUserNumbers() async {
    await showDialog(
      context: context,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 1, sigmaY: 1),
        child: AlertDialog(
          title: Text(context.l10n.messaging_ConversationsScreen_noNumberAlert_title),
          content: Text(context.l10n.messaging_ConversationsScreen_noNumberAlert_text),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
        ),
      ),
    );
    builderCubit.onBackToCommon();
  }

  Future<void> onWrongNumberSelected(String recipientNumber) async {
    await showDialog(
      context: context,
      builder: (context) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 1, sigmaY: 1),
          child: AlertDialog(
            title: Text(
              context.l10n.messaging_ConversationBuilders_invalidNumber_title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            content: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: context.l10n.messaging_ConversationBuilders_invalidNumber_message1,
                    style: const TextStyle(fontWeight: FontWeight.normal),
                  ),
                  TextSpan(
                    text: context.l10n.messaging_ConversationBuilders_numberFormatExample,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(
                    text: context.l10n.messaging_ConversationBuilders_invalidNumber_message2,
                    style: const TextStyle(fontWeight: FontWeight.normal),
                  ),
                ],
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.l10n.messaging_ConversationBuilders_invalidNumber_ok),
              ),
            ],
          ),
        );
      },
    );

    builderCubit.onBackToCommon();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SmsConversationBuilderCubit, SmsCBState>(
      listener: (context, state) {
        if (state is SmsCBCommon && state.recipients.length > _recipientCount) searchController.clear();
        if (state is SmsCBCommon) _recipientCount = state.recipients.length;
        if (state is SmsCBUserNumberConfirmationNeeded) {
          state.userNumbers.isNotEmpty ? onMultipleUserNumbers(state) : onEmptyUserNumbers();
        }
        if (state is SmsCBWrongNumberSelected) {
          onWrongNumberSelected(state.recipientNumber);
        }
      },
      builder: (context, state) {
        final recipients = state is SmsCBCommon ? state.recipients : const <RecipientCreds>[];
        final groupMode = state is SmsCBCommon && state.groupMode;

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Scaffold(
            appBar: buildAppBar(recipients, groupMode),
            body: switch (state) {
              SmsCBInitializing() => const Center(child: CircularProgressIndicator()),
              SmsCBInitializingError() => buildInitErrror(state.error),
              // As the new chat sheet: the stages are widgets of their own and slide,
              // forward from the right, back from the left. Unlike there, the stage
              // left behind slides out the other way instead of vanishing at once,
              // which left one empty frame before the new one came in.
              SmsCBCommon() => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutExpo,
                switchOutCurve: Curves.easeInExpo,
                child: state.groupMode
                    ? _GroupRecipientsStage(key: const ValueKey(true), child: buildGroupStage(state))
                    : _SmsRecipientStage(key: const ValueKey(false), child: buildSmsStage(state)),
                transitionBuilder: (child, animation) {
                  final forward = state.groupMode;
                  final incoming = child.key == ValueKey(state.groupMode);
                  // In from the right going forward, from the left going back; out the
                  // other way.
                  final side = incoming == forward ? 1.0 : -1.0;

                  return SlideTransition(
                    position: animation.drive(Tween(begin: Offset(side, 0), end: Offset.zero)),
                    child: child,
                  );
                },
              ),
            },
          ),
        );
      },
    );
  }

  /// The plain new SMS: "Create group" where groups are on, then a tap on a
  /// contact or a number opens the SMS at once.
  Widget buildSmsStage(SmsCBCommon state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        if (builderCubit.groupsEnabled)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            // Named by its own text, and the reason under it when no number of
            // the user's may start a group.
            child: SemanticAction(
              identifier: smsBuilderCreateGroupId,
              child: ListTile(
                enabled: !state.groupStartBlocked,
                title: Text(context.l10n.messaging_ConversationBuilders_createGroup),
                subtitle: state.groupStartBlocked
                    ? Text(context.l10n.messaging_ConversationBuilders_createGroupTollFree)
                    : null,
                leading: Icon(
                  Icons.group_add_rounded,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                ),
                onTap: builderCubit.onCreateGroupChosen,
              ),
            ),
          ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: buildField(state)),
        const SizedBox(height: 8),
        Expanded(child: buildContactsList(state.externalContacts, state.localContacts)),
      ],
    );
  }

  /// Picking a group's recipients, laid out as the new chat sheet picks a group
  /// chat's members: the picked ones on top, then a row with a round checkbox per
  /// number, where a tap anywhere on the row ticks it or takes it back. A typed
  /// number is added with Add.
  Widget buildGroupStage(SmsCBCommon state) {
    List<Widget> rowsOf(Iterable<Contact> contacts) => [for (final contact in contacts) buildGroupContact(contact)];
    final externalRows = rowsOf(state.externalContacts);
    final localRows = rowsOf(state.localContacts);

    return Column(
      children: [
        SmsRecipientsChips(
          recipients: [for (final r in state.recipients) r.number],
          maxRecipients: builderCubit.maxRecipients,
          onRemove: builderCubit.removeRecipient,
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: buildField(state)),
        const SizedBox(height: 8),
        Flexible(
          child: externalRows.isEmpty && localRows.isEmpty
              ? buildNoContactsError()
              : ListView(
                  children: [
                    if (externalRows.isNotEmpty) ...[
                      _ContactsHeading(context.l10n.messaging_ConversationBuilders_externalContacts_heading),
                      ...externalRows,
                      const SizedBox(height: 8),
                    ],
                    if (localRows.isNotEmpty) ...[
                      _ContactsHeading(context.l10n.messaging_ConversationBuilders_localContacts_heading),
                      ...localRows,
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  /// A contact in the group's picking, one row as every other contact: its
  /// number ticked on the row itself, or - for a contact with several - the
  /// row opens a sheet of its numbers, each ticked on its own, and is ticked
  /// while any of them is picked.
  Widget buildGroupContact(Contact contact) {
    final numbers = contact.smsNumbers;
    final extId = contact.sourceType == ContactSourceType.external ? contact.sourceId : null;
    if (numbers.length == 1) {
      final number = numbers.single;
      return _GroupContactRow(
        contact: contact,
        selected: _picked(number),
        subtitle: number,
        onTap: () => _togglePicked(builderCubit, number, extId),
      );
    }

    final picked = numbers.where(_picked).toList();
    return _GroupContactRow(
      contact: contact,
      selected: picked.isNotEmpty,
      subtitle: (picked.isEmpty ? numbers : picked).join(', '),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.showModalBottomSheet(
        builder: (_) => BlocProvider.value(
          value: builderCubit,
          child: _GroupContactNumbersSheet(contact: contact, extId: extId),
        ),
      ),
    );
  }

  AppBar buildAppBar(List<RecipientCreds> recipients, bool groupMode) {
    // Accent-colored on purpose: these are modal-sheet actions, not bar chrome.
    final actionColor = Theme.of(context).colorScheme.primary;

    if (groupMode) {
      return AppBar(
        title: Text(context.l10n.messaging_ConversationBuilders_title_group),
        automaticallyImplyLeading: false,
        // Named by its own text.
        leading: SemanticAction(
          identifier: smsBuilderBackId,
          child: TextButton(
            onPressed: builderCubit.onBackFromGroup,
            child: Text(context.l10n.messaging_ConversationBuilders_back, style: TextStyle(color: actionColor)),
          ),
        ),
        leadingWidth: 100,
        actions: [
          SmsBuilderGroupActions(
            // A group needs two recipients at least: one is an SMS.
            canGoOn: recipients.length >= 2,
            onNext: builderCubit.onConfirmRecipients,
          ),
        ],
      );
    }

    return AppBar(
      title: Text(context.l10n.messaging_ConversationBuilders_title_new),
      automaticallyImplyLeading: false,
      leading: TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.messaging_ConversationBuilders_cancel, style: TextStyle(color: actionColor)),
      ),
      leadingWidth: 100,
    );
  }

  Widget buildContactsList(Iterable<Contact> externalContactsToShow, Iterable<Contact> localContactsToShow) {
    if (externalContactsToShow.isEmpty && localContactsToShow.isEmpty) {
      return buildNoContactsError();
    }

    return ListView(
      children: [
        if (externalContactsToShow.isNotEmpty) ...[
          _ContactsHeading(context.l10n.messaging_ConversationBuilders_externalContacts_heading),
        ],
        ...externalContactsToShow.map((Contact contact) => buildTile(contact)),
        const SizedBox(height: 8),
        if (localContactsToShow.isNotEmpty) ...[
          _ContactsHeading(context.l10n.messaging_ConversationBuilders_localContacts_heading),
        ],
        ...localContactsToShow.map((Contact contact) => buildTile(contact)),
      ],
    );
  }

  Widget buildNoContactsError() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: FadeIn(
        child: Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.symmetric(horizontal: 64),
          decoration: BoxDecoration(color: colorScheme.surface, borderRadius: BorderRadius.circular(12)),
          child: Text(
            context.l10n.messaging_ConversationBuilders_noContacts,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget buildInitErrror(Object error) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: FadeIn(
        child: Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.symmetric(horizontal: 64),
          decoration: BoxDecoration(color: colorScheme.surface, borderRadius: BorderRadius.circular(12)),
          child: Text(error.toString(), style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  /// The search field. Once what is typed is a number, what can be done with it
  /// - write to it, or add it to the group - is a button under the field, in
  /// place of the format hint, and the keyboard's done key does the same.
  Widget buildField(SmsCBCommon state) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final SmsCBCommon(:searchFilter, :parsedNumber, :groupMode) = state;
    final groupFull = groupMode && state.recipients.length >= builderCubit.maxRecipients;
    final canSubmit = parsedNumber.isNotEmpty && !groupFull;

    final numbersEntered = SmsCBCommon.looksLikeNumber(searchFilter);

    String prefix = '';
    if (numbersEntered && parsedNumber.isNotEmpty) {
      if (parsedNumber.contains(searchFilter)) {
        prefix = parsedNumber.substring(0, parsedNumber.length - searchFilter.length);
      }
    }

    final field = TextFormField(
      controller: searchController,
      textInputAction: TextInputAction.done,
      // Replaces the default, which would close the keyboard: in a group the
      // next number is typed right after.
      onEditingComplete: canSubmit ? builderCubit.onConfirmByParsedNumber : FocusScope.of(context).unfocus,
      decoration: InputDecoration(
        error: parsedNumber.isNotEmpty
            ? null
            : Builder(
                builder: (context) {
                  if (numbersEntered && parsedNumber.isEmpty) {
                    return RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: context.l10n.messaging_ConversationBuilders_numberSearch_errorError,
                            style: const TextStyle(fontWeight: FontWeight.normal),
                          ),
                          TextSpan(
                            text: context.l10n.messaging_ConversationBuilders_numberFormatExample,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                        style: theme.textTheme.bodySmall!.copyWith(color: Colors.red, fontSize: 13),
                      ),
                    );
                  }

                  return RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: context.l10n.messaging_ConversationBuilders_numberSearch_errorHint,
                          style: const TextStyle(fontWeight: FontWeight.normal),
                        ),
                        TextSpan(
                          text: context.l10n.messaging_ConversationBuilders_numberFormatExample,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                      style: theme.textTheme.bodySmall!.copyWith(color: Colors.grey, fontSize: 13),
                    ),
                  );
                },
              ),
        hintText: context.l10n.messaging_ConversationBuilders_contactOrNumberSearch_hint,
        prefix: Text(prefix),
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.circular(12)),
        prefixIcon: const Icon(Icons.search),
        errorMaxLines: 3,
      ),
      onChanged: (v) => builderCubit.setSearchFilter(v),
    );
    // Always the same column: the field changing its place in the tree would be
    // built anew and lose the focus, closing the keyboard mid-typing.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field,
        if (parsedNumber.isNotEmpty)
          SmsBuilderTypedNumberAction(
            number: parsedNumber,
            groupMode: groupMode,
            groupFull: groupFull,
            onPressed: builderCubit.onConfirmByParsedNumber,
          ),
      ],
    );
  }

  Widget buildTile(Contact contact) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final extId = contact.sourceType == ContactSourceType.external ? contact.sourceId : null;
    var phones = contact.smsNumbers;

    if (phones.length > 1) {
      return Theme(
        data: theme.copyWith(
          dividerColor: Colors.transparent,
          highlightColor: colorScheme.primary.withValues(alpha: 0.1),
        ),
        child: ExpansionTile(
          leading: LeadingAvatar(
            username: contact.displayTitle,
            thumbnail: contact.thumbnail,
            thumbnailUrl: contact.thumbnailUrl,
            badge: AvatarStatusBadge.ofContact(contact),
            radius: 24,
          ),
          title: Text(contact.displayTitle),
          subtitle: Text(phones.first, style: theme.textTheme.bodySmall),
          children: phones.map((number) {
            return ListTile(title: Text(number), onTap: () => builderCubit.onConfirm(number, extId));
          }).toList(),
        ),
      );
    }

    return ListTile(
      leading: LeadingAvatar(
        username: contact.displayTitle,
        thumbnail: contact.thumbnail,
        thumbnailUrl: contact.thumbnailUrl,
        badge: AvatarStatusBadge.ofContact(contact),
        radius: 24,
      ),
      title: Text(contact.displayTitle),
      subtitle: Text(phones.first, style: theme.textTheme.bodySmall),
      onTap: () => builderCubit.onConfirm(phones.first, extId),
    );
  }

  bool _picked(String number) => _isPicked(builderCubit.state, number);
}

class SmsRecipientsChips extends StatelessWidget {
  const SmsRecipientsChips({required this.recipients, required this.maxRecipients, required this.onRemove, super.key});

  final List<String> recipients;
  final int maxRecipients;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Laid out as the new chat sheet lists a group chat's members, but by number:
    // a group is its set of numbers, and its screen shows numbers too.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  l10n.messaging_ConversationBuilders_numbers_heading,
                  style: TextStyle(color: colorScheme.secondary.withValues(alpha: 0.7), fontSize: 16),
                ),
              ),
              for (final number in recipients)
                // One stop per recipient, and what a tap on it does is take it back.
                SemanticAction(
                  label: l10n.messaging_ConversationBuilders_removeRecipient(number),
                  identifier: smsBuilderRecipientId(number),
                  child: GestureDetector(
                    onTap: () => onRemove(number),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colorScheme.secondary.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(number, style: TextStyle(color: colorScheme.secondary, fontSize: 12)),
                          const SizedBox(width: 4),
                          Icon(Icons.close, size: 14, color: colorScheme.secondary),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.messaging_ConversationBuilders_recipientsLimit(recipients.length, maxRecipients),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}

/// The action of the new SMS sheet where several recipients may be picked: Next,
/// once there is a group to write to.
class SmsBuilderGroupActions extends StatelessWidget {
  const SmsBuilderGroupActions({required this.canGoOn, required this.onNext, super.key});

  final bool canGoOn;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    if (!canGoOn) return const SizedBox.shrink();

    // Accent-colored on purpose: a modal-sheet action, not bar chrome.
    return SemanticAction(
      identifier: smsBuilderNextId,
      child: TextButton(
        onPressed: onNext,
        style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.primary),
        child: Text(context.l10n.messaging_ConversationBuilders_next_action),
      ),
    );
  }
}

/// Under the field of the new SMS sheet, once what is typed is a number: write
/// to it, or in a group add it to the recipients; in a full group, only that
/// it is full.
class SmsBuilderTypedNumberAction extends StatelessWidget {
  const SmsBuilderTypedNumberAction({
    required this.number,
    required this.groupMode,
    required this.groupFull,
    required this.onPressed,
    super.key,
  });

  final String number;
  final bool groupMode;
  final bool groupFull;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    if (groupFull) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Text(
          l10n.messaging_ConversationBuilders_groupFull,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
        ),
      );
    }

    // Named by its own text, which carries the number.
    return SemanticAction(
      identifier: groupMode ? smsBuilderAddRecipientId : smsBuilderWriteToNumberId,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
          ),
          // Add says it in words; a plus beside it would say it twice.
          icon: groupMode ? null : const Icon(Icons.sms_outlined),
          label: Text(
            groupMode
                ? l10n.messaging_ConversationBuilders_addNumber(number)
                : l10n.messaging_ConversationBuilders_writeToNumber(number),
          ),
        ),
      ),
    );
  }
}

// The two stages are widgets of their own, so the switcher tells them apart by
// type and slides one over the other, as the new chat sheet's stages do.
class _SmsRecipientStage extends StatelessWidget {
  const _SmsRecipientStage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class _GroupRecipientsStage extends StatelessWidget {
  const _GroupRecipientsStage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// The heading of a part of the contact list: Cloud PBX contacts or local ones.
class _ContactsHeading extends StatelessWidget {
  const _ContactsHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
    );
  }
}

/// Whether [number] is among the recipients picked so far.
bool _isPicked(SmsCBState state, String number) {
  if (state is! SmsCBCommon) return false;
  final e164 = number.e164Phone ?? number;
  return state.recipients.any((r) => r.number == e164);
}

/// Ticks [number] as a recipient, or takes it back.
void _togglePicked(SmsConversationBuilderCubit cubit, String number, String? extId) =>
    _isPicked(cubit.state, number) ? cubit.removeRecipient(number.e164Phone ?? number) : cubit.onConfirm(number, extId);

/// A contact's row in the group's picking, as the new chat sheet picks a group
/// chat's members: a round checkbox, then the contact; a tap anywhere on it
/// does what [onTap] says.
class _GroupContactRow extends StatelessWidget {
  const _GroupContactRow({
    required this.contact,
    required this.selected,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final Contact contact;
  final bool selected;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          AbsorbPointer(
            child: Checkbox(value: selected, shape: const CircleBorder(), onChanged: (_) {}),
          ),
          Expanded(
            child: ListTile(
              contentPadding: const EdgeInsets.only(right: 16),
              leading: LeadingAvatar(
                username: contact.displayTitle,
                thumbnail: contact.thumbnail,
                thumbnailUrl: contact.thumbnailUrl,
                badge: AvatarStatusBadge.ofContact(contact),
              ),
              title: Text(contact.displayTitle),
              subtitle: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: trailing,
            ),
          ),
        ],
      ),
    );
  }
}

/// The numbers of a contact with several, to pick for a group: a round
/// checkbox per number, ticked as the recipients stand, a tap ticking it or
/// taking it back. The sheet stays until it is closed, so several can go.
class _GroupContactNumbersSheet extends StatelessWidget {
  const _GroupContactNumbersSheet({required this.contact, required this.extId});

  final Contact contact;
  final String? extId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SmsConversationBuilderCubit>();
    return BlocBuilder<SmsConversationBuilderCubit, SmsCBState>(
      builder: (context, state) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                contact.displayTitle,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final number in contact.smsNumbers)
                    GestureDetector(
                      onTap: () => _togglePicked(cubit, number, extId),
                      child: Row(
                        children: [
                          AbsorbPointer(
                            child: Checkbox(
                              value: _isPicked(state, number),
                              shape: const CircleBorder(),
                              onChanged: (_) {},
                            ),
                          ),
                          Expanded(child: Text(number)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
