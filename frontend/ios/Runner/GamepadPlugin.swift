import Flutter
import UIKit
import AVFoundation

final class GamepadPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var silentPlayer: AVAudioPlayer?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = GamepadPlugin()
    let method = FlutterMethodChannel(
      name: "fc_gamepad/bridge", binaryMessenger: registrar.messenger()
    )
    let events = FlutterEventChannel(
      name: "fc_gamepad/events", binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: method)
    events.setStreamHandler(instance)

    ControllerHub.shared.onChange = { [weak instance] in
      instance?.emit()
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getStatus":
      result(ControllerHub.shared.snapshot())

    case "setMappingEnabled":
      let enabled = (call.arguments as? Bool) ?? false
      ControllerHub.shared.mappingEnabled = enabled
      if !enabled { TouchInjector.shared.releaseAll() }
      startKeepAliveIfNeeded()
      result(nil)

    case "setProfile":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "bad_args", message: "profile inválido", details: nil))
        return
      }
      let buttons = args["buttons"] as? [String: [String: Double]] ?? [:]
      let sticks = args["sticks"] as? [String: [String: Double]] ?? [:]
      ControllerHub.shared.applyProfile(buttons: buttons, sticks: sticks)
      result(nil)

    case "screenSize":
      let b = UIScreen.main.bounds
      let s = UIScreen.main.scale
      result([
        "width": b.width,
        "height": b.height,
        "scale": s,
      ])

    case "testTap":
      guard let args = call.arguments as? [String: Any],
            let x = args["x"] as? Double,
            let y = args["y"] as? Double
      else {
        result(FlutterError(code: "bad_args", message: nil, details: nil))
        return
      }
      let id = "test_tap"
      let before = TouchInjector.shared.dispatchCount
      TouchInjector.shared.touchDown(id: id, x: CGFloat(x), y: CGFloat(y))
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
        TouchInjector.shared.touchUp(id: id)
      }
      result([
        "available": TouchInjector.shared.available,
        "dispatched": TouchInjector.shared.dispatchCount > before,
        "dispatchCount": TouchInjector.shared.dispatchCount,
        "lastError": TouchInjector.shared.lastError,
        "x": x,
        "y": y,
      ])

    case "getDiagnostics":
      result(ControllerHub.shared.snapshot())

    case "releaseAll":
      TouchInjector.shared.releaseAll()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    emit()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  private func emit() {
    eventSink?(ControllerHub.shared.snapshot())
  }

  /// Mantém o processo vivo em background (áudio silencioso) — necessário para sideload.
  private func startKeepAliveIfNeeded() {
    guard ControllerHub.shared.mappingEnabled else {
      silentPlayer?.stop()
      return
    }
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
      try AVAudioSession.sharedInstance().setActive(true)
      if silentPlayer == nil {
        // 1 frame de silêncio em memória
        let url = Bundle.main.url(forResource: "silence", withExtension: "caf")
        if let url {
          silentPlayer = try AVAudioPlayer(contentsOf: url)
        } else if let data = Self.tinySilentWav() {
          silentPlayer = try AVAudioPlayer(data: data)
        }
        silentPlayer?.numberOfLoops = -1
        silentPlayer?.volume = 0.01
      }
      silentPlayer?.play()
    } catch {
      // Sem keep-alive o mapeamento pode pausar em background.
    }
  }

  private static func tinySilentWav() -> Data? {
    // WAV PCM 8-bit mono 8000Hz, ~0.1s silêncio
    var data = Data()
    func appendASCII(_ s: String) { data.append(contentsOf: s.utf8) }
    func appendU32(_ v: UInt32) {
      var le = v.littleEndian
      data.append(Data(bytes: &le, count: 4))
    }
    func appendU16(_ v: UInt16) {
      var le = v.littleEndian
      data.append(Data(bytes: &le, count: 2))
    }
    let samples: UInt32 = 800
    let dataSize = samples
    appendASCII("RIFF")
    appendU32(36 + dataSize)
    appendASCII("WAVE")
    appendASCII("fmt ")
    appendU32(16)
    appendU16(1)
    appendU16(1)
    appendU32(8000)
    appendU32(8000)
    appendU16(1)
    appendU16(8)
    appendASCII("data")
    appendU32(dataSize)
    data.append(Data(repeating: 128, count: Int(samples)))
    return data
  }
}
