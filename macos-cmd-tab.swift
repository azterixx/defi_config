// The macOS Command+Tab switcher (system shortcuts 1 and 2) and Mission Control on Control+Up (32) and App Exposé on Control+Down (33). macos-cmd-tab [on|off|watch]
// watch: off while Defi runs, on when it is closed. It also keeps the top bar visible on the MacBook's own
// screen while macOS hides it on the others (macOS has only one setting for all screens).
import AppKit
setvbuf(stdout, nil, _IOLBF, 0)
typealias SetF = @convention(c) (Int32, Bool) -> Int32
typealias GetF = @convention(c) (Int32) -> Bool
let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
guard let s = dlsym(h, "CGSSetSymbolicHotKeyEnabled") ?? dlsym(h, "SLSSetSymbolicHotKeyEnabled"),
  let g = dlsym(h, "CGSIsSymbolicHotKeyEnabled") ?? dlsym(h, "SLSIsSymbolicHotKeyEnabled") else { print("not available"); exit(1) }
let set = unsafeBitCast(s, to: SetF.self), get = unsafeBitCast(g, to: GetF.self)
func turn(_ on: Bool) { for k in [1, 2, 32, 33] as [Int32] where get(k) != on { _ = set(k, on) } }
func show() { print("macOS switcher:", get(1) && get(2) ? "on" : "off") }

typealias BarF = @convention(c) (Int32, UInt32, Bool) -> Int32
let connection = dlsym(h, "SLSMainConnectionID").map { unsafeBitCast($0, to: (@convention(c) () -> Int32).self) }
let setBar = dlsym(h, "SLSSetMenuBarVisibilityOverrideOnDisplay").map { unsafeBitCast($0, to: BarF.self) }
func showBar(_ on: Bool = true) {
  var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
  CGGetActiveDisplayList(16, &ids, &count)
  guard let connection, let setBar else { return }
  for id in ids.prefix(Int(count)) where CGDisplayIsBuiltin(id) != 0 { _ = setBar(connection(), id, on) }
}
func barHidden() -> Bool {
  var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
  CGGetActiveDisplayList(16, &ids, &count)
  guard let id = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }),
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
  let screen = CGDisplayBounds(id)
  return !windows.contains {
    guard $0["kCGWindowOwnerName"] as? String == "Window Server", $0["kCGWindowLayer"] as? Int == 24,
      let b = $0["kCGWindowBounds"], let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { return false }
    return r.origin == screen.origin && r.width == screen.width
  }
}

switch CommandLine.arguments.dropFirst().first {
case "on": turn(true); show()
case "off": turn(false); show()
case "watch":
  let id = "com.qeude.defi"
  func update() { turn(!NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == id && !$0.isTerminated }) }
  let seen = NSWorkspace.shared.observe(\.runningApplications, options: [.initial]) { _, _ in DispatchQueue.main.async { update() } }
  _ = NSApplication.shared
  showBar()
  // A new monitor or sleep can reset it; macOS needs a moment to settle first.
  func again() { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showBar() } }
  CGDisplayRegisterReconfigurationCallback({ _, flags, _ in if !flags.contains(.beginConfigurationFlag) { again() } }, nil)
  for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
    NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in again() }
  }
  // macOS can also drop it without any of these events, so look at the bar itself. Two tries, then wait until
  // it is back: a full-screen app hides the bar on purpose.
  var tries = 0
  let check = Timer(timeInterval: 5, repeats: true) { _ in
    guard barHidden() else { tries = 0; return }
    guard tries < 2 else { return }
    tries += 1
    print(Date(), "top bar was hidden, try", tries)
    if tries == 2 { showBar(false) }
    showBar()
  }
  check.tolerance = 1
  RunLoop.main.add(check, forMode: .common)
  signal(SIGTERM, SIG_IGN)
  let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main); term.setEventHandler { turn(true); showBar(false); exit(0) }; term.resume()
  withExtendedLifetime(seen) { RunLoop.main.run() }
default: show()
}
