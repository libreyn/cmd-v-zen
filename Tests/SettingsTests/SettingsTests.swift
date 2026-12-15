import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import App

final class SettingsTests: XCTestCase {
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
