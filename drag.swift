import AppKit
import IOKit

// Hold a mouse button and drag: left/right -> windows, up/down -> desktops, and the same in the Overview.
// Content follows the hand, a flick goes one further.
// Defi starts it (spawn-sh) at the first press. It then stays until Defi quits and hears the button itself,
// because an open Overview starts no scripts. Later starts see the first one and leave.
// The mouse plays the trackpad: it sends Defi the same finger touches as a real swipe (private macOS calls).
// If a macOS update breaks them, or Defi swipes with another modifier, each drag makes plain jumps instead.
// Usage: drag <button> [speed]    G305: 5 = front side button, 3 = back one
// Rebuild: swiftc -O ~/.config/defi/drag.swift -o ~/.config/defi/drag
let args = CommandLine.arguments
let button = CGMouseButton(rawValue: args.count > 1 ? UInt32(args[1]) ?? 5 : 5)!
let speed = args.count > 2 ? Double(args[2]) ?? 1.5 : 1.5   // 1 = windows move exactly as far as the mouse

let lock = open(NSTemporaryDirectory() + "defi-drag-\(button.rawValue).lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
if flock(lock, LOCK_EX | LOCK_NB) != 0 { exit(0) }

func config() -> [Substring] {
    ((try? String(contentsOfFile: NSHomeDirectory() + "/.config/defi/config.toml", encoding: .utf8)) ?? "").split(separator: "\n")
}
func setting(_ key: String) -> String? {
    return config().first { $0.hasPrefix(key + " ") || $0.hasPrefix(key + "=") }?
        .split(separator: "=", maxSplits: 1).last?.trimmingCharacters(in: CharacterSet(charactersIn: " \""))
}
// Read again at each press, so changes in Defi's settings count at once.
var fingers = 2, modifier: String?, start = CGPoint.zero
var flags: CGEventFlags { modifier == "none" ? [] : [.maskControl, .maskAlternate] }
func held() -> Bool { CGEventSource.buttonState(.hidSystemState, button: button) }

func defi(_ command: String...) {
    let p = Process()
    p.executableURL = URL(filePath: "/usr/bin/env")
    p.arguments = ["defi"] + command
    p.standardOutput = FileHandle.nullDevice
    try? p.run()
}

/// Trackpad touches from the mouse, for Defi's three- and four-finger swipes.
struct Fingers {
    typealias Hand = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32, UInt32, UInt32,
        Double, Double, Double, Double, Double, UInt8, UInt8, UInt32) -> Unmanaged<CFTypeRef>?
    typealias Finger = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32,
        Double, Double, Double, Double, Double, UInt8, UInt8, UInt32) -> Unmanaged<CFTypeRef>?
    typealias Vendor = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32, UInt32,
        UnsafeRawPointer, CFIndex, UInt32) -> Unmanaged<CFTypeRef>?
    let hand: Hand, finger: Finger, vendor: Vendor
    let append: @convention(c) (CFTypeRef, CFTypeRef, UInt32) -> Void
    let setInteger: @convention(c) (CFTypeRef, UInt32, CFIndex) -> Void
    let attach: @convention(c) (CGEvent, CFTypeRef) -> Void
    var registryID: UInt64 = 0, deviceID: UInt64 = 0

    init?() {
        let kit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
        let touch = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
        guard let hand = dlsym(kit, "IOHIDEventCreateDigitizerEvent"),
              let finger = dlsym(kit, "IOHIDEventCreateDigitizerFingerEvent"),
              let vendor = dlsym(kit, "IOHIDEventCreateVendorDefinedEvent"),
              let append = dlsym(kit, "IOHIDEventAppendEvent"),
              let setInteger = dlsym(kit, "IOHIDEventSetIntegerValue"),
              let attach = dlsym(sky, "SLEventSetIOHIDEvent"),
              let device = dlsym(touch, "_mthid_getDeviceIDForRegistryEntryID") else { return nil }
        self.hand = unsafeBitCast(hand, to: Hand.self)
        self.finger = unsafeBitCast(finger, to: Finger.self)
        self.vendor = unsafeBitCast(vendor, to: Vendor.self)
        self.append = unsafeBitCast(append, to: (@convention(c) (CFTypeRef, CFTypeRef, UInt32) -> Void).self)
        self.setInteger = unsafeBitCast(setInteger, to: (@convention(c) (CFTypeRef, UInt32, CFIndex) -> Void).self)
        self.attach = unsafeBitCast(attach, to: (@convention(c) (CGEvent, CFTypeRef) -> Void).self)
        // macOS accepts touches only in the name of a trackpad that is really there.
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        IORegistryEntryGetRegistryEntryID(service, &registryID)
        deviceID = unsafeBitCast(device, to: (@convention(c) (UInt64) -> UInt64).self)(registryID)
        guard deviceID != 0 else { return nil }
    }

    /// x and y are shares of the trackpad's size, y going down.
    func event(x: Double, y: Double, down: Bool, count: Int? = nil) -> CGEvent? {
        let now = mach_absolute_time(), on: UInt8 = down ? 1 : 0
        guard let event = CGEvent(source: nil),
              let hand = hand(nil, now, 3, 0, 0, 7, 0, x, y, 0, 0, 0, on, on, 0)?.takeRetainedValue() else { return nil }
        setInteger(hand, 0xB0016, 1)   // a collection of fingers
        for i in 0..<(count ?? fingers) {
            guard let one = finger(nil, now, UInt32(i + 1), UInt32(i + 2), 7,
                                   x + 0.02 * Double(i), y, 0, 0.5, 0, on, on, 0)?.takeRetainedValue() else { return nil }
            append(hand, one, 0)
        }
        var id = deviceID
        guard let note = vendor(nil, now, 0xFF00, 0x1777, 1, &id, 8, 0)?.takeRetainedValue() else { return nil }
        append(hand, note, 0)
        event.type = CGEventType(rawValue: 29)!   // gesture
        attach(event, hand)
        event.setIntegerValueField(CGEventField(rawValue: 87)!, value: Int64(registryID))
        event.location = start   // the strip that was under the pointer moves, wherever the pointer goes
        event.flags = flags
        return event
    }

    /// Whether macOS reads our touches as a trackpad's.
    var work: Bool {
        guard let event = event(x: 0.5, y: 0.5, down: true), let seen = NSEvent(cgEvent: event) else { return false }
        let touches = seen.touches(matching: .touching, in: nil)
        return touches.count == fingers && touches.allSatisfy { $0.type == .indirect }
    }
}

