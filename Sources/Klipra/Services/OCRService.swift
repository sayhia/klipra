import AppKit
import Foundation
import Vision

enum OCRService {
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

    /// Performs local on-device OCR using Apple's Vision framework.
    static func recognizeText(in imageURL: URL) async -> String? {
        guard let image = NSImage(contentsOf: imageURL),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              cgImage.width >= 16, cgImage.height >= 16 else {
            return nil
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "ja-JP", "en-US"]

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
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
