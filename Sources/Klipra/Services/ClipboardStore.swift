import AppKit
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ClipboardStore: ObservableObject {
    @Published var clips: [ClipItem] = [] {
        didSet {
            clipsRevision &+= 1
        }
    }
    @Published var collections: [ClipCollection] = []
    @Published var settings: AppSettings {
        didSet {
            persistSettings()
            applySettingsSideEffects(previous: oldValue)
        }
    }

    @Published var searchQuery: String = ""
    @Published var recentSearches: [String] = []
    @Published var activeFilter: TimelineFilter = .all
    @Published var selectedSourceApp: String? = nil
    @Published var sortOrder: ClipSortOrder = .recent
    @Published var selectedClipID: UUID?
    @Published var multiSelectedClipIDs: [UUID] = [] {
        didSet {
            multiSelectedClipIDSet = Set(multiSelectedClipIDs)
        }
    }
    @Published var previewClipID: UUID?
    @Published var isPaused: Bool = false
    @Published var toastMessage: String?
    @Published var searchFocusTrigger: UUID = UUID()
    @Published var newSnippetTrigger: UUID = UUID()
    @Published var cheatSheetTrigger: UUID = UUID()
    @Published var previewZoomEvent: (id: UUID, delta: CGFloat)? = nil
    @Published var pasteQueueIDs: [UUID] = [] {
        didSet {
            rebuildPasteQueuePositionMap()
            syncQueueCommandVMonitor()
            if pasteQueueIDs.isEmpty && !oldValue.isEmpty { queueSessionEpoch &+= 1 }
        }
    }
    @Published var isQueueRecording: Bool = false {
        didSet {
            if isQueueRecording && !oldValue { queueSessionEpoch &+= 1 }
        }
    }
    /// Identifies the current Paste Queue session: bumped when recording starts and when the queue empties
    /// (cleared, or fully pasted). A clip captured while recording but inserted later (image saves run in the
    /// background) still joins the queue if the session it was captured in is the current one.
    private var queueSessionEpoch: Int = 0
    @Published var isQueuePaused: Bool = false {
        didSet {
            syncQueueCommandVMonitor()
        }
    }
    @Published var queueAfterPasteKey: QueueAfterPasteKey = .none
    @Published var queueSessionCompleted: Int = 0
    @Published var isQueueCommandVMonitorActive: Bool = false
    @Published var recentlyDeleted: [(item: ClipItem, originalIndex: Int)] = []
    /// Clip ID → batch it was deleted in. Entries of one multi-delete share a batch, so one undo restores them all.
    private var deletedBatchIDs: [UUID: UUID] = [:]
    /// Undo keeps this many deleted clips, or the whole most recent batch if that is larger.
    static let undoHistoryLimit = 20
    var draggingClipID: UUID?
    /// Unsaved New Snippet title/content. The editor is a popover that closes on any outside click; keeping the
    /// draft here (in memory, not @Published) restores it on reopen. Cleared on Save or Cancel.
    var snippetDraft: (title: String, content: String) = ("", "")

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
    private var missingAppBundleIDs: Set<String> = []
    private var clipsRevision: UInt64 = 0

    var clipsVersion: UInt64 { clipsRevision }

    private struct FilteredClipsCacheKey: Equatable {
        let clipsRevision: UInt64
        let searchQuery: String
        let activeFilter: TimelineFilter
        let selectedSourceApp: String?
        let sortOrder: ClipSortOrder
        let pinToTopFirst: Bool
    }

    /// Cached `filteredClips` result plus what is needed to tell whether a date-window query is still valid.
    private struct FilteredClipsCacheEntry {
        let key: FilteredClipsCacheKey
        let dateWindow: SearchDateWindow?
        /// `startOfToday` used for `.today` / `.yesterday`; the result is stale once the day changes.
        let dayBucket: Date?
        /// Oldest `lastUsedAt` among results, for `.last7Days`. As time passes the rolling window can only
        /// drop items (any `lastUsedAt` change bumps `clipsRevision`), so the result stays exact while
        /// this item is still inside the window.
        let oldestIncludedLastUsedAt: Date?
        let items: [ClipItem]

        func isValid(at context: @autoclosure () -> ParsedSearchQuery.MatchContext) -> Bool {
            switch dateWindow {
            case nil:
                return true
            case .today, .yesterday:
                return context().startOfToday == dayBucket
            case .last7Days:
                guard let oldest = oldestIncludedLastUsedAt else { return true }
                guard let startOfWeek = context().startOfWeek else { return false }
                return oldest >= startOfWeek
            }
        }
    }

    private struct FilterCountsSnapshot {
        let clipsRevision: UInt64
        let pinned: Int
        let byType: [ClipType: Int]
        let byCollection: [UUID: Int]
    }

    private struct InsightsSnapshot {
        let clipsRevision: UInt64
        let totalCopyInteractions: Int
        let ocrIndexedCount: Int
        let topSourceApps: [(app: String, bundleID: String?, count: Int)]
    }

    private var multiSelectedClipIDSet: Set<UUID> = []
    private var pasteQueuePositionMap: [UUID: Int] = [:]
    private var clipsByIDCache: (revision: UInt64, map: [UUID: ClipItem])?
    private var queuedClipsCache: (revision: UInt64, queueIDs: [UUID], items: [ClipItem])?
    private var filteredClipsCache: FilteredClipsCacheEntry?
    private var availableSourceAppsCache: (revision: UInt64, apps: [String])?
    private var filterCountsCache: FilterCountsSnapshot?
    private var insightsCache: InsightsSnapshot?
    private var todayClipCountCache: (revision: UInt64, todayStart: Date, count: Int)?
    private var dailyActivityCache: (revision: UInt64, todayStart: Date, points: [DailyActivityPoint])?
    private var toastDismissWorkItem: DispatchWorkItem?
    private var pendingPersistWorkItem: DispatchWorkItem?
    private var pendingSettingsPersistWorkItem: DispatchWorkItem?
    private var workspaceObserver: NSObjectProtocol?
    private let queuePasteKeyMonitor = GlobalPasteKeyMonitor()
    private var queueMonitorRetryTimer: Timer?
    private var secretExpiryTimer: Timer?
    private var lastExternalQueuePasteAt: Date = .distantPast

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        queueMonitorRetryTimer?.invalidate()
        secretExpiryTimer?.invalidate()
        toastDismissWorkItem?.cancel()
        pendingPersistWorkItem?.cancel()
        pendingSettingsPersistWorkItem?.cancel()
    }
    private var suppressQueueAdvanceUntil: Date = .distantPast
    /// `NSPasteboard.changeCount` right after the queue head was written by `primePasteboardWithQueueHead`.
    private var queueHeadPasteboardChangeCount: Int?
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

        // Seed demo clips only on a genuinely empty history, never after a failed/partial load.
        if self.clips.isEmpty && startMonitors && !storage.lastClipsLoadWasIncomplete {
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
        expTimer.tolerance = 5.0
        RunLoop.main.add(expTimer, forMode: .common)
        secretExpiryTimer = expTimer

        // Gentle background startup hygiene: remove orphaned media files off the launch path and main thread
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self else { return }
            // Entries that could not be decoded may still reference media files; keep everything this session.
            guard !self.storage.lastClipsLoadWasIncomplete else { return }
            let keep = self.clips + self.recentlyDeleted.map(\.item)
            self.storage.pruneOrphanedMediaAsync(keeping: keep)
        }
    }

    private func applySettingsSideEffects(previous: AppSettings) {
        if settings.watchScreenshotsFolder {
            screenshotWatcher.start()
        } else {
            screenshotWatcher.stop()
        }
        // Only on an actual toggle: re-applying on every settings change would hide a shelf the user summoned by
        // hotkey while the feature is off (e.g. pressing ⌘M inside it changes the mode setting).
        if settings.notchShelfEnabled != previous.notchShelfEnabled {
            onSettingsNotchChanged?(settings.notchShelfEnabled)
        }
        onSettingsDockChanged?(settings.showInDock)
        onSettingsHotkeysChanged?(settings.shortcuts)
        onSettingsAppearanceChanged?(settings.appearance)
    }

    // MARK: - Filtering & Search

    var availableSourceApps: [String] {
        if let cached = availableSourceAppsCache, cached.revision == clipsRevision {
            return cached.apps
        }
        var seen = Set<String>()
        var ordered: [String] = []
        for item in clips {
            if let name = item.sourceAppName, !name.isEmpty, seen.insert(name).inserted {
                ordered.append(name)
            }
        }
        availableSourceAppsCache = (clipsRevision, ordered)
        return ordered
    }

    var todayClipCount: Int {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        if let cached = todayClipCountCache,
           cached.revision == clipsRevision,
           cached.todayStart == startOfToday {
            return cached.count
        }
        var count = 0
        for item in clips where item.createdAt >= startOfToday {
            count += 1
        }
        todayClipCountCache = (clipsRevision, startOfToday, count)
        return count
    }

    func recordSearchQuery(_ query: String) {
        let cleaned = query
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard cleaned.count >= 2, recentSearches.first != cleaned else { return }
        var updated = recentSearches
        updated.removeAll { $0.caseInsensitiveCompare(cleaned) == .orderedSame }
        updated.insert(cleaned, at: 0)
        if updated.count > 6 {
            updated.removeSubrange(6...)
        }
        recentSearches = updated
    }

    func clearRecentSearches() {
        guard !recentSearches.isEmpty else { return }
        recentSearches.removeAll()
    }

    var filteredClips: [ClipItem] {
        let key = FilteredClipsCacheKey(
            clipsRevision: clipsRevision,
            searchQuery: searchQuery,
            activeFilter: activeFilter,
            selectedSourceApp: selectedSourceApp,
            sortOrder: sortOrder,
            pinToTopFirst: settings.pinToTopFirst
        )
        // Fast path: no query parsing and no calendar math unless the cached query has a date window.
        if let cached = filteredClipsCache, cached.key == key, cached.isValid(at: ParsedSearchQuery.MatchContext()) {
            return cached.items
        }

        let parsedQuery = ParsedSearchQuery.parse(searchQuery)
        let hasQuery = !parsedQuery.isEmpty
        let matchContext = parsedQuery.dateWindow != nil ? ParsedSearchQuery.MatchContext() : nil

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

            return hasQuery ? parsedQuery.matches(item, context: matchContext) : true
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

        let result: [ClipItem]
        if settings.pinToTopFirst {
            var pinned: [ClipItem] = []
            var others: [ClipItem] = []
            others.reserveCapacity(sorted.count)
            for item in sorted {
                if item.isPinned {
                    pinned.append(item)
                } else {
                    others.append(item)
                }
            }
            result = pinned.isEmpty ? others : (pinned + others)
        } else {
            result = sorted
        }
        filteredClipsCache = FilteredClipsCacheEntry(
            key: key,
            dateWindow: parsedQuery.dateWindow,
            dayBucket: matchContext?.startOfToday,
            oldestIncludedLastUsedAt: parsedQuery.dateWindow == .last7Days ? result.lazy.map(\.lastUsedAt).min() : nil,
            items: result
        )
        return result
    }

    var selectedClip: ClipItem? {
        let list = filteredClips
        if let id = selectedClipID, let match = list.first(where: { $0.id == id }) {
            return match
        }
        return list.first
    }

    func selectClipIfNeeded(_ id: UUID?) {
        guard selectedClipID != id else { return }
        selectedClipID = id
    }

    func clip(withID id: UUID) -> ClipItem? {
        if let cached = clipsByIDCache, cached.revision == clipsRevision {
            return cached.map[id]
        }
        var map: [UUID: ClipItem] = [:]
        map.reserveCapacity(clips.count)
        for item in clips where map[item.id] == nil {
            map[item.id] = item
        }
        clipsByIDCache = (clipsRevision, map)
        return map[id]
    }

    private func rebuildPasteQueuePositionMap() {
        var map: [UUID: Int] = [:]
        map.reserveCapacity(pasteQueueIDs.count)
        for (idx, id) in pasteQueueIDs.enumerated() where map[id] == nil {
            map[id] = idx + 1
        }
        pasteQueuePositionMap = map
    }

    var previewClip: ClipItem? {
        guard let id = previewClipID else { return nil }
        return clip(withID: id)
    }

    private func currentFilterCounts() -> FilterCountsSnapshot {
        if let cached = filterCountsCache, cached.clipsRevision == clipsRevision {
            return cached
        }
        var pinned = 0
        var byType: [ClipType: Int] = [:]
        var byCollection: [UUID: Int] = [:]
        for item in clips {
            if item.isPinned { pinned += 1 }
            byType[item.type, default: 0] += 1
            for colID in item.collectionIDs {
                byCollection[colID, default: 0] += 1
            }
        }
        let snapshot = FilterCountsSnapshot(
            clipsRevision: clipsRevision,
            pinned: pinned,
            byType: byType,
            byCollection: byCollection
        )
        filterCountsCache = snapshot
        return snapshot
    }

    func count(for filter: TimelineFilter) -> Int {
        switch filter {
        case .all: return clips.count
        case .pinned: return currentFilterCounts().pinned
        case .type(let t): return currentFilterCounts().byType[t, default: 0]
        case .collection(let id): return currentFilterCounts().byCollection[id, default: 0]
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
        if !searchQuery.isEmpty { searchQuery = "" }
        if activeFilter != .all { activeFilter = .all }
        if selectedSourceApp != nil { selectedSourceApp = nil }
        if sortOrder != .recent { sortOrder = .recent }
        if !multiSelectedClipIDs.isEmpty { multiSelectedClipIDs.removeAll() }
        ensureValidSelection()
    }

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
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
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
    private func promoteExistingClip(at index: Int, mutate: (inout ClipItem) -> Void) -> ClipItem {
        if index == 0 {
            var first = clips[0]
            mutate(&first)
            clips[0] = first
            return first
        }
        var updated = clips
        var item = updated.remove(at: index)
        mutate(&item)
        updated.insert(item, at: 0)
        clips = updated
        return item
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
    private struct ImageHandoff: @unchecked Sendable {
        let image: NSImage
        let storage: StorageManager
    }

    /// Serial, so images copied in quick succession are inserted in the order they were captured.
    private static let imageSaveQueue = DispatchQueue(label: "com.local.klipra.image-save", qos: .userInitiated)
    /// Content hashes whose PNG/thumbnail are being written, with the callers waiting for the resulting clip.
    private var pendingImageSaves: [String: PendingImageSave] = [:]

    private struct PendingImageSave {
        /// Copies of the same image made while it was being saved.
        var extraCopies = 0
        /// Latest queue session one of the copies was captured in while recording (nil: none was).
        var queueEpoch: Int?
        var completions: [(ClipItem) -> Void] = []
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
            let pending = self.pendingImageSaves.removeValue(forKey: hash) ?? PendingImageSave(queueEpoch: nil)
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

        pendingImageSaves[hash] = PendingImageSave(queueEpoch: queueEpoch, completions: completion.map { [$0] } ?? [])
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
        DispatchQueue.global(qos: .userInitiated).async {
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

    private func enforceRetentionLimit() {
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
        suppressFallbackToast: Bool = false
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
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
            if let prevApp = previouslyActiveApp,
               !prevApp.isTerminated,
               prevApp.bundleIdentifier != Bundle.main.bundleIdentifier,
               !prevApp.isActive {
                prevApp.activate(options: [])
            }
            PasteService.simulateCommandVAfterModifierRelease(initialDelay: 0.08, maxWait: 0.45, target: directPasteTarget)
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
            suppressQueueAdvanceUntil = Date().addingTimeInterval(0.65)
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
                self.monitor.suppressNextCapture()
                PasteService.copyRawImage(image, pngData: data)
                self.monitor.suppressNextCapture()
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
        selectClipIfNeeded(copy.id)
        persistClips()
        showToast(t(.toastClipDuplicated))
    }

    func copyImageScaled(_ item: ClipItem, scale: CGFloat = 0.5) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let scaled = MediaUtilities.resizedImage(img, scale: scale) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(scaled)
        monitor.suppressNextCapture()
        showToast(tf(.toastCopied1xImage, Int(scaled.size.width), Int(scaled.size.height)))
    }

    func copyImageAsJPEG(_ item: ClipItem, quality: CGFloat = 0.82) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let jpeg = MediaUtilities.jpegData(from: img, quality: quality),
              let jpegImage = NSImage(data: jpeg) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(jpegImage, jpegData: jpeg)
        monitor.suppressNextCapture()
        let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(jpeg.count), countStyle: .file)
        showToast(tf(.toastCopiedJPEGImage, sizeStr))
    }

    func copyImageRotated90(_ item: ClipItem) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let rotated = MediaUtilities.rotatedImage90Clockwise(img) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(rotated)
        monitor.suppressNextCapture()
        showToast(tf(.toastCopiedRotatedImage, Int(rotated.size.width), Int(rotated.size.height)))
    }

    func copyImageGrayscale(_ item: ClipItem) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let gray = MediaUtilities.grayscaleImage(img) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(gray)
        monitor.suppressNextCapture()
        showToast(t(.toastCopiedGrayscaleImage))
    }

    func copyImageFlipped(_ item: ClipItem, horizontal: Bool) {
        guard let filename = item.imageFilename,
              let img = storage.loadImage(filename: filename),
              let flipped = MediaUtilities.flippedImage(img, horizontal: horizontal) else { return }
        monitor.suppressNextCapture()
        PasteService.copyRawImage(flipped)
        monitor.suppressNextCapture()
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

        // Merge collections by ID atomically (deduplicating within payload as well)
        var updatedCollections = collections
        var seenColIDs = Set(updatedCollections.map(\.id))
        var collectionsChanged = false
        for col in payload.collections where seenColIDs.insert(col.id).inserted {
            updatedCollections.append(col)
            collectionsChanged = true
        }
        if collectionsChanged {
            collections = updatedCollections
            storage.saveCollections(updatedCollections)
        }

        // Merge clips by contentHash atomically (deduplicating against existing clips and within backup file)
        var updatedClips = clips
        var seenHashes = Set(updatedClips.map(\.contentHash))
        var seenIDs = Set(updatedClips.map(\.id))
        var importedCount = 0
        var importedIDs = Set<UUID>()
        var importedImageFiles = Set<String>()
        for clip in payload.clips where !seenIDs.contains(clip.id) && seenHashes.insert(clip.contentHash).inserted {
            seenIDs.insert(clip.id)
            importedIDs.insert(clip.id)
            if let file = clip.imageFilename { importedImageFiles.insert(file) }
            updatedClips.append(clip)
            importedCount += 1
        }
        if importedCount > 0 {
            updatedClips.sort { $0.lastUsedAt > $1.lastUsedAt }
            // Imported clips may match deleted ones still in the undo stack. Drop those entries so undo cannot
            // re-insert a duplicate, and so the undo stack's eviction cannot delete media an imported clip uses.
            recentlyDeleted.removeAll { entry in
                let drop = importedIDs.contains(entry.item.id)
                    || entry.item.imageFilename.map(importedImageFiles.contains) == true
                if drop { deletedBatchIDs.removeValue(forKey: entry.item.id) }
                return drop
            }
            clips = updatedClips
            persistClips()
            ensureValidSelection()
        }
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

    private static let exportISOFormatter: ISO8601DateFormatter = {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime]
        return df
    }()

    /// Formats a list of clips into a clean, readable Markdown digest report.
    func buildMarkdownExport(for items: [ClipItem]) -> String {
        var lines: [String] = [
            "# Klipra Clipboard Export",
            "",
            "- Generated: \(Self.exportISOFormatter.string(from: Date()))",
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
                "Saved: \(Self.exportISOFormatter.string(from: item.createdAt))"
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
        ensureValidSelection()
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
            selectedClipID = lastEntry.item.id
            return false
        }
        clips = updatedClips
        selectedClipID = lastEntry.item.id
        persistClips()
        showToast(t(.toastUndoRestored))
        return true
    }

    // MARK: - Sequential Paste Queue (FIFO)

    var queuedClips: [ClipItem] {
        if let cached = queuedClipsCache,
           cached.revision == clipsRevision,
           cached.queueIDs == pasteQueueIDs {
            return cached.items
        }
        let items = pasteQueueIDs.compactMap { clip(withID: $0) }
        queuedClipsCache = (clipsRevision, pasteQueueIDs, items)
        return items
    }

    func queuePosition(for itemID: UUID) -> Int? {
        pasteQueuePositionMap[itemID]
    }

    func toggleInPasteQueue(_ item: ClipItem) {
        if let pos = pasteQueuePositionMap[item.id] {
            pasteQueueIDs.remove(at: pos - 1)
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
              target >= 0, target < pasteQueueIDs.count,
              target != index else { return }
        var updated = pasteQueueIDs
        let moved = updated.remove(at: index)
        updated.insert(moved, at: target)
        pasteQueueIDs = updated
        if index == 0 || target == 0 {
            primePasteboardWithQueueHead()
        }
    }

    func promoteQueuedItemToFront(_ itemID: UUID) {
        guard let pos = pasteQueuePositionMap[itemID], pos > 1 else { return }
        var updated = pasteQueueIDs
        let id = updated.remove(at: pos - 1)
        updated.insert(id, at: 0)
        pasteQueueIDs = updated
        primePasteboardWithQueueHead()
    }

    func skipNextQueuedItem() {
        guard !pasteQueueIDs.isEmpty else { return }
        pasteQueueIDs.removeFirst()
        if pasteQueueIDs.isEmpty {
            isQueueRecording = false
            isQueuePaused = false
            queueSessionCompleted = 0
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
        if !pasteQueueIDs.isEmpty { pasteQueueIDs.removeAll() }
        if isQueueRecording { isQueueRecording = false }
        if isQueuePaused { isQueuePaused = false }
        if queueSessionCompleted != 0 { queueSessionCompleted = 0 }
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
        monitor.suppressNextCapture()
        PasteService.copyRawString(merged)
        monitor.suppressNextCapture()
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
        if let ext = strippingExtension, !ext.isEmpty,
           let range = cleaned.range(of: ".\(ext)", options: [.caseInsensitive, .anchored, .backwards]) {
            cleaned = String(cleaned[..<range.lowerBound])
        }
        cleaned = String(cleaned.prefix(maxLength)).trimmingCharacters(in: Self.filenameTrimCharacters)
        return cleaned.isEmpty ? "Klipra" : cleaned
    }

    private static let codeFileExtensionMap: [String: String] = [
        "json": "json", "swift": "swift", "python": "py", "typescript": "ts",
        "javascript": "js", "html": "html", "css": "css", "sql": "sql",
        "bash": "sh", "shell": "sh", "yaml": "yaml", "rust": "rs",
        "go": "go", "markdown": "md", "xml": "xml", "kotlin": "kt",
        "java": "java", "c++": "cpp", "c": "c", "ruby": "rb"
    ]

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
            ext = Self.codeFileExtensionMap[lang] ?? "txt"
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
        monitor.suppressNextCapture()
        let wrote = PasteService.copyToPasteboard(
            item: headClip,
            storage: storage,
            asPlainText: settings.pasteAsPlainTextByDefault
        )
        monitor.suppressNextCapture()
        queueHeadPasteboardChangeCount = wrote ? NSPasteboard.general.changeCount : nil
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
            timer.tolerance = 0.25
            RunLoop.main.add(timer, forMode: .common)
            queueMonitorRetryTimer = timer
        }
    }

    private func handleExternalCommandV() {
        // Ignore ⌘V typed inside Klipra's own windows (e.g. search bar / snippet editor)
        guard !NSApp.isActive else { return }
        guard !pasteQueueIDs.isEmpty else { return }
        // Only count this ⌘V as "pasted the queue head" if the clipboard still holds the head we loaded.
        // Otherwise the user copied or pasted something else in between, and the queue must not skip items.
        guard let headChangeCount = queueHeadPasteboardChangeCount,
              NSPasteboard.general.changeCount == headChangeCount else { return }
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
            if let clip = clip(withID: nextID) {
                let outcome = pasteClip(clip, suppressFallbackToast: true)
                if outcome == .failed {
                    continue
                }
                queueSessionCompleted += 1
                let remaining = pasteQueueIDs.count
                if remaining == 0 {
                    isQueueRecording = false
                    isQueuePaused = false
                    queueSessionCompleted = 0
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
                    break
                }
                return true
            }
        }
        isQueueRecording = false
        isQueuePaused = false
        queueSessionCompleted = 0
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
        var updated = clips
        var clipsChanged = false
        for idx in updated.indices where updated[idx].collectionIDs.contains(collection.id) {
            updated[idx].collectionIDs.removeAll { $0 == collection.id }
            clipsChanged = true
        }
        if clipsChanged {
            clips = updated
        }
        for idx in recentlyDeleted.indices {
            recentlyDeleted[idx].item.collectionIDs.removeAll { $0 == collection.id }
        }
        if activeFilter == .collection(collection.id) {
            activeFilter = .all
        }
        storage.saveCollections(collections)
        if clipsChanged {
            persistClips()
        }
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

    private static let filenameTrimCharacters = CharacterSet(charactersIn: ". ")

    func sourceAppIcon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = appIconCache[bundleID] {
            return cached
        }
        guard !missingAppBundleIDs.contains(bundleID) else { return nil }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let icon = MediaUtilities.cachedFileIcon(forPath: appURL.path)
            appIconCache[bundleID] = icon
            return icon
        }
        if missingAppBundleIDs.count >= 256 {
            missingAppBundleIDs.removeAll(keepingCapacity: true)
        }
        missingAppBundleIDs.insert(bundleID)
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

    private func currentInsights() -> InsightsSnapshot {
        if let cached = insightsCache, cached.clipsRevision == clipsRevision {
            return cached
        }
        var totalCopies = 0
        var ocrCount = 0
        var appCounts: [String: (bundleID: String?, count: Int)] = [:]
        for item in clips {
            totalCopies += max(1, item.copyCount)
            if item.ocrText?.isEmpty == false {
                ocrCount += 1
            }
            if let app = item.sourceAppName, !app.isEmpty {
                var current = appCounts[app] ?? (item.sourceAppBundleID, 0)
                current.count += 1
                if current.bundleID == nil { current.bundleID = item.sourceAppBundleID }
                appCounts[app] = current
            }
        }
        let topApps = appCounts
            .map { (app: $0.key, bundleID: $0.value.bundleID, count: $0.value.count) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.app.localizedCaseInsensitiveCompare(rhs.app) == .orderedAscending
            }
            .prefix(5)
            .map { $0 }
        let snapshot = InsightsSnapshot(
            clipsRevision: clipsRevision,
            totalCopyInteractions: totalCopies,
            ocrIndexedCount: ocrCount,
            topSourceApps: topApps
        )
        insightsCache = snapshot
        return snapshot
    }

    var totalCopyInteractions: Int {
        currentInsights().totalCopyInteractions
    }

    var ocrIndexedCount: Int {
        currentInsights().ocrIndexedCount
    }

    struct DailyActivityPoint: Identifiable {
        let id: String
        let label: String
        let count: Int
        let isToday: Bool
    }

    private static let shortMonthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "MM/dd"
        return f
    }()

    var last7DaysActivityBreakdown: [DailyActivityPoint] {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        if let cached = dailyActivityCache,
           cached.revision == clipsRevision,
           cached.todayStart == todayStart {
            return cached.points
        }
        let windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        var buckets: [Date: Int] = [:]
        for item in clips where item.lastUsedAt >= windowStart {
            let day = calendar.startOfDay(for: item.lastUsedAt)
            buckets[day, default: 0] += 1
        }
        let points = (0..<7).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let label = Self.shortMonthDayFormatter.string(from: date)
            return DailyActivityPoint(
                id: label,
                label: label,
                count: buckets[date] ?? 0,
                isToday: offset == 0
            )
        }
        dailyActivityCache = (clipsRevision, todayStart, points)
        return points
    }

    var topSourceAppsBreakdown: [(app: String, bundleID: String?, count: Int)] {
        currentInsights().topSourceApps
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

    /// Debounced like `persistClips()`: dragging a slider or typing in a settings field fires `didSet`
    /// many times, but only the latest value is written, on the storage I/O queue.
    private func persistSettings() {
        if !monitorsEnabled {
            // Synchronous write for deterministic unit tests
            storage.saveSettings(settings)
            return
        }
        pendingSettingsPersistWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingSettingsPersistWorkItem = nil
            self.storage.saveSettingsAsync(self.settings)
        }
        pendingSettingsPersistWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func flushPendingPersistence() {
        pendingPersistWorkItem?.cancel()
        pendingPersistWorkItem = nil
        // `saveClips` is a blocking write on the serial ioQueue, so it also drains any async settings write already queued.
        storage.saveClips(clips)
        if pendingSettingsPersistWorkItem != nil {
            pendingSettingsPersistWorkItem?.cancel()
            pendingSettingsPersistWorkItem = nil
            storage.saveSettings(settings)
        }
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
