import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/iterable.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/incoming_call_type/incoming_call_type_repository.dart';
import 'package:webtrit_phone/services/services.dart';

import '../models/models.dart';

part 'network_state.dart';

part 'network_cubit.freezed.dart';

class NetworkCubit extends Cubit<NetworkState> {
  NetworkCubit(
    this._deviceInfo,
    this._incomingCallTypeRepository,
    this._onIncomingCallTypeChanged,
    this._callkeepPermissions, {
    NetworkCrashlyticsContext crashlyticsContext = const NetworkCrashlyticsContext(),
  }) : _crashlyticsContext = crashlyticsContext,
       super(const NetworkState()) {
    _initializeActiveIncomingType();
  }

  final DeviceInfo _deviceInfo;
  final IncomingCallTypeRepository _incomingCallTypeRepository;
  final Future<void> Function(IncomingCallType) _onIncomingCallTypeChanged;
  final WebtritCallkeepPermissions _callkeepPermissions;
  final NetworkCrashlyticsContext _crashlyticsContext;

  void _initializeActiveIncomingType() {
    final currentType = _incomingCallTypeRepository.getIncomingCallType();
    final models = _buildIncomingCallTypeModels(currentType);
    final incomingCallTypesRemainder = _buildIncomingCallTypesRemainder();
    emit(state.copyWith(incomingCallTypeModels: models, incomingCallTypesRemainder: incomingCallTypesRemainder));
  }

  List<IncomingCallTypeModel> _buildIncomingCallTypeModels(IncomingCallType currentType) {
    return IncomingCallType.values.map((type) => IncomingCallTypeModel(type, type == currentType)).toList();
  }

  // The socket type relies on a foreground service holding a persistent
  // WebSocket, which the OS only lets us run reliably under the Android 14+
  // foreground-service type rules - so the option simply is not offered below
  // that. Everywhere else the list is empty and the app stays on the default
  // push-notification type.
  List<IncomingCallType> _buildIncomingCallTypesRemainder() {
    return _isAndroid14OrAbove() ? [IncomingCallType.socket] : <IncomingCallType>[];
  }

  bool _isAndroid14OrAbove() {
    return (_deviceInfo.sdkVersion ?? 0) >= 34;
  }

  Future<void> selectIncomingCallType(IncomingCallTypeModel selectedTypeModel) async {
    await _incomingCallTypeRepository.setIncomingCallType(selectedTypeModel.incomingCallType);
    try {
      await _onIncomingCallTypeChanged(selectedTypeModel.incomingCallType);
    } finally {
      // The repository already holds the new type: re-emit the state (and so
      // sync the Crashlytics key) even when the change callback throws.
      if (isClosed) {
        // Applying the change takes a while and the screen may be left
        // meanwhile. There is no state to re-emit then, but the key still has
        // to follow the type: nothing else writes it until the next start.
        _crashlyticsContext.logIncomingCallType(_incomingCallTypeRepository.getIncomingCallType());
      } else {
        _initializeActiveIncomingType();
      }
    }
  }

  /// Single sync point for the incomingCallType Crashlytics key, driven off
  /// the state so any change path is covered; the startup seed lives in the
  /// App widget.
  @override
  void onChange(Change<NetworkState> change) {
    super.onChange(change);
    if (change.currentState.incomingCallType != change.nextState.incomingCallType) {
      _crashlyticsContext.logIncomingCallType(change.nextState.incomingCallType);
    }
  }

  Future<bool> isSocketMissingBatteryExemption() async {
    if (!Platform.isAndroid) return false;
    if (state.incomingCallType != IncomingCallType.socket) return false;
    try {
      final mode = await _callkeepPermissions.getBatteryMode();
      if (state.incomingCallType != IncomingCallType.socket) return false;
      return mode != CallkeepAndroidBatteryMode.unrestricted;
    } catch (_) {
      return false;
    }
  }

  Future<void> openBatterySettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _callkeepPermissions.openSettings();
    } catch (_) {}
  }
}
