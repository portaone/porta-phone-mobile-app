import flutter_webrtc
import webtrit_callkeep_ios

/// callkeep decides when call audio may run; WebRTC's audio engine follows.
///
/// The two plugins know nothing of each other: callkeep asks a `WTPAudioEngineGate`, and this
/// application answers it with WebRTC's engine.
final class WebRTCAudioEngineGate: NSObject, WTPAudioEngineGate {
  /// Shuts the engine and hands the gate to callkeep, which keeps it for the life of the
  /// process. Called once, before the plugins come up: no call audio runs before CallKit
  /// activates a session for a live call.
  static func install() {
    FlutterWebRTCPlugin.setEngineAvailable(false)
    WebtritCallkeepPlugin.setAudioEngineGate(WebRTCAudioEngineGate())
  }

  func callkeepSetAudioEngineAvailable(_ available: Bool) {
    FlutterWebRTCPlugin.setEngineAvailable(available)
  }
}
