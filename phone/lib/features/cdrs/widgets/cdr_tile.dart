import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/recents/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/app_localizations.g.mapper.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'call_recording_clip.dart';

class CdrTile extends StatelessWidget {
  const CdrTile({
    super.key,
    required this.cdr,
    required this.callNumbers,
    required this.timeOrDateFormat,
    this.contact,
    this.onTap,
    this.expanded = false,
    this.recordingsEnabled = false,
    this.onDialPressed,
    this.pick,
    this.onAudioCallPressed,
    this.onVideoCallPressed,
    this.onTransferPressed,
    this.onChatPressed,
    this.onSendSmsPressed,
    this.onViewContactPressed,
    this.onCallLogPressed,
    this.onCallFrom,
    this.identifier,
  });

  final CdrRecord cdr;
  final Contact? contact;
  final List<String> callNumbers;
  final TimeOrDateFormat timeOrDateFormat;
  final Function()? onTap;
  final bool expanded;

  /// Whether a recorded call shows that it was recorded, and its player when
  /// opened.
  final bool recordingsEnabled;
  final Function()? onDialPressed;

  /// What this row offers while somebody is being chosen; see [DestinationPickOffer].
  final DestinationPickOffer? pick;
  final Function()? onAudioCallPressed;
  final Function()? onVideoCallPressed;
  final Function()? onTransferPressed;
  final Function()? onChatPressed;
  final Function()? onSendSmsPressed;
  final Function()? onViewContactPressed;
  final Function()? onCallLogPressed;
  final Function(String)? onCallFrom;

  /// Stable automation id of the row (see [CallTile.identifier]).
  final String? identifier;

  String get participant => cdr.participant;
  String? get participantNumber => cdr.participantNumber;
  String get name => contact?.maybeName ?? participant;
  String get number => participantNumber ?? participant;
  bool get nameSameAsNumber => name == number;

  /// The call's recording, when it has one and this list plays them.
  String? get _recordingId => recordingsEnabled ? cdr.recordingId : null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    // Reasons suppressed from display (ITU-T Q.850):
    // - unknown: no meaningful info for the user
    // - normalCallClearing: expected happy-path ending (cause 16)
    // - validCauseCodeNotYetReceived: cause 0, written to CDR when no Reason header is present
    // - internetworkingUnspecified: cause 127, fallback for SIP responses without specific Q.850 mapping
    String? disconnectText;
    if (cdr.disconnectReasonEnum != null) {
      if (cdr.disconnectReasonEnum != CdrDisconnectReason.unknown &&
          cdr.disconnectReasonEnum != CdrDisconnectReason.normalCallClearing &&
          cdr.disconnectReasonEnum != CdrDisconnectReason.validCauseCodeNotYetReceived &&
          cdr.disconnectReasonEnum != CdrDisconnectReason.internetworkingUnspecified) {
        disconnectText = l10n.parseL10n(cdr.disconnectReasonEnum!.l10nKey) ?? cdr.disconnectReasonEnum!.rawValue;
      }
    } else if (cdr.disconnectReason.isNotEmpty) {
      disconnectText = cdr.disconnectReason;
    }

    return CallTile(
      leading: LeadingAvatar(
        username: name,
        thumbnail: contact?.thumbnail,
        thumbnailUrl: contact?.thumbnailUrl,
        badge: AvatarStatusBadge.maybe(
          registered: contact?.registered,
          presenceInfo: contact?.presenceInfo,
          dialogInfo: contact?.dialogInfo,
        ),
      ),
      name: name,
      subName: nameSameAsNumber ? null : number,
      subtitleLeading: Icon(
        cdr.direction.icon(cdr.status == CdrStatus.accepted),
        size: 14,
        color: cdr.direction == CallDirection.incoming ? Colors.blue : Colors.green,
      ),
      timeLabel: timeOrDateFormat.format(cdr.connectTime),
      durationLabel: cdr.duration.format(),
      durationLeading: _recordingId == null ? null : const _RecordedMark(),
      disconnectReason: disconnectText,
      onTap: onTap,
      expanded: expanded,
      expandedContent: _recordingId == null ? null : _player(context, _recordingId!),
      expandedContentOverhang: AudioClip.overhangOf(_avatarWidth(context)),
      onDialPressed: onDialPressed,
      pick: pick,
      callNumbers: callNumbers,
      onAudioCallPressed: onAudioCallPressed,
      onVideoCallPressed: onVideoCallPressed,
      onTransferPressed: onTransferPressed,
      onChatPressed: onChatPressed,
      onSendSmsPressed: onSendSmsPressed,
      onViewContactPressed: onViewContactPressed,
      onCallLogPressed: onCallLogPressed,
      onCallFrom: onCallFrom,
      copyNumber: participantNumber,
      copyCallId: cdr.callId,
      identifier: identifier,
    );
  }

  /// The avatar column the player's button is centred under.
  static double _avatarWidth(BuildContext context) => LeadingAvatarStyles.of(context).radius! * 2;

  Widget _player(BuildContext context, String recordingId) => CallRecordingClip(
    recordingId: recordingId,
    length: cdr.duration,
    caption: AudioClipCaption(
      title: name,
      subtitle: '${context.l10n.cdrs_Text_recording} \u00B7 ${timeOrDateFormat.format(cdr.connectTime)}',
    ),
    leadingWidth: _avatarWidth(context),
    trackGap: CallTile.textGap,
  );
}

/// That the call was recorded, beside its length.
class _RecordedMark extends StatelessWidget {
  const _RecordedMark();

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.cdrs_SemanticsLabel_recorded,
    child: Icon(Icons.radio_button_checked, size: 12, color: Theme.of(context).colorScheme.error),
  );
}
