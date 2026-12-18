import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:logging/logging.dart';

final _roleLogger = Logger('ProcessRole');

/// A role that at most one isolate of the process holds at a time.
///
/// The app runs several isolates in one process - the UI one, the FCM background
/// handler, the push isolate - and each builds its own dependencies. When a job must
/// run once per process rather than once per isolate, every candidate creates a
/// [ProcessRole] under the same [name] and does the job only while it holds the role.
///
/// The holder is whoever the process-wide [IsolateNameServer] records under [name] -
/// that mapping is the only truth. The name server has no compare-and-set, so a
/// candidate never trusts its own memory: one whose port is no longer recorded has
/// lost the role, whoever replaced it and however. The holder answers liveness
/// probes, so a holder that died without [release] (its engine destroyed) loses the
/// role to the next [tryAcquire].
///
/// Native only: the web name server throws.
class ProcessRole {
  ProcessRole(this.name, {Duration probeTimeout = const Duration(milliseconds: 500)}) : _probeTimeout = probeTimeout;

  /// The [IsolateNameServer] key shared by every candidate for this role.
  final String name;

  final Duration _probeTimeout;

  // The port this isolate registered last; [isHeld] says whether it is still recorded.
  ReceivePort? _port;
  Future<bool>? _pendingAcquire;

  /// Whether the name server currently records this isolate as the holder.
  bool get isHeld {
    final port = _port;
    return port != null && IsolateNameServer.lookupPortByName(name) == port.sendPort;
  }

  /// Takes the role from whoever holds it.
  void forceAcquire() {
    if (isHeld) return;
    final hadHolder = IsolateNameServer.removePortNameMapping(name);
    if (_registerOwnPort()) {
      _roleLogger.info('$name: taken over by ${Isolate.current.debugName} (had holder: $hadHolder)');
    }
  }

  /// Returns whether the role is held, claiming it first if it is free or its holder
  /// no longer answers. Concurrent calls share one probe.
  Future<bool> tryAcquire() {
    if (isHeld) return Future.value(true);
    return _pendingAcquire ??= _acquireIfFreeOrAbandoned().whenComplete(() => _pendingAcquire = null);
  }

  /// Claims the role only when nobody is recorded as its holder; never probes.
  /// Returns whether the role is held.
  bool tryAcquireFree() {
    if (isHeld) return true;
    final claimed = _registerOwnPort();
    if (claimed) _roleLogger.info('$name: claimed by ${Isolate.current.debugName} (was free)');
    return claimed;
  }

  /// Gives the role up. Leaves the mapping alone when someone else has taken it since.
  Future<void> release() async {
    await _pendingAcquire;
    if (isHeld) IsolateNameServer.removePortNameMapping(name);
    _port?.close();
    _port = null;
  }

  Future<bool> _acquireIfFreeOrAbandoned() async {
    final holder = IsolateNameServer.lookupPortByName(name);
    if (holder != null) {
      if (await _isAlive(holder)) return false;
      if (IsolateNameServer.lookupPortByName(name) != holder) return false;
      IsolateNameServer.removePortNameMapping(name);
    }
    final claimed = _registerOwnPort();
    if (claimed) {
      _roleLogger.info('$name: claimed by ${Isolate.current.debugName} (holder gone: ${holder != null})');
    }
    return claimed;
  }

  bool _registerOwnPort() {
    _port?.close();
    _port = null;
    final port = ReceivePort();
    if (!IsolateNameServer.registerPortWithName(port.sendPort, name)) {
      port.close();
      return false;
    }
    // The only message a holder gets is a liveness probe carrying the reply port.
    port.listen((reply) => (reply as SendPort).send(true));
    _port = port;
    return true;
  }

  Future<bool> _isAlive(SendPort holder) async {
    final reply = ReceivePort();
    try {
      holder.send(reply.sendPort);
      await reply.first.timeout(_probeTimeout);
      return true;
    } on TimeoutException {
      return false;
    } finally {
      reply.close();
    }
  }
}
