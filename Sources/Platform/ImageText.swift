import ImageIO
import Vision

enum ImageText {
    // This nonisolated async entry point keeps decoding and Vision off the UI actor.
    static func recognize(_ data: Data) async -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        if let supported = try? request.supportedRecognitionLanguages() {
            let languages = Bundle.preferredLocalizations(from: supported) + ["ko-KR", "en-US"]
            var seen = Set<String>()
            request.recognitionLanguages = languages.filter { supported.contains($0) && seen.insert($0).inserted }
        }

        return await withTaskCancellationHandler {
            autoreleasepool {
                guard !Task.isCancelled,
                      let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                          kCGImageSourceCreateThumbnailFromImageAlways: true,
                          kCGImageSourceCreateThumbnailWithTransform: true,
                          kCGImageSourceThumbnailMaxPixelSize: 3072
                      ] as CFDictionary), !Task.isCancelled else { return nil }
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    return request.results?.compactMap { $0.topCandidates(1).first?.string }
                        .joined(separator: "\n") ?? ""
                } catch {
                    return nil
                }
            }
        } onCancel: {
            request.cancel()
        }
    }
}
