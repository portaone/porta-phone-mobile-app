// The state of PushDeliveryCubit: what the push delivery check is doing and what
// it concluded for the network the device is on.
//
// Read by the session status and the Network settings (through `warns`) and
// by the Diagnostic screen (steps, verdict, running). Built only by the cubit, one emit per step of a
// run and one per change of network, mode or dismissal.
//
// What lives elsewhere: the order and rules of the check - the cubit; what is
// remembered per network between launches - PushDeliveryRecord.
part of 'push_delivery_cubit.dart';

class PushDeliveryState extends Equatable {
  const PushDeliveryState({
    this.supported = false,
    this.pushMode = true,
    this.running = false,
    this.steps = const {},
    this.verdict = PushDeliveryVerdict.unknown,
    this.checkedAt,
    this.dismissed = false,
    this.offline = false,
  });

  /// False where the diagnosis makes no sense (not Android): the UI hides it
  /// and nothing ever runs.
  final bool supported;

  /// Whether incoming calls are delivered by push. Under the persistent
  /// connection a failed delivery harms nobody, so it never warns.
  final bool pushMode;

  final bool running;

  /// The steps of the current or last run. A step missing here was not part
  /// of that run (read as [PushDeliveryStepStatus.pending]).
  final Map<PushDeliveryStep, PushDeliveryStepStatus> steps;

  /// The conclusion for the network the device is on now.
  final PushDeliveryVerdict verdict;
  final DateTime? checkedAt;

  /// The user closed the warning for this network; it stays quiet until the
  /// dismissal expires or a check passes.
  final bool dismissed;

  /// A check by hand was asked while our server does not answer: no network, or none that reaches
  /// it. Nothing can be said about pushes then, and nothing was recorded; it clears once the
  /// server answers again.
  final bool offline;

  PushDeliveryStepStatus statusOf(PushDeliveryStep step) => steps[step] ?? PushDeliveryStepStatus.pending;

  /// Whether the session status should carry the side issue.
  bool get warns => supported && pushMode && !dismissed && !offline && verdict == PushDeliveryVerdict.notDelivered;

  PushDeliveryState copyWith({
    bool? supported,
    bool? pushMode,
    bool? running,
    Map<PushDeliveryStep, PushDeliveryStepStatus>? steps,
    PushDeliveryVerdict? verdict,
    DateTime? Function()? checkedAt,
    bool? dismissed,
    bool? offline,
  }) {
    return PushDeliveryState(
      supported: supported ?? this.supported,
      pushMode: pushMode ?? this.pushMode,
      running: running ?? this.running,
      steps: steps ?? this.steps,
      verdict: verdict ?? this.verdict,
      checkedAt: checkedAt != null ? checkedAt() : this.checkedAt,
      dismissed: dismissed ?? this.dismissed,
      offline: offline ?? this.offline,
    );
  }

  @override
  List<Object?> get props => [supported, pushMode, running, steps, verdict, checkedAt, dismissed, offline];
}
