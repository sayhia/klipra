import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

final class StorageManager {
    let baseDirectory: URL
    let mediaDirectory: URL
    let thumbnailsDirectory: URL
    private let clipsFileURL: URL
    private let clipsBackupFileURL: URL
    private let collectionsFileURL: URL
    private let settingsFileURL: URL
    private let ioQueue = DispatchQueue(label: "com.local.klipra.storage.io", qos: .utility)
    private let thumbnailCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 180
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()
    private let fullImageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()
    private let missingLock = NSLock()
    private var missingImageFilenames: Set<String> = []
    private var missingThumbnailFilenames: Set<String> = []

    private func isMarkedMissing(_ name: String, thumbnail: Bool) -> Bool {
        missingLock.lock()
        defer { missingLock.unlock() }
        return thumbnail ? missingThumbnailFilenames.contains(name) : missingImageFilenames.contains(name)
    }

    private func markMissing(_ name: String, thumbnail: Bool) {
        missingLock.lock()
        defer { missingLock.unlock() }
        if thumbnail {
            if missingThumbnailFilenames.count >= 256 { missingThumbnailFilenames.removeAll(keepingCapacity: true) }
            missingThumbnailFilenames.insert(name)
        } else {
            if missingImageFilenames.count >= 256 { missingImageFilenames.removeAll(keepingCapacity: true) }
            missingImageFilenames.insert(name)
        }
    }

    private func clearMissing(_ name: String, thumbnail: Bool) {
        missingLock.lock()
        defer { missingLock.unlock() }
        if thumbnail {
            missingThumbnailFilenames.remove(name)
        } else {
            missingImageFilenames.remove(name)
        }
    }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// Accessed strictly on `ioQueue` to avoid repeated encoder setup and cross-thread mutation.
    private let ioCompactEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(baseDirectory: URL? = nil) {
        let root: URL
        if let baseDirectory {
            root = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            root = appSupport.appendingPathComponent("Klipra", isDirectory: true)
            let legacyRoot = appSupport.appendingPathComponent("Supaste", isDirectory: true)
            let fm = FileManager.default
            if !fm.fileExists(atPath: root.path), fm.fileExists(atPath: legacyRoot.path) {
                try? fm.copyItem(at: legacyRoot, to: root)
            }
        }
        self.baseDirectory = root
        self.mediaDirectory = root.appendingPathComponent("Media", isDirectory: true)
        self.thumbnailsDirectory = root.appendingPathComponent("Thumbnails", isDirectory: true)
        self.clipsFileURL = root.appendingPathComponent("clips.json")
        self.clipsBackupFileURL = root.appendingPathComponent("clips.json.bak")
        self.collectionsFileURL = root.appendingPathComponent("collections.json")
        self.settingsFileURL = root.appendingPathComponent("settings.json")

        ensureDirectories()
    }

