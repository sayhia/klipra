import Foundation
import ImageIO

final class ScreenshotWatcher {
    private final class DirectoryMonitor {
        let directory: URL
        var source: DispatchSourceFileSystemObject?
        var knownFiles: Set<String>

        init(directory: URL, knownFiles: Set<String>) {
            self.directory = directory
            self.knownFiles = knownFiles
        }
    }

    private static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "webp", "tiff", "tif", "bmp"
    ]

    private static let screenshotFilenameKeywords: [String] = [
        "screenshot", "screen shot", "screen capture",
        "截屏", "截图", "截圖", "屏幕快照", "快照", "スクリーンショット",
        "cleanshot", "shottr", "pixpin", "snipaste", "xnapper", "ishot"
    ]

    private static let pngEndMarker = Data([0x49, 0x45, 0x4E, 0x44]) // IEND

    private var monitors: [DirectoryMonitor] = []
    private var activeSignature: (paths: [String], customPrefix: String?)?
    private let queue = DispatchQueue(label: "com.klipra.screenshot-watcher", qos: .utility)
    private let stateLock = NSLock()
    private var watchGeneration: UInt64 = 0
    private var isActive: Bool = false

    private func currentGeneration() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        return watchGeneration
    }

    private func isCurrentlyActive() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isActive
    }

    private func setActive(_ active: Bool) {
        stateLock.lock()
        isActive = active
        stateLock.unlock()
    }

    @discardableResult
    private func bumpGeneration() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        watchGeneration &+= 1
        return watchGeneration
    }

    var onScreenshotDetected: ((URL) -> Void)?

    deinit {
        setActive(false)
        bumpGeneration()
        for monitor in monitors {
            monitor.source?.cancel()
            monitor.source = nil
        }
        monitors.removeAll()
    }

    static func resolveMacOSScreenshotDirectory() -> URL {
        if let defaults = UserDefaults(suiteName: "com.apple.screencapture"),
           let customLocation = defaults.string(forKey: "location") {
            let expanded = (customLocation as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
    }

    static func resolveWatchedDirectories() -> [URL] {
        var candidates: [URL] = [resolveMacOSScreenshotDirectory()]
        let picturesShots = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Screenshots", isDirectory: true)
        if let picturesShots, FileManager.default.fileExists(atPath: picturesShots.path) {
            candidates.append(picturesShots)
        }
        var seen = Set<String>()
        return candidates.filter { url in
            let std = url.standardizedFileURL.path
            return seen.insert(std).inserted
        }
    }

    static func customMacOSScreenshotPrefix() -> String? {
        guard let defaults = UserDefaults(suiteName: "com.apple.screencapture"),
              let prefix = defaults.string(forKey: "name")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !prefix.isEmpty else {
            return nil
        }
        return prefix
    }

    static func isLikelyScreenshotFilename(_ name: String, customPrefix: String? = nil) -> Bool {
        isLikelyScreenshotFilename(name, loweredCustomPrefix: customPrefix?.lowercased())
    }

    private static func isLikelyScreenshotFilename(_ name: String, loweredCustomPrefix: String?) -> Bool {
        guard !name.hasPrefix(".") else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        guard supportedImageExtensions.contains(ext) else { return false }
        let lower = name.lowercased()
        if let loweredCustomPrefix, !loweredCustomPrefix.isEmpty, lower.contains(loweredCustomPrefix) {
            return true
        }
        return screenshotFilenameKeywords.contains { lower.contains($0) }
    }

    /// Verifies image headers via ImageIO (and PNG trailing `IEND`) without decoding the full bitmap
    /// or reading multi-megabyte screenshots into memory twice.
    static func isReadableCompleteImage(at fileURL: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else {
            return false
        }
        if fileURL.pathExtension.lowercased() == "png" {
            guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return false }
            defer { try? handle.close() }
            guard let fileSize = try? handle.seekToEnd(), fileSize >= 12 else { return false }
            let tailStart = fileSize > 64 ? fileSize - 64 : 0
            guard (try? handle.seek(toOffset: tailStart)) != nil,
                  let tail = try? handle.readToEnd(),
                  tail.range(of: pngEndMarker) != nil else {
                return false
            }
        }
        return true
    }

    func start() {
        setActive(true)
        queue.async { [weak self] in
            guard let self, self.isCurrentlyActive() else { return }
            let directories = Self.resolveWatchedDirectories()
            let loweredPrefix = Self.customMacOSScreenshotPrefix()?.lowercased()
            let requestedPaths = directories.map { $0.standardizedFileURL.path }
            if !self.monitors.isEmpty,
               let activeSignature = self.activeSignature,
               activeSignature.paths == requestedPaths,
               activeSignature.customPrefix == loweredPrefix {
                return
            }

            // Bump generation only when we are actually replacing monitors so redundant start() calls never
            // invalidate existing DispatchSource event handlers.
            let generation = self.bumpGeneration()
            self.cancelMonitorsOnQueue()

            var openedPaths: [String] = []
            for directory in directories {
                guard self.isCurrentlyActive(), self.currentGeneration() == generation else {
                    self.cancelMonitorsOnQueue()
                    return
                }
                let fd = open(directory.path, O_EVTONLY)
                guard fd >= 0 else { continue }

                let initialKnown = self.currentImageFilenames(in: directory, loweredCustomPrefix: loweredPrefix)
                let monitor = DirectoryMonitor(directory: directory, knownFiles: initialKnown)
                let src = DispatchSource.makeFileSystemObjectSource(
                    fileDescriptor: fd,
                    eventMask: [.write, .rename, .extend],
                    queue: self.queue
                )
                src.setEventHandler { [weak self, weak monitor] in
                    guard let self, let monitor, self.currentGeneration() == generation else { return }
                    self.scanForNewScreenshots(in: monitor, loweredCustomPrefix: loweredPrefix, generation: generation)
                }
                // Capture `fd` directly by value so `close(fd)` still runs after `stop()` releases `monitor`.
                src.setCancelHandler {
                    close(fd)
                }
                monitor.source = src
                self.monitors.append(monitor)
                openedPaths.append(directory.standardizedFileURL.path)
                src.resume()
            }

            // Record only actually opened paths so any temporarily denied directory is retried on next start().
            self.activeSignature = openedPaths.isEmpty ? nil : (openedPaths, loweredPrefix)
        }
    }

    func stop() {
        setActive(false)
        bumpGeneration()
        queue.async { [weak self] in
            self?.cancelMonitorsOnQueue()
        }
    }

    private func cancelMonitorsOnQueue() {
        activeSignature = nil
        for monitor in monitors {
            monitor.source?.cancel()
            monitor.source = nil
        }
        monitors.removeAll()
    }

    private func currentImageFilenames(in directory: URL, loweredCustomPrefix: String?) -> Set<String> {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        return Set(entries.filter { Self.isLikelyScreenshotFilename($0, loweredCustomPrefix: loweredCustomPrefix) })
    }

    private func scanForNewScreenshots(in monitor: DirectoryMonitor, loweredCustomPrefix: String?, generation: UInt64) {
        let current = currentImageFilenames(in: monitor.directory, loweredCustomPrefix: loweredCustomPrefix)
        let added = current.subtracting(monitor.knownFiles)
        monitor.knownFiles = current

        for filename in added {
            let fileURL = monitor.directory.appendingPathComponent(filename)
            deliverScreenshotWithRetry(fileURL, retryDelays: [0.35, 0.9, 1.8, 3.2], generation: generation)
        }
    }

    /// Retries validating newly written screenshots with exponential backoff so large 5K Retina PNGs
    /// or iCloud Desktop flush delays are never dropped prematurely.
    private func deliverScreenshotWithRetry(_ fileURL: URL, retryDelays: [TimeInterval], generation: UInt64) {
        guard let delay = retryDelays.first else { return }
        let remaining = Array(retryDelays.dropFirst())
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.currentGeneration() == generation else { return }
            if Self.isReadableCompleteImage(at: fileURL) {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.currentGeneration() == generation else { return }
                    self.onScreenshotDetected?(fileURL)
                }
            } else if !remaining.isEmpty {
                self.deliverScreenshotWithRetry(fileURL, retryDelays: remaining, generation: generation)
            }
        }
    }
}
