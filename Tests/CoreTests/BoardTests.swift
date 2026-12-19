import XCTest
import AppKit
import History
@testable import ClipboardModule

final class BoardTests: XCTestCase {
    let board = NSPasteboard.withUniqueName()
    override func tearDown() { board.releaseGlobally() }
    func read() -> Clip? {
        Board.read(board, source: "Notes", bundle: "test.notes", excluded: [])
    }
    func checkReplayMarkers(count: Int) {
        let items = board.pasteboardItems ?? []
        XCTAssertEqual(items.count, count)
        for item in items {
            XCTAssertTrue(item.types.contains(.init("org.clipboardzen.replay")))
            XCTAssertTrue(item.types.contains(.init("com.thezensuite.clipboardzen.replay")))
        }
        XCTAssertNil(read())
    }
    func testRichAndPlain() {
        let rtf = Data("sample".utf8)
        board.setString("Hello", forType: .string)
        board.setData(rtf, forType: .rtf)
        guard let clip = read() else { return XCTFail() }
        XCTAssertEqual(clip.data, rtf)
        XCTAssertTrue(Board.write(clip, to: board, plain: false))
        XCTAssertEqual(board.data(forType: .rtf), rtf)
        checkReplayMarkers(count: 1)
        XCTAssertTrue(Board.write(clip, to: board, plain: true))
        XCTAssertEqual(board.string(forType: .string), "Hello")
        XCTAssertNil(board.data(forType: .rtf))
    }
    func testFileReferences() {
        let urls = [URL(fileURLWithPath: "/bin/sh"), URL(fileURLWithPath: "/bin/ls")]
        board.writeObjects(urls as [NSURL])
        guard let clip = read() else { return XCTFail() }
        XCTAssertEqual(clip.paths, urls)
        XCTAssertTrue(Board.write(clip, to: board, plain: false))
        checkReplayMarkers(count: urls.count)
        XCTAssertEqual(board.readObjects(forClasses: [NSURL.self]) as? [URL], urls)
    }
    func testMissingFileDoesNotReplaceCurrentClipboard() {
        board.setString("Unchanged", forType: .string)
        let count = board.changeCount
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let clip = Clip(.files, "Missing", source: "Fixture", paths: [URL(fileURLWithPath: "/bin/sh"), missing])
        XCTAssertTrue(Board.writeFailure(clip, to: board, plain: false)?.contains("unavailable") == true)
        XCTAssertEqual(board.changeCount, count)
        XCTAssertEqual(board.string(forType: .string), "Unchanged")
    }

    func testConcealed() {
        board.setString("Test", forType: .string)
        board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        XCTAssertNil(read())
    }
    func testLink() {
        board.setString("https://example.com", forType: .string)
        XCTAssertEqual(read()?.kind, .link)
    }
    func testImage() {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 4, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let png = bitmap.representation(using: .png, properties: [:])!
        board.setData(png, forType: .png)
        guard let clip = read() else { return XCTFail() }
        XCTAssertEqual(clip.kind, .image)
        XCTAssertTrue(Board.write(clip, to: board, plain: false))
        XCTAssertEqual(board.data(forType: .png), png)
    }
}
