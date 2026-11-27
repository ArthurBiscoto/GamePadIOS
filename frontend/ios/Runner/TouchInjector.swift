import UIKit
import Darwin

/// Injeta toques sintetizados via IOHIDEvent (API privada, sideload).
final class TouchInjector {
  static let shared = TouchInjector()

  private var client: UnsafeMutableRawPointer?
  private var nextFinger: UInt32 = 1
  private var fingers: [String: (index: UInt32, x: CGFloat, y: CGFloat)] = [:]
  private let lock = NSLock()
  private(set) var available = false

  private var dispatchEvent: ((UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void)?
  private var createFinger: (
    (CFAllocator?, UInt64, UInt32, UInt32, UInt64, UInt32, UInt32, UInt32,
     CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, Int32, Int32, Int32) -> UnsafeMutableRawPointer?
  )?
  private var createParent: (
    (CFAllocator?, UInt64, UInt32, UInt32, UInt64) -> UnsafeMutableRawPointer?
  )?
  private var setFloat: ((UnsafeMutableRawPointer?, UInt32, CGFloat) -> Void)?
  private var setInteger: ((UnsafeMutableRawPointer?, UInt32, Int) -> Void)?
  private var appendEvent: ((UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void)?

  private init() { bootstrap() }

  private func bootstrap() {
    guard let handle = dlopen(
      "/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW
    ) else { return }

    typealias ClientCreate = @convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?
    typealias Dispatch = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void
    typealias CreateFinger = @convention(c) (
      CFAllocator?, UInt64, UInt32, UInt32, UInt64, UInt32, UInt32, UInt32,
      CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, Int32, Int32, Int32
    ) -> UnsafeMutableRawPointer?
    typealias CreateParent = @convention(c) (
      CFAllocator?, UInt64, UInt32, UInt32, UInt64
    ) -> UnsafeMutableRawPointer?
    typealias SetFloat = @convention(c) (UnsafeMutableRawPointer?, UInt32, CGFloat) -> Void
    typealias SetInt = @convention(c) (UnsafeMutableRawPointer?, UInt32, Int) -> Void
    typealias Append = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void

    guard
      let s0 = dlsym(handle, "IOHIDEventSystemClientCreate"),
      let s1 = dlsym(handle, "IOHIDEventSystemClientDispatchEvent"),
      let s2 = dlsym(handle, "IOHIDEventCreateDigitizerFingerEvent"),
      let s3 = dlsym(handle, "IOHIDEventCreateDigitizerEvent"),
      let s4 = dlsym(handle, "IOHIDEventSetFloatValue"),
      let s5 = dlsym(handle, "IOHIDEventSetIntegerValue"),
      let s6 = dlsym(handle, "IOHIDEventAppendEvent")
    else { return }

    let createClient = unsafeBitCast(s0, to: ClientCreate.self)
    dispatchEvent = unsafeBitCast(s1, to: Dispatch.self)
    createFinger = unsafeBitCast(s2, to: CreateFinger.self)
    createParent = unsafeBitCast(s3, to: CreateParent.self)
    setFloat = unsafeBitCast(s4, to: SetFloat.self)
    setInteger = unsafeBitCast(s5, to: SetInt.self)
    appendEvent = unsafeBitCast(s6, to: Append.self)

    client = createClient(kCFAllocatorDefault)
    available = client != nil
  }

  func touchDown(id: String, x: CGFloat, y: CGFloat) {
    lock.lock(); defer { lock.unlock() }
    if fingers[id] == nil {
      fingers[id] = (nextFinger, x, y)
      nextFinger = nextFinger >= 10 ? 1 : nextFinger + 1
    } else {
      fingers[id]?.x = x
      fingers[id]?.y = y
    }
    guard let f = fingers[id] else { return }
    send(finger: f.index, x: x, y: y, touching: true, range: true)
  }

  func touchMove(id: String, x: CGFloat, y: CGFloat) {
    lock.lock(); defer { lock.unlock() }
    guard var f = fingers[id] else { return }
    f.x = x; f.y = y
    fingers[id] = f
    send(finger: f.index, x: x, y: y, touching: true, range: true)
  }

  func touchUp(id: String) {
    lock.lock(); defer { lock.unlock() }
    guard let f = fingers.removeValue(forKey: id) else { return }
    send(finger: f.index, x: f.x, y: f.y, touching: false, range: false)
  }

  func releaseAll() {
    lock.lock()
    let ids = Array(fingers.keys)
    lock.unlock()
    ids.forEach { touchUp(id: $0) }
  }

  private func send(finger: UInt32, x: CGFloat, y: CGFloat, touching: Bool, range: Bool) {
    guard available,
          let client,
          let createFinger,
          let createParent,
          let setFloat,
          let setInteger,
          let appendEvent,
          let dispatchEvent
    else { return }

    let bounds = UIScreen.main.bounds
    let nx = max(0, min(1, x / max(bounds.width, 1)))
    let ny = max(0, min(1, y / max(bounds.height, 1)))
    let now = mach_absolute_time()
    let eventMask: UInt32 = touching ? 0x00000003 : 0
    let transducer: UInt32 = 3 // finger

    guard let child = createFinger(
      kCFAllocatorDefault, now, transducer, finger, 1,
      eventMask, 0, 0, nx, ny, 0, 0, 0,
      touching ? 1 : 0, range ? 1 : 0, 0
    ) else { return }

    // Digitizer X/Y fields
    setFloat(child, 0xb0016, nx)
    setFloat(child, 0xb0017, ny)
    setInteger(child, 0xb0007, touching ? 1 : 0)
    setInteger(child, 0xb0013, range ? 1 : 0)

    guard let parent = createParent(kCFAllocatorDefault, now, transducer, 1, 1) else { return }
    setInteger(parent, 0xb0001, 1)
    appendEvent(parent, child)
    dispatchEvent(client, parent)
  }
}
