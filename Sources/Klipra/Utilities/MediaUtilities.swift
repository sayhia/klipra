import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

enum DataURIFormat: String, CaseIterable, Identifiable {
    case dataURI
    case htmlImg
    case cssURL
    case markdown
    case rawBase64

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .dataURI: return "Data URI"
        case .htmlImg: return "HTML"
        case .cssURL: return "CSS"
        case .markdown: return "MD"
        case .rawBase64: return "Base64"
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .dataURI: return .dataURIFormatDataURI
        case .htmlImg: return .dataURIFormatHTML
        case .cssURL: return .dataURIFormatCSS
        case .markdown: return .dataURIFormatMarkdown
        case .rawBase64: return .dataURIFormatRawBase64
        }
    }
}

struct DataURIPayload: Equatable {
    let mimeType: String
    let rawBase64: String
    let originalByteCount: Int

    var dataURI: String {
        "data:\(mimeType);base64,\(rawBase64)"
    }

    var formattedByteSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(originalByteCount), countStyle: .file)
    }

    private func normalizedAlt(for title: String) -> String {
        let safeAlt = title
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return safeAlt.isEmpty ? "image" : safeAlt
    }

    func formatted(as format: DataURIFormat, title: String) -> String {
        let alt = normalizedAlt(for: title)

        switch format {
        case .dataURI:
            return dataURI
        case .htmlImg:
            return "<img src=\"\(dataURI)\" alt=\"\(alt)\" />"
        case .cssURL:
            return "background-image: url(\"\(dataURI)\");"
        case .markdown:
            return "![\(alt)](\(dataURI))"
        case .rawBase64:
            return rawBase64
        }
    }

    /// Computes exact formatted character count in O(1) without allocating multi-MB strings.
    func formattedCharacterCount(for format: DataURIFormat, title: String) -> Int {
        let dataURILength = 5 + mimeType.count + 8 + rawBase64.count // "data:" + mime + ";base64," + base64
        let alt = normalizedAlt(for: title)
        switch format {
        case .dataURI:
            return dataURILength
        case .htmlImg:
            return 10 + dataURILength + 7 + alt.count + 4 // <img src=" + uri + " alt=" + alt + " />
        case .cssURL:
            return 23 + dataURILength + 3 // background-image: url(" + uri + ");
        case .markdown:
            return 2 + alt.count + 2 + dataURILength + 1 // ![ + alt + ]( + uri + )
        case .rawBase64:
            return rawBase64.count
        }
    }

    /// Compact preview snippet computed without materializing huge Base64 strings.
    func previewSnippet(for format: DataURIFormat, title: String, maxLength: Int = 180) -> String {
        let total = formattedCharacterCount(for: format, title: title)
        guard total > maxLength else {
            return formatted(as: format, title: title)
        }

        let alt = normalizedAlt(for: title)
        let prefix: String
        let suffix: String
        switch format {
        case .dataURI:
            prefix = "data:\(mimeType);base64,"
            suffix = ""
        case .htmlImg:
            prefix = "<img src=\"data:\(mimeType);base64,"
            suffix = "\" alt=\"\(alt)\" />"
        case .cssURL:
            prefix = "background-image: url(\"data:\(mimeType);base64,"
            suffix = "\");"
        case .markdown:
            prefix = "![\(alt)](data:\(mimeType);base64,"
            suffix = ")"
        case .rawBase64:
            prefix = ""
            suffix = ""
        }

        let headBudget = max(16, Int(Double(maxLength) * 0.72))
        let tailBudget = max(12, maxLength - headBudget - 5)

        let headBase64Count = max(0, headBudget - prefix.count)
        let head = prefix.count >= headBudget
            ? String(prefix.prefix(headBudget))
            : prefix + String(rawBase64.prefix(headBase64Count))

        let tailBase64Count = max(0, tailBudget - suffix.count)
        let tail = suffix.count >= tailBudget
            ? String(suffix.suffix(tailBudget))
            : String(rawBase64.suffix(tailBase64Count)) + suffix

        return "\(head) ... \(tail)"
    }
}

enum MediaUtilities {
    /// Generates a crisp, pixel-sharp QR code NSImage for any text or URL (up to 1500 chars).
    static func generateQRCode(
        from string: String,
        dimension: CGFloat = 240,
        correctionLevel: String = "M"
    ) -> NSImage? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 1500,
              let data = trimmed.data(using: .utf8) else {
            return nil
        }

        let validLevels: Set<String> = ["L", "M", "Q", "H"]
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = validLevels.contains(correctionLevel) ? correctionLevel : "M"

        guard let outputImage = filter.outputImage else { return nil }
        let extent = outputImage.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scale = max(1, floor(dimension / extent.width))
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        let cgImage: CGImage?
        if let gpuImage = CIContext().createCGImage(transformed, from: transformed.extent) {
            cgImage = gpuImage
        } else {
            cgImage = CIContext(options: [.useSoftwareRenderer: true])
                .createCGImage(transformed, from: transformed.extent)
        }

