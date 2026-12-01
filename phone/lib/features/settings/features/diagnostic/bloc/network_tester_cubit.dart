import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/features/call/utils/peer_connection_factory.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

part 'network_tester_state.dart';

class NetworkTesterCubit extends Cubit<NetworkTesterState> {
  NetworkTesterCubit({
    required this.iceChecker,
    IceServersResolver? iceServersResolver,
    TurnCertificateVerificationResolver? certificateVerificationResolver,
    Connectivity? connectivity,
  }) : _iceServersResolver = iceServersResolver,
       _certificateVerificationResolver = certificateVerificationResolver,
       _connectivity = connectivity ?? Connectivity(),
       super(const NetworkTesterState()) {
    _connectivity.checkConnectivity().then(_onConnectivityChanged);
    _connectivitySub = _connectivity.onConnectivityChanged.listen(_onConnectivityChanged);
  }

  /// Resolves the deployment's own ICE servers, so the gathered candidates
  /// reflect the servers a real call would use. `null` falls back to the public
  /// STUN server.
  final IceServersResolver? _iceServersResolver;

  /// The certificate policy the next call would use. Null falls back to
  /// [TurnCertificateVerification.verify], which is what an unconfigured
  /// deployment does anyway.
  final TurnCertificateVerificationResolver? _certificateVerificationResolver;

  final IceChecker iceChecker;
  final Connectivity _connectivity;
  late final StreamSubscription<List<ConnectivityResult>> _connectivitySub;
  StreamSubscription<CandidateInfo>? _gatherSub;

  /// Set at the top of [close], which awaits before `super.close()`: until
  /// then `isClosed` is still false, and a refresh that got past an await
  /// would start a gathering nobody cancels.
  bool _closing = false;

  bool get _gone => _closing || isClosed;

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    // The first answer is asked for in the constructor and may arrive after
    // the screen is left.
    if (_gone) return;
    emit(state.copyWith(networks: results));
    refresh();
  }

  Future<void> refresh() async {
    if (_gone) return;

    await _gatherSub?.cancel();
    if (_gone) return;
    _gatherSub = null;
    emit(state.copyWith(candidates: const [], gatheringStatus: IceGatheringStatus.gathering));

    final connectedToAnyNetwork = state.networks.any((net) => net != ConnectivityResult.none);
    if (!connectedToAnyNetwork) {
      emit(state.copyWith(gatheringStatus: IceGatheringStatus.complete));
      return;
    }

    final iceServers = await _resolveIceServers();
    if (_gone) return;

    _gatherSub = iceChecker
        .gatherCandidates(
          iceServers: iceServers,
          verification: _certificateVerificationResolver?.call() ?? TurnCertificateVerification.verify,
        )
        .listen(
          (candidate) => emit(state.copyWith(candidates: [...state.candidates, candidate])),
          onDone: () => emit(state.copyWith(gatheringStatus: IceGatheringStatus.complete)),
          onError: (Object e) => emit(state.copyWith(gatheringStatus: IceGatheringStatus.complete)),
        );
  }

  Future<IceServersConfig> _resolveIceServers() async {
    final resolver = _iceServersResolver;
    if (resolver == null) return IceServersConfig.fallback();

    // The repository already answers a fallback rather than an empty list; this
    // keeps the guarantee at this boundary too, for a resolver that does not.
    final config = await resolver();
    return config.servers.isEmpty ? IceServersConfig.fallback() : config;
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _connectivitySub.cancel();
    await _gatherSub?.cancel();
    return super.close();
  }
}
