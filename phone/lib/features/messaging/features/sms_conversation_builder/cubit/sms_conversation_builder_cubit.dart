import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:equatable/equatable.dart';
import 'package:device_region/device_region.dart';
import 'package:dlibphonenumber/dlibphonenumber.dart';

import 'package:webtrit_phone/features/messaging/extensions/extensions.dart';
import 'package:webtrit_phone/models/contact.dart';
import 'package:webtrit_phone/models/contact_source_type.dart';
import 'package:webtrit_phone/models/messaging/sms_sender_rules.dart';
import 'package:webtrit_phone/repositories/contacts/contacts_repository.dart';
import 'package:webtrit_phone/repositories/messaging/messaging.dart';
import 'package:webtrit_phone/utils/string_phone_utils.dart';

part 'sms_conversation_builder_state.dart';

final _logger = Logger('SmsConversationBuilderCubit');

class SmsConversationBuilderCubit extends Cubit<SmsCBState> {
  SmsConversationBuilderCubit(
    this.smsRepository,
    this.contactsRepository, {
    required this.openSmsDialog,
    this.openGroupDraft,
    this.maxRecipients = 1,
    this.senderRules = SmsSenderRules.any,
    this.contactfilter = _defaultFilter,
  }) : super(SmsCBState.initializing()) {
    // Initialize the contacts subscription.
    _contactsSub = _contactsSubFactory;
    if (groupsEnabled && senderRules.restrictsGroupMms) _checkGroupSenders();

    // Get the SIM country code to use it in the phone number parsing.
    DeviceRegion.getSIMCountryCode().then(
      (value) => (!isClosed) ? _simCountryCode = value : _logger.warning('Cubit is closed'),
      onError: (e) => _logger.warning('Error getting simCountryCode: $e'),
    );
  }

  final SmsRepository smsRepository;
  final ContactsRepository contactsRepository;

  /// Calls when user decided to start dialog with the given [recipientNumber].
  /// and app should route user to appropriate dialog screen.
  final void Function(String userNumber, String recipientNumber, String? recipientId) openSmsDialog;

  /// Calls when the user chose several recipients: a group MMS conversation of
  /// [numbers], the user's sender number included. Null where groups are not offered.
  final void Function(List<String> numbers)? openGroupDraft;

  /// The most recipients the user may pick; above one, picking adds a recipient
  /// instead of opening the conversation, and one recipient is still an SMS.
  final int maxRecipients;

  /// Whether several recipients may be picked, which makes a group.
  bool get groupsEnabled => openGroupDraft != null && maxRecipients >= 2;

  /// Which of the user's numbers may send an SMS, and which a group message. A
  /// number that may not is never picked by itself: the user is asked, and
  /// sees it offered disabled with the reason.
  final SmsSenderRules senderRules;

  /// Whether none of the user's numbers may start a group; false until they
  /// are read, and when nothing restricts groups.
  bool _groupStartBlocked = false;

  /// The filter of contact that able to involve in the sms conversation.
  final bool Function(Contact) contactfilter;

  late final PhoneNumberUtil _phoneUtil = PhoneNumberUtil.instance;
  late final String? _simCountryCode;
  late final StreamSubscription _contactsSub;

  StreamSubscription get _contactsSubFactory {
    return contactsRepository
        .watchContacts('')
        .debounce(const Duration(milliseconds: 250))
        .listen(
          (contacts) => _contactsUpdateHandler(contacts),
          onError: (error) => emit(SmsCBState.initializingError(error)),
        );
  }

  void _contactsUpdateHandler(List<Contact> contacts) {
    final state = this.state;
    final filtered = contacts.where(contactfilter).toList();

    /// Initialize builder state with the contacts list filtered by the provided filter
    /// If the state is already initialized update the contacts list using covariant copyWith method
    state is SmsCBCommon
        ? emit(state.copyWith(contacts: filtered))
        : emit(SmsCBCommon(filtered, groupStartBlocked: _groupStartBlocked));
  }

