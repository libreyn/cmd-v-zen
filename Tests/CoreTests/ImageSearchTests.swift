import AppKit
import CryptoKit
import History
import Vision
import XCTest
@testable import ClipboardModule

final class ImageSearchTests: XCTestCase {
    private let board = NSPasteboard.withUniqueName()
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let key = SymmetricKey(size: .bits256)

    override func tearDown() {
        board.releaseGlobally()
        try? FileManager.default.removeItem(at: root)
    }

    private func fixture(_ text: String, type: NSBitmapImageRep.FileType = .png) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 160,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 960, height: 160).fill()
        (text as NSString).draw(at: NSPoint(x: 36, y: 36), withAttributes: [
            .font: NSFont.systemFont(ofSize: 64), .foregroundColor: NSColor.black
        ])
        return try XCTUnwrap(bitmap.representation(using: type, properties: [:]))
    }

    @MainActor
    func testVisionReadsEnglishAndKoreanOnDevice() async throws {
        let korean = "\u{C2A4}\u{D0C0}\u{BC85}\u{C2A4}"
        for (word, type) in [("PINEAPPLE", NSBitmapImageRep.FileType.png), (korean, .tiff), ("Latte " + korean, .png)] {
            let data = try fixture(word, type: type)
            let text: String?
            do {
                text = try await ImageText.recognize(data)
            } catch {
                // Some virtual Macs cannot run even a stock Vision request. Only skip when
                // that independent control fails on the same input, never on a mismatch.
                do {
                    try VNImageRequestHandler(data: data).perform([VNRecognizeTextRequest()])
                } catch {
                    throw XCTSkip("System Vision control failed on this host: \(error as NSError)")
                }
                throw error
            }
            let compact = try XCTUnwrap(text).filter { !$0.isWhitespace }
            XCTAssertTrue(compact.localizedCaseInsensitiveContains(word.filter { !$0.isWhitespace }))
        }
    }

    private func makeModel(recognize: @escaping (Data) async throws -> String?) -> Model {
        Model(defaults: nil, openVault: { [self] _, _ in
            try Vault(root: root, bundle: "fixture") { _, _ in key }
        }, recognize: recognize, makeReader: { [self] in ClipboardReader(board) })
    }

    @MainActor
    private func waitFor(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !ready() {
            guard ContinuousClock.now < deadline else { throw CocoaError(.coderValueNotFound) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    func testCaptureSearchReplayAndReopenEncryptedImage() async throws {
        let data = try fixture("BLUEBERRY")
        let model = makeModel { input in
            XCTAssertEqual(input, data)
            return "BLUEBERRY"
        }
        model.setRecording(true)
        func copy() {
            board.clearContents()
            XCTAssertTrue(board.setData(data, forType: .png))
            model.poll(now: Date()) { ("Canvas", "test.canvas") }
        }
        copy()
        model.query = "blueberry canvas"
        model.filter = "Images"
        try await waitFor { model.current != nil }
        let image = try XCTUnwrap(model.current)
        XCTAssertEqual(image.kind, .image)
        XCTAssertEqual(image.text, "Image · 960 × 160")
        model.pin(image)
        copy()
        XCTAssertEqual(model.results.map(\.id), [image.id])
        XCTAssertTrue(try XCTUnwrap(model.current).pinned)
        XCTAssertTrue(Board.write(image, to: board, plain: false))
        XCTAssertEqual(board.data(forType: .png), data)
        XCTAssertNil(board.string(forType: .string))
        model.finish()

        let vault = try Vault(root: root, bundle: "fixture") { _, _ in key }
        let archive = try Data(contentsOf: vault.location)
        XCTAssertNil(archive.range(of: Data("BLUEBERRY".utf8)))
        let reopened = makeModel { _ in XCTFail("Already indexed"); return nil }
        defer { reopened.finish() }
        reopened.setRecording(true)
        reopened.query = "blueberry canvas"
        reopened.filter = "Pinned"
        XCTAssertEqual(reopened.current?.id, image.id)
        reopened.setRecording(false)
        reopened.remove(try XCTUnwrap(reopened.current))
        XCTAssertTrue(try vault.load().items.isEmpty)
    }

    @MainActor
    func testBackfillPreservesSelectionAndContentBudgetAndSkipsFailures() async throws {
        let vault = try Vault(root: root, bundle: "fixture") { _, _ in key }
        var history = History()
        let existing = Clip(.text, "Sample", source: "Test")
        history.insert(existing)
        history.insert(Clip(.image, "Image", source: "Test", data: Data([1])))
        history.insert(Clip(.image, "Image", source: "Test", data: Data([2])))
        let bytes = history.items.map(\.bytes)
        try history.sealed(key: key).write(to: vault.location)
        let model = makeModel { data in
            guard data == Data([1]) else { throw CocoaError(.featureUnsupported) }
            return "Sample " + String(repeating: "A", count: 9000)
        }
        defer { model.finish() }
        XCTAssertTrue(model.loadHistory(create: false))
        XCTAssertTrue(model.history.items.allSatisfy { $0.imageText == nil })
        model.query = "Sample"
        model.setRecording(true)
        try await waitFor { model.results.count == 2 }
        XCTAssertEqual(model.current?.id, existing.id)
        XCTAssertEqual(model.results.first?.imageText?.count, 4096)
        XCTAssertEqual(model.history.items.map(\.bytes), bytes)
        XCTAssertNil(model.history.items.first?.imageText)
        model.query = "Image Test"
        let fallback = try XCTUnwrap(model.results.first)
        XCTAssertTrue(Board.write(fallback, to: board, plain: false))
        XCTAssertEqual(board.data(forType: .tiff), Data([2]))
    }

    @MainActor
    func testPausingCancelsRecognitionAndResumeRetries() async throws {
        let started = expectation(description: "In progress")
        let cancelled = expectation(description: "Cancelled on pause")
        var attempts = 0
        let model = makeModel { @MainActor _ in
            attempts += 1
            if attempts == 1 {
                started.fulfill()
                do {
                    try await Task.sleep(for: .seconds(10))
                    XCTFail("Request should be cancelled")
                } catch {
                    cancelled.fulfill()
                }
                return "Stale"
            }
            return "Retry"
        }
        defer { model.finish() }
        model.setRecording(true)
        board.clearContents()
        XCTAssertTrue(board.setData(try fixture("Example"), forType: .png))
        model.poll(now: Date()) { ("Canvas", "test.canvas") }
        await fulfillment(of: [started], timeout: 3)
        model.pause(until: .distantFuture)
        await fulfillment(of: [cancelled], timeout: 3)
        XCTAssertNil(model.current?.imageText)
        model.resume()
        try await waitFor { model.current?.imageText == "Retry" }
        XCTAssertEqual(attempts, 2)
    }

    @MainActor
    func testExcludedPausedAndDeletedImagesCannotPublishResults() async throws {
        let started = expectation(description: "Recognition started")
        let completed = expectation(description: "Recognition completed after deletion")
        var release: CheckedContinuation<String?, Never>?
        let model = makeModel { @MainActor _ in
            let result = await withCheckedContinuation { continuation in
                release = continuation
                started.fulfill()
            }
            completed.fulfill()
            return result
        }
        defer { model.finish() }
        model.setRecording(true)
        let data = try fixture("Example")
        func copy(_ bundle: String) {
            board.clearContents()
            XCTAssertTrue(board.setData(data, forType: .png))
            model.poll(now: Date()) { ("Canvas", bundle) }
        }
        model.excluded = "test.private"
        copy("test.private")
        model.pause(until: .distantFuture)
        copy("test.paused")
        model.resume()
        XCTAssertTrue(model.history.items.isEmpty)
        copy("test.canvas")
        await fulfillment(of: [started], timeout: 3)
        model.remove(try XCTUnwrap(model.current))
        release?.resume(returning: "Discard")
        await fulfillment(of: [completed], timeout: 3)
        XCTAssertTrue(model.history.items.isEmpty)
        let vault = try Vault(root: root, bundle: "fixture") { _, _ in key }
        XCTAssertTrue(try vault.load().items.isEmpty)
    }
}
