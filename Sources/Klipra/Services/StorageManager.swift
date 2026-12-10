import AppKit
import Foundation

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

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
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

    func loadClips() -> [ClipItem] {
        if let data = try? Data(contentsOf: clipsFileURL),
           let items = try? decoder.decode([ClipItem].self, from: data) {
            return items
        }
        // Auto-recover from rotating .bak snapshot if primary JSON was corrupted
        if let backupData = try? Data(contentsOf: clipsBackupFileURL),
           let recovered = try? decoder.decode([ClipItem].self, from: backupData) {
            try? backupData.write(to: clipsFileURL, options: [.atomic])
            return recovered
        }
        return []
    }

    func saveClips(_ clips: [ClipItem]) {
        let compactEncoder = JSONEncoder()
        compactEncoder.dateEncodingStrategy = .iso8601
        guard let data = try? compactEncoder.encode(clips) else { return }
        Self.writeWithBackupRotation(data: data, primaryURL: clipsFileURL, backupURL: clipsBackupFileURL)
    }

    func saveClipsAsync(_ clips: [ClipItem]) {
        let snapshot = clips
        let url = clipsFileURL
        let backupURL = clipsBackupFileURL
        ioQueue.async {
            let localEncoder = JSONEncoder()
            localEncoder.dateEncodingStrategy = .iso8601
            guard let data = try? localEncoder.encode(snapshot) else { return }
            Self.writeWithBackupRotation(data: data, primaryURL: url, backupURL: backupURL)
        }
    }

    private static func writeWithBackupRotation(data: Data, primaryURL: URL, backupURL: URL) {
        let fm = FileManager.default
        if fm.fileExists(atPath: primaryURL.path) {
            if let existing = try? Data(contentsOf: primaryURL), !existing.isEmpty {
                try? existing.write(to: backupURL, options: [.atomic])
            }
        }
        try? data.write(to: primaryURL, options: [.atomic])
    }

    func waitForPendingWrites() {
        ioQueue.sync {}
    }

    // MARK: - Collections Persistence

    func loadCollections() -> [ClipCollection] {
        guard let data = try? Data(contentsOf: collectionsFileURL),
              let items = try? decoder.decode([ClipCollection].self, from: data),
              !items.isEmpty else {
            return ClipCollection.defaults
        }
        return items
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

    func saveSettings(_ settings: AppSettings) {
        ensureDirectories()
        guard let data = try? encoder.encode(settings) else { return }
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
        let bitmap: NSBitmapImageRep
        if let tiffData = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiffData) {
            bitmap = rep
        } else if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            bitmap = NSBitmapImageRep(cgImage: cgImage)
        } else {
            return nil
        }

        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }

        let imageFilename = "\(id.uuidString).png"
        let thumbFilename = "\(id.uuidString)_thumb.jpg"

        let imageURL = mediaDirectory.appendingPathComponent(imageFilename)
        let thumbURL = thumbnailsDirectory.appendingPathComponent(thumbFilename)

        do {
            try pngData.write(to: imageURL, options: [.atomic])
        } catch {
            return nil
        }

        // Create compact thumbnail (max 480px) and pre-warm memory cache
        let thumbImage = resizedImage(image, maxDimension: 480)
        if let thumbTiff = thumbImage.tiffRepresentation,
           let thumbRep = NSBitmapImageRep(data: thumbTiff),
           let jpegData = thumbRep.representation(using: .jpeg, properties: [.compressionFactor: 0.78]) {
            try? jpegData.write(to: thumbURL, options: [.atomic])
        }
        thumbnailCache.setObject(thumbImage, forKey: thumbFilename as NSString, cost: estimatedByteCost(for: thumbImage))

        return SavedImageInfo(
            imageFilename: imageFilename,
            thumbnailFilename: thumbFilename,
            width: bitmap.pixelsWide,
            height: bitmap.pixelsHigh
        )
    }

    func imageURL(for filename: String) -> URL {
        mediaDirectory.appendingPathComponent(filename)
    }

    func thumbnailURL(for filename: String) -> URL {
        thumbnailsDirectory.appendingPathComponent(filename)
    }

    func loadImage(filename: String?) -> NSImage? {
        guard let filename else { return nil }
        let key = filename as NSString
        if let cached = fullImageCache.object(forKey: key) {
            return cached
        }
        guard let img = NSImage(contentsOf: mediaDirectory.appendingPathComponent(filename)) else {
            return nil
        }
        fullImageCache.setObject(img, forKey: key, cost: estimatedByteCost(for: img))
        return img
    }

    func loadThumbnail(item: ClipItem) -> NSImage? {
        if let thumb = item.thumbnailFilename {
            let key = thumb as NSString
            if let cached = thumbnailCache.object(forKey: key) {
                return cached
            }
            if let img = NSImage(contentsOf: thumbnailsDirectory.appendingPathComponent(thumb)) {
                thumbnailCache.setObject(img, forKey: key, cost: estimatedByteCost(for: img))
                return img
            }
        }
        return loadImage(filename: item.imageFilename)
    }

    func clearImageCaches() {
        thumbnailCache.removeAllObjects()
        fullImageCache.removeAllObjects()
    }

    private func estimatedByteCost(for image: NSImage) -> Int {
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
        let validImages = Set(clips.compactMap(\.imageFilename))
        let validThumbs = Set(clips.compactMap(\.thumbnailFilename))
        let fm = FileManager.default
        var removedCount = 0

        if let mediaFiles = try? fm.contentsOfDirectory(atPath: mediaDirectory.path) {
            for file in mediaFiles where !validImages.contains(file) {
                if (try? fm.removeItem(at: mediaDirectory.appendingPathComponent(file))) != nil {
                    removedCount += 1
                }
            }
        }
        if let thumbFiles = try? fm.contentsOfDirectory(atPath: thumbnailsDirectory.path) {
            for file in thumbFiles where !validThumbs.contains(file) {
                if (try? fm.removeItem(at: thumbnailsDirectory.appendingPathComponent(file))) != nil {
                    removedCount += 1
                }
            }
        }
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

    private func resizedImage(_ image: NSImage, maxDimension: CGFloat) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let ratio = min(maxDimension / size.width, maxDimension / size.height, 1.0)
        let targetSize = NSSize(width: floor(size.width * ratio), height: floor(size.height * ratio))

        let newImage = NSImage(size: targetSize)
        newImage.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        newImage.unlockFocus()
        return newImage
    }
}