        if let cgImage {
            return NSImage(cgImage: cgImage, size: NSSize(width: dimension, height: dimension))
        }

        let rep = NSCIImageRep(ciImage: transformed)
        let nsImage = NSImage(size: NSSize(width: dimension, height: dimension))
        nsImage.addRepresentation(rep)
        return nsImage
    }

    /// Generates a high-resolution white-padded QR PNG ready for clipboard copy or saving to disk.
    static func generateExportableQRCodePNG(
        from string: String,
        pixelSize: Int = 640,
        correctionLevel: String = "M"
    ) -> Data? {
        guard let qr = generateQRCode(
            from: string,
            dimension: CGFloat(pixelSize - 96),
            correctionLevel: correctionLevel
        ) else {
            return nil
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        nsCtx.imageInterpolation = .none

        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)).fill()

        let inset: CGFloat = 48
        let target = NSRect(x: inset, y: inset, width: CGFloat(pixelSize) - inset * 2, height: CGFloat(pixelSize) - inset * 2)
        qr.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1.0)

        NSGraphicsContext.restoreGraphicsState()
        guard let cg = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    /// Builds a structured PNG Data URI payload from a local file URL.
    static func pngDataURIPayload(from fileURL: URL) -> DataURIPayload? {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return nil }
        return DataURIPayload(
            mimeType: "image/png",
            rawBase64: data.base64EncodedString(),
            originalByteCount: data.count
        )
    }

    /// Builds a structured SVG Data URI payload from raw SVG markup.
    static func svgDataURIPayload(from svgMarkup: String) -> DataURIPayload? {
        guard let data = svgMarkup.data(using: .utf8), !data.isEmpty else { return nil }
        return DataURIPayload(
            mimeType: "image/svg+xml",
            rawBase64: data.base64EncodedString(),
            originalByteCount: data.count
        )
    }

    static func pngDataURI(from fileURL: URL) -> String? {
        pngDataURIPayload(from: fileURL)?.dataURI
    }

    static func svgDataURI(from svgMarkup: String) -> String? {
        svgDataURIPayload(from: svgMarkup)?.dataURI
    }

    /// Downscales an image by `scale` (e.g. 0.5 for Retina 2x -> 1x) and returns PNG data + NSImage.
    static func resizedImage(_ image: NSImage, scale: CGFloat) -> NSImage? {
        let clamped = max(0.1, min(scale, 2.0))
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        let targetW = max(1, Int(round(CGFloat(bitmap.pixelsWide) * clamped)))
        let targetH = max(1, Int(round(CGFloat(bitmap.pixelsHigh) * clamped)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgSource = bitmap.cgImage else { return nil }

        ctx.interpolationQuality = .high
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let resizedCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: resizedCG, size: NSSize(width: targetW, height: targetH))
    }

    /// Converts an NSImage into compressed JPEG data.
    static func jpegData(from image: NSImage, quality: CGFloat = 0.82) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }

    /// Rotates an NSImage 90 degrees clockwise using pure CoreGraphics (headless-safe).
    static func rotatedImage90Clockwise(_ image: NSImage) -> NSImage? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let cgSource = bitmap.cgImage else { return nil }
        let srcW = bitmap.pixelsWide
        let srcH = bitmap.pixelsHigh
        guard srcW > 0, srcH > 0 else { return nil }

        let dstW = srcH
        let dstH = srcW
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: dstW,
            height: dstH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        // Rotate -90 deg (clockwise in CoreGraphics bottom-left coordinate space)
        ctx.translateBy(x: 0, y: CGFloat(dstH))
        ctx.rotate(by: -.pi / 2)
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: srcW, height: srcH))
        guard let rotatedCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: rotatedCG, size: NSSize(width: dstW, height: dstH))
    }

    /// Converts an NSImage to monochrome grayscale using pure CoreGraphics (headless-safe).
    static func grayscaleImage(_ image: NSImage) -> NSImage? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let cgSource = bitmap.cgImage else { return nil }
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        guard width > 0, height > 0 else { return nil }

        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let grayCtx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        grayCtx.interpolationQuality = .high
        grayCtx.draw(cgSource, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let grayCG = grayCtx.makeImage() else { return nil }

        // Render back into standard RGB bitmap so NSPasteboard PNG/TIFF consumers always render cleanly
        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        guard let rgbCtx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: rgbSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(cgImage: grayCG, size: NSSize(width: width, height: height))
        }
        rgbCtx.draw(grayCG, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let finalCG = rgbCtx.makeImage() else {
            return NSImage(cgImage: grayCG, size: NSSize(width: width, height: height))
        }
        return NSImage(cgImage: finalCG, size: NSSize(width: width, height: height))
    }

    /// Flips an NSImage horizontally or vertically using pure CoreGraphics (headless-safe).
    static func flippedImage(_ image: NSImage, horizontal: Bool) -> NSImage? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let cgSource = bitmap.cgImage else { return nil }
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        guard width > 0, height > 0 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        if horizontal {
            ctx.translateBy(x: CGFloat(width), y: 0)
            ctx.scaleBy(x: -1, y: 1)
        } else {
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let flippedCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: flippedCG, size: NSSize(width: width, height: height))
    }

    /// Extracts SVG vector dimensions (`W × H`) from `viewBox` or explicit `width`/`height` attributes.
    static func extractSVGDimensions(from svgMarkup: String) -> String? {
        let range = NSRange(svgMarkup.startIndex..<svgMarkup.endIndex, in: svgMarkup)
        if let vbRegex = try? NSRegularExpression(
            pattern: #"viewBox\s*=\s*["']\s*[-+]?\d*\.?\d+[\s,]+[-+]?\d*\.?\d+[\s,]+(\d*\.?\d+)[\s,]+(\d*\.?\d+)\s*["']"#,
            options: [.caseInsensitive]
        ),
           let match = vbRegex.firstMatch(in: svgMarkup, range: range),
           let wRange = Range(match.range(at: 1), in: svgMarkup),
           let hRange = Range(match.range(at: 2), in: svgMarkup),
           let w = Double(svgMarkup[wRange]),
           let h = Double(svgMarkup[hRange]),
           w > 0, h > 0 {
            let wStr = w.rounded() == w ? "\(Int(w))" : String(format: "%.1f", w)
            let hStr = h.rounded() == h ? "\(Int(h))" : String(format: "%.1f", h)
            return "\(wStr) × \(hStr)"
        }

        if let wRegex = try? NSRegularExpression(pattern: #"\bwidth\s*=\s*["'](\d+(?:\.\d+)?)(?:px)?["']"#, options: [.caseInsensitive]),
           let hRegex = try? NSRegularExpression(pattern: #"\bheight\s*=\s*["'](\d+(?:\.\d+)?)(?:px)?["']"#, options: [.caseInsensitive]),
           let wm = wRegex.firstMatch(in: svgMarkup, range: range),
           let hm = hRegex.firstMatch(in: svgMarkup, range: range),
           let wr = Range(wm.range(at: 1), in: svgMarkup),
           let hr = Range(hm.range(at: 1), in: svgMarkup) {
            return "\(svgMarkup[wr]) × \(svgMarkup[hr])"
        }
        return nil
    }

    /// Extracts up to `maxColors` visually distinct dominant colors from an image via fast quantized sampling.
    static func extractDominantColors(from imageURL: URL, maxColors: Int = 5) -> [ParsedColor] {
        guard let image = NSImage(contentsOf: imageURL),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return []
        }

        let sampleSize = 48
        var pixelBuffer = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixelBuffer,
            width: sampleSize,
            height: sampleSize,
            bitsPerComponent: 8,
            bytesPerRow: sampleSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        // Quantize into 5-bit RGB buckets (32x32x32)
        struct Bucket {
            var count: Int = 0
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
        }
        var buckets: [Int: Bucket] = [:]

        for i in stride(from: 0, to: pixelBuffer.count, by: 4) {
            let a = pixelBuffer[i + 3]
            guard a > 120 else { continue }
            let r = Int(pixelBuffer[i])
            let g = Int(pixelBuffer[i + 1])
            let b = Int(pixelBuffer[i + 2])
            let key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
            var bucket = buckets[key] ?? Bucket()
            bucket.count += 1
            bucket.rSum += Double(r)
            bucket.gSum += Double(g)
            bucket.bSum += Double(b)
            buckets[key] = bucket
        }

        let sorted = buckets.values.sorted { $0.count > $1.count }
        var picked: [ParsedColor] = []

        for bucket in sorted {
            guard picked.count < maxColors else { break }
            let c = ParsedColor(
                red: (bucket.rSum / Double(bucket.count)) / 255.0,
                green: (bucket.gSum / Double(bucket.count)) / 255.0,
                blue: (bucket.bSum / Double(bucket.count)) / 255.0,
                alpha: 1.0
            )
            // Keep visually distinct swatches
            let isTooClose = picked.contains { existing in
                let dr = existing.red - c.red
                let dg = existing.green - c.green
                let db = existing.blue - c.blue
                return (dr * dr + dg * dg + db * db) < 0.022
            }
            if !isTooClose {
                picked.append(c)
            }
        }
        return picked
    }

    /// Returns a human-readable disk size string (e.g. "342 KB") for a local media file.
    static func formattedFileSize(at url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64, size > 0 else {
            return nil
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
