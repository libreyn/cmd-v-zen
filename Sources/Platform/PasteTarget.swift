import ZenCompatibility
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
              ZenPermissions.live.isTrusted else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard ZenAX.setTimeout(0.1, on: root) == .success else { return nil }
        return PasteTarget(app: app) {
            ZenAX.element(root, kAXFocusedWindowAttribute)
        }
    }

    func canPaste(using permissions: ZenPermissions = .live) -> Bool {
        permissions.isTrusted && windowStillFocused
    }

    var windowStillFocused: Bool {
        guard let current = focusedWindow() else { return false }
        return CFEqual(current, window)
    }
}