/// A two-finger scroll, for Defi's "Fingers: Two": phase 1 began, 2 moved, 4 ended.
func scroll(_ phase: Int64, _ dx: Double = 0, _ dy: Double = 0) {
    guard let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                          wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0) else { return }
    e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    e.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    e.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: dy)
    e.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: dx)
    e.location = start
    e.flags = flags
    e.post(tap: .cghidEventTap)
}

// The mouse's own movement, not the pointer's place: a drag goes on at the edge of the screen.
var moved = CGVector.zero, pressed = false, released = false
func listen(_ types: [CGEventType], _ callback: @escaping CGEventTapCallBack) -> CFMachPort? {
    guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly,
        eventsOfInterest: types.reduce(0) { $0 | 1 << $1.rawValue }, callback: callback, userInfo: nil) else { return nil }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    return tap
}
var presses: CFMachPort?
presses = listen([.otherMouseDown, .otherMouseUp]) { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let presses { CGEvent.tapEnable(tap: presses, enable: true) }
    } else if event.getIntegerValueField(.mouseEventButtonNumber) != Int64(button.rawValue) {
    } else if type == .otherMouseUp { released = true
    } else if event.flags.isDisjoint(with: [.maskControl, .maskAlternate, .maskCommand, .maskShift]) { pressed = true }
    return Unmanaged.passUnretained(event)
}
// On only during a drag: a mouse moves up to a thousand times a second.
let moves = listen([.mouseMoved, .leftMouseDragged, .otherMouseDragged]) { _, type, event, _ in
    if type != .tapDisabledByTimeout, type != .tapDisabledByUserInput {
        moved.dx += event.getDoubleValueField(.mouseEventDeltaX)
        moved.dy += event.getDoubleValueField(.mouseEventDeltaY)
    }
    return Unmanaged.passUnretained(event)
}
guard let presses, let moves else { print("no permission to read the mouse"); exit(1) }
CGEvent.tapEnable(tap: moves, enable: false)

