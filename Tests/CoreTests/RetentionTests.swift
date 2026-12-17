import History
import XCTest
@testable import ClipboardModule

final class RetentionTests: XCTestCase {
    private let model = Model(defaults: nil, openVault: { _, _ in nil })
    private let small = Limits(days: 1, count: 1, megabytes: 1)

    private func clip(_ name: String, pinned: Bool = false, age: TimeInterval = 0, bytes: Int = 0) -> Clip {
        var item = Clip(.text, name, source: "Fixture", data: Data(count: bytes))
        item.pinned = pinned
        item.date = Date().addingTimeInterval(-age)
        return item
    }

    func testLimitCancelAndApprovalRecheckExactIDs() throws {
        let older = clip("Earlier", age: 60)
        let recent = clip("Recent")
        model.history.items = [recent, older]
        model.apply(.limits(small))
        XCTAssertEqual(model.deletion?.removed, [older.id])
        model.deletion = nil
        XCTAssertEqual(model.history.items.map(\.id), [recent.id, older.id])
        XCTAssertEqual(model.limits, Limits(days: 7, count: 200, megabytes: 50))
        model.apply(.limits(small))
        let other = clip("Other", age: 60)
        model.history.items = [recent, other]
        let stale = try XCTUnwrap(model.deletion)
        model.confirmDeletion(stale)
        model.confirmDeletion(stale)
        XCTAssertEqual(model.deletion?.removed, [other.id])
        XCTAssertEqual(model.limit, 200)
        model.confirmDeletion(try XCTUnwrap(model.deletion))
        XCTAssertEqual(model.limits, small)
        XCTAssertEqual(model.history.items.map(\.id), [recent.id])
    }

    func testPinsBlockOversizedReductionAndSurviveExistingOverage() {
        let pin = clip("Pinned", pinned: true, bytes: small.bytes)
        model.history.items = [pin]
        model.apply(.limits(small))
        XCTAssertEqual(model.size, 50)
        XCTAssertNil(model.deletion)
        XCTAssertFalse(model.limitError.isEmpty)
        model.history.trim(to: small, now: Date())
        XCTAssertEqual(model.history.items.map(\.id), [pin.id])
    }

    func testUnpinExpiredRequiresExplicitConfirmation() throws {
        let old = clip("Old", pinned: true, age: 8 * 86400)
        let recent = clip("Recent")
        model.history.items = [old, recent]
        model.pin(old)
        XCTAssertEqual(model.deletion?.removed, [old.id])
        XCTAssertTrue(model.history.items[0].pinned)
        model.deletion = nil
        model.pin(old)
        model.confirmDeletion(try XCTUnwrap(model.deletion))
        XCTAssertEqual(model.history.items.map(\.id), [recent.id])
        model.pin(recent)
        model.pin(recent)
        XCTAssertNil(model.deletion)
        XCTAssertFalse(model.history.items[0].pinned)
    }

    func testUnpinCanDisplaceAnotherClipAtTheCountLimit() throws {
        let pin = clip("Recent", pinned: true)
        let older = clip("Earlier", age: 90)
        model.limit = 1
        model.history.items = [pin, older]
        model.pin(pin)
        let review = try XCTUnwrap(model.deletion)
        XCTAssertEqual(review.removed, [older.id])
        XCTAssertEqual(review.pins, 0)
        XCTAssertTrue(review.explanation.contains("make room"))
        model.confirmDeletion(review)
        XCTAssertEqual(model.history.items.map(\.id), [pin.id])
        XCTAssertTrue(model.history.items.first?.pinned == false)
    }

    func testSizeReductionPreservesPinAndPreviewsUnpinnedLoss() throws {
        let pin = clip("Pin", pinned: true, bytes: small.bytes - 4)
        let recent = clip("Large")
        model.history.items = [pin, recent]
        model.apply(.limits(small))
        XCTAssertEqual(model.deletion?.removed, [recent.id])
        XCTAssertEqual(model.deletion?.pins, 0)
        model.confirmDeletion(try XCTUnwrap(model.deletion))
        XCTAssertEqual(model.history.items.map(\.id), [pin.id])
    }
}
