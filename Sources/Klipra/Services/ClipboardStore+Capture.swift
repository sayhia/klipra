import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension ClipboardStore {
    // MARK: - Capture & Ingestion

    func togglePause() {
        isPaused.toggle()
        monitor.setPaused(isPaused)
        showToast(t(isPaused ? .toastPaused : .toastResumed))
    }

    func ingestCapturedPayload(_ payload: CapturedClipboardPayload) {
        switch payload.content {
        case .text(let text):
            addTextClip(
                text,
                sourceAppName: payload.sourceAppName,
                sourceAppBundleID: payload.sourceAppBundleID
            )
        case .image(let image, let hash, let isScreenshot):
            addImageClip(
                image,
                dataHash: hash,
                isScreenshot: isScreenshot,
                sourceAppName: payload.sourceAppName,
                sourceAppBundleID: payload.sourceAppBundleID
            )
        case .files(let urls):
            addFilesClip(
                urls,
                sourceAppName: payload.sourceAppName,
                sourceAppBundleID: payload.sourceAppBundleID
            )
        }
    }

    static let maxPersistedTextLength: Int = 500_000

    @discardableResult
    func promoteExistingClip(at index: Int, mutate: (inout ClipItem) -> Void) -> ClipItem {
        let result: ClipItem
        if index == 0 {
            var first = clips[0]
            mutate(&first)
            clips[0] = first
            result = first
        } else {
            var updated = clips
            var item = updated.remove(at: index)
            mutate(&item)
            updated.insert(item, at: 0)
            clips = updated
            result = item
        }
        focusNewlyCapturedClip(result.id)
        return result
    }

    @discardableResult
    func addTextClip(
        _ text: String,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        title: String? = nil,
        isPinned: Bool = false,
        collectionIDs: [UUID] = []
    ) -> ClipItem {
        let safeText = (text.utf8.count > Self.maxPersistedTextLength && text.count > Self.maxPersistedTextLength)
            ? String(text.prefix(Self.maxPersistedTextLength))
            : text
        let classification = ContentClassifier.classifyText(safeText)
        let hash = ContentClassifier.sha256Hex("\(classification.type.rawValue)::\(safeText)")

        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            let existing = promoteExistingClip(at: existingIdx) { item in
                item.lastUsedAt = Date()
                item.copyCount += 1
                if let sourceAppName { item.sourceAppName = sourceAppName }
                if let sourceAppBundleID { item.sourceAppBundleID = sourceAppBundleID }
            }
            enqueueIfRecording(existing)
            persistClips()
            return existing
        }

        let item = ClipItem(
            type: classification.type,
            title: title,
            textContent: safeText,
            colorHex: classification.normalizedColorHex,
            sourceAppName: sourceAppName,
            sourceAppBundleID: sourceAppBundleID,
            isPinned: isPinned,
            collectionIDs: collectionIDs,
            characterCount: safeText.count,
            contentHash: hash
        )
        insertClip(item)
        return item
    }

    /// Hands an `NSImage` to the image-save queue; it is not touched on the main thread afterwards.
    /// `StorageManager.saveImage` only uses thread-safe state (NSCache, the lock-guarded missing-file sets, ImageIO).
    struct ImageHandoff: @unchecked Sendable {
        let image: NSImage
        let storage: StorageManager
    }

    /// Serial, so images copied in quick succession are inserted in the order they were captured.
    private static let imageSaveQueue = DispatchQueue(label: "com.local.klipra.image-save", qos: .userInitiated)
    /// Serial, so multi-file image drops / rapid screenshots load and enqueue in FIFO order.
    private static let imageFileLoadQueue = DispatchQueue(label: "com.local.klipra.image-load", qos: .userInitiated)

    func pendingMediaFilenamesSnapshot() -> (images: Set<String>, thumbnails: Set<String>) {
        var images = Set<String>()
        var thumbs = Set<String>()
        for pending in pendingImageSaves.values {
            images.insert("\(pending.id.uuidString).png")
            thumbs.insert("\(pending.id.uuidString)_thumb.jpg")
            thumbs.insert("\(pending.id.uuidString)_thumb.png")
        }
        return (images, thumbs)
    }

    /// Adds an image clip, or promotes the existing one with the same content.
    ///
    /// PNG encoding, the thumbnail and the disk writes run on a background queue (~160 ms on the main thread for a
    /// MacBook-size screenshot before), and the clip is inserted when they finish. `completion` receives the clip
    /// that was inserted or promoted; use it instead of reading `clips.first` right after the call.
    /// Unit-test stores (`startMonitors: false`) save synchronously, like `persistClips()`.
    func addImageClip(
        _ image: NSImage,
        dataHash: String,
        isScreenshot: Bool,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        title: String? = nil,
        completion: ((ClipItem) -> Void)? = nil
    ) {
        addImageClip(
            image, dataHash: dataHash, isScreenshot: isScreenshot,
            sourceAppName: sourceAppName, sourceAppBundleID: sourceAppBundleID, title: title,
            queueEpoch: currentRecordingQueueEpoch, completion: completion
        )
    }

    /// The queue session a capture made now belongs to, or nil when not recording.
    private var currentRecordingQueueEpoch: Int? {
        isQueueRecording ? queueSessionEpoch : nil
    }

    /// Enqueues a clip captured while recording (`queueEpoch` non-nil) once it is inserted, even if recording
    /// was switched off in between, as long as the queue session did not end. No-op if already queued.
    private func enqueueIfCapturedWhileRecording(_ item: ClipItem, queueEpoch: Int?) {
        guard let queueEpoch, queueEpoch == queueSessionEpoch, pasteQueuePositionMap[item.id] == nil else { return }
        pasteQueueIDs.append(item.id)
        primePasteboardWithQueueHead()
        showToast(tf(.toastAddedToQueue, pasteQueueIDs.count))
    }

    /// - Parameter queueEpoch: `currentRecordingQueueEpoch` at the moment the image was captured.
    private func addImageClip(
        _ image: NSImage,
        dataHash: String,
        isScreenshot: Bool,
        sourceAppName: String?,
        sourceAppBundleID: String?,
        title: String?,
        queueEpoch: Int?,
        completion: ((ClipItem) -> Void)?
    ) {
        let hash = "img::\(dataHash)"
        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            let existing = promoteExistingClip(at: existingIdx) { item in
                item.lastUsedAt = Date()
                item.copyCount += 1
            }
            enqueueIfRecording(existing)
            enqueueIfCapturedWhileRecording(existing, queueEpoch: queueEpoch)
            persistClips()
            completion?(existing)
            return
        }
        // Same image copied again while its first save is still running: wait for that clip instead of a duplicate.
        if pendingImageSaves[hash] != nil {
            pendingImageSaves[hash]?.extraCopies += 1
            // A re-copy made while recording queues the clip, like re-copying an existing clip does.
            if let queueEpoch { pendingImageSaves[hash]?.queueEpoch = queueEpoch }
            if let completion { pendingImageSaves[hash]?.completions.append(completion) }
            return
        }

        let id = UUID()
        let finish: (StorageManager.SavedImageInfo?) -> Void = { [weak self] saved in
            guard let self else { return }
            let pending = self.pendingImageSaves.removeValue(forKey: hash) ?? PendingImageSave(id: id, queueEpoch: nil)
            guard let saved else { return }
            var item = self.insertSavedImageClip(
                saved, id: id, hash: hash, isScreenshot: isScreenshot,
                sourceAppName: sourceAppName, sourceAppBundleID: sourceAppBundleID, title: title
            )
            // Copies of the same image made while it was saving count like re-copies of an existing clip.
            if pending.extraCopies > 0, let idx = self.clips.firstIndex(where: { $0.id == id }) {
                self.clips[idx].copyCount += pending.extraCopies
                self.clips[idx].lastUsedAt = Date()
                item = self.clips[idx]
                self.persistClips()
            }
            // `insertClip` queued it if recording is on now; this covers recording switched off while saving.
            self.enqueueIfCapturedWhileRecording(item, queueEpoch: pending.queueEpoch)
            pending.completions.forEach { $0(item) }
        }

        pendingImageSaves[hash] = PendingImageSave(id: id, queueEpoch: queueEpoch, completions: completion.map { [$0] } ?? [])
        guard monitorsEnabled else {
            finish(storage.saveImage(image, id: id))
            return
        }
        let handoff = ImageHandoff(image: image, storage: storage)
        Self.imageSaveQueue.async {
            let saved = handoff.storage.saveImage(handoff.image, id: id)
            DispatchQueue.main.async {
                finish(saved)
            }
        }
    }

    private func insertSavedImageClip(
        _ saved: StorageManager.SavedImageInfo,
        id: UUID,
        hash: String,
        isScreenshot: Bool,
        sourceAppName: String?,
        sourceAppBundleID: String?,
        title: String?
    ) -> ClipItem {

        let item = ClipItem(
            id: id,
            type: isScreenshot ? .screenshot : .image,
            title: title,
            imageFilename: saved.imageFilename,
            thumbnailFilename: saved.thumbnailFilename,
            sourceAppName: sourceAppName ?? (isScreenshot ? "Screenshot" : nil),
            sourceAppBundleID: sourceAppBundleID ?? (isScreenshot ? "com.apple.screencaptureui" : nil),
            imageWidth: saved.width,
            imageHeight: saved.height,
            contentHash: hash
        )
        insertClip(item)

        if settings.autoOCREnabled {
            let imageURL = storage.imageURL(for: saved.imageFilename)
            Task {
                if let recognized = await OCRService.recognizeText(in: imageURL) {
                    self.updateOCRText(recognized, for: id)
                }
            }
        }
        return item
    }

    /// Reads, hashes and wraps an image file. Runs on a background queue in the app (the file can be many MB,
    /// SHA-256 over it is not free), inline for unit-test stores. `completion` always runs on the main thread.
    private func loadImageFile(_ url: URL, completion: @escaping ((image: NSImage, hash: String)?) -> Void) {
        let load: () -> ImageFileLoad? = {
            guard let data = try? Data(contentsOf: url), !data.isEmpty, let image = NSImage(data: data) else { return nil }
            return ImageFileLoad(image: image, hash: ContentClassifier.sha256Hex(data))
        }
        guard monitorsEnabled else {
            completion(load().map { ($0.image, $0.hash) })
            return
        }
        Self.imageFileLoadQueue.async {
            let loaded = load()
            DispatchQueue.main.async {
                completion(loaded.map { ($0.image, $0.hash) })
            }
        }
    }

    private struct ImageFileLoad: @unchecked Sendable {
        let image: NSImage
        let hash: String
    }

    /// - Parameter completion: receives the clip that was inserted or promoted (an image clip for a single readable
    ///   image file). The image path finishes asynchronously, so do not read `clips.first` right after the call.
    func addFilesClip(
        _ urls: [URL],
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        completion: ((ClipItem) -> Void)? = nil
    ) {
        // If single image file dropped/copied, treat as visual image if readable (including extensionless temp screenshots)
        if urls.count == 1, let first = urls.first {
            let ext = first.pathExtension.lowercased()
            let shouldTryImage = ClipboardMonitor.temporaryImageExtensions.contains(ext) || ClipboardMonitor.isTemporaryOrCacheImageFile(first)
            if shouldTryImage {
                let queueEpoch = currentRecordingQueueEpoch
                loadImageFile(first) { [weak self] loaded in
                    guard let self else { return }
                    guard let loaded else {
                        // Not a readable image after all: store it as a plain file clip.
                        self.addFilesClipAsFiles(urls, sourceAppName: sourceAppName, sourceAppBundleID: sourceAppBundleID) { added in
                            self.enqueueIfCapturedWhileRecording(added, queueEpoch: queueEpoch)
                            completion?(added)
                        }
                        return
                    }
                    let isShot = ScreenshotWatcher.isLikelyScreenshotFilename(first.lastPathComponent)
                        || ClipboardMonitor.isLikelyScreenshotSource(bundleID: sourceAppBundleID, appName: sourceAppName)
                    self.addImageClip(
                        loaded.image,
                        dataHash: loaded.hash,
                        isScreenshot: isShot,
                        sourceAppName: sourceAppName ?? (isShot ? "Screenshot" : "Finder"),
                        sourceAppBundleID: sourceAppBundleID ?? (isShot ? "com.apple.screencaptureui" : "com.apple.finder"),
                        title: first.lastPathComponent,
                        queueEpoch: queueEpoch,
                        completion: completion
                    )
                }
                return
            }
            if ext == "svg", let svgText = try? String(contentsOf: first, encoding: .utf8) {
                let clip = addTextClip(
                    svgText,
                    sourceAppName: sourceAppName ?? "Finder",
                    sourceAppBundleID: sourceAppBundleID ?? "com.apple.finder",
                    title: first.lastPathComponent
                )
                completion?(clip)
                return
            }
        }
        addFilesClipAsFiles(urls, sourceAppName: sourceAppName, sourceAppBundleID: sourceAppBundleID, completion: completion)
    }

    private func addFilesClipAsFiles(
        _ urls: [URL],
        sourceAppName: String?,
        sourceAppBundleID: String?,
        completion: ((ClipItem) -> Void)?
    ) {

        let paths = urls.map(\.path)
        let hash = ContentClassifier.sha256Hex("files::" + paths.joined(separator: "|"))
        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            let existing = promoteExistingClip(at: existingIdx) { item in
                item.lastUsedAt = Date()
                item.copyCount += 1
            }
            enqueueIfRecording(existing)
            persistClips()
            completion?(existing)
            return
        }

        let item = ClipItem(
            type: .file,
            filePaths: paths,
            sourceAppName: sourceAppName ?? "Finder",
            sourceAppBundleID: sourceAppBundleID ?? "com.apple.finder",
            contentHash: hash
        )
        insertClip(item)
        completion?(item)
    }

    func ingestScreenshotFile(_ url: URL) {
        let queueEpoch = currentRecordingQueueEpoch
        loadImageFile(url) { [weak self] loaded in
            guard let self, let loaded else { return }
            self.addImageClip(
                loaded.image,
                dataHash: loaded.hash,
                isScreenshot: true,
                sourceAppName: "Screenshot",
                sourceAppBundleID: "com.apple.screencaptureui",
                title: url.lastPathComponent,
                queueEpoch: queueEpoch,
                completion: nil
            )
        }
    }

    func insertClip(_ item: ClipItem) {
        clips.insert(item, at: 0)
        enqueueIfRecording(item)
        enforceRetentionLimit()
        persistClips()
        focusNewlyCapturedClip(item.id)
        if settings.playSoundOnCopy {
            NSSound(named: .init("Tink"))?.play()
        }
    }

    func enqueueIfRecording(_ item: ClipItem) {
        guard isQueueRecording else { return }
        if pasteQueuePositionMap[item.id] == nil {
            pasteQueueIDs.append(item.id)
            primePasteboardWithQueueHead()
            showToast(tf(.toastAddedToQueue, pasteQueueIDs.count))
        }
    }

    func updateOCRText(_ text: String, for id: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[idx].ocrText = text
        persistClips()
    }

    func enforceRetentionLimit() {
        let limit = settings.historyLimit
        guard limit > 0 else { return }
        var unpinnedCount = 0
        for item in clips where !item.isPinned && item.collectionIDs.isEmpty {
            unpinnedCount += 1
        }
        guard unpinnedCount > limit else { return }

        var toRemoveIDs = Set<UUID>()
        toRemoveIDs.reserveCapacity(unpinnedCount - limit)
        var seenUnpinned = 0
        for item in clips where !item.isPinned && item.collectionIDs.isEmpty {
            seenUnpinned += 1
            if seenUnpinned > limit {
                toRemoveIDs.insert(item.id)
                storage.deleteMedia(for: item)
            }
        }
        clips.removeAll { toRemoveIDs.contains($0.id) }
        if !multiSelectedClipIDSet.isDisjoint(with: toRemoveIDs) {
            multiSelectedClipIDs.removeAll { toRemoveIDs.contains($0) }
        }
        if let pid = previewClipID, toRemoveIDs.contains(pid) {
            previewClipID = nil
        }
        pruneStaleQueueIDs()
    }

    /// Removes any queued UUIDs that no longer correspond to an existing clip in `clips`.
    @discardableResult
    func pruneStaleQueueIDs() -> Int {
        guard !pasteQueueIDs.isEmpty else { return 0 }
        let validIDs = Set(clips.map(\.id))
        let before = pasteQueueIDs.count
        var seen = Set<UUID>()
        let cleaned = pasteQueueIDs.filter { validIDs.contains($0) && seen.insert($0).inserted }
        let removed = before - cleaned.count
        if removed > 0 {
            let headChanged = cleaned.first != pasteQueueIDs.first
            pasteQueueIDs = cleaned
            if headChanged {
                primePasteboardWithQueueHead()
            }
        }
        return removed
    }

}
