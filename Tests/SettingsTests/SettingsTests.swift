import ZenCompatibility
import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import ClipboardModule

final class SettingsTests: XCTestCase {
    func testRevocationCancelsPendingPasteBeforeWindowRead() throws {
        var trusted = true
        var reads = 0
        let permissions = ZenPermissions(check: { trusted }, prompt: { XCTFail() }, open: { _ in XCTFail() })
        let window = AXUIElementCreateApplication(getpid())
        let target = try XCTUnwrap(PasteTarget(app: .current) { reads += 1; return window })
        XCTAssertTrue(target.canPaste(using: permissions))
        trusted = false
        XCTAssertFalse(target.canPaste(using: permissions))
        XCTAssertEqual(reads, 2)
    }

    func testSettingsUseOnlyTheSelectedPreferences() throws {
        let domain = "SettingsTests." + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { preferences.removePersistentDomain(forName: domain) }
        preferences.set(true, forKey: "capture")
        preferences.set("example.editor", forKey: "excluded")
        let saved = Model(defaults: preferences)
        XCTAssertTrue(saved.capture)
        XCTAssertTrue(saved.ignoreSensitiveContent)
        saved.ignoreSensitiveContent = false
        XCTAssertFalse(Model(defaults: preferences).ignoreSensitiveContent)
        XCTAssertTrue(Model(defaults: nil).ignoreSensitiveContent)
        XCTAssertEqual(saved.excludedIDs, ["example.editor"])
        XCTAssertNil(preferences.persistentDomain(forName: domain)?["days"])
        saved.days = 14
        XCTAssertEqual(preferences.integer(forKey: "days"), 14)

        let preview = Model(defaults: nil)
        XCTAssertFalse(preview.capture)
        XCTAssertEqual(preview.days, 7)
        XCTAssertFalse(preview.excludedIDs.contains("example.editor"))
        preview.days = 30
        XCTAssertEqual(preferences.integer(forKey: "days"), 14)
        XCTAssertEqual(Model(defaults: nil).days, 7)
    }

    @MainActor
    func testSettingsInBothAppearances() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("References")
        let record = ProcessInfo.processInfo.environment["ZEN_RECORD_SNAPSHOTS"] == "1"
        let services = ZenServices(previewLogin: .on, trusted: true, updates: .automatic)
        // A fresh model has no reader or vault until start() is explicitly called.
        let model = Model(defaults: nil)
        let installed = ["com.apple.Passwords": "Passwords", "com.apple.keychainaccess": "Keychain Access"]
        for (tab, name) in [(ZenSection.primary, "clipboard"), (.secondary, "privacy"), (.system, "system")] {
            let view = Settings(model: model, services: services, initial: tab,
                                applicationName: { installed[$0] })
            do {
                try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
            } catch {
                // A light mismatch stops verify before the dark render. Keep both for CI review.
                if let path = ProcessInfo.processInfo.environment["ZEN_SNAPSHOT_OUTPUT"], !path.isEmpty {
                    let dark = URL(fileURLWithPath: path).appendingPathComponent(name + "-dark.png")
                    try ZenSnapshot.render(view, dark: true).write(to: dark, options: .atomic)
                }
                throw error
            }
        }
        XCTAssertTrue(model.history.items.isEmpty)
    }
}
