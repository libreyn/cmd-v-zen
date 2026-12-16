import AppKit
import SwiftUI
import History

final class Model: ObservableObject {
    let demo: Bool
    private let storageID: String?
    private var finished = false
    private let defaults: UserDefaults?
    @Published var capture: Bool {
        didSet { if !demo && !finished { defaults?.set(capture, forKey: "capture") } }
    }
    @Published var days: Int {
        didSet { if !demo && !finished { defaults?.set(days, forKey: "days") } }
    }
    @Published var limit: Int {
        didSet { if !demo && !finished { defaults?.set(limit, forKey: "limit") } }
    }
    @Published var size: Int {
        didSet { if !demo && !finished { defaults?.set(size, forKey: "size") } }
    }
    @Published var center: Bool {
        didSet { if !demo && !finished { defaults?.set(center, forKey: "center") } }
    }
    @Published var shortcut: Int {
        didSet { if !demo && !finished { defaults?.set(shortcut, forKey: "shortcut") } }
    }
    @Published var excluded: String {
        didSet { if !demo && !finished { defaults?.set(excluded, forKey: "excluded") } }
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

    // Passing nil gives offscreen fixtures the first-launch values without touching user preferences.
    init(defaults: UserDefaults? = .standard, storageID: String? = Bundle.main.bundleIdentifier,
         demo: Bool = false) {
        self.demo = demo
        self.storageID = storageID
        self.defaults = defaults
        capture = defaults?.object(forKey: "capture") as? Bool ?? false
        days = defaults?.object(forKey: "days") as? Int ?? 7
        limit = defaults?.object(forKey: "limit") as? Int ?? 200
        size = defaults?.object(forKey: "size") as? Int ?? 50
        center = defaults?.object(forKey: "center") as? Bool ?? false
        shortcut = defaults?.object(forKey: "shortcut") as? Int ?? 0
        excluded = defaults?.object(forKey: "excluded") as? String ??
            "com.apple.Passwords,com.apple.keychainaccess,com.agilebits.onepassword7,com.1password.1password,com.bitwarden.desktop"
    }

    func start() {
        guard !finished, !demo else { return }
        guard capture else { reader = nil; return }
        reader = ClipboardReader(.general)
        if vault == nil {
            do {
                let v = try Vault(storageID: storageID)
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
        guard !finished, !demo, capture, vault != nil else { return }
        if Date().timeIntervalSince(lastPrune) > 3600 { commit() }
        let app = source ?? NSWorkspace.shared.frontmostApplication
        guard let clip = reader?.take(source: app?.localizedName, bundle: app?.bundleIdentifier,
                                      excluded: excludedIDs) else { return }
        history.insert(clip)
        commit()
    }

    func commit() {
        guard !finished else { return }
        lastPrune = Date()
        history.prune(days: days, count: limit, bytes: size * 1024 * 1024)
        saveTimer?.invalidate()
        if history.items.isEmpty { save(); vault?.flush(); return }
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in self?.save() }
    }

    func save() {
        vault?.save(history) { [weak self] in
            guard self?.finished == false else { return }
            self?.capture = false
            self?.message = "Saving failed. Recording paused. Check disk space."
        }
    }
    func finish() {
        finished = true
        reader = nil
        if saveTimer?.isValid == true { save() }
        saveTimer?.invalidate()
        saveTimer = nil
        vault?.flush()
        vault = nil
        history = History()
        query = ""
        selected = nil
        refreshShortcut = {}
        settings = {}
        choose = { _, _ in }
        resize = {}
    }
    func clear() {
        guard !finished else { return }
        if vault == nil && !demo {
            do {
                let v = try Vault(storageID: storageID)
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
