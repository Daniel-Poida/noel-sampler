import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioChannel: FlutterMethodChannel?
  private var audioObservers: [NSObjectProtocol] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    configureAudioSession()
    observeAudioSession()
    return ok
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    audioChannel = FlutterMethodChannel(
      name: "noel/audio",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    // Playback with mixing: other apps' audio does not interrupt the sampler,
    // and the session can be re-activated whenever the app returns to front.
    try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
    try? session.setPreferredSampleRate(48_000)
    try? session.setPreferredIOBufferDuration(0.005)
  }

  private func observeAudioSession() {
    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()
    audioObservers.append(center.addObserver(
      forName: AVAudioSession.interruptionNotification, object: session, queue: .main
    ) { [weak self] note in
      self?.handleInterruption(note)
    })
    audioObservers.append(center.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.activateSessionAndResumeAudio()
    })
  }

  private func handleInterruption(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw),
          type == .ended else { return }
    let optionsRaw = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
    let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
    if options.contains(.shouldResume) {
      activateSessionAndResumeAudio()
    }
  }

  private func activateSessionAndResumeAudio() {
    let session = AVAudioSession.sharedInstance()
    DispatchQueue.global(qos: .userInitiated).async {
      try? session.setActive(true)
      DispatchQueue.main.async { [weak self] in
        self?.audioChannel?.invokeMethod("resume", arguments: nil)
      }
    }
  }
}