/// Calls `step` with each movement until the button is released.
/// The direction is picked once. Only a clearly vertical drag changes the desktop: a slanted one used to
/// throw all windows up or down by accident.
func follow(_ step: (CGVector) -> Void) {
    let began = Date(), deadline = began + 20
    var steps = 0, travel = CGVector.zero, vertical: Bool?
    (moved, released) = (.zero, false)
    CGEvent.tapEnable(tap: moves, enable: true)
    // Either sign of the release is enough: one of them can get lost.
    while held(), !released, Date() < deadline {
        CFRunLoopRunInMode(.defaultMode, 0.004, false)
        guard moved != .zero else { continue }
        var delta = moved
        (moved, steps) = (.zero, steps + 1)
        travel.dx += delta.dx
        travel.dy += delta.dy
        if vertical == nil {
            if abs(travel.dy) >= 40, abs(travel.dy) >= 2 * abs(travel.dx) { vertical = true }
            else if abs(travel.dx) >= 25, abs(travel.dy) < 2 * abs(travel.dx) { vertical = false }
            else { continue }
            delta = travel
        }
        step(vertical! ? CGVector(dx: 0, dy: delta.dy) : CGVector(dx: delta.dx, dy: 0))
    }
    CGEvent.tapEnable(tap: moves, enable: false)
    note("drag \(String(format: "%.2f", -began.timeIntervalSinceNow)) s, \(steps) steps, moved \(Int(travel.dx)) \(Int(travel.dy)) \(vertical.map { $0 ? "desktops" : "windows" } ?? "nothing"), release event \(released), button still down \(held())")
}

/// The last drags, in case one gets stuck: $TMPDIR/defi-drag.log
func note(_ text: String) {
    let path = NSTemporaryDirectory() + "defi-drag.log"
    let old = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n").suffix(200)
    let uptime = String(format: "%.3f", Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9)
    try? (old + ["\(uptime) \(text)"]).joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
}

let trackpad = Fingers()

func drag() {
    fingers = Int(setting("scroll_gesture_fingers") ?? "2") ?? 2
    modifier = setting("scroll_gesture_modifier")
    start = CGEvent(source: nil)?.location ?? .zero
    var display = CGMainDisplayID(), count: UInt32 = 0
    CGGetDisplaysWithPoint(start, 1, &display, &count)
    // Defi moves the strip one screen width per 1,500 scroll points, on both axes alike.
    let points = 1_500 / CGDisplayBounds(display).width * speed

    if modifier == nil || modifier == "none", fingers >= 3, let trackpad, trackpad.work {
        // Defi counts 3,000 points per trackpad width, and turns the direction around without natural scrolling.
        let natural = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
        let share = points / 3_000 * (natural ? 1 : -1), aspect = 215.0 / 351.0
        var x = 0.5, y = 0.5
        trackpad.event(x: x, y: y, down: true)?.post(tap: .cghidEventTap)
        follow {
            x += $0.dx * share
            y += $0.dy * share / aspect
            trackpad.event(x: x, y: y, down: true)?.post(tap: .cghidEventTap)
        }
        trackpad.event(x: x, y: y, down: false)?.post(tap: .cghidEventTap)
        // If Defi missed that, one finger left for over 0.12 s ends the swipe too. Otherwise it ignores this.
        for wait in [0.02, 0.15] {
            let until = Date(timeIntervalSinceNow: wait)
            while !pressed, Date() < until { CFRunLoopRunInMode(.defaultMode, 0.01, true) }
            if pressed { return }
            trackpad.event(x: x, y: y, down: true, count: 1)?.post(tap: .cghidEventTap)
        }
        trackpad.event(x: x, y: y, down: false, count: 1)?.post(tap: .cghidEventTap)
    } else if modifier == nil, fingers == 2 {
        scroll(1)
        follow { scroll(2, $0.dx * points, $0.dy * points) }
        scroll(4)
    } else {
        var travel = CGVector.zero, horizontal: Bool?   // locked at the first jump
        follow {
            travel.dx += $0.dx
            travel.dy += $0.dy
            let sideways = horizontal ?? (abs(travel.dx) >= abs(travel.dy))
            let distance = sideways ? travel.dx : travel.dy
            guard abs(distance) >= (horizontal == nil ? 35 : 300) else { return }
            horizontal = sideways
            if sideways { defi("focus-column", distance < 0 ? "right" : "left") }
            else { defi("focus-workspace", distance < 0 ? "down" : "up") }
            travel = .zero
        }
    }
}

guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.qeude.defi").first else { exit(0) }
let quit = DispatchSource.makeProcessSource(identifier: app.processIdentifier, eventMask: .exit, queue: .main)
quit.setEventHandler { exit(0) }
quit.resume()

pressed = held()   // the press that started us
while true {
    if pressed {
        pressed = false
        // Removed from Defi's shortcuts: the button is free again.
        guard config().contains(where: { !$0.hasPrefix("#") && $0.contains("defi/drag") }) else { exit(0) }
        drag()
    }
    CFRunLoopRunInMode(.defaultMode, 3_600, true)
}
