import XCTest
import ZenCompatibility
@testable import ClipboardModule

final class PastePolicyTests: XCTestCase {
    func testAccessGuidanceAndTargetAvailability() {
        for os in [ZenOSVersion(14), .init(15), .init(26), .init(27), .init(27, 2), .init(27, 3), .init(99)] {
            let hint = PasteAction.permissionHint(on: os)
            XCTAssertTrue(hint.contains("⌘V"))
            XCTAssertEqual(hint.contains("System & App Protection Override"), os == .init(27, 3))
        }
        XCTAssertEqual(PasteAction.resolve(name: "Editor", trusted: true, windowVerified: true).title, "Paste to Editor")
        XCTAssertEqual(PasteAction.resolve(name: "Editor", trusted: false, windowVerified: true), .copy(.permission))
        XCTAssertEqual(PasteAction.resolve(name: "Other", trusted: true, windowVerified: false), .copy(.noWindow))
        XCTAssertEqual(PasteAction.resolve(name: nil, trusted: true, windowVerified: true), .copy(.noWindow))
    }

    func testScopedAccessAndRevocation() {
        var allowed = true
        var focused = true
        var active = true
        var matches = true
        var held = false
        func evaluate(_ attempts: Int = 1, duringRead: () -> Void = {}) -> PasteDecision {
            PasteDecision.evaluate(attempts: attempts, clipboardMatches: { matches }, active: { active },
                                   modifiersHeld: { held }, trusted: { allowed },
                                   focused: { duringRead(); return focused })
        }
        XCTAssertEqual(evaluate(), .send)
        focused = false
        XCTAssertEqual(evaluate(), .cancel(.changedWindow))
        focused = true
        XCTAssertEqual(evaluate { allowed = false }, .cancel(.permission))
        XCTAssertEqual(evaluate { XCTFail("No AX read after revocation") }, .cancel(.permission))
        allowed = true
        XCTAssertEqual(evaluate { active = false }, .cancel(.changedWindow))
        active = true
        XCTAssertEqual(evaluate { matches = false }, .cancel(.changedClipboard))
        XCTAssertFalse(PasteAction.Reason.changedClipboard.feedback.contains("⌘V"))
        matches = true
        held = true
        XCTAssertEqual(evaluate(), .wait)
        XCTAssertEqual(evaluate(0), .cancel(.heldKeys))
        held = false
        XCTAssertEqual(evaluate(), .send)
    }
}
