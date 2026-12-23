// The macOS Command+Tab switcher (system shortcuts 1 and 2). macos-cmd-tab [on|off|watch]
// watch: off while Defi runs, on when it is closed.
import AppKit
setvbuf(stdout, nil, _IOLBF, 0)
typealias SetF = @convention(c) (Int32, Bool) -> Int32
typealias GetF = @convention(c) (Int32) -> Bool
let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
guard let s = dlsym(h, "CGSSetSymbolicHotKeyEnabled") ?? dlsym(h, "SLSSetSymbolicHotKeyEnabled"),
  let g = dlsym(h, "CGSIsSymbolicHotKeyEnabled") ?? dlsym(h, "SLSIsSymbolicHotKeyEnabled") else { print("not available"); exit(1) }
let set = unsafeBitCast(s, to: SetF.self), get = unsafeBitCast(g, to: GetF.self)
func turn(_ on: Bool) { for k in [1, 2] as [Int32] where get(k) != on { _ = set(k, on) } }
func show() { print("macOS switcher:", get(1) && get(2) ? "on" : "off") }

switch CommandLine.arguments.dropFirst().first {
case "on": turn(true); show()
case "off": turn(false); show()
case "watch":
  let id = "com.qeude.defi"
  func update() { turn(!NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == id && !$0.isTerminated }) }
  let seen = NSWorkspace.shared.observe(\.runningApplications, options: [.initial]) { _, _ in DispatchQueue.main.async { update() } }
  signal(SIGTERM, SIG_IGN)
  let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main); term.setEventHandler { turn(true); exit(0) }; term.resume()
  withExtendedLifetime(seen) { RunLoop.main.run() }
default: show()
}
