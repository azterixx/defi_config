import AppKit

// Started by Defi (spawn-sh) when a mouse button goes down; lives until the button is released.
// Drag left/right -> windows, up/down -> desktops. Content follows the hand.
// Live mode: Defi's strip follows the pointer. Defi accepts it only with "Fingers: Two" in its settings.
// Step mode, any other setting: one jump per step.
// Usage: drag <button> [speed]    G305: 5 = front side button, 3 = back one
// Rebuild: swiftc -O ~/.config/defi/drag.swift -o ~/.config/defi/drag
let args = CommandLine.arguments
let button = CGMouseButton(rawValue: args.count > 1 ? UInt32(args[1]) ?? 5 : 5)!
let speed = args.count > 2 ? Double(args[2]) ?? 1.5 : 1.5
let firstStep = 35.0, nextStep = 300.0

func setting(_ key: String) -> String? {
    let text = (try? String(contentsOfFile: NSHomeDirectory() + "/.config/defi/config.toml", encoding: .utf8)) ?? ""
    return text.split(separator: "\n").first { $0.hasPrefix(key + " ") || $0.hasPrefix(key + "=") }?
        .split(separator: "=", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces)
}
let live = setting("scroll_gestures") == "true" && (setting("scroll_gesture_fingers") ?? "2") == "2"
    && setting("scroll_gesture_modifier") == nil

func pointer() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
func held() -> Bool { CGEventSource.buttonState(.hidSystemState, button: button) }

// A trackpad-like scroll with Ctrl+Option held: phase 1 began, 2 moved, 4 ended.
func scroll(_ phase: Int64, _ dx: Double = 0, _ dy: Double = 0) {
    guard let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                          wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0) else { return }
    e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    e.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    e.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: dy)
    e.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: dx)
    e.flags = [.maskControl, .maskAlternate]
    e.post(tap: .cghidEventTap)
}
func defi(_ command: String...) {
    let p = Process()
    p.executableURL = URL(filePath: "/usr/bin/env")
    p.arguments = ["defi"] + command
    p.standardOutput = FileHandle.nullDevice
    try? p.run()
}

var origin = pointer()
let deadline = Date(timeIntervalSinceNow: 20)

if live {
    scroll(1)
    while held(), Date() < deadline {
        let now = pointer()
        if now != origin { scroll(2, (now.x - origin.x) * speed, (now.y - origin.y) * speed); origin = now }
        usleep(5000)
    }
    scroll(4)
} else {
    var horizontal: Bool?   // locked at the first switch
    while held(), Date() < deadline {
        let now = pointer()
        let dx = now.x - origin.x, dy = now.y - origin.y
        let sideways = horizontal ?? (abs(dx) >= abs(dy))
        let travel = sideways ? dx : dy
        if abs(travel) >= (horizontal == nil ? firstStep : nextStep) {
            horizontal = sideways
            if sideways { defi("focus-column", travel < 0 ? "right" : "left") }
            else { defi("focus-workspace", travel < 0 ? "down" : "up") }
            origin = now
        }
        usleep(5000)
    }
}
