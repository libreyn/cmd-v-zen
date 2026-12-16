import AppKit
import XCTest
@testable import ClipboardModule

final class PasteTargetTests: XCTestCase {
    // Distinct opaque AX handles model window identity without querying user apps.
    func testMissingWindowStaysCopyOnly() {
        XCTAssertNil(PasteTarget(app:.current) { nil })
        XCTAssertNil(PasteTarget.capture(nil))
        XCTAssertNil(PasteTarget.capture(.current))
    }

    func testWindowChangedInSameApp() throws {
        var focus: AXUIElement? = AXUIElementCreateApplication(getpid())
        let target = try XCTUnwrap(PasteTarget(app:.current) { focus })
        XCTAssertTrue(target.windowStillFocused)
        focus = AXUIElementCreateSystemWide()
        XCTAssertFalse(target.windowStillFocused)
        focus = nil
        XCTAssertFalse(target.windowStillFocused)
    }

    func testFreshHandleForOriginalTargetStillMatches() throws {
        let target = try XCTUnwrap(PasteTarget(app:.current) { AXUIElementCreateApplication(getpid()) })
        XCTAssertTrue(target.windowStillFocused)
    }
}
