import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers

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

    private func normalizedAlt(for title: String, format: DataURIFormat) -> String {
        var safeAlt = title
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if safeAlt.isEmpty { return "image" }
        switch format {
        case .htmlImg:
            safeAlt = safeAlt
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
        case .markdown:
            safeAlt = safeAlt
                .replacingOccurrences(of: "[", with: "\\[")
                .replacingOccurrences(of: "]", with: "\\]")
        default:
            safeAlt = safeAlt.replacingOccurrences(of: "\"", with: "")
        }
        return safeAlt.isEmpty ? "image" : safeAlt
    }

    func formatted(as format: DataURIFormat, title: String) -> String {
        let alt = normalizedAlt(for: title, format: format)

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
        let alt = normalizedAlt(for: title, format: format)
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

        let alt = normalizedAlt(for: title, format: format)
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
        if let gpuImage = Self.gpuCIContext.createCGImage(transformed, from: transformed.extent) {
            cgImage = gpuImage
        } else {
            cgImage = Self.softwareCIContext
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
        guard pixelSize > 96 else { return nil }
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

    /// Extracts a backing CGImage directly when available, avoiding large uncompressed TIFF round-trips.
    private static func extractCGImage(from image: NSImage) -> CGImage? {
        if let direct = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return direct
        }
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.cgImage
    }

    /// Downscales an image by `scale` (e.g. 0.5 for Retina 2x -> 1x) and returns PNG data + NSImage.
    static func resizedImage(_ image: NSImage, scale: CGFloat) -> NSImage? {
        let clamped = max(0.1, min(scale, 2.0))
        guard let cgSource = extractCGImage(from: image) else { return nil }
        let targetW = max(1, Int(round(CGFloat(cgSource.width) * clamped)))
        let targetH = max(1, Int(round(CGFloat(cgSource.height) * clamped)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let resizedCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: resizedCG, size: NSSize(width: targetW, height: targetH))
    }

    /// Converts an NSImage into compressed JPEG data directly via ImageIO.
    static func jpegData(from image: NSImage, quality: CGFloat = 0.82) -> Data? {
        guard let cgSource = extractCGImage(from: image) else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, cgSource, options)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    /// Rotates an NSImage 90 degrees clockwise using pure CoreGraphics (headless-safe).
    static func rotatedImage90Clockwise(_ image: NSImage) -> NSImage? {
        guard let cgSource = extractCGImage(from: image) else { return nil }
        let srcW = cgSource.width
        let srcH = cgSource.height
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
        guard let cgSource = extractCGImage(from: image) else { return nil }
        let width = cgSource.width
        let height = cgSource.height
        guard width > 0, height > 0 else { return nil }

        // Desaturate in premultiplied RGBA so transparent pixels (icons, rounded screenshots, window shadows)
        // keep their alpha channel intact instead of compositing onto opaque black.
        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: rgbSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: width, height: height))

        var i = 0
        while i < pixels.count {
            let alpha = Int(pixels[i + 3])
            if alpha == 0 {
                pixels[i] = 0
                pixels[i + 1] = 0
                pixels[i + 2] = 0
            } else {
                // Luminance is linear, so weighted sum on premultiplied channels remains premultiplied.
                let r: Int = 77 * Int(pixels[i])
                let g: Int = 150 * Int(pixels[i + 1])
                let b: Int = 29 * Int(pixels[i + 2])
                let weighted: Int = (r + g + b + 128) >> 8
                let luma = UInt8(min(alpha, weighted))
                pixels[i] = luma
                pixels[i + 1] = luma
                pixels[i + 2] = luma
            }
            i += 4
        }
        guard let finalCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: finalCG, size: NSSize(width: width, height: height))
    }

    /// Flips an NSImage horizontally or vertically using pure CoreGraphics (headless-safe).
    static func flippedImage(_ image: NSImage, horizontal: Bool) -> NSImage? {
        guard let cgSource = extractCGImage(from: image) else { return nil }
        let width = cgSource.width
        let height = cgSource.height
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
    private static let gpuCIContext = CIContext()
    private static let softwareCIContext = CIContext(options: [.useSoftwareRenderer: true])
    private static let svgViewBoxRegex = try? NSRegularExpression(
        pattern: #"viewBox\s*=\s*["']\s*[-+]?\d*\.?\d+[\s,]+[-+]?\d*\.?\d+[\s,]+(\d*\.?\d+)[\s,]+(\d*\.?\d+)\s*["']"#,
        options: [.caseInsensitive]
    )
    private static let svgWidthRegex = try? NSRegularExpression(
        pattern: #"\bwidth\s*=\s*["'](\d+(?:\.\d+)?)(?:px)?["']"#,
        options: [.caseInsensitive]
    )
    private static let svgHeightRegex = try? NSRegularExpression(
        pattern: #"\bheight\s*=\s*["'](\d+(?:\.\d+)?)(?:px)?["']"#,
        options: [.caseInsensitive]
    )

    static func extractSVGDimensions(from svgMarkup: String) -> String? {
        // Inspect ONLY the root `<svg ...>` opening tag so child `<rect>` / `<symbol>` attributes never override it.
        guard let openStart = svgMarkup.range(of: "<svg", options: [.caseInsensitive]),
              let openEnd = svgMarkup[openStart.lowerBound...].firstIndex(of: ">") else {
            return nil
        }
        let header = String(svgMarkup[openStart.lowerBound...openEnd])
        let range = NSRange(header.startIndex..<header.endIndex, in: header)
        if let vbRegex = Self.svgViewBoxRegex,
           let match = vbRegex.firstMatch(in: header, range: range),
           let wRange = Range(match.range(at: 1), in: header),
           let hRange = Range(match.range(at: 2), in: header),
           let w = Double(header[wRange]),
           let h = Double(header[hRange]),
           w > 0, h > 0 {
            let wStr = w.rounded() == w ? "\(Int(w))" : String(format: "%.1f", w)
            let hStr = h.rounded() == h ? "\(Int(h))" : String(format: "%.1f", h)
            return "\(wStr) × \(hStr)"
        }

        if let wRegex = Self.svgWidthRegex,
           let hRegex = Self.svgHeightRegex,
           let wm = wRegex.firstMatch(in: header, range: range),
           let hm = hRegex.firstMatch(in: header, range: range),
           let wr = Range(wm.range(at: 1), in: header),
           let hr = Range(hm.range(at: 1), in: header),
           let w = Double(header[wr]),
           let h = Double(header[hr]),
           w > 0, h > 0 {
            return "\(header[wr]) × \(header[hr])"
        }
        return nil
    }

    private final class DominantPaletteBox: NSObject {
        let colors: [ParsedColor]

        init(colors: [ParsedColor]) {
            self.colors = colors
        }
    }

    private static let dominantPaletteCache: NSCache<NSString, DominantPaletteBox> = {
        let cache = NSCache<NSString, DominantPaletteBox>()
        cache.countLimit = 128
        return cache
    }()

    private static let paletteThumbnailOptions: CFDictionary = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 96,
        kCGImageSourceShouldCacheImmediately: false
    ] as CFDictionary

    private static func dominantPaletteCacheKey(for imageURL: URL, maxColors: Int) -> NSString? {
        let path = imageURL.path
        guard !path.isEmpty else { return nil }
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        return "\(path)#\(maxColors)#\(st.st_size)#\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)" as NSString
    }

    /// Returns a previously computed dominant palette when the backing image file is unchanged.
    static func cachedDominantColors(from imageURL: URL, maxColors: Int = 5) -> [ParsedColor]? {
        guard maxColors > 0, let key = dominantPaletteCacheKey(for: imageURL, maxColors: maxColors) else {
            return nil
        }
        return dominantPaletteCache.object(forKey: key)?.colors
    }

    /// Extracts up to `maxColors` visually distinct dominant colors by decoding directly at thumbnail scale.
    static func extractDominantColors(from imageURL: URL, maxColors: Int = 5) -> [ParsedColor] {
        guard maxColors > 0 else { return [] }
        let cacheKey = dominantPaletteCacheKey(for: imageURL, maxColors: maxColors)
        if let cacheKey, let cached = dominantPaletteCache.object(forKey: cacheKey) {
            return cached.colors
        }

        guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, paletteThumbnailOptions) else {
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

        // Quantize into 4-bit RGB buckets (16x16x16), un-premultiplying translucent pixels
        struct Bucket {
            var count: Int = 0
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
        }
        var buckets: [Int: Bucket] = [:]

        for i in stride(from: 0, to: pixelBuffer.count, by: 4) {
            let a = Int(pixelBuffer[i + 3])
            guard a > 120 else { continue }
            var r = Int(pixelBuffer[i])
            var g = Int(pixelBuffer[i + 1])
            var b = Int(pixelBuffer[i + 2])
            if a < 255 {
                r = min(255, (r * 255 + (a >> 1)) / a)
                g = min(255, (g * 255 + (a >> 1)) / a)
                b = min(255, (b * 255 + (a >> 1)) / a)
            }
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
        if let cacheKey {
            dominantPaletteCache.setObject(DominantPaletteBox(colors: picked), forKey: cacheKey)
        }
        return picked
    }

    struct CachedFileMetadata {
        let exists: Bool
        let formattedSize: String?
    }

    private final class CachedFileMetadataBox: NSObject {
        let metadata: CachedFileMetadata
        let timestamp: CFAbsoluteTime

        init(metadata: CachedFileMetadata, timestamp: CFAbsoluteTime) {
            self.metadata = metadata
            self.timestamp = timestamp
        }
    }

    private static let fileIconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 160
        return cache
    }()

    private static let fileMetadataCache: NSCache<NSString, CachedFileMetadataBox> = {
        let cache = NSCache<NSString, CachedFileMetadataBox>()
        cache.countLimit = 200
        return cache
    }()

    /// Returns a cached Finder icon for a local path to avoid repeated synchronous LaunchServices lookups on redraw.
    static func cachedFileIcon(forPath path: String) -> NSImage {
        let key = (path.isEmpty ? "__klipra_empty_path__" : path) as NSString
        if let cached = fileIconCache.object(forKey: key) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: path)
        fileIconCache.setObject(icon, forKey: key)
        return icon
    }

    /// Returns cached existence and formatted file size with a short TTL to avoid per-frame filesystem checks.
    static func cachedFileMetadata(forPath path: String, ttl: TimeInterval = 5.0) -> CachedFileMetadata {
        guard !path.isEmpty else {
            return CachedFileMetadata(exists: false, formattedSize: nil)
        }
        let key = path as NSString
        let now = CFAbsoluteTimeGetCurrent()
        if ttl > 0, let box = fileMetadataCache.object(forKey: key) {
            let effectiveTTL = box.metadata.exists ? ttl : min(ttl, 1.5)
            if (now - box.timestamp) < effectiveTTL {
                return box.metadata
            }
        }
        let metadata: CachedFileMetadata
        var st = stat()
        if stat(path, &st) == 0 {
            let isDirectory = (st.st_mode & S_IFMT) == S_IFDIR
            let sizeText: String? = (!isDirectory && st.st_size > 0)
                ? ByteCountFormatter.string(fromByteCount: Int64(st.st_size), countStyle: .file)
                : nil
            metadata = CachedFileMetadata(exists: true, formattedSize: sizeText)
        } else {
            metadata = CachedFileMetadata(exists: false, formattedSize: nil)
        }
        fileMetadataCache.setObject(CachedFileMetadataBox(metadata: metadata, timestamp: now), forKey: key)
        return metadata
    }

    /// Returns a human-readable disk size string (e.g. "342 KB") for a local media file.
    static func formattedFileSize(at url: URL) -> String? {
        cachedFileMetadata(forPath: url.path).formattedSize
    }
}
