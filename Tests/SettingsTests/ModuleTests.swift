import XCTest
import SwiftUI
import ZenUI
import ZenModule
import ZenSystem
import ClipboardModule

final class ModuleTests: XCTestCase {
    @MainActor func testStandaloneLabelsWithoutPresentingTheWindow() {
        _ = NSApplication.shared
        let product = ClipboardModule().name
        let window = ZenSettingsWindow.make(product: product) { EmptyView() }
        defer { window.close() }
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(window.title, "ClipboardZen Settings")
        let menu = NSMenu()
        ZenStatusMenu.append(to: menu, product: product, target: window, settings: #selector(NSWindow.orderFront(_:)))
        XCTAssertEqual(menu.items.last?.title, "Quit ClipboardZen")
    }

    @MainActor func testInertRegistration() async throws {
        let module = ClipboardModule()
        let services = ZenServices(previewLogin: .off, trusted: false, updates: .unavailable)
        let host = try ZenModuleHost(modules: [module], services: services)
        XCTAssertEqual(module.id, "com.thezensuite.ClipboardZen")
        XCTAssertEqual(module.name, "ClipboardZen")
        XCTAssertEqual(module.legacyIDs, ["dev.chanjeon.ClipboardZen"])
        XCTAssertFalse(host.isEnabled(module.id))
        XCTAssertNil(host.settingsView(for: module.id))
        try await host.disable(module.id)
        await host.shutdown()
    }
}
