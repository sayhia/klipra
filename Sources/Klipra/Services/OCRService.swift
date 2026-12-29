import Foundation
import ImageIO
import Vision

enum OCRService {
    /// Serial queue so batch image drops / rapid screenshots never spawn unbounded concurrent Vision ML pipelines.
    private static let ocrQueue = DispatchQueue(label: "com.local.klipra.ocr", qos: .utility)

    /// Normalizes raw OCR lines by trimming trailing whitespace and collapsing runs of empty lines.
    static func cleanRecognizedLines(_ lines: [String]) -> String? {
        var cleaned: [String] = []
        var previousWasEmpty = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if !previousWasEmpty && !cleaned.isEmpty {
                    cleaned.append("")
                    previousWasEmpty = true
                }
            } else {
                cleaned.append(trimmed)
                previousWasEmpty = false
            }
        }
        while cleaned.last == "" {
            cleaned.removeLast()
        }
        let result = cleaned.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    /// Performs local on-device OCR using Apple's Vision framework, reading image metadata and
    /// decoding entirely off the caller's executor.
    static func recognizeText(in imageURL: URL) async -> String? {
        await withCheckedContinuation { continuation in
            ocrQueue.async {
                guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil) else {
                    continuation.resume(returning: nil)
                    return
                }

                let handler: VNImageRequestHandler
                if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                   let width = props[kCGImagePropertyPixelWidth] as? Int,
                   let height = props[kCGImagePropertyPixelHeight] as? Int {
                    guard width >= 16, height >= 16 else {
                        continuation.resume(returning: nil)
                        return
                    }
                    handler = VNImageRequestHandler(url: imageURL, options: [:])
                } else if let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
                          cgImage.width >= 16, cgImage.height >= 16 {
                    handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                } else {
                    continuation.resume(returning: nil)
                    return
                }

                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "ja-JP", "en-US"]

                do {
                    try handler.perform([request])
                    let observations = request.results ?? []
                    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                    continuation.resume(returning: cleanRecognizedLines(lines))
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