  /// Reads the user's numbers once to tell whether any of them may start a
  /// group, so that "Create group" is not offered to a user none of whose
  /// numbers can. A user with no number at all is told so on the first pick,
  /// as for an SMS.
  Future<void> _checkGroupSenders() async {
    final List<String> userNumbers;
    try {
      userNumbers = await smsRepository.getUserSmsNumbers();
    } catch (e) {
      _logger.warning('Error reading user sms numbers: $e');
      return;
    }
    if (isClosed) return;
    _groupStartBlocked = userNumbers.isNotEmpty && !userNumbers.any(senderRules.canSendGroupMms);
    // A stage over the common one (a dialog on screen) is left as it is: the
    // read is local and ends long before the contacts arrive, so it is rare.
    final state = this.state;
    if (state.runtimeType == SmsCBCommon) {
      emit((state as SmsCBCommon).copyWith(groupStartBlocked: _groupStartBlocked));
    }
  }

  /// The number to send from without asking: the user's only one, when it may
  /// send what [allowed] is about. Otherwise the user picks, and sees why a
  /// number cannot be picked.
  String? _soleSender(List<String> userNumbers, bool Function(String number) allowed) {
    return userNumbers.length == 1 && allowed(userNumbers.single) ? userNumbers.single : null;
  }

  SmsCBUserNumberConfirmationNeeded _askUserNumber(
    SmsCBCommon state,
    RecipientCreds recipient,
    List<String> userNumbers, {
    List<String> groupRecipients = const [],
  }) {
    final allowed = groupRecipients.isEmpty ? senderRules.canSendSms : senderRules.canSendGroupMms;
    return state.toUserNumberConfirmationNeeded(
      recipient,
      userNumbers,
      groupRecipients: groupRecipients,
      blockedUserNumbers: [
        for (final number in userNumbers)
          if (!allowed(number)) number,
      ],
    );
  }

  /// Handles the change in the contact search filter.
  ///
  /// This method is triggered when the search filter is updated, allowing to filter
  /// the contact list based on the provided search criteria.
  ///
  /// [searchFilter] The new search filter string.
  void setSearchFilter(String searchFilter) {
    final state = this.state;
    if (state is! SmsCBCommon) return;

    // Try to regognize and validate the search filter for a phone number.
    // If user input a valid phone number, we will propose use it as a recipient number.
    String parsedNumber = '';
    try {
      final maybeNumber = _phoneUtil.parse(searchFilter, _simCountryCode?.toUpperCase());
      if (_phoneUtil.isValidNumber(maybeNumber)) {
        parsedNumber = _phoneUtil.format(maybeNumber, PhoneNumberFormat.e164);
      }
    } catch (e) {
      _logger.info('NumberParseException: $e');
    }

    emit(state.copyWith(searchFilter: searchFilter, parsedNumber: parsedNumber));
  }

  /// Handles the confirmation action by parsing the provided phone number.
  ///
  /// This method is typically called when the user confirms to use
  /// phone number that was parsed and validated from the search filter.
  void onConfirmByParsedNumber() {
    final state = this.state;
    if (state is SmsCBCommon) onConfirm(state.parsedNumber, null);
  }

  /// Handles the confirmation action for an SMS conversation.
  ///
  /// This method is triggered when the user confirms the recipient's number selection.
  ///
  /// Heads user to appropriate state based on choosen number. If user has multiple
  /// phone numbers, user will be asked to confirm which number to use.
  /// If the recipient number is invalid, user will be warned to enter a valid number.
  ///
  /// [recipientNumber] The phone number of the recipient.
  /// [recipientId] The optional ID of the recipient.
  void onConfirm(String recipientNumber, String? recipientId) async {
    if (state is! SmsCBCommon) return;

    if (recipientNumber.isValidPhone) {
      final recipientE164 = recipientNumber.e164Phone!;
      final userNumbers = await smsRepository.getUserSmsNumbers();

      // The state read before the wait may be gone: a recipient added or
      // removed meanwhile, or the sheet closed.
      if (isClosed) return;
      final state = this.state;
      if (state is! SmsCBCommon) return;

      if (userNumbers.contains(recipientE164)) {
        emit(state.toWrongNumberSelected(recipientE164));
      } else if (groupsEnabled && state.groupMode) {
        _addRecipient(state, (number: recipientE164, id: recipientId));
      } else if (_soleSender(userNumbers, senderRules.canSendSms) case final sender?) {
        openSmsDialog(sender, recipientE164, recipientId);
      } else {
        emit(_askUserNumber(state, (number: recipientE164, id: recipientId), userNumbers));
      }
    } else {
      final state = this.state as SmsCBCommon;
      emit(state.toWrongNumberSelected(recipientNumber));
    }
  }

