import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_voicemail_list_response.freezed.dart';

part 'user_voicemail_list_response.g.dart';

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class UserVoicemailListResponse with _$UserVoicemailListResponse {
  const UserVoicemailListResponse({required this.hasNewMessages, required this.items});

  final bool hasNewMessages;

  final List<UserVoicemailSummary> items;

  factory UserVoicemailListResponse.fromJson(Map<String, dynamic> json) => _$UserVoicemailListResponseFromJson(json);

  Map<String, dynamic> toJson() => _$UserVoicemailListResponseToJson(this);
}

/// One message as the LIST reports it, which is less than the message has.
///
/// There is no attachment description here - that is on the message itself,
/// [UserVoicemail] - and the sender and receiver are optional: see [sender].
@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class UserVoicemailSummary with _$UserVoicemailSummary {
  const UserVoicemailSummary({
    required this.id,
    required this.date,
    required this.seen,
    required this.size,
    required this.type,
    this.duration,
    this.saved,
    this.forwardedBy,
    this.sender,
    this.receiver,
    this.transcriptionAvailable,
  });

  final String id;

  final String date;

  /// How long the recording is, in seconds; null when the backend lists the
  /// message without it.
  ///
  /// The field is optional all the way down - the PBX adapter passes on what
  /// the mailbox reports and has nothing to put in its place - so a message
  /// without a length must not cost the client the whole list.
  final double? duration;

  final bool seen;

  final int size;

  final String type;

  /// Whether the user is keeping this message.
  ///
  /// Null when the backend did not report the field at all, which it omits when
  /// the mailbox behind it cannot persist the flag. That is not the same as
  /// `false`: it means the control does not apply to this message, so a client
  /// hides it rather than offering to save something that will not stay saved.
  final bool? saved;

  /// The id of the user who forwarded this message on, present only on a message
  /// that reached this mailbox by being forwarded.
  ///
  /// The sender stays the original caller, so this is the only field naming the
  /// colleague who passed it along.
  final String? forwardedBy;

  /// Who left the message, when the list says.
  ///
  /// Null on a single message whose headers the backend could not read: it
  /// lists such a row without a sender rather than failing the whole list. Null
  /// on every row of an older backend, whose list did not carry senders at all.
  final String? sender;

  /// Whose mailbox the message was left in; null where [sender] would be.
  final String? receiver;

  /// Whether the message has a text, which its details carry:
  /// [UserVoicemail.transcription].
  ///
  /// Absent in every other case - not transcribed, or not yet, a PBX that does
  /// not transcribe, an older backend - and none of those is an error.
  final bool? transcriptionAvailable;

  factory UserVoicemailSummary.fromJson(Map<String, dynamic> json) => _$UserVoicemailSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$UserVoicemailSummaryToJson(this);
}
