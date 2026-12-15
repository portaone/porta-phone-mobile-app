import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// Asks which of the user's own SMS numbers a new conversation is sent from,
/// for an account that has more than one - or whose only one may not send it,
/// which the sheet then shows disabled with the reason.
class SmsSenderNumberSheet extends StatelessWidget {
  const SmsSenderNumberSheet({required this.numbers, this.blocked = const [], this.blockedNote, super.key});

  /// The user's own SMS numbers, as Core gives them over the messaging socket.
  final List<String> numbers;

  /// The [numbers] that may not send this conversation (toll-free ones, where
  /// the core says so), listed disabled with [blockedNote] under them.
  final List<String> blocked;

  /// Why a [blocked] number cannot be picked.
  final String? blockedNote;

  /// The number picked, or null when the sheet was closed without a pick.
  static Future<String?> show(
    BuildContext context, {
    required List<String> numbers,
    List<String> blocked = const [],
    String? blockedNote,
  }) async {
    final result = await context.showModalBottomSheet(
      builder: (context) => SmsSenderNumberSheet(numbers: numbers, blocked: blocked, blockedNote: blockedNote),
    );
    return result is String ? result : null;
  }

  /// The number of the user's a new one-to-one SMS conversation goes from:
  /// the only one, taken without asking, when [rules] let it send; otherwise
  /// the sheet over every one of [numbers], those [rules] keep from SMS listed
  /// disabled with the reason, so a user whose only number may not send sees
  /// why rather than a conversation that refuses every reply. Null when none
  /// was picked, or when there is no number at all.
  static Future<String?> pick(
    BuildContext context, {
    required List<String> numbers,
    required SmsSenderRules rules,
  }) async {
    if (numbers.isEmpty) return null;
    if (numbers.length == 1 && rules.canSendSms(numbers.single)) return numbers.single;

    return show(
      context,
      numbers: numbers,
      blocked: [
        for (final number in numbers)
          if (!rules.canSendSms(number)) number,
      ],
      blockedNote: context.l10n.messaging_MessageView_notSentSmsTollFree,
    );
  }

  @override
  Widget build(BuildContext context) {
    return NumberChoiceSheet(
      title: context.l10n.messaging_ConversationsScreen_selectNumberSheet_title,
      choices: [
        for (final number in numbers)
          blocked.contains(number)
              ? NumberChoice(number: number, label: blockedNote, enabled: false)
              : NumberChoice(number: number),
      ],
      choiceIdentifier: (index) => smsSenderNumberId(numbers[index]),
    );
  }
}
