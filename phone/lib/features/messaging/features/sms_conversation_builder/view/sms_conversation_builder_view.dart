import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/sms_sender_number_sheet.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../cubit/sms_conversation_builder_cubit.dart';

class SmsConversationBuilderView extends StatefulWidget {
  const SmsConversationBuilderView({super.key});

  @override
  State<SmsConversationBuilderView> createState() => _SmsConversationBuilderViewState();
}

class _SmsConversationBuilderViewState extends State<SmsConversationBuilderView> {
  late final builderCubit = context.read<SmsConversationBuilderCubit>();

  Future<void> onMultipleUserNumbers(List<String> userNumbers) async {
    final result = await SmsSenderNumberSheet.show(context, numbers: userNumbers);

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
        if (state is SmsCBUserNumberConfirmationNeeded) {
          state.userNumbers.isNotEmpty ? onMultipleUserNumbers(state.userNumbers) : onEmptyUserNumbers();
        }
        if (state is SmsCBWrongNumberSelected) {
          onWrongNumberSelected(state.recipientNumber);
        }
      },
      builder: (context, state) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Scaffold(
            appBar: buildAppBar(),
            body: switch (state) {
              SmsCBInitializing() => const Center(child: CircularProgressIndicator()),
              SmsCBInitializingError() => buildInitErrror(state.error),
              SmsCBCommon() => FadeIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: buildField(state.searchFilter, state.parsedNumber),
                    ),
                    const SizedBox(height: 8),
                    Expanded(child: buildContactsList(state.externalContacts, state.localContacts)),
                  ],
                ),
              ),
            },
          ),
        );
      },
    );
  }

  AppBar buildAppBar() {
    // Accent-colored on purpose: these are modal-sheet actions, not bar chrome.
    final actionColor = Theme.of(context).colorScheme.primary;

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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.l10n.messaging_ConversationBuilders_externalContacts_heading,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 8),
        ],
        ...externalContactsToShow.map((Contact contact) => buildTile(contact)),
        const SizedBox(height: 8),
        if (localContactsToShow.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.l10n.messaging_ConversationBuilders_localContacts_heading,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 8),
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

  /// The search field. Once what is typed is a number, writing to it is a
  /// button under the field, in place of the format hint, and the keyboard's
  /// done key does the same.
  Widget buildField(String searchFilter, String parsedNumber) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final numbersEntered = SmsCBCommon.looksLikeNumber(searchFilter);

    String prefix = '';
    if (numbersEntered && parsedNumber.isNotEmpty) {
      if (parsedNumber.contains(searchFilter)) {
        prefix = parsedNumber.substring(0, parsedNumber.length - searchFilter.length);
      }
    }

    final field = TextFormField(
      textInputAction: TextInputAction.done,
      onEditingComplete: parsedNumber.isNotEmpty
          ? builderCubit.onConfirmByParsedNumber
          : FocusScope.of(context).unfocus,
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
          SmsBuilderTypedNumberAction(number: parsedNumber, onPressed: builderCubit.onConfirmByParsedNumber),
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
}

/// Under the field of the new SMS sheet, once what is typed is a number: write
/// to it.
class SmsBuilderTypedNumberAction extends StatelessWidget {
  const SmsBuilderTypedNumberAction({required this.number, required this.onPressed, super.key});

  final String number;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    // Named by its own text, which carries the number.
    return SemanticAction(
      identifier: smsBuilderWriteToNumberId,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
          ),
          icon: const Icon(Icons.sms_outlined),
          label: Text(l10n.messaging_ConversationBuilders_writeToNumber(number)),
        ),
      ),
    );
  }
}
