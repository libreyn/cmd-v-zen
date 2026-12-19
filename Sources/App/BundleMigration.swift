import Foundation

enum BundleMigration {
    // These IDs also select the history directory, Keychain service and module lock.
    static let current = "com.thezensuite.ClipboardZen"
    static let previous = "dev.chanjeon.ClipboardZen"
    private static let marker = "zenSuitePreferencesImported"
    private static let keys = [
        "days", "limit", "size", "center",
        "shortcut", "excluded", "capture", "SUEnableAutomaticChecks",
        "SUAutomaticallyUpdate", "SUSendProfileInfo"
    ]

    static func run(defaults: UserDefaults = .standard, source: String = previous, target: String = current) {
        let existing = defaults.persistentDomain(forName: target) ?? [:]
        guard existing[marker] == nil, let old = defaults.persistentDomain(forName: source) else { return }
        var result = [String: Any]()
        for key in keys where existing[key] == nil {
            result[key] = old[key]
        }
        if let text = result["excluded"] as? String {
            var ids = text.split(separator: ",").map(String.init)
            for (legacy, updated) in aliases where ids.contains(legacy) && !ids.contains(updated) {
                ids.append(updated)
            }
            result["excluded"] = ids.joined(separator: ",")
        }
        result[marker] = true
        defaults.setPersistentDomain(existing.merging(result) { current, _ in current }, forName: target)
    }

    // Users can update the three utilities independently.
    private static let aliases = [
        "io.github.chanjeon-dev.AltTabZen": "com.thezensuite.AltTabZen",
        "io.github.chanjeon-dev.BarZen": "com.thezensuite.BarZen"
    ]
}
