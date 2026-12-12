import UIKit
import Flutter
import flutter_local_notifications
import flutter_webrtc
import webtrit_callkeep_ios

/// callkeep decides when call audio may run; WebRTC's audio engine follows.
final class WebRTCAudioEngineGate: NSObject, WTPAudioEngineGate {
  func callkeepSetAudioEngineAvailable(_ available: Bool, reason: String) {
    FlutterWebRTCPlugin.setEngineAvailable(available)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var screenBroadcast: ScreenBroadcastChannel?
  private let audioEngineGate = WebRTCAudioEngineGate()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // No call audio before CallKit activates a session for a live call.
    FlutterWebRTCPlugin.setEngineAvailable(false)
    WebtritCallkeepPlugin.setAudioEngineGate(audioEngineGate)

    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { (registry) in
      GeneratedPluginRegistrant.register(with: registry)
    }

    if #available(iOS 10.0, *) {
      UNUserNotificationCenter
        .current().delegate = self as UNUserNotificationCenterDelegate
    }

    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    screenBroadcast = ScreenBroadcastChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }
}
