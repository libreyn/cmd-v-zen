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
    @Published var ignoreSensitiveContent: Bool {
        didSet { if !demo && !finished { defaults?.set(ignoreSensitiveContent, forKey: "ignoreSensitiveContent") } }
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
    @Published var limitError = ""
    @Published var deletion: DeletionReview?
    @Published var pasteAction = PasteAction.copy(.noWindow)
    @Published var pickerError = ""
    @Published private(set) var pauseUntil: Date? {
        didSet { if !demo && !finished { defaults?.set(pauseUntil, forKey: "pauseUntil") } }
    }
    var mayHaveUnloadedHistory: Bool { vault == nil && defaults?.object(forKey: "capture") != nil }
    var recording: Bool { capture && pauseUntil == nil }
    var recordingStatus: String {
        guard let until = pauseUntil else { return capture ? "Recording locally" : "Recording off" }
        if until == .distantFuture { return "Recording paused" }
        return "Paused until " + until.formatted(date: .omitted, time: .shortened)
    }
    private let openVault: (String?, Bool) throws -> Vault?
    private let makeReader: () -> ClipboardReader
    var refreshShortcut: () -> Void = {}
    var choose: (Clip, Bool) -> Void = { _,_ in }
    var settings: () -> Void = {}
    var resize: () -> Void = {}
    var excludedIDs: [String] { excluded.split(separator: ",").map(String.init) }
    var results: [Clip] {
        history.items.filter { clip in
            let included = filter == "All" || filter == clip.kind.rawValue || (filter == "Pinned" && clip.pinned)
                || (filter == Kind.image.rawValue && clip.fileThumbnail != nil)
            return included && clip.matches(query)
        }
    }
    var current: Clip? { results.first { $0.id == selected } ?? results.first }
    private var vault: Vault?
    private var reader: ClipboardReader?
    private var saveTimer: Timer?
    private let recognize: (Data) async throws -> String?
    private var imageTask: (id: UUID, task: Task<Void, Never>)?
    // Never open paths from old archives just because the user launches the app.
    private var pendingFiles = Set<UUID>()
    private var failedImages = Set<UUID>()
    private var lastPrune = Date()

    // Passing nil gives offscreen fixtures the first-launch values without touching user preferences.
    init(defaults: UserDefaults? = .standard, storageID: String? = Bundle.main.bundleIdentifier,
         demo: Bool = false,
         openVault: @escaping (String?, Bool) throws -> Vault? = Vault.open,
         recognize: @escaping (Data) async throws -> String? = ImageText.recognize,
         makeReader: @escaping () -> ClipboardReader = { ClipboardReader(.general) }) {
        self.recognize = recognize
        self.openVault = openVault
        self.makeReader = makeReader
        self.demo = demo
        self.storageID = storageID
        self.defaults = defaults
        let enabled = defaults?.object(forKey: "capture") as? Bool ?? false
        capture = enabled
        pauseUntil = enabled ? defaults?.object(forKey: "pauseUntil") as? Date : nil
        days = defaults?.object(forKey: "days") as? Int ?? 7
        limit = defaults?.object(forKey: "limit") as? Int ?? 200
        size = defaults?.object(forKey: "size") as? Int ?? 50
        center = defaults?.object(forKey: "center") as? Bool ?? false
        shortcut = defaults?.object(forKey: "shortcut") as? Int ?? 0
        ignoreSensitiveContent = defaults?.object(forKey: "ignoreSensitiveContent") as? Bool ?? true
        excluded = defaults?.object(forKey: "excluded") as? String ??
            "com.apple.Passwords,com.apple.keychainaccess,com.agilebits.onepassword7,com.1password.1password,com.bitwarden.desktop"
    }

    func loadHistory(create: Bool) -> Bool {
        guard !finished, !demo else { return false }
        guard vault == nil else { return true }
        do {
            guard let v = try openVault(storageID, create) else { return !create }
            history = try v.load()
            vault = v
            message = ""
            return true
        } catch {
            reader = nil
            capture = false
            pauseUntil = nil
            message = "Cannot open local history. Check Keychain access and try again."
            return false
        }
    }

    func start(now: Date = Date()) {
        guard !finished, !demo, capture else { return }
        if let until = pauseUntil, until <= now { pauseUntil = nil }
        if recording { reader = makeReader() }
        if loadHistory(create: true) { commit() }
    }

    func setRecording(_ enabled: Bool) {
        guard !finished, !demo else { return }
        reader = nil
        pauseUntil = nil
        capture = enabled
        if !enabled { stopIndexing(); pendingFiles.removeAll() }
        if enabled { message = ""; start() }
    }

    func pause(until: Date) {
        guard !finished, !demo, recording else { return }
        reader = nil
        pauseUntil = until
        stopIndexing()
    }

    func resume() {
        guard !finished, !demo, capture, pauseUntil != nil else { return }
        // Start with the current change count so the last paused copy is never imported.
        reader = makeReader()
        pauseUntil = nil
        indexNextImage()
    }

    func poll(from source: NSRunningApplication? = nil) {
        poll(now: Date()) {
            let app = source ?? NSWorkspace.shared.frontmostApplication
            return (app?.localizedName, app?.bundleIdentifier)
        }
    }

    func poll(now: Date, source: () -> (String?, String?)) {
        guard !finished, !demo, capture, vault != nil else { return }
        if now.timeIntervalSince(lastPrune) > 3600 { commit() }
        if let until = pauseUntil {
            if now >= until { resume() }
            return
        }
        let (name, bundle) = source()
        guard let clip = reader?.take(source: name, bundle: bundle, excluded: excludedIDs) else { return }
        if ignoreSensitiveContent && SensitiveContent.matches(clip.text) { return }
        history.insert(clip)
        if clip.kind == .files, let id = history.items.first?.id {
            if imageTask?.id == id { stopIndexing() }
            pendingFiles.remove(id)
            if clip.bundle == "com.apple.finder" { pendingFiles.insert(id) }
        }
        commit()
    }

    func commit() {
        guard !finished else { return }
        let now = Date()
        history.trim(to: limits, now: now)
        persistTrimmed(now: now)
    }

    func persistTrimmed(now: Date) {
        lastPrune = now
        guard vault != nil else { return }
        if let id = imageTask?.id, !history.items.contains(where: { $0.id == id }) { stopIndexing() }
        if !pendingFiles.isEmpty { pendingFiles.formIntersection(history.items.map(\.id)) }
        if !failedImages.isEmpty { failedImages.formIntersection(history.items.map(\.id)) }
        saveTimer?.invalidate()
        if history.items.isEmpty { save(); vault?.flush(); return }
        scheduleSave(after: 0.45)
        indexNextImage()
    }

    private func scheduleSave(after delay: TimeInterval) {
        saveTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in self?.save() }
    }

    private func stopIndexing() {
        imageTask?.task.cancel()
        imageTask = nil
    }

    // Pull one image at a time from retained history. Never queue snapshots of deleted clips.
    private func indexNextImage() {
        guard recording, !finished, !demo, vault != nil, imageTask == nil,
              let clip = history.items.first(where: {
                  pendingFiles.contains($0.id) ||
                      ($0.kind == .image && $0.imageText == nil && $0.data != nil && !failedImages.contains($0.id))
              }) else { return }
        let id = clip.id
        let task = Task(priority: .utility) { @MainActor [weak self, recognize] in
            guard !Task.isCancelled else { return }
            var thumbnail: Data?
            var text: String?
            if clip.kind == .files {
                let result = await FinderImage.index(clip.paths, recognize: recognize)
                thumbnail = result?.thumbnail
                text = result?.text
            } else if let data = clip.data {
                text = try? await recognize(data)
            }
            guard let self, !Task.isCancelled else { return }
            self.pendingFiles.remove(id)
            self.imageTask = nil
            defer { self.indexNextImage() }
            guard let i = self.history.items.firstIndex(where: { $0.id == id }) else { return }
            guard let text else {
                if clip.kind == .image { self.failedImages.insert(id) }
                return
            }
            // Keep Return targeting the visible result if a newer image now matches.
            if self.selected == nil, !self.query.isEmpty || self.filter == Kind.image.rawValue {
                self.selected = self.current?.id
            }
            self.history.items[i].indexImageText(text, fileThumbnail: thumbnail)
            // Coalesce archive writes during backfill without delaying normal saves.
            if self.saveTimer?.isValid != true { self.scheduleSave(after: 5) }
        }
        imageTask = (id, task)
    }

    func save() {
        vault?.save(history) { [weak self] in
            guard self?.finished == false else { return }
            self?.setRecording(false)
            self?.message = "Saving failed. Recording paused. Check disk space."
        }
    }
    func finish() {
        finished = true
        stopIndexing()
        pendingFiles.removeAll()
        reader = nil
        if saveTimer?.isValid == true { save() }
        saveTimer?.invalidate()
        saveTimer = nil
        vault?.flush()
        vault = nil
        deletion = nil
        history = History()
        query = ""
        selected = nil
        refreshShortcut = {}
        settings = {}
        choose = { _, _ in }
        resize = {}
    }
    func pin(_ clip: Clip) {
        guard deletion == nil else { return }
        guard let i = history.items.firstIndex(where: { $0.id == clip.id }) else { return }
        if history.items[i].pinned { apply(.unpin(clip.id)); return }
        history.items[i].pinned = true
        selected = clip.id
        commit()
    }
    func remove(_ clip: Clip) {
        guard deletion == nil else { return }
        limitError = ""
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
