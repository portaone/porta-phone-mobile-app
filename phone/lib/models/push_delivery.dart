/// One check of the push delivery diagnosis, in the order they run.
///
/// The first three are local and need nothing from the backend; [testPush] is
/// the end-to-end proof and exists only where the backend can send a push on
/// request.
enum PushDeliveryStep { pushService, pushToken, deliveryChannel, testPush }

enum PushDeliveryStepStatus {
  /// Not reached yet in this run.
  pending,
  running,
  passed,
  failed,

  /// Could not be run here (e.g. the backend has no test push); says nothing
  /// about delivery either way.
  skipped,
}

/// What the last finished check concluded for the current network.
enum PushDeliveryVerdict { unknown, delivered, notDelivered }

/// What is kept about one network between app launches: the last verdict there
/// and whether the user closed the warning about it.
///
/// The check answers for a network, not for the phone - a block of the push
/// channel belongs to an operator or a Wi-Fi - so each network has its own.
class PushDeliveryRecord {
  const PushDeliveryRecord({this.verdict = PushDeliveryVerdict.unknown, this.checkedAt, this.dismissedUntil});

  final PushDeliveryVerdict verdict;
  final DateTime? checkedAt;

  /// Until when the warning stays closed on this network; null when it was
  /// never closed or a passed check cleared it.
  final DateTime? dismissedUntil;

  PushDeliveryRecord copyWith({
    PushDeliveryVerdict? verdict,
    DateTime? Function()? checkedAt,
    DateTime? Function()? dismissedUntil,
  }) {
    return PushDeliveryRecord(
      verdict: verdict ?? this.verdict,
      checkedAt: checkedAt != null ? checkedAt() : this.checkedAt,
      dismissedUntil: dismissedUntil != null ? dismissedUntil() : this.dismissedUntil,
    );
  }

  Map<String, Object?> toJson() => {
    'verdict': verdict.name,
    'checkedAt': checkedAt?.toIso8601String(),
    'dismissedUntil': dismissedUntil?.toIso8601String(),
  };

  /// Reads what [toJson] wrote; anything it cannot read becomes the empty
  /// record, which only costs one more check.
  factory PushDeliveryRecord.fromJson(Map<String, Object?> json) {
    DateTime? time(Object? value) => value is String ? DateTime.tryParse(value) : null;

    return PushDeliveryRecord(
      verdict: PushDeliveryVerdict.values.asNameMap()[json['verdict']] ?? PushDeliveryVerdict.unknown,
      checkedAt: time(json['checkedAt']),
      dismissedUntil: time(json['dismissedUntil']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PushDeliveryRecord &&
          verdict == other.verdict &&
          checkedAt == other.checkedAt &&
          dismissedUntil == other.dismissedUntil;

  @override
  int get hashCode => Object.hash(verdict, checkedAt, dismissedUntil);

  @override
  String toString() => 'PushDeliveryRecord($verdict, checkedAt: $checkedAt, dismissedUntil: $dismissedUntil)';
}
