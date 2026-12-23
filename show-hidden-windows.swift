// Lists minimized windows and hidden apps; brings the chosen one back. Runs only while the list is open.
import AppKit

struct Item { let app: NSRunningApplication; let window: AXUIElement?; let title: String }
let lock = open(NSTemporaryDirectory() + "defi-restore.lock", O_CREAT | O_RDWR, 0o600)
if flock(lock, LOCK_EX | LOCK_NB) != 0 { exit(0) }
func attr(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }

func collect() -> [Item] {
  let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
  var found = [[Item]](repeating: [], count: apps.count); let m = NSLock()
  DispatchQueue.concurrentPerform(iterations: apps.count) { i in
    let app = apps[i], ax = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(ax, 0.4)
    let name = app.localizedName ?? "?"; var r: [Item] = []; var seen = Set<String>()
    for w in (attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? [] where (attr(w, kAXMinimizedAttribute) as? Bool) == true {
      var pt = CGPoint.zero, sz = CGSize.zero
      if let v = attr(w, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &pt) }; if let v = attr(w, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &sz) }
      guard seen.insert("\(pt)\(sz)").inserted else { continue }
      let t = (attr(w, kAXTitleAttribute) as? String) ?? ""; r.append(Item(app: app, window: w, title: t.isEmpty || t == name ? name : "\(name) – \(t)")) }
    if r.isEmpty && app.isHidden { r.append(Item(app: app, window: nil, title: name)) }
    m.lock(); found[i] = r; m.unlock()
  }
  return found.flatMap { $0 }
}

final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }
final class List: NSView {
  let items: [Item]; var sel = 0 { didSet { needsDisplay = true } }; let rowH: CGFloat = 44, pad: CGFloat = 10
  init(_ i: [Item]) { items = i; super.init(frame: NSRect(x: 0, y: 0, width: 520, height: CGFloat(max(i.count, 1)) * 44 + 20)) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }; override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
  override func draw(_ r: NSRect) {
    let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
    func text(_ s: String, _ c: NSColor, _ rect: NSRect) { s.draw(in: rect, withAttributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: c, .paragraphStyle: p]) }
    if items.isEmpty { text("No hidden windows", .secondaryLabelColor, NSRect(x: 20, y: pad + 12, width: 480, height: 22)); return }
    for (i, it) in items.enumerated() {
      let row = NSRect(x: pad, y: pad + CGFloat(i) * rowH, width: bounds.width - 2 * pad, height: rowH)
      if i == sel { NSColor.controlAccentColor.setFill(); NSBezierPath(roundedRect: row, xRadius: 8, yRadius: 8).fill() }
      it.app.icon?.draw(in: NSRect(x: row.minX + 8, y: row.minY + 8, width: 28, height: 28), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      let c: NSColor = i == sel ? .white : .labelColor
      text(it.title, c, NSRect(x: row.minX + 48, y: row.minY + 12, width: row.width - 90, height: 22))
      if i < 9 { text("\(i + 1)", c.withAlphaComponent(0.6), NSRect(x: row.maxX - 24, y: row.minY + 12, width: 16, height: 22)) }
    }
  }
  func move(_ d: Int) { if !items.isEmpty { sel = (sel + d + items.count) % items.count } }
  func pick(_ i: Int) {
    guard items.indices.contains(i) else { return }; let it = items[i]; window?.orderOut(nil)
    if it.app.isHidden { it.app.unhide() }
    if let w = it.window { AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse); AXUIElementPerformAction(w, kAXRaiseAction as CFString) }
    AXUIElementSetAttributeValue(AXUIElementCreateApplication(it.app.processIdentifier), kAXFrontmostAttribute as CFString, kCFBooleanTrue); exit(0)
  }
  func key(_ code: Int64) {
    let digits: [Int64: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]
    switch code { case 53: exit(0); case 36, 76: if items.isEmpty { exit(0) }; pick(sel); case 125, 48, 4: move(1); case 126: move(-1)
    default: if let n = digits[code] { pick(n) } }
  }
  func row(_ e: NSEvent) -> Int { Int(((convert(e.locationInWindow, from: nil).y - pad) / rowH).rounded(.down)) }
  override func mouseUp(with e: NSEvent) { pick(row(e)) }
  override func mouseMoved(with e: NSEvent) { let i = row(e); if items.indices.contains(i), i != sel { sel = i } }
}

let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let list = List(collect())
let panel = KeyPanel(contentRect: list.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
panel.level = .popUpMenu; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true; panel.acceptsMouseMovedEvents = true
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
let bg = NSVisualEffectView(frame: list.frame); bg.material = .menu; bg.state = .active; bg.wantsLayer = true; bg.layer?.cornerRadius = 14; bg.layer?.masksToBounds = true
bg.addSubview(list); panel.contentView = bg
let scr = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main!
panel.setFrameOrigin(NSPoint(x: scr.frame.midX - list.frame.width / 2, y: scr.frame.midY - list.frame.height / 2))
panel.orderFrontRegardless()
let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: 1 << CGEventType.keyDown.rawValue,
  callback: { _, type, e, _ in
    guard type == .keyDown else { return Unmanaged.passUnretained(e) }
    let code = e.getIntegerValueField(.keyboardEventKeycode); DispatchQueue.main.async { list.key(code) }; return nil
  }, userInfo: nil)
guard let tap else { exit(1) }
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in exit(0) }
DispatchQueue.main.asyncAfter(deadline: .now() + (list.items.isEmpty ? 1.5 : 30)) { exit(0) }
app.run()
