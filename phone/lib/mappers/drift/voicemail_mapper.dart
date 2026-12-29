import 'package:api/api.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

mixin VoicemailMapper {
  /// A row is built from the list item alone. The backend may list a message
  /// without its sender - one whose headers it could not read, or every one on
  /// a backend too old to list senders - and such a row is stored with an empty
  /// one rather than left out: the recording is still there to be heard. See
  /// [Voicemail.hasSender].
  VoicemailData voicemailToDrift(UserVoicemailSummary userVoicemailItem, String attachmentUrl) {
    final voicemail = VoicemailData(
      id: userVoicemailItem.id,
      date: userVoicemailItem.date,
      // A message listed without its length is stored with none: see
      // [Voicemail.length].
      duration: userVoicemailItem.duration ?? 0,
      sender: userVoicemailItem.sender ?? '',
      receiver: userVoicemailItem.receiver ?? '',
      seen: userVoicemailItem.seen,
      size: userVoicemailItem.size,
      type: userVoicemailItem.type,
      attachmentPath: attachmentUrl,
      // Read off the list item rather than the details: both carry them, and
      // the list is the half a refresh always has.
      saved: userVoicemailItem.saved,
      forwardedBy: userVoicemailItem.forwardedBy,
      transcriptionAvailable: userVoicemailItem.transcriptionAvailable ?? false,
    );

    return voicemail;
  }

  /// [senderContact] is the address book's card for the sender, where there is
  /// one; the caller looks it up, because the two folders reach it differently.
  Voicemail voicemailFromDrift(VoicemailData voicemailData, Contact? senderContact, {ReadStatus? readStatus}) {
    final currentReadStatus = readStatus ?? (voicemailData.seen ? ReadStatus.read : ReadStatus.unread);
    return Voicemail(
      id: voicemailData.id,
      date: voicemailData.date,
      duration: voicemailData.duration,
      sender: voicemailData.sender,
      senderContact: senderContact,
      receiver: voicemailData.receiver,
      status: currentReadStatus,
      size: voicemailData.size,
      type: voicemailData.type,
      url: voicemailData.attachmentPath,
      saved: voicemailData.saved,
      forwardedBy: voicemailData.forwardedBy,
      transcriptionAvailable: voicemailData.transcriptionAvailable,
      transcription: voicemailData.transcription,
    );
  }
}
