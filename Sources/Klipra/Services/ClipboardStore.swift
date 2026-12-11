import AppKit
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ClipboardStore: ObservableObject {
    @Published var clips: [ClipItem] = []
    @Published var collections: [ClipCollection] = []
    @Published var settings: AppSettings {
        didSet {
            storage.saveSettings(settings)
            applySettingsSideEffects()
        }
    }

    @Published var searchQuery: String = ""
    @Published var recentSearches: [String] = []
    @Published var activeFilter: TimelineFilter = .all
    @Published var selectedSourceApp: String? = nil
    @Published var sortOrder: ClipSortOrder = .recent
    @Published var selectedClipID: UUID?
    @Published var multiSelectedClipIDs: [UUID] = []
    @Published var previewClipID: UUID?
    @Published var isPaused: Bool = false
    @Published var toastMessage: String?
    @Published var searchFocusTrigger: UUID = UUID()
    @Published var newSnippetTrigger: UUID = UUID()
    @Published var cheatSheetTrigger: UUID = UUID()
    @Published var previewZoomEvent: (id: UUID, delta: CGFloat)? = nil
    @Published var pasteQueueIDs: [UUID] = [] {
        didSet {
            syncQueueCommandVMonitor()
        }
    }
    @Published var isQueueRecording: Bool = false
    @Published var isQueuePaused: Bool = false {
        didSet {
            syncQueueCommandVMonitor()
        }
    }
    @Published var queueAfterPasteKey: QueueAfterPasteKey = .none
    @Published var queueSessionCompleted: Int = 0
    @Published var isQueueCommandVMonitorActive: Bool = false
    @Published var recentlyDeleted: [(item: ClipItem, originalIndex: Int)] = []
    var draggingClipID: UUID?

    var language: AppLanguage {
        settings.language
    }

    func t(_ key: L10nKey) -> String {
        L10n.string(key, language: settings.language)
    }

    func tf(_ key: L10nKey, _ args: CVarArg...) -> String {
        let template = L10n.string(key, language: settings.language)
        return String(format: template, arguments: args)
    }

    let storage: StorageManager
    private let monitor = ClipboardMonitor()
    private let screenshotWatcher = ScreenshotWatcher()
    private var appIconCache: [String: NSImage] = [:]
    private var toastDismissWorkItem: DispatchWorkItem?
    private var pendingPersistWorkItem: DispatchWorkItem?
    private var workspaceObserver: NSObjectProtocol?
    private let queuePasteKeyMonitor = GlobalPasteKeyMonitor()
    private var queueMonitorRetryTimer: Timer?
    private var secretExpiryTimer: Timer?
    private var lastExternalQueuePasteAt: Date = .distantPast
    private var suppressQueueAdvanceUntil: Date = .distantPast
    private let monitorsEnabled: Bool

    /// Previously active non-Klipra app so we can re-activate it before pasting
    weak var previouslyActiveApp: NSRunningApplication?
    var onRequestHideOverlays: (() -> Void)?
    var onSettingsNotchChanged: ((Bool) -> Void)?
    var onSettingsDockChanged: ((Bool) -> Void)?
    var onSettingsHotkeysChanged: ((CustomShortcuts) -> Void)?
    var onShortcutRecordingStateChanged: ((Bool) -> Void)?
    var onSettingsAppearanceChanged: ((AppAppearance) -> Void)?

    init(storage: StorageManager = StorageManager(), startMonitors: Bool = true) {
        self.storage = storage
        self.monitorsEnabled = startMonitors
        self.settings = storage.loadSettings()
        self.collections = storage.loadCollections()
        self.clips = storage.loadClips()

        if self.clips.isEmpty && startMonitors {
            seedStarterDemoClips()
        }

        self.selectedClipID = filteredClips.first?.id

        if startMonitors {
            setupMonitors()
        }
    }

    private func setupMonitors() {
        monitor.settingsProvider = { [weak self] in
            self?.settings ?? AppSettings()
        }
        monitor.onCapture = { [weak self] payload in
            Task { @MainActor [weak self] in
                self?.ingestCapturedPayload(payload)
            }
        }
        monitor.start()

        screenshotWatcher.onScreenshotDetected = { [weak self] url in
            Task { @MainActor [weak self] in
                self?.ingestScreenshotFile(url)
            }
        }
        if settings.watchScreenshotsFolder {
            screenshotWatcher.start()
        }

        // Continuously track the most recently active non-Klipra app for reliable direct paste
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previouslyActiveApp = front
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            Task { @MainActor [weak self] in
                self?.previouslyActiveApp = app
            }
        }

        queuePasteKeyMonitor.onCommandVDetected = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleExternalCommandV()
            }
        }

        let expTimer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = self?.sweepExpiredSecrets()
            }
        }
        RunLoop.main.add(expTimer, forMode: .common)
        secretExpiryTimer = expTimer

        // Gentle background startup hygiene: remove orphaned media files off the launch path
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self else { return }
            let keep = self.clips + self.recentlyDeleted.map(\.item)
            _ = self.storage.pruneOrphanedMedia(keeping: keep)
        }
    }

    private func applySettingsSideEffects() {
        if settings.watchScreenshotsFolder {
            screenshotWatcher.start()
        } else {
            screenshotWatcher.stop()
        }
        onSettingsNotchChanged?(settings.notchShelfEnabled)
        onSettingsDockChanged?(settings.showInDock)
        onSettingsHotkeysChanged?(settings.shortcuts)
        onSettingsAppearanceChanged?(settings.appearance)
    }

    // MARK: - Filtering & Search

    var availableSourceApps: [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for item in clips {
            if let name = item.sourceAppName, !name.isEmpty, seen.insert(name).inserted {
                ordered.append(name)
            }
        }
        return ordered
    }

    var todayClipCount: Int {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return clips.filter { $0.createdAt >= startOfToday }.count
    }

    func recordSearchQuery(_ query: String) {
        let cleaned = query
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard cleaned.count >= 2 else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(cleaned) == .orderedSame }
        recentSearches.insert(cleaned, at: 0)
        if recentSearches.count > 6 {
            recentSearches = Array(recentSearches.prefix(6))
        }
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
    }

    var filteredClips: [ClipItem] {
        let parsedQuery = ParsedSearchQuery.parse(searchQuery)

        let base = clips.filter { item in
            switch activeFilter {
            case .all:
                break
            case .pinned:
                if !item.isPinned { return false }
            case .type(let clipType):
                if item.type != clipType { return false }
            case .collection(let colID):
                if !item.collectionIDs.contains(colID) { return false }
            }

            if let app = selectedSourceApp, item.sourceAppName != app {
                return false
            }

            if !parsedQuery.isEmpty {
                return parsedQuery.matches(item)
            }
            return true
        }

        let sorted: [ClipItem]
        switch sortOrder {
        case .recent:
            sorted = base
        case .mostUsed:
            sorted = base.sorted { lhs, rhs in
                if lhs.copyCount != rhs.copyCount {
                    return lhs.copyCount > rhs.copyCount
                }
                return lhs.lastUsedAt > rhs.lastUsedAt
            }
        }

        if settings.pinToTopFirst {
            let pinned = sorted.filter(\.isPinned)
            let others = sorted.filter { !$0.isPinned }
            return pinned + others
        }
        return sorted
    }

    var selectedClip: ClipItem? {
        if let id = selectedClipID, let match = filteredClips.first(where: { $0.id == id }) {
            return match
        }
        return filteredClips.first
    }

    var previewClip: ClipItem? {
        guard let id = previewClipID else { return nil }
        return clips.first(where: { $0.id == id })
    }

    func count(for filter: TimelineFilter) -> Int {
        switch filter {
        case .all: return clips.count
        case .pinned: return clips.filter(\.isPinned).count
        case .type(let t): return clips.filter { $0.type == t }.count
        case .collection(let id): return clips.filter { $0.collectionIDs.contains(id) }.count
        }
    }

    // MARK: - Selection Navigation

    func moveSelection(by delta: Int) {
        let list = filteredClips
        guard !list.isEmpty else {
            selectedClipID = nil
            return
        }
        if let currentID = selectedClipID, let idx = list.firstIndex(where: { $0.id == currentID }) {
            let nextIdx = max(0, min(list.count - 1, idx + delta))
            selectedClipID = list[nextIdx].id
        } else {
            selectedClipID = list.first?.id
        }
    }

    func jumpToEdge(first: Bool) {
        let list = filteredClips
        selectedClipID = first ? list.first?.id : list.last?.id
    }

    func resetAllFilters() {
        searchQuery = ""
        activeFilter = .all
        selectedSourceApp = nil
        sortOrder = .recent
        multiSelectedClipIDs.removeAll()
        ensureValidSelection()
    }

    // MARK: - Multi-Select & Batch Actions

    var hasMultiSelection: Bool {
        multiSelectedClipIDs.count > 1
    }

    func isMultiSelected(_ id: UUID) -> Bool {
        multiSelectedClipIDs.contains(id)
    }

    func clearMultiSelection() {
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
        multiSelectedClipIDs.compactMap { id in
            clips.first(where: { $0.id == id })
        }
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

        monitor.suppressNextCapture(for: 1.0)
        PasteService.copyRawString(merged)
        monitor.suppressNextCapture(for: 1.0)
        clearMultiSelection()
        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
            if let prevApp = previouslyActiveApp,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45)
            showToast(tf(.toastMergedPasted, pieces.count))
        } else {
            showToast(tf(.toastMergedCopied, pieces.count))
        }
    }

    func addMultiSelectedToQueue() {
        let items = multiSelectedClips
        guard !items.isEmpty else { return }
        var added = 0
        for item in items where !pasteQueueIDs.contains(item.id) {
            pasteQueueIDs.append(item.id)
            added += 1
        }
        if added > 0 {
            primePasteboardWithQueueHead()
            showToast(tf(.toastBatchAddedToQueue, added))
        }
        clearMultiSelection()
    }

    func pinAllMultiSelected() {
        let idSet = Set(multiSelectedClipIDs)
        guard !idSet.isEmpty else { return }
        for idx in clips.indices where idSet.contains(clips[idx].id) {
            clips[idx].isPinned = true
        }
        persistClips()
        showToast(tf(.toastBatchPinned, idSet.count))
        clearMultiSelection()
    }

    func addMultiSelected(toCollection collectionID: UUID) {
        let idSet = Set(multiSelectedClipIDs)
        guard !idSet.isEmpty else { return }
        for idx in clips.indices where idSet.contains(clips[idx].id) {
            if !clips[idx].collectionIDs.contains(collectionID) {
                clips[idx].collectionIDs.append(collectionID)
            }
        }
        persistClips()
        if let name = collections.first(where: { $0.id == collectionID })?.name {
            showToast(tf(.toastAddedToCollection, name))
        }
        clearMultiSelection()
    }

    func deleteMultiSelected() {
        let targets = multiSelectedClips
        guard !targets.isEmpty else { return }
        for item in targets {
            if let idx = clips.firstIndex(where: { $0.id == item.id }) {
                let removed = clips.remove(at: idx)
                recentlyDeleted.append((item: removed, originalIndex: idx))
                if recentlyDeleted.count > 20 {
                    let dropped = recentlyDeleted.removeFirst()
                    storage.deleteMedia(for: dropped.item)
                }
            }
            pasteQueueIDs.removeAll { $0 == item.id }
            if previewClipID == item.id {
                previewClipID = nil
            }
        }
        primePasteboardWithQueueHead()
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

    func copyAsDataURI(_ item: ClipItem, format: DataURIFormat = .dataURI) {
        guard let payload = dataURIPayload(for: item) else { return }
        let formatted = payload.formatted(as: format, title: item.displayTitle)
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawString(formatted)
        monitor.suppressNextCapture(for: 0.9)
        showToast(tf(.toastDataURICopied, t(format.l10nKey), payload.formattedByteSize))
    }

    func copyQRCodeImage(from content: String, correctionLevel: String = "M") {
        guard let pngData = MediaUtilities.generateExportableQRCodePNG(
            from: content,
            correctionLevel: correctionLevel
        ),
              let image = NSImage(data: pngData) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(image, pngData: pngData)
        monitor.suppressNextCapture(for: 0.9)
        showToast(t(.qrCopiedToast))
    }

    func saveQRCodeImage(from content: String, suggestedName: String, correctionLevel: String = "M") {
        guard let pngData = MediaUtilities.generateExportableQRCodePNG(
            from: content,
            correctionLevel: correctionLevel
        ) else { return }
        let safeBase = Self.sanitizedExportFilename(suggestedName, maxLength: 40)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(safeBase)-QR.png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try pngData.write(to: dest, options: [.atomic])
                showToast(t(.qrSavedToast))
            } catch {
                // Ignore save errors cleanly
            }
        }
    }

    func ensureValidSelection() {
        let list = filteredClips
        if let id = selectedClipID, list.contains(where: { $0.id == id }) {
            return
        }
        selectedClipID = list.first?.id
    }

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
    func addTextClip(
        _ text: String,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        title: String? = nil,
        isPinned: Bool = false,
        collectionIDs: [UUID] = []
    ) -> ClipItem {
        let safeText = text.count > Self.maxPersistedTextLength
            ? String(text.prefix(Self.maxPersistedTextLength))
            : text
        let classification = ContentClassifier.classifyText(safeText)
        let hash = ContentClassifier.sha256Hex("\(classification.type.rawValue)::\(safeText)")

        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            var existing = clips.remove(at: existingIdx)
            existing.lastUsedAt = Date()
            existing.copyCount += 1
            if let sourceAppName { existing.sourceAppName = sourceAppName }
            if let sourceAppBundleID { existing.sourceAppBundleID = sourceAppBundleID }
            clips.insert(existing, at: 0)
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

    func addImageClip(
        _ image: NSImage,
        dataHash: String,
        isScreenshot: Bool,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        title: String? = nil
    ) {
        let hash = "img::\(dataHash)"
        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            var existing = clips.remove(at: existingIdx)
            existing.lastUsedAt = Date()
            existing.copyCount += 1
            clips.insert(existing, at: 0)
            enqueueIfRecording(existing)
            persistClips()
            return
        }

        let id = UUID()
        guard let saved = storage.saveImage(image, id: id) else { return }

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
    }

    func addFilesClip(
        _ urls: [URL],
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil
    ) {
        // If single image file dropped/copied, treat as visual image if readable (including extensionless temp screenshots)
        if urls.count == 1, let first = urls.first {
            let ext = first.pathExtension.lowercased()
            let knownImageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "tiff", "tif", "heic", "heif", "bmp", "gif"]
            let shouldTryImage = knownImageExts.contains(ext) || ClipboardMonitor.isTemporaryOrCacheImageFile(first)
            if shouldTryImage,
               let data = try? Data(contentsOf: first),
               !data.isEmpty,
               let img = NSImage(data: data) {
                let isShot = ScreenshotWatcher.isLikelyScreenshotFilename(first.lastPathComponent)
                    || ClipboardMonitor.isLikelyScreenshotSource(bundleID: sourceAppBundleID, appName: sourceAppName)
                addImageClip(
                    img,
                    dataHash: ContentClassifier.sha256Hex(data),
                    isScreenshot: isShot,
                    sourceAppName: sourceAppName ?? (isShot ? "Screenshot" : "Finder"),
                    sourceAppBundleID: sourceAppBundleID ?? (isShot ? "com.apple.screencaptureui" : "com.apple.finder"),
                    title: first.lastPathComponent
                )
                return
            }
            if ext == "svg", let svgText = try? String(contentsOf: first, encoding: .utf8) {
                addTextClip(
                    svgText,
                    sourceAppName: sourceAppName ?? "Finder",
                    sourceAppBundleID: sourceAppBundleID ?? "com.apple.finder",
                    title: first.lastPathComponent
                )
                return
            }
        }

        let paths = urls.map(\.path)
        let hash = ContentClassifier.sha256Hex("files::" + paths.joined(separator: "|"))
        if let existingIdx = clips.firstIndex(where: { $0.contentHash == hash }) {
            var existing = clips.remove(at: existingIdx)
            existing.lastUsedAt = Date()
            existing.copyCount += 1
            clips.insert(existing, at: 0)
            enqueueIfRecording(existing)
            persistClips()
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
    }

    func ingestScreenshotFile(_ url: URL) {
        guard let data = try? Data(contentsOf: url),
              let image = NSImage(data: data) else { return }
        addImageClip(
            image,
            dataHash: ContentClassifier.sha256Hex(data),
            isScreenshot: true,
            sourceAppName: "Screenshot",
            sourceAppBundleID: "com.apple.screencaptureui",
            title: url.lastPathComponent
        )
    }

    private func insertClip(_ item: ClipItem) {
        clips.insert(item, at: 0)
        enqueueIfRecording(item)
        enforceRetentionLimit()
        persistClips()
        if selectedClipID == nil {
            selectedClipID = item.id
        }
        if settings.playSoundOnCopy {
            NSSound(named: .init("Tink"))?.play()
        }
    }

    private func enqueueIfRecording(_ item: ClipItem) {
        guard isQueueRecording else { return }
        if !pasteQueueIDs.contains(item.id) {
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

    private func enforceRetentionLimit() {
        let limit = settings.historyLimit
        guard limit > 0 else { return }
        let unpinned = clips.filter { !$0.isPinned && $0.collectionIDs.isEmpty }
        guard unpinned.count > limit else { return }

        let overflowCount = unpinned.count - limit
        let toRemoveIDs = Set(unpinned.suffix(overflowCount).map(\.id))
        for item in clips where toRemoveIDs.contains(item.id) {
            storage.deleteMedia(for: item)
        }
        clips.removeAll { toRemoveIDs.contains($0.id) }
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

    // MARK: - Paste & Actions

    @discardableResult
    func pasteClip(
        _ item: ClipItem,
        asPlainText: Bool? = nil,
        suppressFallbackToast: Bool = false
    ) -> PasteOutcome {
        let plain = asPlainText ?? settings.pasteAsPlainTextByDefault
        monitor.suppressNextCapture(for: 1.0)

        let copied = PasteService.copyToPasteboard(item: item, storage: storage, asPlainText: plain)
        // Update monitor changeCount AFTER pasteboard write so we never self-re-capture
        monitor.suppressNextCapture(for: 1.0)
        guard copied else { return .failed }

        // Bump lastUsedAt
        if let idx = clips.firstIndex(where: { $0.id == item.id }) {
            clips[idx].lastUsedAt = Date()
            let updated = clips.remove(at: idx)
            clips.insert(updated, at: 0)
            persistClips()
        }

        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
            if let prevApp = previouslyActiveApp,
               !prevApp.isTerminated,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45)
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

        monitor.suppressNextCapture(for: 1.0)
        PasteService.copyRawString(transformed)
        monitor.suppressNextCapture(for: 1.0)
        onRequestHideOverlays?()

        if settings.directPasteEnabled && PasteService.hasAccessibilityPermission {
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
            if let prevApp = previouslyActiveApp,
               !prevApp.isTerminated,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45)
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
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(sanitizedBase).png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let dest = panel.url {
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: sourceURL, to: dest)
                showToast(t(.toastSavedImage))
            } catch {
                // Ignore save errors cleanly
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
            try? process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0,
                  let data = try? Data(contentsOf: tempURL),
                  !data.isEmpty,
                  let image = NSImage(data: data) else {
                return
            }
            let hash = ContentClassifier.sha256Hex(data)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.addImageClip(
                    image,
                    dataHash: hash,
                    isScreenshot: true,
                    sourceAppName: "Screenshot",
                    sourceAppBundleID: "com.apple.screencaptureui"
                )
                self.monitor.suppressNextCapture(for: 0.9)
                PasteService.copyRawImage(image, pngData: data)
                self.monitor.suppressNextCapture(for: 0.9)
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
                self.monitor.suppressNextCapture(for: 0.9)
                PasteService.copyRawString(hex)
                self.monitor.suppressNextCapture(for: 0.9)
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
        storage.saveCollections(collections)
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
        let expiredIDs = Set(clips.filter { item in
            guard !item.isPinned,
                  (item.type == .text || item.type == .code),
                  let raw = item.textContent,
                  SensitiveContentDetector.isLikelySecret(raw) else {
                return false
            }
            return item.lastUsedAt < cutoff
        }.map(\.id))

        guard !expiredIDs.isEmpty else { return 0 }
        clips.removeAll { expiredIDs.contains($0.id) }
        pasteQueueIDs.removeAll { expiredIDs.contains($0) }
        if let pid = previewClipID, expiredIDs.contains(pid) {
            previewClipID = nil
        }
        ensureValidSelection()
        persistClips()
        return expiredIDs.count
    }

    func addTag(_ rawTag: String, to clipID: UUID) {
        let cleaned = rawTag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .lowercased()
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
        if let filename = item.imageFilename,
           let img = storage.loadImage(filename: filename),
           let saved = storage.saveImage(img, id: copy.id) {
            copy.imageFilename = saved.imageFilename
            copy.thumbnailFilename = saved.thumbnailFilename
        }
        clips.insert(copy, at: 0)
        selectedClipID = copy.id
        persistClips()
        showToast(t(.toastClipDuplicated))
    }

    func copyImageScaled(_ item: ClipItem, scale: CGFloat = 0.5) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let scaled = MediaUtilities.resizedImage(img, scale: scale) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(scaled)
        monitor.suppressNextCapture(for: 0.9)
        showToast(tf(.toastCopied1xImage, Int(scaled.size.width), Int(scaled.size.height)))
    }

    func copyImageAsJPEG(_ item: ClipItem, quality: CGFloat = 0.82) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let jpeg = MediaUtilities.jpegData(from: img, quality: quality),
              let jpegImage = NSImage(data: jpeg) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(jpegImage, jpegData: jpeg)
        monitor.suppressNextCapture(for: 0.9)
        let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(jpeg.count), countStyle: .file)
        showToast(tf(.toastCopiedJPEGImage, sizeStr))
    }

    func copyImageRotated90(_ item: ClipItem) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let rotated = MediaUtilities.rotatedImage90Clockwise(img) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(rotated)
        monitor.suppressNextCapture(for: 0.9)
        showToast(tf(.toastCopiedRotatedImage, Int(rotated.size.width), Int(rotated.size.height)))
    }

    func copyImageGrayscale(_ item: ClipItem) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let gray = MediaUtilities.grayscaleImage(img) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(gray)
        monitor.suppressNextCapture(for: 0.9)
        showToast(t(.toastCopiedGrayscaleImage))
    }

    func copyImageFlipped(_ item: ClipItem, horizontal: Bool) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let flipped = MediaUtilities.flippedImage(img, horizontal: horizontal) else { return }
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawImage(flipped)
        monitor.suppressNextCapture(for: 0.9)
        showToast(t(.toastCopiedFlippedImage))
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
        multiSelectedClipIDs.removeAll { removedIDs.contains($0) }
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
        let count = storage.pruneOrphanedMedia(keeping: activeClips)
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

    // MARK: - Export / Import Backup

    func exportBackup(to url: URL) throws -> Int {
        let payload = KlipraBackupPayload(collections: collections, clips: clips)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        try data.write(to: url, options: [.atomic])
        return clips.count
    }

    func importBackup(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        let payload: KlipraBackupPayload
        if let decoded = try? isoDecoder.decode(KlipraBackupPayload.self, from: data) {
            payload = decoded
        } else {
            let fallbackDecoder = JSONDecoder()
            payload = try fallbackDecoder.decode(KlipraBackupPayload.self, from: data)
        }

        // Merge collections by ID (deduplicating within payload as well)
        var seenColIDs = Set(collections.map(\.id))
        for col in payload.collections where seenColIDs.insert(col.id).inserted {
            collections.append(col)
        }
        storage.saveCollections(collections)

        // Merge clips by contentHash (deduplicating both against existing clips and within backup file)
        var seenHashes = Set(clips.map(\.contentHash))
        var importedCount = 0
        for clip in payload.clips where seenHashes.insert(clip.contentHash).inserted {
            clips.append(clip)
            importedCount += 1
        }
        clips.sort { $0.lastUsedAt > $1.lastUsedAt }
        persistClips()
        ensureValidSelection()
        return importedCount
    }

    func presentExportBackupPanel() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Klipra-Backup.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let count = try exportBackup(to: url)
                showToast(tf(.toastExportSuccess, count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    func presentImportBackupPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let count = try importBackup(from: url)
                showToast(tf(.toastImportSuccess, count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    /// Formats a list of clips into a clean, readable Markdown digest report.
    func buildMarkdownExport(for items: [ClipItem]) -> String {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime]
        var lines: [String] = [
            "# Klipra Clipboard Export",
            "",
            "- Generated: \(df.string(from: Date()))",
            "- Total Clips: \(items.count)",
            ""
        ]

        for (index, item) in items.enumerated() {
            let title = item.displayTitle
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("---")
            lines.append("")
            lines.append("## \(index + 1). \(title.isEmpty ? "Clip" : title)")
            var meta: [String] = [
                "Type: `\(item.type.rawValue)`",
                "Source: \(item.sourceAppName ?? "Unknown")",
                "Saved: \(df.string(from: item.createdAt))"
            ]
            if item.isPinned { meta.append("Pinned") }
            if !item.tags.isEmpty {
                meta.append("Tags: " + item.tags.map { "#\($0)" }.joined(separator: " "))
            }
            lines.append("")
            lines.append("> " + meta.joined(separator: " · "))
            lines.append("")

            switch item.type {
            case .code:
                let code = item.textContent ?? ""
                let lang = SyntaxHighlighter.detectLanguage(code).lowercased()
                lines.append("```\(lang)")
                lines.append(code)
                lines.append("```")
            case .svg:
                lines.append("```xml")
                lines.append(item.textContent ?? "")
                lines.append("```")
            case .link:
                let url = (item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                lines.append("[\(url)](\(url))")
            case .color:
                let hex = item.colorHex ?? item.textContent ?? ""
                lines.append("`\(hex)`")
            case .file:
                for path in (item.filePaths ?? []) {
                    lines.append("- `\(path)`")
                }
            case .image, .screenshot:
                if let res = item.resolutionText {
                    lines.append("*Image (\(res))*")
                }
                if let ocr = item.ocrText, !ocr.isEmpty {
                    lines.append("")
                    lines.append("**OCR Text:**")
                    lines.append("")
                    lines.append("```text")
                    lines.append(ocr)
                    lines.append("```")
                }
            case .text:
                lines.append(item.textContent ?? "")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    func exportFilteredClipsAsMarkdown() {
        let targets = filteredClips.isEmpty ? clips : filteredClips
        guard !targets.isEmpty else { return }
        let markdown = buildMarkdownExport(for: targets)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Klipra-Clips.md"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try markdown.write(to: url, atomically: true, encoding: .utf8)
                showToast(tf(.toastMarkdownExported, targets.count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    func quickPasteRecent(slotIndex: Int) {
        let list = clips
        guard slotIndex >= 0, slotIndex < list.count else { return }
        pasteClip(list[slotIndex])
    }

    func copyClipWithoutClosing(_ item: ClipItem, asPlainText: Bool = false) {
        monitor.suppressNextCapture(for: 0.9)
        let ok = PasteService.copyToPasteboard(item: item, storage: storage, asPlainText: asPlainText)
        monitor.suppressNextCapture(for: 0.9)
        if ok {
            showToast(t(.copied))
        }
    }

    func copyRawValue(_ value: String, label: String = "Copied") {
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawString(value)
        monitor.suppressNextCapture(for: 0.9)
        showToast("\(label): \(value)")
    }

    func togglePin(_ item: ClipItem) {
        guard let idx = clips.firstIndex(where: { $0.id == item.id }) else { return }
        clips[idx].isPinned.toggle()
        persistClips()
    }

    func deleteClip(_ item: ClipItem) {
        if let idx = clips.firstIndex(where: { $0.id == item.id }) {
            let removed = clips.remove(at: idx)
            recentlyDeleted.append((item: removed, originalIndex: idx))
            if recentlyDeleted.count > 20 {
                let dropped = recentlyDeleted.removeFirst()
                storage.deleteMedia(for: dropped.item)
            }
        }
        let wasQueueHead = pasteQueueIDs.first == item.id
        pasteQueueIDs.removeAll { $0 == item.id }
        multiSelectedClipIDs.removeAll { $0 == item.id }
        if wasQueueHead {
            primePasteboardWithQueueHead()
        }
        if previewClipID == item.id {
            previewClipID = nil
        }
        ensureValidSelection()
        persistClips()
        showToast(t(.toastClipDeletedUndoHint))
    }

    var canUndoDelete: Bool {
        !recentlyDeleted.isEmpty
    }

    @discardableResult
    func undoLastDelete() -> Bool {
        guard let last = recentlyDeleted.popLast() else { return false }
        let safeIndex = max(0, min(last.originalIndex, clips.count))
        clips.insert(last.item, at: safeIndex)
        selectedClipID = last.item.id
        persistClips()
        showToast(t(.toastUndoRestored))
        return true
    }

    // MARK: - Sequential Paste Queue (FIFO)

    var queuedClips: [ClipItem] {
        pasteQueueIDs.compactMap { id in
            clips.first(where: { $0.id == id })
        }
    }

    func queuePosition(for itemID: UUID) -> Int? {
        guard let idx = pasteQueueIDs.firstIndex(of: itemID) else { return nil }
        return idx + 1
    }

    func toggleInPasteQueue(_ item: ClipItem) {
        if let idx = pasteQueueIDs.firstIndex(of: item.id) {
            pasteQueueIDs.remove(at: idx)
            primePasteboardWithQueueHead()
            showToast(t(.toastRemovedFromQueue))
        } else {
            pasteQueueIDs.append(item.id)
            primePasteboardWithQueueHead()
            showToast(tf(.toastAddedToQueue, pasteQueueIDs.count))
        }
    }

    func removeFromPasteQueue(_ itemID: UUID) {
        let wasHead = pasteQueueIDs.first == itemID
        pasteQueueIDs.removeAll { $0 == itemID }
        if wasHead {
            primePasteboardWithQueueHead()
        }
    }

    func moveQueuedItem(at index: Int, by delta: Int) {
        let target = index + delta
        guard index >= 0, index < pasteQueueIDs.count,
              target >= 0, target < pasteQueueIDs.count else { return }
        let moved = pasteQueueIDs.remove(at: index)
        pasteQueueIDs.insert(moved, at: target)
        if index == 0 || target == 0 {
            primePasteboardWithQueueHead()
        }
    }

    func promoteQueuedItemToFront(_ itemID: UUID) {
        guard let idx = pasteQueueIDs.firstIndex(of: itemID), idx > 0 else { return }
        let id = pasteQueueIDs.remove(at: idx)
        pasteQueueIDs.insert(id, at: 0)
        primePasteboardWithQueueHead()
    }

    func skipNextQueuedItem() {
        guard !pasteQueueIDs.isEmpty else { return }
        pasteQueueIDs.removeFirst()
        if pasteQueueIDs.isEmpty {
            isQueueRecording = false
            showToast(t(.toastQueueCleared))
        } else {
            primePasteboardWithQueueHead()
        }
    }

    func reversePasteQueue() {
        guard pasteQueueIDs.count > 1 else { return }
        pasteQueueIDs.reverse()
        primePasteboardWithQueueHead()
    }

    func toggleQueueRecording() {
        isQueueRecording.toggle()
        if isQueueRecording && !pasteQueueIDs.isEmpty {
            primePasteboardWithQueueHead()
        }
        showToast(t(isQueueRecording ? .toastQueueRecordingOn : .toastQueueRecordingOff))
    }

    /// One-key global toggle: starts FIFO Paste Queue when idle, or closes & clears it cleanly when active.
    func togglePasteQueueMode() {
        if isQueueRecording || !pasteQueueIDs.isEmpty {
            clearPasteQueue()
        } else {
            toggleQueueRecording()
        }
    }

    func clearPasteQueue() {
        pasteQueueIDs.removeAll()
        isQueueRecording = false
        isQueuePaused = false
        queueSessionCompleted = 0
        showToast(t(.toastQueueCleared))
    }

    func toggleQueuePause() {
        isQueuePaused.toggle()
        if !isQueuePaused {
            primePasteboardWithQueueHead()
        }
    }

    @discardableResult
    func copyAllRemainingQueuedItemsMerged() -> Bool {
        let items = queuedClips
        guard !items.isEmpty else { return false }
        let pieces: [String] = items.compactMap { clip in
            if let text = clip.textContent, !text.isEmpty { return text }
            if let ocr = clip.ocrText, !ocr.isEmpty { return ocr }
            if let paths = clip.filePaths, !paths.isEmpty { return paths.joined(separator: "\n") }
            return clip.displayTitle
        }
        guard !pieces.isEmpty else { return false }
        let merged = pieces.joined(separator: "\n")
        monitor.suppressNextCapture(for: 0.9)
        PasteService.copyRawString(merged)
        monitor.suppressNextCapture(for: 0.9)
        showToast(tf(.toastQueueMergedCopied, items.count))
        return true
    }

    static func sanitizedExportFilename(_ raw: String, strippingExtension: String? = nil, maxLength: Int = 48) -> String {
        var cleaned = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let ext = strippingExtension, !ext.isEmpty {
            let suffix = ".\(ext.lowercased())"
            if cleaned.lowercased().hasSuffix(suffix) {
                cleaned = String(cleaned.dropLast(suffix.count))
            }
        }
        cleaned = String(cleaned.prefix(maxLength)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? "Klipra" : cleaned
    }

    func exportSingleClipToFile(_ item: ClipItem) {
        if item.type == .image || item.type == .screenshot {
            saveImageToDisk(item)
            return
        }
        guard let text = item.textContent, !text.isEmpty else { return }
        let ext: String
        let contentType: UTType
        switch item.type {
        case .svg:
            ext = "svg"
            contentType = .svg
        case .code:
            let lang = SyntaxHighlighter.detectLanguage(text).lowercased()
            let extMap: [String: String] = [
                "json": "json", "swift": "swift", "python": "py", "typescript": "ts",
                "javascript": "js", "html": "html", "css": "css", "sql": "sql",
                "bash": "sh", "shell": "sh", "yaml": "yaml", "rust": "rs",
                "go": "go", "markdown": "md", "xml": "xml", "kotlin": "kt",
                "java": "java", "c++": "cpp", "c": "c", "ruby": "rb"
            ]
            ext = extMap[lang] ?? "txt"
            contentType = ext == "json" ? .json : .plainText
        default:
            ext = "txt"
            contentType = .plainText
        }

        let safeBase = Self.sanitizedExportFilename(item.displayTitle, strippingExtension: ext, maxLength: 40)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(safeBase).\(ext)"
        panel.allowedContentTypes = [contentType]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try text.write(to: dest, atomically: true, encoding: .utf8)
                showToast(t(.toastClipExported))
            } catch {
                // Ignore save errors cleanly
            }
        }
    }

    /// Writes the current FIFO head (#1) onto NSPasteboard so pressing normal ⌘V pastes #1 immediately.
    func primePasteboardWithQueueHead() {
        guard monitorsEnabled, !isQueuePaused else { return }
        guard let headClip = queuedClips.first else { return }
        monitor.suppressNextCapture(for: 0.9)
        _ = PasteService.copyToPasteboard(
            item: headClip,
            storage: storage,
            asPlainText: settings.pasteAsPlainTextByDefault
        )
        monitor.suppressNextCapture(for: 0.9)
    }

    func retryQueueCommandVMonitor() {
        syncQueueCommandVMonitor()
    }

    private func syncQueueCommandVMonitor() {
        guard monitorsEnabled else { return }
        if pasteQueueIDs.isEmpty || isQueuePaused {
            queuePasteKeyMonitor.stop()
            queueMonitorRetryTimer?.invalidate()
            queueMonitorRetryTimer = nil
            isQueueCommandVMonitorActive = false
            return
        }

        let started = queuePasteKeyMonitor.start()
        isQueueCommandVMonitorActive = started

        if started {
            queueMonitorRetryTimer?.invalidate()
            queueMonitorRetryTimer = nil
        } else if queueMonitorRetryTimer == nil {
            // Auto-retry every 1.5s so granting Accessibility takes effect immediately without restarting
            let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.syncQueueCommandVMonitor()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            queueMonitorRetryTimer = timer
        }
    }

    private func handleExternalCommandV() {
        // Ignore ⌘V typed inside Klipra's own windows (e.g. search bar / snippet editor)
        guard !NSApp.isActive else { return }
        guard !pasteQueueIDs.isEmpty else { return }
        let now = Date()
        guard now >= suppressQueueAdvanceUntil else { return }
        guard now.timeIntervalSince(lastExternalQueuePasteAt) >= 0.16 else { return }
        lastExternalQueuePasteAt = now

        // Allow the target app 0.12s to finish reading #1 from NSPasteboard before loading #2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.advanceQueueAfterExternalPaste()
        }
    }

    @discardableResult
    func advanceQueueAfterExternalPaste() -> Bool {
        while let poppedID = pasteQueueIDs.first {
            pasteQueueIDs.removeFirst()
            if let idx = clips.firstIndex(where: { $0.id == poppedID }) {
                clips[idx].lastUsedAt = Date()
                queueSessionCompleted += 1
                persistClips()

                // Optional auto-Tab / auto-Enter after paste for rapid form filling
                if queueAfterPasteKey != .none && monitorsEnabled {
                    let keyCode: CGKeyCode = queueAfterPasteKey == .tab ? 48 : 36
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                        PasteService.simulateKey(keyCode: keyCode)
                    }
                }

                let remaining = pasteQueueIDs.count
                if remaining > 0 {
                    primePasteboardWithQueueHead()
                    showToast(tf(.toastQueuePastedRemaining, remaining))
                } else {
                    isQueueRecording = false
                    isQueuePaused = false
                    queueSessionCompleted = 0
                    showToast(t(.toastQueueCompleted))
                }
                return true
            }
        }
        isQueueRecording = false
        isQueuePaused = false
        queueSessionCompleted = 0
        return false
    }

    @discardableResult
    func pasteNextFromQueue() -> Bool {
        // Drop any stale IDs no longer in clips
        while let nextID = pasteQueueIDs.first {
            pasteQueueIDs.removeFirst()
            if let clip = clips.first(where: { $0.id == nextID }) {
                let outcome = pasteClip(clip, suppressFallbackToast: true)
                let remaining = pasteQueueIDs.count
                if remaining == 0 {
                    isQueueRecording = false
                } else if outcome == .pastedDirectly {
                    // After synthetic ⌘V finishes reading #1, prime #2 so the user can press ⌘V directly next
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                        self?.primePasteboardWithQueueHead()
                    }
                }

                switch outcome {
                case .pastedDirectly:
                    if remaining > 0 {
                        showToast(tf(.toastQueuePastedRemaining, remaining))
                    } else {
                        showToast(t(.toastQueueCompleted))
                    }
                case .copiedOnly:
                    if remaining > 0 {
                        showToast(tf(.toastQueueCopiedRemaining, remaining))
                    } else {
                        showToast(t(.toastQueueCopiedCompleted))
                    }
                case .failed:
                    continue
                }
                return true
            }
        }
        isQueueRecording = false
        showToast(t(.toastQueueEmpty))
        return false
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
        persistClips()
    }

    func clearHistory(keepPinned: Bool = true) {
        for item in clips {
            if keepPinned && (item.isPinned || !item.collectionIDs.isEmpty) {
                continue
            }
            storage.deleteMedia(for: item)
        }
        if keepPinned {
            clips.removeAll { !$0.isPinned && $0.collectionIDs.isEmpty }
        } else {
            clips.removeAll()
            for entry in recentlyDeleted {
                storage.deleteMedia(for: entry.item)
            }
            recentlyDeleted.removeAll()
        }
        let remainingIDs = Set(clips.map(\.id))
        multiSelectedClipIDs.removeAll { !remainingIDs.contains($0) }
        if let previewID = previewClipID, !remainingIDs.contains(previewID) {
            previewClipID = nil
        }
        pruneStaleQueueIDs()
        ensureValidSelection()
        persistClips()
        showToast(t(keepPinned ? .toastClearedUnpinned : .toastClearedAll))
    }

    // MARK: - Collections (Pinboards)

    func createCollection(name: String, icon: String, accentHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let col = ClipCollection(name: trimmed, icon: icon, accentHex: accentHex)
        collections.append(col)
        storage.saveCollections(collections)
        activeFilter = .collection(col.id)
    }

    func deleteCollection(_ collection: ClipCollection) {
        collections.removeAll { $0.id == collection.id }
        for idx in clips.indices {
            clips[idx].collectionIDs.removeAll { $0 == collection.id }
        }
        if activeFilter == .collection(collection.id) {
            activeFilter = .all
        }
        storage.saveCollections(collections)
        persistClips()
    }

    func toggleCollection(_ collectionID: UUID, for itemID: UUID) {
        guard let idx = clips.firstIndex(where: { $0.id == itemID }) else { return }
        if clips[idx].collectionIDs.contains(collectionID) {
            clips[idx].collectionIDs.removeAll { $0 == collectionID }
        } else {
            clips[idx].collectionIDs.append(collectionID)
        }
        persistClips()
    }

    // MARK: - App Icon Lookup

    func sourceAppIcon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = appIconCache[bundleID] {
            return cached
        }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            appIconCache[bundleID] = icon
            return icon
        }
        return nil
    }

    // MARK: - Toast Feedback

    func showToast(_ message: String) {
        toastDismissWorkItem?.cancel()
        toastMessage = message
        let work = DispatchWorkItem { [weak self] in
            self?.toastMessage = nil
        }
        toastDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    // MARK: - Persistence & Insights

    var totalCopyInteractions: Int {
        clips.reduce(0) { $0 + max(1, $1.copyCount) }
    }

    var ocrIndexedCount: Int {
        clips.filter { ($0.ocrText?.isEmpty == false) }.count
    }

    struct DailyActivityPoint: Identifiable {
        let id: String
        let label: String
        let count: Int
        let isToday: Bool
    }

    private static let shortMonthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd"
        return f
    }()

    var last7DaysActivityBreakdown: [DailyActivityPoint] {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        var buckets: [Date: Int] = [:]
        for item in clips {
            let day = calendar.startOfDay(for: item.lastUsedAt)
            buckets[day, default: 0] += 1
        }
        return (0..<7).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let label = Self.shortMonthDayFormatter.string(from: date)
            return DailyActivityPoint(
                id: label,
                label: label,
                count: buckets[date] ?? 0,
                isToday: offset == 0
            )
        }
    }

    var topSourceAppsBreakdown: [(app: String, bundleID: String?, count: Int)] {
        var counts: [String: (bundleID: String?, count: Int)] = [:]
        for item in clips {
            guard let app = item.sourceAppName, !app.isEmpty else { continue }
            var current = counts[app] ?? (item.sourceAppBundleID, 0)
            current.count += 1
            if current.bundleID == nil { current.bundleID = item.sourceAppBundleID }
            counts[app] = current
        }
        return counts
            .map { (app: $0.key, bundleID: $0.value.bundleID, count: $0.value.count) }
            .sorted { $0.count > $1.count }
            .prefix(5)
            .map { $0 }
    }

    func persistClips() {
        if !monitorsEnabled {
            // Synchronous write for deterministic unit tests
            storage.saveClips(clips)
            return
        }
        pendingPersistWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.storage.saveClipsAsync(self.clips)
        }
        pendingPersistWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    func flushPendingPersistence() {
        pendingPersistWorkItem?.cancel()
        pendingPersistWorkItem = nil
        storage.saveClips(clips)
        storage.waitForPendingWrites()
    }

    func seedStarterDemoClips() {
        let designColID = collections.first(where: { $0.name == "Design" })?.id
        let snippetsColID = collections.first(where: { $0.name == "Snippets" })?.id
        let linksColID = collections.first(where: { $0.name == "Links" })?.id

        _ = addTextClip(
            "Welcome to Klipra for macOS! Press ⌃⌘V anytime to open your visual clipboard timeline, ⌃⌘N to open the Notch Shelf, Space to quick preview, and Return to paste.",
            sourceAppName: "Notes",
            sourceAppBundleID: "com.apple.Notes",
            title: "Welcome to Klipra",
            isPinned: true
        )

        _ = addTextClip(
            "#6366F1",
            sourceAppName: "Figma",
            sourceAppBundleID: "com.figma.Desktop",
            isPinned: true,
            collectionIDs: designColID.map { [$0] } ?? []
        )

        _ = addTextClip(
            """
            struct KlipraCard: View {
                let clip: ClipItem
                var body: some View {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(clip.displayTitle).font(.headline)
                        Text(clip.relativeTimestamp).font(.caption)
                    }
                    .padding(12)
                    .background(.ultraThinMaterial)
                }
            }
            """,
            sourceAppName: "Xcode",
            sourceAppBundleID: "com.apple.dt.Xcode",
            title: "KlipraCard.swift",
            collectionIDs: snippetsColID.map { [$0] } ?? []
        )

        _ = addTextClip(
            "https://klipra.app",
            sourceAppName: "Safari",
            sourceAppBundleID: "com.apple.Safari",
            collectionIDs: linksColID.map { [$0] } ?? []
        )

        _ = addTextClip(
            """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="120" height="120">
              <defs>
                <linearGradient id="g" x1="0%" y1="0%" x2="100%" y2="100%">
                  <stop offset="0%" stop-color="#6366F1"/>
                  <stop offset="100%" stop-color="#EC4899"/>
                </linearGradient>
              </defs>
              <rect x="10" y="10" width="100" height="100" rx="24" fill="url(#g)"/>
              <path d="M38 62 L54 78 L84 44" stroke="white" stroke-width="10" stroke-linecap="round" stroke-linejoin="round" fill="none"/>
            </svg>
            """,
            sourceAppName: "Sketch",
            sourceAppBundleID: "com.bohemiancoding.sketch3",
            title: "Klipra Badge.svg",
            collectionIDs: designColID.map { [$0] } ?? []
        )

        _ = addTextClip(
            "rgb(16, 185, 129)",
            sourceAppName: "Safari",
            sourceAppBundleID: "com.apple.Safari",
            collectionIDs: designColID.map { [$0] } ?? []
        )
    }
}
