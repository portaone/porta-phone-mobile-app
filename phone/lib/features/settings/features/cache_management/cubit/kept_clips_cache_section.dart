import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';

/// The clips the player keeps of one kind - voicemail messages, call
/// recordings - as a manageable [CacheSection]. Where they are kept and how
/// they are sized and cleared is the player's store's business; a cleared clip
/// is fetched again on its next play.
class KeptClipsCacheSection implements CacheSection {
  KeptClipsCacheSection(this._store, this._shelf);

  final AudioClipStore _store;
  final AudioClipShelf _shelf;

  @override
  String get id => switch (_shelf) {
    AudioClipShelf.voicemail => 'voicemail',
    AudioClipShelf.callRecordings => 'callRecordings',
  };

  @override
  String get titleL10n => switch (_shelf) {
    AudioClipShelf.voicemail => 'voicemail_Cache_title',
    AudioClipShelf.callRecordings => 'callRecordings_Cache_title',
  };

  @override
  String get descriptionL10n => switch (_shelf) {
    AudioClipShelf.voicemail => 'voicemail_Cache_description',
    AudioClipShelf.callRecordings => 'callRecordings_Cache_description',
  };

  @override
  Future<CacheUsage> usage() async => CacheUsage.bytes(await _store.keptBytes(_shelf));

  @override
  Future<void> clear() => _store.forget(_shelf);
}
