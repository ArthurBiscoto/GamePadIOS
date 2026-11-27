import Foundation
import GameController
import UIKit

struct StickState {
  var x: Float = 0
  var y: Float = 0
}

final class ControllerHub {
  static let shared = ControllerHub()

  private(set) var connected = false
  private(set) var controllerName = ""
  private(set) var buttons: [String: Bool] = [:]
  private(set) var leftStick = StickState()
  private(set) var rightStick = StickState()

  var onChange: (() -> Void)?
  var mappingEnabled = false
  /// Perfil: botões -> ponto absoluto; sticks -> centro + raio
  var buttonPoints: [String: CGPoint] = [:]
  var stickZones: [String: (center: CGPoint, radius: CGFloat)] = [:]

  private var holdIds: Set<String> = []
  private let deadzone: Float = 0.12
  private var pollTimer: CADisplayLink?

  private init() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(controllersChanged),
      name: .GCControllerDidConnect, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(controllersChanged),
      name: .GCControllerDidDisconnect, object: nil
    )
    GCController.startWirelessControllerDiscovery {}
    attach(GCController.controllers().first)
    startPolling()
  }

  @objc private func controllersChanged() {
    attach(GCController.controllers().first)
  }

  private func attach(_ controller: GCController?) {
    guard let controller else {
      connected = false
      controllerName = ""
      resetInputs()
      onChange?()
      return
    }
    connected = true
    controllerName = controller.vendorName ?? "Controle"
    bind(controller)
    onChange?()
  }

  private func resetInputs() {
    buttons = [:]
    leftStick = StickState()
    rightStick = StickState()
    TouchInjector.shared.releaseAll()
    holdIds.removeAll()
  }

  private func bind(_ controller: GCController) {
    guard let pad = controller.extendedGamepad else { return }

    let map: [(GCControllerButtonInput?, String)] = [
      (pad.buttonA, "a"),
      (pad.buttonB, "b"),
      (pad.buttonX, "x"),
      (pad.buttonY, "y"),
      (pad.leftShoulder, "l1"),
      (pad.rightShoulder, "r1"),
      (pad.buttonMenu, "options"),
      (pad.dpad.up, "dpad_up"),
      (pad.dpad.down, "dpad_down"),
      (pad.dpad.left, "dpad_left"),
      (pad.dpad.right, "dpad_right"),
    ]

    for (input, key) in map {
      input?.pressedChangedHandler = { [weak self] _, _, pressed in
        self?.setButton(key, pressed: pressed)
      }
    }

    pad.leftTrigger.valueChangedHandler = { [weak self] _, value, _ in
      self?.setButton("l2", pressed: value > 0.25)
    }
    pad.rightTrigger.valueChangedHandler = { [weak self] _, value, _ in
      self?.setButton("r2", pressed: value > 0.25)
    }

    if #available(iOS 14.0, *) {
      pad.buttonOptions?.pressedChangedHandler = { [weak self] _, _, pressed in
        self?.setButton("share", pressed: pressed)
      }
    }

    pad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
      self?.leftStick = StickState(x: x, y: y)
      self?.applyStick(id: "left_stick", stick: self?.leftStick ?? StickState())
      self?.onChange?()
    }
    pad.rightThumbstick.valueChangedHandler = { [weak self] _, x, y in
      self?.rightStick = StickState(x: x, y: y)
      self?.applyStick(id: "right_stick", stick: self?.rightStick ?? StickState())
      self?.onChange?()
    }

    if #available(iOS 14.0, *) {
      pad.buttonHome?.pressedChangedHandler = { [weak self] _, _, pressed in
        self?.setButton("ps", pressed: pressed)
      }
      pad.leftThumbstickButton?.pressedChangedHandler = { [weak self] _, _, pressed in
        self?.setButton("l3", pressed: pressed)
      }
      pad.rightThumbstickButton?.pressedChangedHandler = { [weak self] _, _, pressed in
        self?.setButton("r3", pressed: pressed)
      }
    }
  }

  private func setButton(_ key: String, pressed: Bool) {
    let was = buttons[key] ?? false
    buttons[key] = pressed
    if was != pressed {
      applyButton(key, pressed: pressed)
      onChange?()
    }
  }

  private func applyButton(_ key: String, pressed: Bool) {
    guard mappingEnabled, let point = buttonPoints[key] else { return }
    let id = "btn_\(key)"
    if pressed {
      TouchInjector.shared.touchDown(id: id, x: point.x, y: point.y)
      holdIds.insert(id)
    } else {
      TouchInjector.shared.touchUp(id: id)
      holdIds.remove(id)
    }
  }

  private func applyStick(id: String, stick: StickState) {
    guard mappingEnabled, let zone = stickZones[id] else { return }
    let mag = hypot(stick.x, stick.y)
    let touchId = "stick_\(id)"
    if mag < deadzone {
      if holdIds.contains(touchId) {
        TouchInjector.shared.touchUp(id: touchId)
        holdIds.remove(touchId)
      }
      return
    }
    let nx = CGFloat(max(-1, min(1, stick.x)))
    let ny = CGFloat(max(-1, min(1, -stick.y))) // Y do controle: cima = +1
    let x = zone.center.x + nx * zone.radius
    let y = zone.center.y + ny * zone.radius
    if holdIds.contains(touchId) {
      TouchInjector.shared.touchMove(id: touchId, x: x, y: y)
    } else {
      TouchInjector.shared.touchDown(id: touchId, x: x, y: y)
      holdIds.insert(touchId)
    }
  }

  private func startPolling() {
    // Reaplica sticks a ~60 Hz caso o jogo consuma toques esporádicos.
    pollTimer?.invalidate()
    let link = CADisplayLink(target: self, selector: #selector(tick))
    link.add(to: .main, forMode: .common)
    pollTimer = link
  }

  @objc private func tick() {
    guard mappingEnabled else { return }
    applyStick(id: "left_stick", stick: leftStick)
    applyStick(id: "right_stick", stick: rightStick)
  }

  func snapshot() -> [String: Any] {
    var out: [String: Any] = [
      "connected": connected,
      "name": controllerName,
      "injectorAvailable": TouchInjector.shared.available,
      "mappingEnabled": mappingEnabled,
      "buttons": buttons,
      "leftStick": ["x": leftStick.x, "y": leftStick.y],
      "rightStick": ["x": rightStick.x, "y": rightStick.y],
      "mappedButtons": buttonPoints.count,
      "mappedSticks": stickZones.count,
    ]
    out["injector"] = TouchInjector.shared.diagnostics()
    return out
  }

  func applyProfile(buttons: [String: [String: Double]], sticks: [String: [String: Double]]) {
    var bp: [String: CGPoint] = [:]
    for (k, v) in buttons {
      if let x = v["x"], let y = v["y"] {
        bp[k] = CGPoint(x: x, y: y)
      }
    }
    var sz: [String: (CGPoint, CGFloat)] = [:]
    for (k, v) in sticks {
      if let x = v["x"], let y = v["y"], let r = v["radius"] {
        sz[k] = (CGPoint(x: x, y: y), CGFloat(r))
      }
    }
    buttonPoints = bp
    stickZones = sz
  }
}
