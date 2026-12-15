import ZenModule
import ZenSystem
import ZenUI
import SwiftUI
import Carbon
import History

final class Panel: ZenPanel {
    var demo = false
    override func resignKey() {
        super.resignKey()
        if !demo { orderOut(nil) }
    }
}

@MainActor
final class Delegate: NSObject, ZenSession {
    let model: Model
    let context: ZenModuleContext
    private var services: ZenServices { context.services }
    private var demo: Bool { model.demo }
    private var handler: ZenHotKeyHandler?
    private var monitor: Any?
    private var timer: Timer?
    private var active = false
    private let product = "CmdVZen"

    init(context: ZenModuleContext) {
        self.context = context
        let fixture = context.standalone && CommandLine.arguments.contains("--demo")
        model = Model(defaults: fixture ? nil : context.defaults, storageID: context.storageID, demo: fixture)
    }

    var item: NSStatusItem!
    var panel: Panel!
    var window: NSWindow?
    var target: PasteTarget?
    var hot: ZenShortcut?
    var anchor = NSPoint.zero

    func start() {
        active = true
        if context.standalone {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            ZenStatusMenu.configure(item, product: product, fallback: "doc.on.doc.fill",
                                    target: self, action: #selector(clicked))
        }
        panel = Panel()
        panel.demo = demo
        panel.isFloatingPanel = true
        if !demo { panel.sharingType = .none }
        model.choose = { [weak self] in self?.choose($0, plain: $1) }
        model.settings = { [weak self] in self?.settings() }
        model.resize = { [weak self] in self?.resize() }
        model.refreshShortcut = { [weak self] in self?.register() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] in self?.key($0) == true ? nil : $0 }
        if demo {
            seed()
            toggle()
            return
        }
        handler = ZenHotKeyHandler(signature: 0x5A454E56) { [weak self] id in
            guard id == 1 else { return }
            DispatchQueue.main.async { [weak self] in self?.toggle() }
        }
        register()
        model.start()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in self?.model.poll() }
        if context.standalone && (!model.capture || model.shortcutError) { settings() }
    }

    func register() {
        hot = nil
        model.shortcutError = false
        guard (0...2).contains(model.shortcut), !demo else { return }
        let mods = [cmdKey | shiftKey, cmdKey | optionKey, controlKey | optionKey][model.shortcut]
        if handler != nil {
            hot = ZenShortcut(keyCode: kVK_ANSI_V, modifiers: UInt32(mods), signature: 0x5A454E56)
        }
        model.shortcutError = hot == nil
    }

    @MainActor @objc func clicked() {
        if ZenStatusMenu.isSecondaryClick(NSApp.currentEvent) {
            panel.orderOut(nil)
            let menu = NSMenu()
            ZenStatusMenu.append(to: menu, product: product, target: self, settings: #selector(settings))
            ZenStatusMenu.present(menu, on: item)
        } else { toggle() }
    }

    @MainActor @objc func settings() {
        panel.orderOut(nil)
        target = nil
        if let request = context.requestSettings { request(); return }
        window?.close()
        let newWindow = ZenSettingsWindow.make(product: product) {
            settingsView()
        }
        window = newWindow
        ZenSettingsWindow.show(newWindow)
    }

    func toggle() {
        guard active else { return }
        if panel.isVisible { panel.orderOut(nil); return }
        let front = NSWorkspace.shared.frontmostApplication
        target = demo ? nil : PasteTarget.capture(front)
        // Collect a copy made since the last timer tick before showing result 1.
        model.poll(from: front)
        model.trusted = target != nil
        model.query = ""
        model.filter = "All"
        model.selected = nil
        model.preview = false
        anchor = NSEvent.mouseLocation
        panel.contentView = NSHostingView(rootView: ClipPicker(model: model))
        resize()
        panel.makeKeyAndOrderFront(nil)
    }

    func resize() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let width: CGFloat = model.preview ? 731 : 416
        let x = model.center || demo ? area.midX - width/2 : anchor.x - 32
        let y = model.center || demo ? area.midY - 219 : anchor.y - 452
        panel.setFrame(NSRect(x: max(area.minX, min(x, area.maxX - width)),
                              y: max(area.minY, min(y, area.maxY - 438)), width: width, height: 438), display: true)
    }

    @MainActor func key(_ e: NSEvent) -> Bool {
        guard panel.isKeyWindow, (panel.firstResponder as? NSTextView)?.hasMarkedText() != true else { return false }
        let flags = e.modifierFlags.intersection([.command,.option,.shift,.control])
        if flags == .command {
            let s = e.charactersIgnoringModifiers ?? ""
            if let n = Int(s), n > 0, n <= model.results.count { choose(model.results[n-1], plain: false) }
            else if e.keyCode == kVK_ANSI_P, let clip = model.current { model.pin(clip) }
            else if e.keyCode == 51, let clip = model.current { model.remove(clip) }
            else if ZenStatusMenu.isSettingsShortcut(e) { settings() }
            else { return false }
            return true
        }
        guard flags.isEmpty || (flags == .shift && e.keyCode == 36) else { return false }
        switch e.keyCode {
        case 53: panel.orderOut(nil)
        case 125: model.step(1)
        case 126: model.step(-1)
        case 48 where !model.query.isEmpty, 49 where model.query.isEmpty: model.preview.toggle(); resize()
        case 36, 76:
            if let clip = model.current { choose(clip, plain: flags == .shift) }
        default: return false
        }
        return true
    }

    func choose(_ clip: Clip, plain: Bool) {
        guard !demo else { panel.orderOut(nil); return }
        guard Board.write(clip, to: .general, plain: plain) else { NSSound.beep(); return }
        let count = NSPasteboard.general.changeCount
        panel.orderOut(nil)
        guard let destination = target else { return }
        target = nil
        paste(destination, count, attempts: 14)
    }

    // Wait for the shortcut modifiers to lift, then recheck the exact window.
    func paste(_ destination: PasteTarget, _ count: Int, attempts: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            let app = destination.app
            guard self.active, app.isActive, !self.panel.isVisible, NSPasteboard.general.changeCount == count else { return }
            if !NSEvent.modifierFlags.intersection([.shift, .option, .control, .command]).isEmpty {
                if attempts > 0 { self.paste(destination, count, attempts: attempts - 1) }
                return
            }
            guard destination.canPaste(), app.isActive,
                  NSPasteboard.general.changeCount == count else { return }
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
                event?.flags = .maskCommand
                event?.postToPid(app.processIdentifier)
            }
        }
    }

    func presentFeature() { toggle() }

    func settingsView() -> AnyView {
        context.settings(Settings(model: model, services: services))
    }

    func stop() async {
        active = false
        timer?.invalidate()
        timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hot = nil
        handler = nil
        target = nil
        window?.close()
        window = nil
        panel.orderOut(nil)
        panel.contentView = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
        model.finish()
    }

    func seed() {
        let samples: [(String, String, String, Kind)] = [
            ("Agenda for the design review", "Notes", "com.apple.Notes", .text),
            ("https://developer.apple.com/swift/", "Safari", "com.apple.Safari", .link),
            ("swift test --parallel", "Terminal", "com.apple.Terminal", .text),
            ("Let’s meet at 3:30 tomorrow.", "Messages", "com.apple.MobileSMS", .text),
            ("Project brief.pdf", "Finder", "com.apple.finder", .files),
            ("Confirm the meeting time", "Mail", "com.apple.mail", .text)]
        for (i,s) in samples.enumerated() {
            var c = Clip(s.3, s.0, source: s.1, bundle: s.2)
            c.date = Date().addingTimeInterval(-Double(i+1)*180)
            c.pinned = i == 0
            model.history.items.append(c)
        }
    }
}
