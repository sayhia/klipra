import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Isolated observable state for the transient Toast HUD so showing/dismissing toasts
/// never broadcasts `objectWillChange` across the Timeline, Notch Shelf, Menu Bar, or Settings.
@MainActor
final class KlipraToastState: ObservableObject {
    @Published var message: String? = nil
    @Published var language: AppLanguage = .system
}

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
    struct ClipCaptureEvent: Equatable {
        let revision: UInt64
        let clipID: UUID
    }

    @Published var selectedClipID: UUID?
    @Published private(set) var latestCaptureEvent: ClipCaptureEvent? = nil
    @Published var multiSelectedClipIDs: [UUID] = [] {
        didSet {
            multiSelectedClipIDSet = Set(multiSelectedClipIDs)
        }
    }
    @Published var previewClipID: UUID?
    /// Tracks whether `ClipPreviewOverlay` is currently in inline text-editing mode (non-published to avoid broadcast overhead).
    var isPreviewInlineEditing: Bool = false
    @Published var isPaused: Bool = false
    let toastState = KlipraToastState()
    var toastMessage: String? {
        get { toastState.message }
        set { toastState.message = newValue }
    }
    @Published var searchFocusTrigger: UUID = UUID()
    @Published var newSnippetTrigger: UUID = UUID()
    @Published var cheatSheetTrigger: UUID = UUID()
    @Published var previewZoomEvent: (id: UUID, delta: CGFloat)? = nil
    @Published var pasteQueueIDs: [UUID] = [] {
        didSet {
            rebuildPasteQueuePositionMap()
            if pasteQueueIDs.isEmpty && !oldValue.isEmpty {
                queueSessionEpoch &+= 1
                queueHeadPasteboardChangeCount = nil
                if isQueuePaused { isQueuePaused = false }
                if queueSessionCompleted != 0 { queueSessionCompleted = 0 }
            }
            syncQueueCommandVMonitor()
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
    var queueSessionEpoch: Int = 0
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
    var deletedBatchIDs: [UUID: UUID] = [:]
    /// Undo keeps this many deleted clips, or the whole most recent batch if that is larger.
    static let undoHistoryLimit = 20
    var onDragSessionStarted: (() -> Void)?
    var draggingClipID: UUID? {
        didSet {
            if draggingClipID != nil {
                onDragSessionStarted?()
            }
        }
    }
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
    let monitor = ClipboardMonitor()
    let screenshotWatcher = ScreenshotWatcher()
    private let appIconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        return cache
    }()
    private var missingAppBundleIDs: Set<String> = []
    var clipsRevision: UInt64 = 0
    private var captureRevision: UInt64 = 0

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
        let hasExcludedDateWindows: Bool
        /// `startOfToday` used for `.today` / `.yesterday`; the result is stale once the day changes.
        let dayBucket: Date?
        /// Oldest `lastUsedAt` among results, for `.last7Days`. As time passes the rolling window can only
        /// drop items (any `lastUsedAt` change bumps `clipsRevision`), so the result stays exact while
        /// this item is still inside the window.
        let oldestIncludedLastUsedAt: Date?
        let items: [ClipItem]

        func isValid(at context: @autoclosure () -> ParsedSearchQuery.MatchContext) -> Bool {
            if hasExcludedDateWindows {
                return false
            }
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

    var multiSelectedClipIDSet: Set<UUID> = []
    var pasteQueuePositionMap: [UUID: Int] = [:]
    private var clipsByIDCache: (revision: UInt64, map: [UUID: ClipItem])?
    var queuedClipsCache: (revision: UInt64, queueIDs: [UUID], items: [ClipItem])?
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
    let queuePasteKeyMonitor = GlobalPasteKeyMonitor()
    var queueMonitorRetryTimer: Timer?
    private var secretExpiryTimer: Timer?
    var lastExternalQueuePasteAt: Date = .distantPast

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        queuePasteKeyMonitor.stop()
        queueMonitorRetryTimer?.invalidate()
        secretExpiryTimer?.invalidate()
        toastDismissWorkItem?.cancel()
        pendingPersistWorkItem?.cancel()
        pendingSettingsPersistWorkItem?.cancel()
    }
    var suppressQueueAdvanceUntil: Date = .distantPast
    /// `NSPasteboard.changeCount` right after the queue head was written by `primePasteboardWithQueueHead`.
    var queueHeadPasteboardChangeCount: Int?
    let monitorsEnabled: Bool

    struct PendingImageSave {
        let id: UUID
        /// Copies of the same image made while it was being saved.
        var extraCopies = 0
        /// Latest queue session one of the copies was captured in while recording (nil: none was).
        var queueEpoch: Int?
        var completions: [(ClipItem) -> Void] = []
    }

    /// Content hashes whose PNG/thumbnail are being written, with the callers waiting for the resulting clip.
    var pendingImageSaves: [String: PendingImageSave] = [:]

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
        self.toastState.language = self.settings.language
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

        queuePasteKeyMonitor.onCommandVDetected = { [weak self] hasShift in
            Task { @MainActor [weak self] in
                self?.handleExternalCommandV(hasShift: hasShift)
            }
        }

        syncSecretExpiryTimer()

        // Gentle background startup hygiene: remove orphaned media files off the launch path and main thread
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self else { return }
            // Entries that could not be decoded may still reference media files; keep everything this session.
            guard !self.storage.lastClipsLoadWasIncomplete else { return }
            let keep = self.clips + self.recentlyDeleted.map(\.item)
            let pending = self.pendingMediaFilenamesSnapshot()
            self.storage.pruneOrphanedMediaAsync(
                keeping: keep,
                extraImageFilenames: pending.images,
                extraThumbnailFilenames: pending.thumbnails
            )
        }
    }

    private func applySettingsSideEffects(previous: AppSettings) {
        if monitorsEnabled && settings.watchScreenshotsFolder != previous.watchScreenshotsFolder {
            if settings.watchScreenshotsFolder {
                screenshotWatcher.start()
            } else {
                screenshotWatcher.stop()
            }
        }
        // Only on an actual toggle: re-applying on every settings change would hide a shelf the user summoned by
        // hotkey while the feature is off (e.g. pressing ⌘M inside it changes the mode setting).
        if settings.notchShelfEnabled != previous.notchShelfEnabled {
            onSettingsNotchChanged?(settings.notchShelfEnabled)
        }
        if settings.showInDock != previous.showInDock {
            onSettingsDockChanged?(settings.showInDock)
        }
        if settings.shortcuts != previous.shortcuts {
            onSettingsHotkeysChanged?(settings.shortcuts)
        }
        if settings.appearance != previous.appearance {
            onSettingsAppearanceChanged?(settings.appearance)
        }
        if settings.language != previous.language {
            toastState.language = settings.language
        }
        if monitorsEnabled && settings.secretAutoExpireMinutes != previous.secretAutoExpireMinutes {
            syncSecretExpiryTimer()
        }
    }

    /// Runs the periodic secret-expiry sweep ONLY when auto-expiry is enabled, eliminating idle wakeups when off.
    private func syncSecretExpiryTimer() {
        guard monitorsEnabled else { return }
        if settings.secretAutoExpireMinutes > 0 {
            guard secretExpiryTimer == nil else { return }
            let expTimer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    _ = self?.sweepExpiredSecrets()
                }
            }
            expTimer.tolerance = 6.0
            RunLoop.main.add(expTimer, forMode: .common)
            secretExpiryTimer = expTimer
        } else {
            secretExpiryTimer?.invalidate()
            secretExpiryTimer = nil
        }
    }

    func persistCollections() {
        if monitorsEnabled {
            storage.saveCollectionsAsync(collections)
        } else {
            storage.saveCollections(collections)
        }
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
        let matchContext = parsedQuery.hasDateFilter ? ParsedSearchQuery.MatchContext() : nil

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
            hasExcludedDateWindows: !parsedQuery.excludedDateWindows.isEmpty,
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

    /// Moves focus to a newly captured, promoted, or duplicated clip when visible under active filters,
    /// and publishes `latestCaptureEvent` so Notch Shelf and Menu Bar stay focused on the newest clip too.
    func focusNewlyCapturedClip(_ id: UUID) {
        captureRevision &+= 1
        latestCaptureEvent = ClipCaptureEvent(revision: captureRevision, clipID: id)
        if searchQuery.isEmpty && activeFilter == .all && selectedSourceApp == nil {
            selectClipIfNeeded(id)
        } else if filteredClips.contains(where: { $0.id == id }) {
            selectClipIfNeeded(id)
        } else {
            ensureValidSelection()
        }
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


    func ensureValidSelection() {
        let list = filteredClips
        if let id = selectedClipID, list.contains(where: { $0.id == id }) {
            return
        }
        selectedClipID = list.first?.id
    }


    // MARK: - Collections (Pinboards)

    func createCollection(name: String, icon: String, accentHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let col = ClipCollection(name: trimmed, icon: icon, accentHex: accentHex)
        collections.append(col)
        persistCollections()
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
        persistCollections()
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

    static let filenameTrimCharacters = CharacterSet(charactersIn: ". ")

    func sourceAppIcon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        let cacheKey = bundleID as NSString
        if let cached = appIconCache.object(forKey: cacheKey) {
            return cached
        }
        guard !missingAppBundleIDs.contains(bundleID) else { return nil }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let icon = MediaUtilities.cachedFileIcon(forPath: appURL.path)
            appIconCache.setObject(icon, forKey: cacheKey)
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
