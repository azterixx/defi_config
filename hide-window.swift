// Minimizes the focused window; hides the app if that window can't be minimized (e.g. full screen).
import AppKit
guard let app = NSWorkspace.shared.frontmostApplication else { exit(1) }
let ax = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(ax, 1)
var v: CFTypeRef?
if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &v) == .success, let w = v {
  if AXUIElementSetAttributeValue(w as! AXUIElement, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success {
    for _ in 0..<8 { usleep(50000); var m: CFTypeRef?; AXUIElementCopyAttributeValue(w as! AXUIElement, kAXMinimizedAttribute as CFString, &m); if (m as? Bool) == true { exit(0) } }
  }
}
app.hide()