    private func ensureDirectories() {
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Clips Persistence

    /// True when the last `loadClips()` found history data it could not fully read. The unreadable file was
    /// preserved next to clips.json, so callers must not treat the result as the complete history
    /// (no demo seeding, no orphaned-media pruning: unread items may still reference media files).
    private(set) var lastClipsLoadWasIncomplete = false

    /// Decodes one array element, or records nil instead of failing the whole array.
    private struct LossyClip: Decodable {
        let item: ClipItem?
        init(from decoder: Decoder) throws {
            item = try? ClipItem(from: decoder)
        }
    }

    func loadClips() -> [ClipItem] {
        lastClipsLoadWasIncomplete = false
        let fm = FileManager.default
        let primaryData = try? Data(contentsOf: clipsFileURL)
        if let primaryData, let items = try? decoder.decode([ClipItem].self, from: primaryData) {
            return items
        }
        // Auto-recover from rotating .bak snapshot if primary JSON was corrupted
        let backupData = try? Data(contentsOf: clipsBackupFileURL)
        if let backupData, let recovered = try? decoder.decode([ClipItem].self, from: backupData) {
            if let primaryData, !primaryData.isEmpty {
                preserveUnreadableFile(clipsFileURL)
            }
            try? backupData.write(to: clipsFileURL, options: [.atomic])
            return recovered
        }

        let hasPrimary = primaryData.map { !$0.isEmpty } ?? false
        let hasBackup = backupData.map { !$0.isEmpty } ?? false
        guard hasPrimary || hasBackup else { return [] }

        // Neither file decodes as a whole (e.g. one malformed entry, or a newer build's clip type after a
        // downgrade). Keep every readable entry, and preserve the original files so nothing is lost when
        // the next save rotates clips.json into clips.json.bak.
        lastClipsLoadWasIncomplete = true
        let partial = [primaryData, backupData].lazy
            .compactMap { $0 }
            .compactMap { try? self.decoder.decode([LossyClip].self, from: $0) }
            .first
            .map { $0.compactMap(\.item) } ?? []
        if hasPrimary { preserveUnreadableFile(clipsFileURL) }
        if hasBackup, fm.fileExists(atPath: clipsBackupFileURL.path) { preserveUnreadableFile(clipsBackupFileURL) }
        return partial
    }

    /// Copies `url` to `<name>.unreadable-<timestamp>` in the same folder. Copy (not move) so a hard-linked
    /// `.bak` rotation can never act on the preserved file.
    private func preserveUnreadableFile(_ url: URL) {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let target = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).unreadable-\(stamp)")
        try? FileManager.default.copyItem(at: url, to: target)
    }

    func saveClips(_ clips: [ClipItem]) {
        let url = clipsFileURL
        let backupURL = clipsBackupFileURL
        ioQueue.sync {
            guard let data = try? self.ioCompactEncoder.encode(clips) else { return }
            Self.writeWithBackupRotation(data: data, primaryURL: url, backupURL: backupURL)
        }
    }

    func saveClipsAsync(_ clips: [ClipItem]) {
        let snapshot = clips
        let url = clipsFileURL
        let backupURL = clipsBackupFileURL
        ioQueue.async { [weak self] in
            guard let self, let data = try? self.ioCompactEncoder.encode(snapshot) else { return }
            Self.writeWithBackupRotation(data: data, primaryURL: url, backupURL: backupURL)
        }
    }

