import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/models/models.dart';

abstract class MainShellRouteStateRepository {
  String get activeRouteName;
  dynamic get activeRouteArgs;

  void setActiveRouteName(String name);
  void setActiveRouteArgs(dynamic args);

  bool isMainScreenActive();
  bool isChatConversationScreenActive(int? chatId, String? participantId);
  bool isSmsConversationScreenActive(String firstNumber, String secondNumber);
  bool isGroupMmsConversationScreenActive(int conversationId, {List<String> numbers});
}

class MainShellRouteStateRepositoryAutoRouteImpl implements MainShellRouteStateRepository {
  String _activeRouteName = '';
  dynamic _activeRouteArgs;

  @override
  dynamic get activeRouteArgs => _activeRouteArgs;

  @override
  String get activeRouteName => _activeRouteName;

  @override
  void setActiveRouteName(String name) => _activeRouteName = name;

  @override
  void setActiveRouteArgs(dynamic args) => _activeRouteArgs = args;

  @override
  bool isMainScreenActive() {
    return activeRouteName == MainScreenPageRoute.name;
  }

  @override
  bool isChatConversationScreenActive(int? chatId, String? participantId) {
    final args = _activeRouteArgs;
    final routeMatch = activeRouteName == ChatConversationScreenPageRoute.name;
    final argsMatch =
        args is ChatConversationScreenPageRouteArgs &&
        ((chatId != null && args.chatId == chatId) || (participantId != null && args.participantId == participantId));
    return routeMatch && argsMatch;
  }

  @override
  bool isSmsConversationScreenActive(String firstNumber, String secondNumber) {
    final args = _activeRouteArgs;
    final routeMatch = activeRouteName == SmsConversationScreenPageRoute.name;
    final argsMatch =
        args is SmsConversationScreenPageRouteArgs &&
        args.firstNumber == firstNumber &&
        args.secondNumber == secondNumber;
    return routeMatch && argsMatch;
  }

  /// The group open by its id, or by its [numbers]: a group the user started
  /// keeps the numbers it was opened with after its first message made it.
  @override
  bool isGroupMmsConversationScreenActive(int conversationId, {List<String> numbers = const []}) {
    final args = _activeRouteArgs;
    if (activeRouteName != GroupMmsConversationScreenPageRoute.name) return false;
    if (args is! GroupMmsConversationScreenPageRouteArgs) return false;
    if (args.conversationId != null) return args.conversationId == conversationId;
    return numbers.isNotEmpty &&
        GroupMmsConversation.numbersKey(args.numbers) == GroupMmsConversation.numbersKey(numbers);
  }
}
