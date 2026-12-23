import AppKit
import IOKit

// Started by Defi (spawn-sh) when a mouse button goes down; lives until the button is released.
// Drag left/right -> windows, up/down -> desktops. Content follows the hand, a flick goes one further.
// The mouse plays the trackpad: it sends Defi the same finger touches as a real swipe (private macOS calls).
// If a macOS update breaks them, or Defi swipes with another modifier, each drag makes plain jumps instead.
// Usage: drag <button> [speed]    G305: 5 = front side button, 3 = back one
// Rebuild: swiftc -O ~/.config/defi/drag.swift -o ~/.config/defi/drag
let args = CommandLine.arguments
let button = CGMouseButton(rawValue: args.count > 1 ? UInt32(args[1]) ?? 5 : 5)!
let speed = args.count > 2 ? Double(args[2]) ?? 1.5 : 1.5   // 1 = windows move exactly as far as the mouse

func setting(_ key: String) -> String? {
    let text = (try? String(contentsOfFile: NSHomeDirectory() + "/.config/defi/config.toml", encoding: .utf8)) ?? ""
    return text.split(separator: "\n").first { $0.hasPrefix(key + " ") || $0.hasPrefix(key + "=") }?
        .split(separator: "=", maxSplits: 1).last?.trimmingCharacters(in: CharacterSet(charactersIn: " \""))
}
let fingers = Int(setting("scroll_gesture_fingers") ?? "2") ?? 2
let modifier = setting("scroll_gesture_modifier")
let flags: CGEventFlags = modifier == "none" ? [] : [.maskControl, .maskAlternate]
let start = CGEvent(source: nil)?.location ?? .zero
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
    func event(x: Double, y: Double, down: Bool) -> CGEvent? {
        let now = mach_absolute_time(), on: UInt8 = down ? 1 : 0
        guard let event = CGEvent(source: nil),
              let hand = hand(nil, now, 3, 0, 0, 7, 0, x, y, 0, 0, 0, on, on, 0)?.takeRetainedValue() else { return nil }
        setInteger(hand, 0xB0016, 1)   // a collection of fingers
        for i in 0..<fingers {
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
var moved = CGVector.zero
let moves = [CGEventType.mouseMoved, .leftMouseDragged, .otherMouseDragged].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: moves,
    callback: { _, _, event, _ in
        moved.dx += event.getDoubleValueField(.mouseEventDeltaX)
        moved.dy += event.getDoubleValueField(.mouseEventDeltaY)
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
if let tap { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }

/// Calls `step` with each movement until the button is released.
func follow(_ step: (CGVector) -> Void) {
    let deadline = Date(timeIntervalSinceNow: 20)
    var place = start
    while held(), Date() < deadline {
        CFRunLoopRunInMode(.defaultMode, 0.004, false)
        if tap == nil {
            let now = CGEvent(source: nil)?.location ?? place
            moved = CGVector(dx: now.x - place.x, dy: now.y - place.y)
            place = now
        }
        if moved != .zero { step(moved); moved = .zero }
    }
}

var display = CGMainDisplayID(), count: UInt32 = 0
CGGetDisplaysWithPoint(start, 1, &display, &count)
// Defi moves the strip one screen width per 1,500 scroll points, on both axes alike.
let points = 1_500 / CGDisplayBounds(display).width * speed

if modifier == nil || modifier == "none", fingers >= 3, let trackpad = Fingers(), trackpad.work {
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
