import 'dart:convert';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/app_preferences.dart';
import 'package:webtrit_phone/models/push_delivery.dart';

final _logger = Logger('PushDeliveryRecordsRepository');

/// Keeps the outcome of the push delivery check per network, so a network the
/// app already knows is not checked again on every launch and a closed warning
/// stays closed.
///
/// The records describe networks, not the account, so signing out keeps them.
abstract interface class PushDeliveryRecordsRepository {
  /// The record of [network]; the empty one for a network never seen.
  PushDeliveryRecord get(String network);

  Future<void> put(String network, PushDeliveryRecord record);
}

class PushDeliveryRecordsRepositoryPrefsImpl implements PushDeliveryRecordsRepository {
  PushDeliveryRecordsRepositoryPrefsImpl(this._appPreferences);

  final AppPreferences _appPreferences;
  final _prefsKey = 'push-delivery-records';

  /// A phone meets few networks; the cap only keeps a pathological list from
  /// growing forever. The ones checked longest ago go first.
  static const maxNetworks = 16;

  @override
  PushDeliveryRecord get(String network) => _read()[network] ?? const PushDeliveryRecord();

  @override
  Future<void> put(String network, PushDeliveryRecord record) {
    final records = _read()..[network] = record;
    if (records.length > maxNetworks) {
      final othersOldestFirst = records.keys.where((key) => key != network).toList()
        ..sort((a, b) => (records[a]!.checkedAt ?? DateTime(0)).compareTo(records[b]!.checkedAt ?? DateTime(0)));
      othersOldestFirst.take(records.length - maxNetworks).forEach(records.remove);
    }
    return _appPreferences.setString(_prefsKey, jsonEncode(records.map((key, value) => MapEntry(key, value.toJson()))));
  }

  Map<String, PushDeliveryRecord> _read() {
    final raw = _appPreferences.getString(_prefsKey);
    if (raw == null) return {};
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return {
        for (final entry in json.entries)
          if (entry.value case final Map<String, Object?> value) entry.key: PushDeliveryRecord.fromJson(value),
      };
    } catch (e) {
      _logger.warning('The stored records are unreadable, starting over: $e');
      return {};
    }
  }
}
