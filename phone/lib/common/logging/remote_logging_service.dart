import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';

/// Who the app acts as, as the records name them: now the signed-in user - the user's id on Core, the tenant
/// (empty on a single-tenant Core) and the numbers, which go out only while Core turns anonymization off.
typedef RemoteLogIdentity = ({String userId, String tenantId, Numbers? numbers});

/// Sends the app's log records off the device.
abstract class RemoteLoggingService {
  /// The lowest level sent now; [Level.OFF] while nothing is sent.
  Level get minLevel;

  /// Called after [minLevel] changes, so that the root logger can let through
  /// the records a lower remote level asks for.
  set onMinLevelChanged(void Function()? listener);

  /// Starts taking records from the root logger, or, when called again,
  /// replaces the [labels] sent with every record.
  void initialize(Map<String, String> labels);

  /// Where the identity the records name is read, for every record; null from it names nobody.
  set readIdentity(RemoteLogIdentity? Function()? read);

  Future<void> dispose();
}
