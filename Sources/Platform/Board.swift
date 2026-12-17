import AppKit
import History

enum Board {
    private static func replayItem() -> NSPasteboardItem {
        let item = NSPasteboardItem()
        for type in History.replayTypes {
            item.setString("1", forType: .init(type))
        }
        return item
    }

    static let maxSize = 10 * 1024 * 1024

    static func read(_ board: NSPasteboard, source: String, bundle: String, excluded: [String]) -> Clip? {
        let types = (board.pasteboardItems ?? []).flatMap { $0.types.map(\.rawValue) }
        guard History.allowed(types: types + (board.types ?? []).map(\.rawValue),
                              bundle: bundle, excluded: excluded) else { return nil }
        if let paths = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !paths.isEmpty {
            return Clip(.files, paths.map(\.lastPathComponent).joined(separator: ", "),
                        source: source, bundle: bundle, paths: paths)
        }
        if let image = board.data(forType: .png) ?? board.data(forType: .tiff) {
            guard image.count <= maxSize, let src = CGImageSourceCreateWithData(image as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
            return Clip(.image, "Image · \(w) × \(h)", source: source, bundle: bundle, data: image)
        }
        guard let text = board.string(forType: .string) ?? board.string(forType: .URL),
              text.utf8.count <= maxSize, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let link = (text.hasPrefix("https://") || text.hasPrefix("http://")) && !text.contains(where: \.isWhitespace)
        let rich = board.data(forType: .rtf)
        return Clip(link ? .link : .text, text, source: source, bundle: bundle,
                    data: (rich?.count ?? 0) + text.utf8.count <= maxSize ? rich : nil)
    }

    static func write(_ clip: Clip, to board: NSPasteboard, plain: Bool) -> Bool {
        writeFailure(clip, to: board, plain: plain) == nil
    }

    static func writeFailure(_ clip: Clip, to board: NSPasteboard, plain: Bool) -> String? {
        let item = replayItem()
        var items = [item]
        switch clip.kind {
        case .image:
            guard let data = clip.data else { return "Image unavailable." }
            item.setData(data, forType: data.starts(with: [137,80,78,71]) ? .png : .tiff)
        case .files:
            guard !clip.paths.isEmpty, clip.paths.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else {
                return "File unavailable. Check the original location or delete this clip."
            }
            items = clip.paths.map { path in
                let file = replayItem()
                file.setString(path.absoluteString, forType: .fileURL)
                return file
            }
        case .text, .link:
            item.setString(clip.text, forType: .string)
            if !plain {
                if let rich = clip.data { item.setData(rich, forType: .rtf) }
                if clip.kind == .link { item.setString(clip.text, forType: .URL) }
            }
        }
        board.clearContents()
        return board.writeObjects(items) ? nil : "Couldn’t copy. Select the clip again."
    }
}

// Timer ticks and opening the picker share a cursor. A skipped or protected
// change must not be reconsidered later with a different app as its source.
struct ClipboardReader {
    private let board: NSPasteboard
    private var change: Int

    init(_ board: NSPasteboard) {
        self.board = board
        change = board.changeCount
    }

    mutating func take(source: String?, bundle: String?, excluded: [String]) -> Clip? {
        let snapshot = board.changeCount
        guard change != snapshot else { return nil }
        change = snapshot
        guard let bundle, bundle != Bundle.main.bundleIdentifier, !excluded.contains(bundle),
              let clip = Board.read(board, source: source ?? bundle, bundle: bundle, excluded: excluded),
              board.changeCount == snapshot, clip.bytes <= Board.maxSize else { return nil }
        return clip
    }
}
