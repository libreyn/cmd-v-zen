import AppKit

// Keep a window reference, never a document title or any selected text.
// A window change while the user releases the shortcut must cancel auto-paste.
struct PasteTarget {
    let app: NSRunningApplication
    private let window: AXUIElement
    private let focusedWindow: () -> AXUIElement?

    init?(app: NSRunningApplication, focusedWindow: @escaping () -> AXUIElement?) {
        guard let window = focusedWindow() else { return nil }
        self.app = app
        self.window = window
        self.focusedWindow = focusedWindow
    }

    static func capture(_ app: NSRunningApplication?) -> PasteTarget? {
        guard let app, app.processIdentifier != getpid(), app.isActive,
              AXIsProcessTrusted() else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.1)
        return PasteTarget(app: app) {
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &raw) == .success,
                  let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
            return (raw as! AXUIElement)
        }
    }

    var windowStillFocused: Bool {
        guard let current = focusedWindow() else { return false }
        return CFEqual(current, window)
    }
}