    private static func writeWithBackupRotation(data: Data, primaryURL: URL, backupURL: URL) {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: primaryURL.path),
           let size = attrs[.size] as? NSNumber,
           size.int64Value > 0 {
            let backupTmpURL = backupURL.appendingPathExtension("tmp")
            _ = unlink(backupTmpURL.path)
            let linked = link(primaryURL.path, backupTmpURL.path) == 0
            if linked || (try? fm.copyItem(at: primaryURL, to: backupTmpURL)) != nil {
                if rename(backupTmpURL.path, backupURL.path) != 0 {
                    _ = unlink(backupTmpURL.path)
                }
            }
        }
        try? data.write(to: primaryURL, options: [.atomic])
    }

    func waitForPendingWrites() {
        ioQueue.sync {}
    }

    // MARK: - Collections Persistence

    func loadCollections() -> [ClipCollection] {
        // Defaults only on first launch: a saved empty list means the user deleted every collection.
        guard let data = try? Data(contentsOf: collectionsFileURL) else {
            return ClipCollection.defaults
        }
        if let items = try? decoder.decode([ClipCollection].self, from: data) {
            return items
        }
        // Unreadable file: keep a copy before the defaults get saved over it.
        preserveUnreadableFile(collectionsFileURL)
        return ClipCollection.defaults
    }

    func saveCollections(_ collections: [ClipCollection]) {
        ensureDirectories()
        guard let data = try? encoder.encode(collections) else { return }
        try? data.write(to: collectionsFileURL, options: [.atomic])
    }

    // MARK: - Settings Persistence

    func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsFileURL),
              let settings = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    /// Blocking write; also waits for any earlier async settings write, since both run on the serial `ioQueue`.
    func saveSettings(_ settings: AppSettings) {
        ioQueue.sync {
            self.writeSettingsOnIOQueue(settings)
        }
    }

    /// Encodes and writes on `ioQueue`, keeping file I/O off the main thread.
    func saveSettingsAsync(_ settings: AppSettings) {
        ioQueue.async { [weak self] in
            self?.writeSettingsOnIOQueue(settings)
        }
    }

    /// Accessed strictly on `ioQueue`. Same pretty-printed format as before, so settings.json stays readable.
    private let ioSettingsEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private func writeSettingsOnIOQueue(_ settings: AppSettings) {
        ensureDirectories()
        guard let data = try? ioSettingsEncoder.encode(settings) else { return }
        try? data.write(to: settingsFileURL, options: [.atomic])
    }

    // MARK: - Media Storage

    struct SavedImageInfo {
        let imageFilename: String
        let thumbnailFilename: String
        let width: Int
        let height: Int
    }

    func saveImage(_ image: NSImage, id: UUID) -> SavedImageInfo? {
        let sourceCGImage: CGImage
        if let direct = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            sourceCGImage = direct
        } else if let tiffData = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiffData),
                  let fallback = rep.cgImage {
            sourceCGImage = fallback
        } else {
            return nil
        }

        let imageFilename = "\(id.uuidString).png"
        let thumbFilename = "\(id.uuidString)_thumb.jpg"

        let imageURL = mediaDirectory.appendingPathComponent(imageFilename)
        let thumbURL = thumbnailsDirectory.appendingPathComponent(thumbFilename)

        guard writeCGImage(sourceCGImage, to: imageURL, type: .png) else {
            return nil
        }
        clearMissing(imageFilename, thumbnail: false)
        fullImageCache.setObject(
            image,
            forKey: imageFilename as NSString,
            cost: sourceCGImage.width * sourceCGImage.height * 4
        )

        // Downscale via CGContext and encode directly via ImageIO (avoids TIFF round-trips and lockFocus)
        let thumbCGImage = resizedCGImage(sourceCGImage, maxDimension: 480)
        if writeCGImage(thumbCGImage, to: thumbURL, type: .jpeg, quality: 0.78) {
            clearMissing(thumbFilename, thumbnail: true)
        }
        let thumbImage = NSImage(
            cgImage: thumbCGImage,
            size: NSSize(width: thumbCGImage.width, height: thumbCGImage.height)
        )
        thumbnailCache.setObject(
            thumbImage,
            forKey: thumbFilename as NSString,
            cost: thumbCGImage.width * thumbCGImage.height * 4
        )

        return SavedImageInfo(
            imageFilename: imageFilename,
            thumbnailFilename: thumbFilename,
            width: sourceCGImage.width,
            height: sourceCGImage.height
        )
    }

    func imageURL(for filename: String) -> URL {
        mediaDirectory.appendingPathComponent(filename)
    }

    func thumbnailURL(for filename: String) -> URL {
        thumbnailsDirectory.appendingPathComponent(filename)
    }

    /// Clones stored image and optional thumbnail files directly on disk without decoding or re-encoding.
    func copyMedia(imageFilename: String, thumbnailFilename: String?, to newID: UUID) -> (imageFilename: String, thumbnailFilename: String?)? {
        let fm = FileManager.default
        let srcImageURL = mediaDirectory.appendingPathComponent(imageFilename)
        guard fm.fileExists(atPath: srcImageURL.path) else { return nil }
        let ext = srcImageURL.pathExtension.isEmpty ? "png" : srcImageURL.pathExtension
        let newImageFilename = "\(newID.uuidString).\(ext)"
        let dstImageURL = mediaDirectory.appendingPathComponent(newImageFilename)
        do {
            try fm.copyItem(at: srcImageURL, to: dstImageURL)
        } catch {
            return nil
        }
        clearMissing(newImageFilename, thumbnail: false)
        if let cached = fullImageCache.object(forKey: imageFilename as NSString) {
            fullImageCache.setObject(cached, forKey: newImageFilename as NSString, cost: estimatedByteCost(for: cached))
        }

        var newThumbFilename: String?
        if let thumbnailFilename {
            let srcThumbURL = thumbnailsDirectory.appendingPathComponent(thumbnailFilename)
            if fm.fileExists(atPath: srcThumbURL.path) {
                let thumbExt = srcThumbURL.pathExtension.isEmpty ? "jpg" : srcThumbURL.pathExtension
                let candidate = "\(newID.uuidString)_thumb.\(thumbExt)"
                let dstThumbURL = thumbnailsDirectory.appendingPathComponent(candidate)
                if (try? fm.copyItem(at: srcThumbURL, to: dstThumbURL)) != nil {
                    newThumbFilename = candidate
                    clearMissing(candidate, thumbnail: true)
                    if let cachedThumb = thumbnailCache.object(forKey: thumbnailFilename as NSString) {
                        thumbnailCache.setObject(cachedThumb, forKey: candidate as NSString, cost: estimatedByteCost(for: cachedThumb))
                    }
                }
            }
        }
        return (newImageFilename, newThumbFilename)
    }

    func loadImage(filename: String?) -> NSImage? {
        guard let filename else { return nil }
        let key = filename as NSString
        if let cached = fullImageCache.object(forKey: key) {
            return cached
        }
        guard !isMarkedMissing(filename, thumbnail: false) else { return nil }
        let decoded = Self.decodeFullImage(at: mediaDirectory.appendingPathComponent(filename))
        return cacheDecodedFullImage(decoded, filename: filename)
    }

    /// Returns the full-size image only if it is already decoded in memory; never touches disk.
    func cachedImage(filename: String?) -> NSImage? {
        guard let filename else { return nil }
        return fullImageCache.object(forKey: filename as NSString)
    }

    /// Reads and decodes the full-size image on a background queue, so large screenshots
    /// never block the main thread. Shares `fullImageCache` with `loadImage(filename:)`.
    func loadImageAsync(filename: String?) async -> NSImage? {
        guard let filename else { return nil }
        if let cached = fullImageCache.object(forKey: filename as NSString) {
            return cached
        }
        guard !isMarkedMissing(filename, thumbnail: false) else { return nil }
        let url = mediaDirectory.appendingPathComponent(filename)
        let decoded = await withCheckedContinuation { continuation in
            Self.decodeQueue.async {
                continuation.resume(returning: Self.decodeFullImage(at: url))
            }
        }
        // Another caller may have decoded the same file meanwhile; keep a single cached instance.
        if let cached = fullImageCache.object(forKey: filename as NSString) {
            return cached
        }
        return cacheDecodedFullImage(decoded, filename: filename)
    }

    private static let decodeQueue = DispatchQueue(
        label: "com.local.klipra.storage.decode",
        qos: .userInitiated,
        attributes: .concurrent
    )

    /// Decodes the file and pre-renders it into a native premultiplied BGRA bitmap, so the first on-screen
    /// draw is a plain copy. A plain `NSImage(contentsOf:)` (or even ImageIO's `ShouldCacheImmediately`)
    /// still leaves decoding / pixel-format conversion to the first draw, i.e. the main thread
    /// (measured ~150 ms for a 5K PNG, vs ~9 ms after pre-rendering).
    /// The point size follows the file's DPI, matching what `NSImage(contentsOf:)` reports.
    private static func decodeFullImage(at url: URL) -> (cgImage: CGImage, size: NSSize)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let lazyImage = CGImageSourceCreateImageAtIndex(
                source,
                0,
                [kCGImageSourceShouldCache: false] as CFDictionary
              ) else {
            return nil
        }
        let cgImage = renderedInNativeFormat(lazyImage) ?? lazyImage
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let dpiX = (properties?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 72
        let dpiY = (properties?[kCGImagePropertyDPIHeight] as? NSNumber)?.doubleValue ?? 72
        let size = NSSize(
            width: CGFloat(cgImage.width) * 72 / CGFloat(dpiX > 0 ? dpiX : 72),
            height: CGFloat(cgImage.height) * 72 / CGFloat(dpiY > 0 ? dpiY : 72)
        )
        return (cgImage, size)
    }

    /// Only for 8-bit RGB images: higher bit depths are left as-is so copy/export actions that reuse
    /// `fullImageCache` never lose precision. Keeps the source color space (e.g. Display P3 screenshots).
    private static func renderedInNativeFormat(_ image: CGImage) -> CGImage? {
        guard image.bitsPerComponent == 8,
              let space = image.colorSpace, space.model == .rgb,
              let ctx = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              ) else {
            return nil
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }

    private func cacheDecodedFullImage(_ decoded: (cgImage: CGImage, size: NSSize)?, filename: String) -> NSImage? {
        guard let decoded else {
            markMissing(filename, thumbnail: false)
            return nil
        }
        let image = NSImage(cgImage: decoded.cgImage, size: decoded.size)
        // Exact cost from the decoded bitmap.
        let cost = decoded.cgImage.bytesPerRow * decoded.cgImage.height
        fullImageCache.setObject(image, forKey: filename as NSString, cost: cost)
        return image
    }

    /// Loads both an `NSImage` (reusing `fullImageCache`) and its raw disk bytes in a single file read on cache miss.
    func loadImageWithRawData(filename: String) -> (image: NSImage?, data: Data?) {
        let key = filename as NSString
        let cached = fullImageCache.object(forKey: key)
        if cached == nil && isMarkedMissing(filename, thumbnail: false) {
            return (nil, nil)
        }
        let url = mediaDirectory.appendingPathComponent(filename)
        let rawData = try? Data(contentsOf: url, options: .mappedIfSafe)
        if let cached {
            return (cached, rawData)
        }
        guard let rawData else {
            markMissing(filename, thumbnail: false)
            return (nil, nil)
        }
        let decoded = NSImage(data: rawData)
        if let decoded {
            fullImageCache.setObject(decoded, forKey: key, cost: estimatedByteCost(for: decoded))
        }
        return (decoded, rawData)
    }

    /// - Parameter allowFullImageFallback: when the thumbnail file is missing, fall back to a synchronous
    ///   full-size load. Pass `false` from views that load the full image asynchronously themselves.
    func loadThumbnail(item: ClipItem, allowFullImageFallback: Bool = true) -> NSImage? {
        if let thumb = item.thumbnailFilename {
            let key = thumb as NSString
            if let cached = thumbnailCache.object(forKey: key) {
                return cached
            }
            if !isMarkedMissing(thumb, thumbnail: true) {
                if let img = NSImage(contentsOf: thumbnailsDirectory.appendingPathComponent(thumb)) {
                    thumbnailCache.setObject(img, forKey: key, cost: estimatedByteCost(for: img))
                    return img
                }
                markMissing(thumb, thumbnail: true)
            }
        }
        guard allowFullImageFallback else { return nil }
        return loadImage(filename: item.imageFilename)
    }

    func clearImageCaches() {
        thumbnailCache.removeAllObjects()
        fullImageCache.removeAllObjects()
        missingLock.lock()
        missingImageFilenames.removeAll()
        missingThumbnailFilenames.removeAll()
        missingLock.unlock()
    }

    private func estimatedByteCost(for image: NSImage) -> Int {
        // Only bitmap reps report real pixel counts. The NSCGImageSnapshotRep behind `NSImage(cgImage:size:)`
        // scales `pixelsWide/High` by the screen backing factor (2× on Retina → 4× cost), which made
        // MacBook-size screenshots exceed the 64 MB cache limit and get evicted immediately.
        if let rep = image.representations.first as? NSBitmapImageRep, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            return rep.pixelsWide * rep.pixelsHigh * 4
        }
        let w = max(1, Int(image.size.width))
        let h = max(1, Int(image.size.height))
        return w * h * 4
    }

    func deleteMedia(for item: ClipItem) {
        let fm = FileManager.default
        if let img = item.imageFilename {
            fullImageCache.removeObject(forKey: img as NSString)
            try? fm.removeItem(at: mediaDirectory.appendingPathComponent(img))
        }
        if let thumb = item.thumbnailFilename {
            thumbnailCache.removeObject(forKey: thumb as NSString)
            try? fm.removeItem(at: thumbnailsDirectory.appendingPathComponent(thumb))
        }
    }

    /// Removes any image or thumbnail files on disk that are no longer referenced by active clips.
    @discardableResult
    func pruneOrphanedMedia(keeping clips: [ClipItem]) -> Int {
        guard !lastClipsLoadWasIncomplete else { return 0 }
        let validImages = Set(clips.compactMap(\.imageFilename))
        let validThumbs = Set(clips.compactMap(\.thumbnailFilename))
        let snapshotTime = Date()
        return ioQueue.sync {
            removeOrphanedMedia(validImages: validImages, validThumbs: validThumbs, olderThan: snapshotTime)
        }
    }

    func pruneOrphanedMediaAsync(keeping clips: [ClipItem]) {
        guard !lastClipsLoadWasIncomplete else { return }
        let validImages = Set(clips.compactMap(\.imageFilename))
        let validThumbs = Set(clips.compactMap(\.thumbnailFilename))
        let snapshotTime = Date()
        ioQueue.async { [weak self] in
            _ = self?.removeOrphanedMedia(validImages: validImages, validThumbs: validThumbs, olderThan: snapshotTime)
        }
    }

    /// Files modified at or after `cutoff` are kept: they may belong to a clip captured after the keep-list
    /// snapshot was taken (images are written synchronously on the main thread while this runs on ioQueue).
    private func removeOrphanedMedia(validImages: Set<String>, validThumbs: Set<String>, olderThan cutoff: Date) -> Int {
        let fm = FileManager.default
        var removedCount = 0

        func sweep(_ directory: URL, keeping valid: Set<String>) {
            guard let files = try? fm.contentsOfDirectory(atPath: directory.path) else { return }
            for file in files where !valid.contains(file) {
                let url = directory.appendingPathComponent(file)
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                guard let modified, modified < cutoff else { continue }
                if (try? fm.removeItem(at: url)) != nil {
                    removedCount += 1
                }
            }
        }
        sweep(mediaDirectory, keeping: validImages)
        sweep(thumbnailsDirectory, keeping: validThumbs)
        return removedCount
    }

    func totalStorageSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: baseDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    func calculateTotalStorageSizeAsync(completion: @escaping @MainActor @Sendable (Int64) -> Void) {
        let root = baseDirectory
        ioQueue.async {
            let fm = FileManager.default
            var total: Int64 = 0
            if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) {
                for case let fileURL as URL in enumerator {
                    if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        total += Int64(size)
                    }
                }
            }
            let finalTotal = total
            Task { @MainActor in
                completion(finalTotal)
            }
        }
    }

    private func resizedCGImage(_ cgImage: CGImage, maxDimension: CGFloat) -> CGImage {
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        guard width > 0, height > 0 else { return cgImage }
        let ratio = min(maxDimension / width, maxDimension / height, 1.0)
        guard ratio < 1.0 else { return cgImage }
        let targetWidth = max(1, Int(floor(width * ratio)))
        let targetHeight = max(1, Int(floor(height * ratio)))
        let preferredSpace = cgImage.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let ctx = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: preferredSpace,
            bitmapInfo: bitmapInfo
        ) ?? CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        )
        guard let ctx else { return cgImage }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return ctx.makeImage() ?? cgImage
    }

    private func writeCGImage(_ cgImage: CGImage, to url: URL, type: UTType, quality: CGFloat? = nil) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            return false
        }
        let options: CFDictionary? = quality.map {
            [kCGImageDestinationLossyCompressionQuality: $0] as CFDictionary
        }
        CGImageDestinationAddImage(destination, cgImage, options)
        return CGImageDestinationFinalize(destination)
    }
}
