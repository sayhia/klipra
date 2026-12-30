import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension ClipboardStore {
    // MARK: - Multi-Select & Batch Actions

    var hasMultiSelection: Bool {
        multiSelectedClipIDs.count > 1
    }

    func isMultiSelected(_ id: UUID) -> Bool {
        multiSelectedClipIDSet.contains(id)
    }

    func clearMultiSelection() {
        guard !multiSelectedClipIDs.isEmpty else { return }
        multiSelectedClipIDs.removeAll()
    }

    func toggleMultiSelect(_ item: ClipItem) {
        // Seed with current single selection when starting multi-select via Cmd+Click
        if multiSelectedClipIDs.isEmpty, let anchor = selectedClipID, anchor != item.id {
            multiSelectedClipIDs.append(anchor)
        }
        if let idx = multiSelectedClipIDs.firstIndex(of: item.id) {
            multiSelectedClipIDs.remove(at: idx)
        } else {
            multiSelectedClipIDs.append(item.id)
        }
        selectedClipID = item.id
    }

    func rangeMultiSelect(to item: ClipItem) {
        let list = filteredClips
        guard let targetIdx = list.firstIndex(where: { $0.id == item.id }) else { return }
        let anchorID = selectedClipID ?? multiSelectedClipIDs.first ?? item.id
        let anchorIdx = list.firstIndex(where: { $0.id == anchorID }) ?? targetIdx
        let lower = min(anchorIdx, targetIdx)
        let upper = max(anchorIdx, targetIdx)
        let rangeIDs = list[lower...upper].map(\.id)
        multiSelectedClipIDs = anchorIdx <= targetIdx ? rangeIDs : Array(rangeIDs.reversed())
    }

    func selectAllFiltered() {
        let ids = filteredClips.map(\.id)
        guard !ids.isEmpty else { return }
        multiSelectedClipIDs = ids
        selectedClipID = ids.first
    }

    var multiSelectedClips: [ClipItem] {
        multiSelectedClipIDs.compactMap { clip(withID: $0) }
    }

    func mergeAndPasteMultiSelected() {
        let items = multiSelectedClips
        let pieces = items.compactMap { clip -> String? in
            if let text = clip.textContent, !text.isEmpty { return text }
            if let ocr = clip.ocrText, !ocr.isEmpty { return ocr }
            if let hex = clip.colorHex, !hex.isEmpty { return hex }
            if let paths = clip.filePaths, !paths.isEmpty { return paths.joined(separator: "\n") }
            return nil
        }
        guard !pieces.isEmpty else { return }
        let merged = pieces.joined(separator: "\n")

        monitor.suppressNextCapture()
        PasteService.copyRawString(merged)
        monitor.suppressNextCapture()
        clearMultiSelection()
        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.95)
            if let prevApp = previouslyActiveApp,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isTerminated,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45, target: directPasteTarget)
            showToast(tf(.toastMergedPasted, pieces.count))
        } else {
            showToast(tf(.toastMergedCopied, pieces.count))
        }
    }

    func addMultiSelectedToQueue() {
        let items = multiSelectedClips
        guard !items.isEmpty else { return }
        var seen = Set<UUID>()
        let toAdd = items.compactMap { item -> UUID? in
            guard pasteQueuePositionMap[item.id] == nil, seen.insert(item.id).inserted else { return nil }
            return item.id
        }
        if !toAdd.isEmpty {
            pasteQueueIDs.append(contentsOf: toAdd)
            primePasteboardWithQueueHead()
            showToast(tf(.toastBatchAddedToQueue, toAdd.count))
        }
        clearMultiSelection()
    }

    func pinAllMultiSelected() {
        let idSet = multiSelectedClipIDSet
        guard !idSet.isEmpty else { return }
        var updated = clips
        var changed = false
        for idx in updated.indices where idSet.contains(updated[idx].id) && !updated[idx].isPinned {
            updated[idx].isPinned = true
            changed = true
        }
        if changed {
            clips = updated
            persistClips()
        }
        showToast(tf(.toastBatchPinned, idSet.count))
        clearMultiSelection()
    }

    func addMultiSelected(toCollection collectionID: UUID) {
        let idSet = multiSelectedClipIDSet
        guard !idSet.isEmpty else { return }
        var updated = clips
        var changed = false
        for idx in updated.indices where idSet.contains(updated[idx].id) {
            if !updated[idx].collectionIDs.contains(collectionID) {
                updated[idx].collectionIDs.append(collectionID)
                changed = true
            }
        }
        if changed {
            clips = updated
            persistClips()
        }
        if let name = collections.first(where: { $0.id == collectionID })?.name {
            showToast(tf(.toastAddedToCollection, name))
        }
        clearMultiSelection()
    }

    func deleteMultiSelected() {
        let targets = multiSelectedClips
        guard !targets.isEmpty else { return }
        var updatedClips = clips
        var updatedDeleted = recentlyDeleted
        var removedIDs = Set<UUID>()
        removedIDs.reserveCapacity(targets.count)
        let droppedMedia: [ClipItem]
        let batchID = UUID()
        var batchCount = 0
        for item in targets {
            if let idx = updatedClips.firstIndex(where: { $0.id == item.id }) {
                let removed = updatedClips.remove(at: idx)
                removedIDs.insert(removed.id)
                updatedDeleted.append((item: removed, originalIndex: idx))
                deletedBatchIDs[removed.id] = batchID
                batchCount += 1
            }
        }
        // Keep the whole batch undoable even past the usual limit; evict only older entries. Before, selecting
        // 300 clips and deleting kept just the last 20 and deleted the media of the other 280 immediately.
        // Nothing removed (targets already gone): leave the undo stack as it is.
        droppedMedia = batchCount > 0 ? trimUndoHistory(&updatedDeleted, newestBatchCount: batchCount) : []
        for dropped in droppedMedia {
            storage.deleteMedia(for: dropped)
        }
        if !removedIDs.isEmpty {
            clips = updatedClips
            recentlyDeleted = updatedDeleted
        }
        let targetIDs = Set(targets.map(\.id))
        if !targetIDs.isDisjoint(with: pasteQueuePositionMap.keys) {
            let headRemoved = pasteQueueIDs.first.map { targetIDs.contains($0) } ?? false
            pasteQueueIDs.removeAll { targetIDs.contains($0) }
            if headRemoved {
                primePasteboardWithQueueHead()
            }
        }
        if let pid = previewClipID, targetIDs.contains(pid) {
            previewClipID = nil
        }
        clearMultiSelection()
        ensureValidSelection()
        persistClips()
        showToast(tf(.toastBatchDeleted, targets.count))
    }

    func dataURIPayload(for item: ClipItem) -> DataURIPayload? {
        if (item.type == .image || item.type == .screenshot),
           let filename = item.imageFilename {
            return MediaUtilities.pngDataURIPayload(from: storage.imageURL(for: filename))
        }
        if item.type == .svg, let svg = item.textContent {
            return MediaUtilities.svgDataURIPayload(from: svg)
        }
        return nil
    }

    /// Same as `dataURIPayload(for:)`, but reads and Base64-encodes off the main thread: a Retina screenshot PNG is
    /// 5–15 MB, which made opening the Data URI popover hitch.
    func dataURIPayloadAsync(for item: ClipItem) async -> DataURIPayload? {
        if (item.type == .image || item.type == .screenshot), let filename = item.imageFilename {
            let url = storage.imageURL(for: filename)
            return await Task.detached(priority: .userInitiated) {
                MediaUtilities.pngDataURIPayload(from: url)
            }.value
        }
        if item.type == .svg, let svg = item.textContent {
            return await Task.detached(priority: .userInitiated) {
                MediaUtilities.svgDataURIPayload(from: svg)
            }.value
        }
        return nil
    }

    /// - Parameter precomputed: pass the payload the caller already built, to skip encoding it a second time.
    func copyAsDataURI(_ item: ClipItem, format: DataURIFormat = .dataURI, precomputed: DataURIPayload? = nil) {
        guard let payload = precomputed ?? dataURIPayload(for: item) else { return }
        let formatted = payload.formatted(as: format, title: item.displayTitle)
        monitor.suppressNextCapture()
        PasteService.copyRawString(formatted)
        monitor.suppressNextCapture()
        showToast(tf(.toastDataURICopied, t(format.l10nKey), payload.formattedByteSize))
    }

    func copyQRCodeImage(from content: String, correctionLevel: String = "M") {
        guard let pngData = MediaUtilities.generateExportableQRCodePNG(
            from: content,
            correctionLevel: correctionLevel
        ),
              let image = NSImage(data: pngData) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(image, pngData: pngData)
        monitor.suppressNextCapture()
        showToast(t(.qrCopiedToast))
    }

    func saveQRCodeImage(from content: String, suggestedName: String, correctionLevel: String = "M") {
        guard let pngData = MediaUtilities.generateExportableQRCodePNG(
            from: content,
            correctionLevel: correctionLevel
        ) else { return }
        let safeBase = Self.sanitizedExportFilename(suggestedName, maxLength: 40)
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(safeBase)-QR.png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try pngData.write(to: dest, options: [.atomic])
                showToast(t(.qrSavedToast))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }


    // MARK: - Paste & Actions

    /// The app a direct paste should land in: the last active non-Klipra app, if it is still running.
    private var directPasteTarget: NSRunningApplication? {
        guard let app = previouslyActiveApp,
              !app.isTerminated,
              app.bundleIdentifier != Bundle.main.bundleIdentifier else { return nil }
        return app
    }

    @discardableResult
    func pasteClip(
        _ item: ClipItem,
        asPlainText: Bool? = nil,
        suppressFallbackToast: Bool = false,
        onDirectPastePosted: (() -> Void)? = nil
    ) -> PasteOutcome {
        let plain = asPlainText ?? settings.pasteAsPlainTextByDefault
        monitor.suppressNextCapture()

        let copied = PasteService.copyToPasteboard(item: item, storage: storage, asPlainText: plain)
        // Update monitor changeCount AFTER pasteboard write so we never self-re-capture
        monitor.suppressNextCapture()
        guard copied else { return .failed }

        // Bump lastUsedAt atomically
        if let idx = clips.firstIndex(where: { $0.id == item.id }) {
            promoteExistingClip(at: idx) { $0.lastUsedAt = Date() }
            persistClips()
        }

        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.95)
            if let prevApp = previouslyActiveApp,
               !prevApp.isTerminated,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(
                initialDelay: 0.08,
                maxWait: 0.45,
                target: directPasteTarget,
                onDidPost: onDirectPastePosted
            )
            return .pastedDirectly
        } else {
            if !suppressFallbackToast {
                showToast(t(.toastCopiedFallback))
            }
            return .copiedOnly
        }
    }

    func pasteTransformed(_ item: ClipItem, kind: TextTransformKind) {
        let sourceText = item.textContent ?? item.ocrText ?? item.colorHex ?? ""
        guard !sourceText.isEmpty else { return }
        guard let transformed = TextTransformer.transform(sourceText, kind: kind) else {
            showToast(t(kind == .prettyJSON || kind == .minifyJSON ? .toastInvalidJSON : .toastTransformFailed))
            return
        }

        monitor.suppressNextCapture()
        PasteService.copyRawString(transformed)
        monitor.suppressNextCapture()
        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.95)
            if let prevApp = previouslyActiveApp,
               !prevApp.isTerminated,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45, target: directPasteTarget)
        } else {
            showToast(t(.toastCopiedFallback))
        }
    }

    func rerunOCR(for item: ClipItem) {
        guard let filename = item.imageFilename else { return }
        let url = storage.imageURL(for: filename)
        Task {
            if let text = await OCRService.recognizeText(in: url) {
                self.updateOCRText(text, for: item.id)
                self.showToast(self.t(.toastOCRDone))
            } else {
                self.showToast(self.t(.toastOCRNoText))
            }
        }
    }

    func saveImageToDisk(_ item: ClipItem) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        guard FileManager.default.fileExists(atPath: sourceURL.path) else { return }

        let sanitizedBase = Self.sanitizedExportFilename(item.displayTitle, strippingExtension: "png")
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(sanitizedBase).png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let dest = panel.url {
            if dest.standardizedFileURL == sourceURL.standardizedFileURL {
                showToast(t(.toastSavedImage))
                return
            }
            do {
                let data = try Data(contentsOf: sourceURL)
                try data.write(to: dest, options: [.atomic])
                showToast(t(.toastSavedImage))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    func captureInteractiveScreenshot() {
        onRequestHideOverlays?()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("klipra-shot-\(UUID().uuidString).png")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            defer { try? FileManager.default.removeItem(at: tempURL) }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-t", "png", tempURL.path]
            guard (try? process.run()) != nil else { return }
            process.waitUntilExit()

            guard process.terminationStatus == 0,
                  let data = try? Data(contentsOf: tempURL),
                  !data.isEmpty,
                  let pasteboardImage = NSImage(data: data),
                  let storageImage = NSImage(data: data) else {
                return
            }
            let hash = ContentClassifier.sha256Hex(data)
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Use distinct NSImage instances so the pasteboard write and background save queue never touch the same NSImage concurrently.
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(pasteboardImage, pngData: data)
                self.monitor.suppressNextCapture()
                self.addImageClip(
                    storageImage,
                    dataHash: hash,
                    isScreenshot: true,
                    sourceAppName: "Screenshot",
                    sourceAppBundleID: "com.apple.screencaptureui"
                )
            }
        }
    }

    /// Launches macOS native pixel color loupe (NSColorSampler), copies HEX, and saves as a color clip.
    func pickColorFromScreen() {
        onRequestHideOverlays?()
        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            guard let self, let nsColor = selectedColor,
                  let srgb = nsColor.usingColorSpace(.sRGB) else {
                return
            }
            let parsed = ParsedColor(
                red: Double(srgb.redComponent),
                green: Double(srgb.greenComponent),
                blue: Double(srgb.blueComponent),
                alpha: Double(srgb.alphaComponent)
            )
            let hex = parsed.hexString
            Task { @MainActor in
                let clip = self.addTextClip(
                    hex,
                    sourceAppName: self.t(.eyedropperSourceName),
                    sourceAppBundleID: Bundle.main.bundleIdentifier
                )
                self.selectedClipID = clip.id
                self.monitor.suppressNextCapture()
                PasteService.copyRawString(hex)
                self.monitor.suppressNextCapture()
                self.showToast(self.tf(.toastColorPicked, hex))
            }
        }
    }

    func updateCollection(id: UUID, name: String, icon: String, accentHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = collections.firstIndex(where: { $0.id == id }) else { return }
        collections[idx].name = trimmed
        collections[idx].icon = icon
        collections[idx].accentHex = accentHex
        persistCollections()
    }

    func addClip(_ clipID: UUID, toCollection collectionID: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == clipID }) else { return }
        if !clips[idx].collectionIDs.contains(collectionID) {
            clips[idx].collectionIDs.append(collectionID)
            persistClips()
            if let colName = collections.first(where: { $0.id == collectionID })?.name {
                showToast(tf(.toastAddedToCollection, colName))
            }
        }
    }

    @discardableResult
    func sweepExpiredSecrets(now: Date = Date()) -> Int {
        let mins = settings.secretAutoExpireMinutes
        guard mins > 0 else { return 0 }
        let cutoff = now.addingTimeInterval(-Double(mins * 60))
        var expiredIDs = Set<UUID>()
        for item in clips {
            guard !item.isPinned,
                  item.lastUsedAt < cutoff,
                  (item.type == .text || item.type == .code),
                  let raw = item.textContent,
                  SensitiveContentDetector.isLikelySecret(raw) else {
                continue
            }
            expiredIDs.insert(item.id)
        }

        guard !expiredIDs.isEmpty else { return 0 }
        clips.removeAll { expiredIDs.contains($0.id) }
        if !expiredIDs.isDisjoint(with: pasteQueuePositionMap.keys) {
            let headExpired = pasteQueueIDs.first.map { expiredIDs.contains($0) } ?? false
            pasteQueueIDs.removeAll { expiredIDs.contains($0) }
            if headExpired {
                primePasteboardWithQueueHead()
            }
        }
        if !multiSelectedClipIDSet.isDisjoint(with: expiredIDs) {
            multiSelectedClipIDs.removeAll { expiredIDs.contains($0) }
        }
        if let pid = previewClipID, expiredIDs.contains(pid) {
            previewClipID = nil
        }
        ensureValidSelection()
        persistClips()
        return expiredIDs.count
    }

    func addTag(_ rawTag: String, to clipID: UUID) {
        let cleaned = ClipItem.normalizeTag(rawTag)
        guard !cleaned.isEmpty,
              let idx = clips.firstIndex(where: { $0.id == clipID }),
              !clips[idx].tags.contains(cleaned) else { return }
        clips[idx].tags.append(cleaned)
        persistClips()
    }

    func removeTag(_ tag: String, from clipID: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[idx].tags.removeAll { $0 == tag }
        persistClips()
    }

    func duplicateClip(_ item: ClipItem) {
        var copy = item
        copy.id = UUID()
        copy.createdAt = Date()
        copy.lastUsedAt = Date()
        copy.copyCount = 1
        copy.isPinned = false
        copy.contentHash = "\(item.contentHash)_dup_\(copy.id.uuidString.prefix(8))"
        if let filename = item.imageFilename {
            if let cloned = storage.copyMedia(imageFilename: filename, thumbnailFilename: item.thumbnailFilename, to: copy.id) {
                copy.imageFilename = cloned.imageFilename
                copy.thumbnailFilename = cloned.thumbnailFilename
            } else if let img = storage.loadImage(filename: filename),
                      let saved = storage.saveImage(img, id: copy.id) {
                copy.imageFilename = saved.imageFilename
                copy.thumbnailFilename = saved.thumbnailFilename
            }
        }
        clips.insert(copy, at: 0)
        focusNewlyCapturedClip(copy.id)
        persistClips()
        showToast(t(.toastClipDuplicated))
    }

    private struct StorageHandoff: @unchecked Sendable {
        let storage: StorageManager
    }

    func copyImageScaled(_ item: ClipItem, scale: CGFloat = 0.5) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        let storageRef = StorageHandoff(storage: self.storage)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Decode an unshared NSImage off-main so we never touch fullImageCache instances rendered by AppKit.
            guard let img = NSImage(contentsOf: sourceURL),
                  let scaled = MediaUtilities.resizedImage(img, scale: scale) else { return }
            let w = Int(scaled.size.width)
            let h = Int(scaled.size.height)
            let handoff = ImageHandoff(image: scaled, storage: storageRef.storage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(handoff.image)
                self.monitor.suppressNextCapture()
                self.showToast(self.tf(.toastCopied1xImage, w, h))
            }
        }
    }

    func copyImageAsJPEG(_ item: ClipItem, quality: CGFloat = 0.82) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        let storageRef = StorageHandoff(storage: self.storage)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let img = NSImage(contentsOf: sourceURL),
                  let jpeg = MediaUtilities.jpegData(from: img, quality: quality),
                  let jpegImage = NSImage(data: jpeg) else { return }
            let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(jpeg.count), countStyle: .file)
            let handoff = ImageHandoff(image: jpegImage, storage: storageRef.storage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(handoff.image, jpegData: jpeg)
                self.monitor.suppressNextCapture()
                self.showToast(self.tf(.toastCopiedJPEGImage, sizeStr))
            }
        }
    }

    func copyImageRotated90(_ item: ClipItem) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        let storageRef = StorageHandoff(storage: self.storage)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let img = NSImage(contentsOf: sourceURL),
                  let rotated = MediaUtilities.rotatedImage90Clockwise(img) else { return }
            let handoff = ImageHandoff(image: rotated, storage: storageRef.storage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(handoff.image)
                self.monitor.suppressNextCapture()
                self.showToast(self.t(.toastCopiedRotatedImage))
            }
        }
    }

    func copyImageGrayscale(_ item: ClipItem) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        let storageRef = StorageHandoff(storage: self.storage)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let img = NSImage(contentsOf: sourceURL),
                  let gray = MediaUtilities.grayscaleImage(img) else { return }
            let handoff = ImageHandoff(image: gray, storage: storageRef.storage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(handoff.image)
                self.monitor.suppressNextCapture()
                self.showToast(self.t(.toastCopiedGrayscaleImage))
            }
        }
    }

    func copyImageFlipped(_ item: ClipItem, horizontal: Bool) {
        guard let filename = item.imageFilename else { return }
        let sourceURL = storage.imageURL(for: filename)
        let storageRef = StorageHandoff(storage: self.storage)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let img = NSImage(contentsOf: sourceURL),
                  let flipped = MediaUtilities.flippedImage(img, horizontal: horizontal) else { return }
            let handoff = ImageHandoff(image: flipped, storage: storageRef.storage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(handoff.image)
                self.monitor.suppressNextCapture()
                self.showToast(self.t(.toastCopiedFlippedImage))
            }
        }
    }

    /// Merges duplicate clips sharing identical normalized text or image content hashes,
    /// preserving pinned status, tags, collections, and summed reuse counts.
    @discardableResult
    func removeDuplicateClips() -> Int {
        var uniqueIndicesByKey: [String: Int] = [:]
        var merged: [ClipItem] = []
        var removedClips: [ClipItem] = []

        for clip in clips {
            let key: String
            switch clip.type {
            case .text, .code, .link, .svg, .color:
                let body = (clip.textContent ?? clip.colorHex ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                key = "\(clip.type.rawValue)::\(ContentClassifier.sha256Hex(body))"
            case .image, .screenshot:
                key = "media::\(clip.contentHash)"
            case .file:
                let joined = (clip.filePaths ?? []).sorted().joined(separator: "\n")
                key = "file::\(ContentClassifier.sha256Hex(joined))"
            }

            if let existingIdx = uniqueIndicesByKey[key] {
                var keeper = merged[existingIdx]
                keeper.isPinned = keeper.isPinned || clip.isPinned
                keeper.copyCount += clip.copyCount
                keeper.lastUsedAt = max(keeper.lastUsedAt, clip.lastUsedAt)
                keeper.createdAt = min(keeper.createdAt, clip.createdAt)
                for tag in clip.tags where !keeper.tags.contains(tag) {
                    keeper.tags.append(tag)
                }
                for colID in clip.collectionIDs where !keeper.collectionIDs.contains(colID) {
                    keeper.collectionIDs.append(colID)
                }
                if (keeper.title ?? "").isEmpty, let altTitle = clip.title, !altTitle.isEmpty {
                    keeper.title = altTitle
                }
                merged[existingIdx] = keeper
                removedClips.append(clip)
            } else {
                uniqueIndicesByKey[key] = merged.count
                merged.append(clip)
            }
        }

        let removedCount = removedClips.count
        guard removedCount > 0 else {
            showToast(t(.toastNoDuplicatesFound))
            return 0
        }

        let removedIDs = Set(removedClips.map(\.id))
        let keptFilenames = Set(merged.compactMap(\.imageFilename) + merged.compactMap(\.thumbnailFilename))
        for removed in removedClips {
            if let img = removed.imageFilename, !keptFilenames.contains(img) {
                storage.deleteMedia(for: removed)
            }
        }
        clips = merged
        pruneStaleQueueIDs()
        if !multiSelectedClipIDSet.isDisjoint(with: removedIDs) {
            multiSelectedClipIDs.removeAll { removedIDs.contains($0) }
        }
        if let pid = previewClipID, removedIDs.contains(pid) {
            previewClipID = nil
        }
        ensureValidSelection()
        persistClips()
        showToast(tf(.toastDuplicatesMergedFormat, removedCount))
        return removedCount
    }

    @discardableResult
    func pruneOrphanedMediaFiles() -> Int {
        let activeClips = clips + recentlyDeleted.map(\.item)
        let pending = pendingMediaFilenamesSnapshot()
        let count = storage.pruneOrphanedMedia(
            keeping: activeClips,
            extraImageFilenames: pending.images,
            extraThumbnailFilenames: pending.thumbnails
        )
        if count > 0 {
            storage.clearImageCaches()
            showToast(tf(.toastCacheCleanedFormat, count))
        } else {
            showToast(t(.toastCacheAlreadyClean))
        }
        return count
    }

    func cycleFilter(forward: Bool) {
        var allFilters: [TimelineFilter] = [.all, .pinned]
        allFilters.append(contentsOf: collections.map { .collection($0.id) })
        for type in ClipType.allCases where count(for: .type(type)) > 0 || activeFilter == .type(type) {
            allFilters.append(.type(type))
        }
        guard !allFilters.isEmpty else { return }
        if let idx = allFilters.firstIndex(of: activeFilter) {
            let next = (idx + (forward ? 1 : -1) + allFilters.count) % allFilters.count
            activeFilter = allFilters[next]
        } else {
            activeFilter = .all
        }
    }


    func quickPasteRecent(slotIndex: Int) {
        let list = clips
        guard slotIndex >= 0, slotIndex < list.count else { return }
        pasteClip(list[slotIndex])
    }

    func copyClipWithoutClosing(_ item: ClipItem, asPlainText: Bool = false) {
        monitor.suppressNextCapture()
        let ok = PasteService.copyToPasteboard(item: item, storage: storage, asPlainText: asPlainText)
        monitor.suppressNextCapture()
        if ok {
            showToast(t(.copied))
        }
    }

    func copyRawValue(_ value: String, label: String? = nil) {
        monitor.suppressNextCapture()
        PasteService.copyRawString(value)
        monitor.suppressNextCapture()
        showToast("\(label ?? t(.copied)): \(value)")
    }

    func togglePin(_ item: ClipItem) {
        guard let idx = clips.firstIndex(where: { $0.id == item.id }) else { return }
        clips[idx].isPinned.toggle()
        persistClips()
    }

    func deleteClip(_ item: ClipItem) {
        let previousFiltered = filteredClips
        let deletedWasSelected = (selectedClipID == item.id)
        let oldFilteredIndex = deletedWasSelected
            ? previousFiltered.firstIndex(where: { $0.id == item.id })
            : nil

        if let idx = clips.firstIndex(where: { $0.id == item.id }) {
            let removed = clips.remove(at: idx)
            var updatedDeleted = recentlyDeleted
            updatedDeleted.append((item: removed, originalIndex: idx))
            deletedBatchIDs[removed.id] = UUID()
            let dropped = trimUndoHistory(&updatedDeleted, newestBatchCount: 1)
            recentlyDeleted = updatedDeleted
            for item in dropped {
                storage.deleteMedia(for: item)
            }
        }
        let wasQueueHead = pasteQueueIDs.first == item.id
        if pasteQueuePositionMap[item.id] != nil {
            pasteQueueIDs.removeAll { $0 == item.id }
        }
        if multiSelectedClipIDSet.contains(item.id) {
            multiSelectedClipIDs.removeAll { $0 == item.id }
        }
        if wasQueueHead {
            primePasteboardWithQueueHead()
        }
        if previewClipID == item.id {
            previewClipID = nil
        }
        if let oldIdx = oldFilteredIndex {
            let remaining = filteredClips
            let visibleIDs = Set(remaining.map(\.id))
            let neighbour = previousFiltered[(oldIdx + 1)...].first(where: { visibleIDs.contains($0.id) })
                ?? previousFiltered[..<oldIdx].last(where: { visibleIDs.contains($0.id) })
            selectClipIfNeeded(neighbour?.id ?? remaining.first?.id)
        } else {
            ensureValidSelection()
        }
        persistClips()
        showToast(t(.toastClipDeletedUndoHint))
    }

    var canUndoDelete: Bool {
        !recentlyDeleted.isEmpty
    }

    /// Evicts the oldest undo entries until at most `max(undoHistoryLimit, newestBatchCount)` remain, always a
    /// whole batch at a time: an undo restores a multi-delete completely or not at all, never a remainder of it.
    /// Returns the evicted clips; the caller deletes their media.
    private func trimUndoHistory(
        _ entries: inout [(item: ClipItem, originalIndex: Int)],
        newestBatchCount: Int
    ) -> [ClipItem] {
        let limit = max(Self.undoHistoryLimit, newestBatchCount)
        var evicted: [ClipItem] = []
        var dropCount = 0
        while entries.count - dropCount > limit {
            let batchID = deletedBatchIDs[entries[dropCount].item.id]
            repeat {
                let item = entries[dropCount].item
                deletedBatchIDs.removeValue(forKey: item.id)
                evicted.append(item)
                dropCount += 1
            } while dropCount < entries.count
                && batchID != nil
                && deletedBatchIDs[entries[dropCount].item.id] == batchID
        }
        entries.removeFirst(dropCount)
        return evicted
    }

    /// Restores the most recent delete: one clip, or every clip of a multi-delete.
    @discardableResult
    func undoLastDelete() -> Bool {
        guard let lastEntry = recentlyDeleted.last else { return false }
        let batchID = deletedBatchIDs[lastEntry.item.id]
        // Entries were appended in removal order with indices taken after earlier removals in the same batch, so
        // re-inserting them newest-first reconstructs the original order.
        var restoredAny = false
        var updatedClips = clips
        var existingIDs = Set(updatedClips.map(\.id))
        let liveCollectionIDs = Set(collections.map(\.id))
        repeat {
            guard var entry = recentlyDeleted.popLast() else { break }
            deletedBatchIDs.removeValue(forKey: entry.item.id)
            // The clip may already be back (e.g. a backup import restored it); never insert a duplicate ID.
            guard !existingIDs.contains(entry.item.id) else { continue }
            // Drop collections deleted while the clip sat in the undo stack, or it would be stuck "in a collection".
            entry.item.collectionIDs.removeAll { !liveCollectionIDs.contains($0) }
            let safeIndex = max(0, min(entry.originalIndex, updatedClips.count))
            updatedClips.insert(entry.item, at: safeIndex)
            existingIDs.insert(entry.item.id)
            restoredAny = true
        } while batchID != nil && recentlyDeleted.last.map({ deletedBatchIDs[$0.item.id] == batchID }) == true

        guard restoredAny else {
            if filteredClips.contains(where: { $0.id == lastEntry.item.id }) {
                selectClipIfNeeded(lastEntry.item.id)
            } else {
                ensureValidSelection()
            }
            return false
        }
        clips = updatedClips
        if filteredClips.contains(where: { $0.id == lastEntry.item.id }) {
            selectClipIfNeeded(lastEntry.item.id)
        } else {
            ensureValidSelection()
        }
        persistClips()
        showToast(t(.toastUndoRestored))
        return true
    }


    func updateClipTitle(_ title: String, for itemID: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == itemID }) else { return }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        clips[idx].title = cleaned.isEmpty ? nil : cleaned
        persistClips()
    }

    func updateClipText(_ text: String, for itemID: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == itemID }) else { return }
        clips[idx].textContent = text
        clips[idx].characterCount = text.count
        let classification = ContentClassifier.classifyText(text)
        clips[idx].type = classification.type
        clips[idx].colorHex = classification.normalizedColorHex
        // Same hash recipe as `addTextClip`, so duplicate detection follows the edited content, not the old one.
        clips[idx].contentHash = ContentClassifier.sha256Hex("\(classification.type.rawValue)::\(text)")
        persistClips()
    }

    func clearHistory(keepPinned: Bool = true) {
        let previousCount = clips.count
        var hasRemovable = false
        if previousCount > 0 {
            for item in clips {
                if keepPinned && (item.isPinned || !item.collectionIDs.isEmpty) {
                    continue
                }
                hasRemovable = true
                storage.deleteMedia(for: item)
            }
            if hasRemovable {
                if keepPinned {
                    clips.removeAll { !$0.isPinned && $0.collectionIDs.isEmpty }
                } else {
                    clips.removeAll()
                }
            }
        }
        if !keepPinned && !recentlyDeleted.isEmpty {
            for entry in recentlyDeleted {
                storage.deleteMedia(for: entry.item)
            }
            recentlyDeleted.removeAll()
            deletedBatchIDs.removeAll()
        }
        if clips.count != previousCount {
            if clips.isEmpty {
                if !multiSelectedClipIDs.isEmpty { multiSelectedClipIDs.removeAll() }
                if previewClipID != nil { previewClipID = nil }
            } else {
                let remainingIDs = Set(clips.map(\.id))
                if !multiSelectedClipIDSet.isSubset(of: remainingIDs) {
                    multiSelectedClipIDs.removeAll { !remainingIDs.contains($0) }
                }
                if let previewID = previewClipID, !remainingIDs.contains(previewID) {
                    previewClipID = nil
                }
            }
            pruneStaleQueueIDs()
            ensureValidSelection()
            persistClips()
        }
        showToast(t(keepPinned ? .toastClearedUnpinned : .toastClearedAll))
    }

}
