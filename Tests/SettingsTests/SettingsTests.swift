import ZenCompatibility
import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import App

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

    @MainActor
    func testSettingsInBothAppearances() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("References")
        let record = ProcessInfo.processInfo.environment["ZEN_RECORD_SNAPSHOTS"] == "1"
        let services = ZenServices(previewLogin: .on, trusted: true, updates: .automatic)
        // A fresh model has no reader or vault until start() is explicitly called.
        let model = Model()
        for (tab, name) in [(ZenSection.primary, "clipboard"), (.secondary, "privacy"), (.system, "system")] {
            let view = Settings(model: model, services: services, initial: tab)
            try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
        }
        XCTAssertTrue(model.history.items.isEmpty)
    }
}
