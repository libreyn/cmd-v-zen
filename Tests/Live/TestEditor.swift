import AppKit

// Interactive fixture for installed-app tests. It never sends keystrokes,
// opens user documents or reads the contents of the system clipboard.
final class TestEditor: NSObject {
    let token = "ClipboardZen-" + UUID().uuidString.prefix(8)
    let status = NSTextField(labelWithString: "Ready")
    var windows = [NSWindow]()
    var editors = [NSTextView]()
    var timer: Timer?
    var number = 0

    func start() {
        let menu = NSMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Quit Editor", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = menu

        let area = NSScreen.main!.visibleFrame
        let width = min(490, area.width / 2 - 12)
        for (index, name) in ["A", "B"].enumerated() {
            let x = index == 0 ? area.midX - width - 6 : area.midX + 6
            let frame = NSRect(x: x, y: area.midY - 100, width: width, height: 200)
            let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "ClipboardZen Editor " + name
            let view = NSStackView()
            view.orientation = .vertical
            view.spacing = 8
            view.frame = NSRect(x: 10, y: 10, width: width - 20, height: 180)
            window.contentView?.addSubview(view)
            if index == 0 {
                let controls = NSStackView()
                for (title, action) in [("New Sample", #selector(sample)), ("Arm Handoff", #selector(arm)),
                                        ("Clear Editors", #selector(clear)), ("Quit", #selector(quit))] {
                    controls.addArrangedSubview(NSButton(title: title, target: self, action: action))
                }
                view.addArrangedSubview(controls)
                view.addArrangedSubview(status)
            }
            let editor = NSTextView()
            editor.isRichText = true
            editor.setAccessibilityLabel("Test input " + name)
            view.addArrangedSubview(editor)
            editor.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
            windows.append(window)
            editors.append(editor)
            window.orderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        sample()
    }

    func focus(_ index: Int) {
        windows[index].makeKeyAndOrderFront(nil)
        windows[index].makeFirstResponder(editors[index])
    }

    @objc func clear() {
        timer?.invalidate()
        for editor in editors {
            editor.string = ""
            editor.typingAttributes = [.font: NSFont.systemFont(ofSize: 16)]
        }
        status.stringValue = "Ready"
        focus(0)
    }

    @objc func sample() {
        clear()
        number += 1
        let text = token + "-" + String(number)
        editors[0].textStorage?.setAttributedString(NSAttributedString(
            string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: 16)]))
        editors[0].selectAll(nil)
        status.stringValue = text + " selected. Copy with Command-C."
    }

    // A replay marker is written before ClipboardZen queues its paste. Hold Shift
    // through confirmation so the agent can verify that B focused in time.
    @objc func arm() {
        clear()
        let board = NSPasteboard.general
        let before = board.changeCount
        let start = ProcessInfo.processInfo.systemUptime
        status.stringValue = "Armed for 30 seconds"
        timer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            guard NSApp.isActive, windows[0].isMainWindow,
                  ProcessInfo.processInfo.systemUptime - start < 30 else {
                timer.invalidate()
                status.stringValue = "Interrupted or expired"
                return
            }
            guard board.changeCount != before,
                  board.types?.contains(where: {
                      $0.rawValue == "com.thezensuite.clipboardzen.replay" || $0.rawValue == "org.clipboardzen.replay"
                  }) == true else { return }
            timer.invalidate()
            focus(1)
            status.stringValue = windows[1].isMainWindow && NSEvent.modifierFlags.contains(.shift)
                ? "B focused while Shift held" : "Handoff timing unconfirmed"
        }
    }

    @objc func quit() { NSApp.terminate(nil) }
}

let application = NSApplication.shared
application.setActivationPolicy(.regular)
let fixture = TestEditor()
DispatchQueue.main.async { fixture.start() }
DispatchQueue.main.asyncAfter(deadline: .now() + 600) { application.terminate(nil) }
application.run()
