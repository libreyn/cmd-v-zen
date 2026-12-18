import AppKit

// Exercise the same AX calls as the app, with no clipboard reads or simulated paste.
@main enum WindowGuard {
    static func main() {
        if CommandLine.arguments.contains("--editor") { runEditor(); return }
        guard AXIsProcessTrusted() else {
            print("Run from a terminal with Accessibility access.")
            exit(2)
        }
        let result = test()
        print(result ? "Passed: kept the original window and rejected its sibling." : "Failed: check focus and Accessibility.")
        exit(result ? 0 : 1)
    }

    static func runEditor() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let windows = (1...2).map { n in
            let window = NSWindow(contentRect:NSRect(x:200+n*40, y:200+n*40, width:300, height:100),
                                  styleMask:[.titled,.closable], backing:.buffered, defer:false)
            window.title = "ClipboardZen test \(n)"
            window.makeKeyAndOrderFront(nil)
            return window
        }
        app.activate(ignoringOtherApps:true)
        DispatchQueue.main.asyncAfter(deadline:.now()+12) { app.terminate(nil) }
        withExtendedLifetime(windows) { app.run() }
    }

    static func test() -> Bool {
        let original = NSWorkspace.shared.frontmostApplication
        let editor = Process()
        editor.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        editor.arguments = ["--editor"]
        do { try editor.run() } catch { return false }
        defer {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == editor.processIdentifier {
                original?.activate(options:[])
            }
            if editor.isRunning { editor.terminate() }
            editor.waitUntilExit()
        }
        let root = AXUIElementCreateApplication(editor.processIdentifier)
        for _ in 0..<50 {
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.08))
            var raw: CFTypeRef?
            guard let app = NSRunningApplication(processIdentifier:editor.processIdentifier), app.isActive,
                  AXUIElementCopyAttributeValue(root,kAXWindowsAttribute as CFString,&raw) == .success,
                  let windows = raw as? [AXUIElement], windows.count == 2,
                  let target = PasteTarget.capture(app), target.windowStillFocused else { continue }
            guard let sibling = windows.first(where: { window in
                var main: CFTypeRef?
                return AXUIElementCopyAttributeValue(window,kAXMainAttribute as CFString,&main) == .success && main as? Bool == false
            }) else { continue }
            guard AXUIElementPerformAction(sibling,kAXRaiseAction as CFString) == .success else { return false }
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.25))
            return app.isActive && !target.windowStillFocused && PasteTarget.capture(app)?.windowStillFocused == true
        }
        return false
    }
}
