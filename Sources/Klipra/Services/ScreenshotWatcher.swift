import AppKit
import Foundation

final class ScreenshotWatcher {
    private final class DirectoryMonitor {
        let directory: URL
        var fd: Int32
        var source: DispatchSourceFileSystemObject?
        var knownFiles: Set<String>

        init(directory: URL, fd: Int32, knownFiles: Set<String>) {
            self.directory = directory
            self.fd = fd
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

    private var monitors: [DirectoryMonitor] = []
    private let queue = DispatchQueue(label: "com.klipra.screenshot-watcher", qos: .utility)

    var onScreenshotDetected: ((URL) -> Void)?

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
        guard !name.hasPrefix(".") else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        guard supportedImageExtensions.contains(ext) else { return false }
        let lower = name.lowercased()
        if let customPrefix, !customPrefix.isEmpty, lower.contains(customPrefix.lowercased()) {
            return true
        }
        return screenshotFilenameKeywords.contains { lower.contains($0) }
    }

    func start() {
        stop()
        let directories = Self.resolveWatchedDirectories()
        let customPrefix = Self.customMacOSScreenshotPrefix()

        for directory in directories {
            let fd = open(directory.path, O_EVTONLY)
            guard fd >= 0 else { continue }

            let initialKnown = currentImageFilenames(in: directory, customPrefix: customPrefix)
            let monitor = DirectoryMonitor(directory: directory, fd: fd, knownFiles: initialKnown)
            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .extend],
                queue: queue
            )
            src.setEventHandler { [weak self, weak monitor] in
                guard let self, let monitor else { return }
                self.scanForNewScreenshots(in: monitor, customPrefix: customPrefix)
            }
            src.setCancelHandler { [weak monitor] in
                if let fd = monitor?.fd, fd >= 0 {
                    close(fd)
                    monitor?.fd = -1
                }
            }
            monitor.source = src
            monitors.append(monitor)
            src.resume()
        }
    }

    func stop() {
        for monitor in monitors {
            monitor.source?.cancel()
            monitor.source = nil
        }
        monitors.removeAll()
    }

    private func currentImageFilenames(in directory: URL, customPrefix: String?) -> Set<String> {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        return Set(entries.filter { Self.isLikelyScreenshotFilename($0, customPrefix: customPrefix) })
    }

    private func scanForNewScreenshots(in monitor: DirectoryMonitor, customPrefix: String?) {
        let current = currentImageFilenames(in: monitor.directory, customPrefix: customPrefix)
        let added = current.subtracting(monitor.knownFiles)
        monitor.knownFiles = current

        for filename in added {
            let fileURL = monitor.directory.appendingPathComponent(filename)
            deliverScreenshotWithRetry(fileURL, retryDelays: [0.35, 0.9, 1.8, 3.2])
        }
    }

    /// Retries reading newly written screenshots with exponential backoff so large 5K Retina PNGs
    /// or iCloud Desktop flush delays are never dropped prematurely.
    private func deliverScreenshotWithRetry(_ fileURL: URL, retryDelays: [TimeInterval]) {
        guard let delay = retryDelays.first else { return }
        let remaining = Array(retryDelays.dropFirst())
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            if let data = try? Data(contentsOf: fileURL),
               !data.isEmpty,
               NSImage(data: data) != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.onScreenshotDetected?(fileURL)
                }
            } else if !remaining.isEmpty {
                self.deliverScreenshotWithRetry(fileURL, retryDelays: remaining)
            }
        }
    }
}
