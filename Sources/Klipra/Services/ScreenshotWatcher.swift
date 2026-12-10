import AppKit
import Foundation

final class ScreenshotWatcher {
    private var directoryFD: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var knownFiles: Set<String> = []
    private var watchedDirectory: URL?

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

    func start() {
        stop()
        let directory = Self.resolveMacOSScreenshotDirectory()
        watchedDirectory = directory
        knownFiles = currentImageFilenames(in: directory)

        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        directoryFD = fd

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: DispatchQueue.global(qos: .utility)
        )

        src.setEventHandler { [weak self] in
            self?.scanForNewScreenshots()
        }

        src.setCancelHandler { [weak self] in
            if let fd = self?.directoryFD, fd >= 0 {
                close(fd)
                self?.directoryFD = -1
            }
        }

        source = src
        src.resume()
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    private func currentImageFilenames(in directory: URL) -> Set<String> {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        return Set(entries.filter { isLikelyScreenshotFilename($0) })
    }

    private func isLikelyScreenshotFilename(_ name: String) -> Bool {
        guard !name.hasPrefix(".") else { return false }
        let lower = name.lowercased()
        let isImage = lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".heic")
        guard isImage else { return false }
        return lower.contains("screenshot")
            || lower.contains("screen shot")
            || lower.contains("截屏")
            || lower.contains("截圖")
            || lower.contains("快照")
            || lower.contains("スクリーンショット")
    }

    private func scanForNewScreenshots() {
        guard let directory = watchedDirectory else { return }
        let current = currentImageFilenames(in: directory)
        let added = current.subtracting(knownFiles)
        knownFiles = current

        for filename in added {
            let fileURL = directory.appendingPathComponent(filename)
            // Brief settle delay so macOS finishes flushing screenshot PNG bytes
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
                self?.onScreenshotDetected?(fileURL)
            }
        }
    }
}