  /// Adds a recipient once, up to [maxRecipients]; the view stops offering more
  /// at the limit, so one past it is ignored rather than refused.
  void _addRecipient(SmsCBCommon state, RecipientCreds recipient) {
    final recipients = state.recipients;
    if (recipients.any((r) => r.number == recipient.number)) return;
    if (recipients.length >= maxRecipients) return;
    emit(state.copyWith(recipients: [...recipients, recipient], searchFilter: '', parsedNumber: ''));
  }

  /// "Create group": from now on a tap adds a recipient.
  void onCreateGroupChosen() {
    final state = this.state;
    if (state is! SmsCBCommon || !groupsEnabled || state.groupStartBlocked) return;
    // What is typed stays, as on the way back: the field keeps showing it, and a
    // typed number is then one tap from being the first recipient.
    emit(state.copyWith(groupMode: true, recipients: const []));
  }

  /// Back from picking a group's recipients to the plain new SMS.
  void onBackFromGroup() {
    final state = this.state;
    if (state is! SmsCBCommon) return;
    emit(state.copyWith(groupMode: false, recipients: const []));
  }

  void removeRecipient(String number) {
    final state = this.state;
    if (state is! SmsCBCommon) return;
    emit(state.copyWith(recipients: state.recipients.where((r) => r.number != number).toList()));
  }

  /// Goes on with the recipients picked for a group, which is made by its first
  /// message; a single one is an SMS conversation after all.
  Future<void> onConfirmRecipients() async {
    final before = this.state;
    if (before is! SmsCBCommon || before.recipients.isEmpty) return;

    final userNumbers = await smsRepository.getUserSmsNumbers();

    // Read again after the wait, as in [onConfirm].
    if (isClosed) return;
    final state = this.state;
    if (state is! SmsCBCommon) return;
    final recipients = state.recipients;
    if (recipients.isEmpty) return;

    if (recipients.length == 1) {
      final recipient = recipients.single;
      final sender = _soleSender(userNumbers, senderRules.canSendSms);
      if (sender != null) return openSmsDialog(sender, recipient.number, recipient.id);
      return emit(_askUserNumber(state, recipient, userNumbers));
    }

    final numbers = [for (final r in recipients) r.number];
    final sender = _soleSender(userNumbers, senderRules.canSendGroupMms);
    if (sender != null) return openGroupDraft?.call([sender, ...numbers]);
    emit(_askUserNumber(state, recipients.first, userNumbers, groupRecipients: numbers));
  }

  /// Handles the back action to the common state from [SmsCBCommon] substates.
  void onBackToCommon() {
    final state = this.state;
    if (state is SmsCBWrongNumberSelected) emit(state.toCommon());
    if (state is SmsCBUserNumberConfirmationNeeded) emit(state.toCommon());
  }

  /// Handles the confirmation of the user's selected phone number.
  ///
  /// This method is triggered when the user confirms their phone number selection
  /// after user headed to select which number to send the message
  /// in case when user has multiple phone numbers.
  ///
  /// [selectedNumber] The phone number selected by the user.
  void onConfirmUserNumber(String selectedNumber) {
    final state = this.state;
    if (state is! SmsCBUserNumberConfirmationNeeded) return;
    // The sheet offers such a number disabled; this only keeps it from going
    // out should it be picked anyway.
    if (state.blockedUserNumbers.contains(selectedNumber)) return emit(state.toCommon());

    if (state.groupRecipients.isNotEmpty) return openGroupDraft?.call([selectedNumber, ...state.groupRecipients]);
    openSmsDialog(selectedNumber, state.recipientCreds.number, state.recipientCreds.id);
  }

  @override
  Future<void> close() {
    _contactsSub.cancel();
    return super.close();
  }
}

bool _defaultFilter(Contact contact) => contact.canSendSms;
