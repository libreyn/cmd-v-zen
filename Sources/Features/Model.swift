import AppKit
import SwiftUI
import History

let product = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "CmdVZen"
let demo = CommandLine.arguments.contains("--demo")

final class Model: ObservableObject {
    @Published var capture = UserDefaults.standard.object(forKey: "capture") as? Bool ?? false {
        didSet { if !demo { UserDefaults.standard.set(capture, forKey: "capture") } }
    }
    @Published var days = UserDefaults.standard.object(forKey: "days") as? Int ?? 7 {
        didSet { if !demo { UserDefaults.standard.set(days, forKey: "days") } }
    }
    @Published var limit = UserDefaults.standard.object(forKey: "limit") as? Int ?? 200 {
        didSet { if !demo { UserDefaults.standard.set(limit, forKey: "limit") } }
    }
    @Published var size = UserDefaults.standard.object(forKey: "size") as? Int ?? 50 {
        didSet { if !demo { UserDefaults.standard.set(size, forKey: "size") } }
    }
    @Published var center = UserDefaults.standard.object(forKey: "center") as? Bool ?? false {
        didSet { if !demo { UserDefaults.standard.set(center, forKey: "center") } }
    }
    @Published var shortcut = UserDefaults.standard.object(forKey: "shortcut") as? Int ?? 0 {
        didSet { if !demo { UserDefaults.standard.set(shortcut, forKey: "shortcut") } }
    }
    @Published var excluded = UserDefaults.standard.object(forKey: "excluded") as? String ?? "com.apple.Passwords,com.apple.keychainaccess,com.agilebits.onepassword7,com.1password.1password,com.bitwarden.desktop" {
        didSet { if !demo { UserDefaults.standard.set(excluded, forKey: "excluded") } }
    }
    @Published var history = History()
    @Published var query = ""
    @Published var filter = "All"
    @Published var selected: UUID?
    @Published var preview = false
    @Published var message = ""
    @Published var shortcutError = false
    @Published var trusted = false
    var refreshShortcut: () -> Void = {}
    var choose: (Clip, Bool) -> Void = { _,_ in }
    var settings: () -> Void = {}
    var resize: () -> Void = {}
    var excludedIDs: [String] { excluded.split(separator: ",").map(String.init) }
    var results: [Clip] {
        history.items.filter { clip in
            (filter == "All" || filter == clip.kind.rawValue || (filter == "Pinned" && clip.pinned)) && clip.matches(query)
        }
    }
    var current: Clip? { results.first { $0.id == selected } ?? results.first }
    private var vault: Vault?
    private var reader: ClipboardReader?
    private var saveTimer: Timer?
    private var lastPrune = Date()

    func start() {
        guard !demo else { return }
        guard capture else { reader = nil; return }
        reader = ClipboardReader(.general)
        if vault == nil {
            do {
                let v = try Vault()
                history = try v.load()
                vault = v
                commit()
            } catch {
                capture = false
                message = "Cannot open local history. Check Keychain access and try again."
            }
        }
    }

    func poll(from source: NSRunningApplication? = nil) {
        guard !demo, capture, vault != nil else { return }
        if Date().timeIntervalSince(lastPrune) > 3600 { commit() }
        let app = source ?? NSWorkspace.shared.frontmostApplication
        guard let clip = reader?.take(source: app?.localizedName, bundle: app?.bundleIdentifier,
                                      excluded: excludedIDs) else { return }
        history.insert(clip)
        commit()
    }

    func commit() {
        lastPrune = Date()
        history.prune(days: days, count: limit, bytes: size * 1024 * 1024)
        saveTimer?.invalidate()
        if history.items.isEmpty { save(); vault?.flush(); return }
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in self?.save() }
    }

    func save() {
        vault?.save(history) { [weak self] in
            self?.capture = false
            self?.message = "Saving failed. Recording paused. Check disk space."
        }
    }
    func finish() { if saveTimer?.isValid == true { save() }; vault?.flush() }
    func clear() {
        if vault == nil && !demo {
            do {
                let v = try Vault()
                _ = try v.load()
                vault = v
            } catch { message = "Could not unlock history to clear it."; return }
        }
        history.items.removeAll()
        commit()
    }
    func pin(_ clip: Clip) {
        guard let i = history.items.firstIndex(where: { $0.id == clip.id }) else { return }
        history.items[i].pinned.toggle()
        selected = clip.id
        commit()
    }
    func remove(_ clip: Clip) {
        history.items.removeAll { $0.id == clip.id }
        selected = nil
        commit()
    }
    func step(_ delta: Int) {
        let list = results
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == selected } ?? 0
        selected = list[(i + delta + list.count) % list.count].id
    }
    func addExcluded() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
           !excludedIDs.contains(id) { excluded += (excluded.isEmpty ? "" : ",") + id }
    }
}
