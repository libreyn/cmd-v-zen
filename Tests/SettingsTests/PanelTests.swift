import History
import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
@testable import ClipboardModule

final class PanelTests: XCTestCase {
    @MainActor
    func testReviewAndPausedViewsWithSyntheticClips() throws {
        let model = Model(defaults: nil, openVault: { _, _ in nil })
        let services = ZenServices(previewLogin: .off, trusted: false, updates: .unavailable)
        var pinned = Clip(.text, "Older sample", source: "Fixture")
        pinned.pinned = true
        pinned.date = Date().addingTimeInterval(-86400 * 10)
        model.history.items = [pinned, Clip(.text, "New sample", source: "Fixture")]
        model.capture = true
        model.pause(until: .distantFuture)
        model.pasteAction = .paste("Sample Editor")
        for dark in [false, true] {
            try render(ClipPicker(model: model), "paused", dark)
            model.pin(pinned)
            XCTAssertTrue(model.deletion?.isUnpin == true)
            try render(ClipPicker(model: model), "unpin", dark)
            model.deletion = nil
            model.apply(.clear(includePins: false))
            try render(Settings(model: model, services: services, initial: .secondary, applicationName: { _ in nil }),
                       "clear-unpinned", dark)
            model.deletion = nil
        }
    }

    @MainActor
    private func render<V: View>(_ view: V, _ name: String, _ dark: Bool) throws {
        let data = try ZenSnapshot.render(view, dark: dark)
        XCTAssertNotNil(NSImage(data: data))
        if let path = ProcessInfo.processInfo.environment["ZEN_SNAPSHOT_OUTPUT"], !path.isEmpty {
            let output = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            try data.write(to: output.appendingPathComponent(name + (dark ? "-dark.png" : "-light.png")))
        }
    }
}
