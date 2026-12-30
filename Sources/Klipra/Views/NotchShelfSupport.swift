import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Notch Tab Model

enum NotchTab: String, CaseIterable, Identifiable {
    case recent
    case visuals
    case pinned

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .recent: return .notchTabRecent
        case .visuals: return .notchTabVisuals
        case .pinned: return .notchTabPinned
        }
    }

    var systemImage: String {
        switch self {
        case .recent: return "clock.fill"
        case .visuals: return "photo.on.rectangle.angled"
        case .pinned: return "pin.fill"
        }
    }

    var next: NotchTab {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .recent }
        return all[(idx + 1) % all.count]
    }

    var previous: NotchTab {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .recent }
        return all[(idx - 1 + all.count) % all.count]
    }

    var orderIndex: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

// MARK: - Style-Aware Surface Token Palette (Sculptural Precision Liquid Palettes)

struct NotchStylePalette {
    let style: NotchVisualStyle

    var cardFill: Color {
        switch style {
        case .obsidian: return Color.white.opacity(0.052)
        case .frostedGlass: return Color.white.opacity(0.095)
        case .aurora: return Color(red: 0.11, green: 0.12, blue: 0.20).opacity(0.58)
        case .minimal: return Color.white.opacity(0.045)
        case .titanium: return Color(red: 0.20, green: 0.21, blue: 0.24).opacity(0.44)
        case .cyberNeon: return Color(red: 0.06, green: 0.11, blue: 0.17).opacity(0.68)
        case .sunsetGlow: return Color(red: 0.18, green: 0.10, blue: 0.12).opacity(0.56)
        case .emeraldGlass: return Color(red: 0.05, green: 0.16, blue: 0.14).opacity(0.52)
        }
    }

    var tabContainerFill: Color {
        switch style {
        case .frostedGlass: return Color.white.opacity(0.09)
        case .titanium: return Color.white.opacity(0.085)
        default: return Color.white.opacity(0.06)
        }
    }

    var activeTabFill: Color {
        switch style {
        case .aurora: return Color(red: 0.45, green: 0.50, blue: 0.88).opacity(0.28)
        case .cyberNeon: return Color(red: 0.18, green: 0.68, blue: 0.78).opacity(0.24)
        case .sunsetGlow: return Color(red: 0.88, green: 0.46, blue: 0.26).opacity(0.28)
        case .emeraldGlass: return Color(red: 0.16, green: 0.68, blue: 0.52).opacity(0.26)
        case .titanium: return Color.white.opacity(0.18)
        case .frostedGlass: return Color.white.opacity(0.20)
        default: return Color.white.opacity(0.15)
        }
    }

    var dividerTint: Color {
        switch style {
        case .aurora: return Color(red: 0.58, green: 0.62, blue: 0.92).opacity(0.16)
        case .cyberNeon: return Color(red: 0.22, green: 0.76, blue: 0.86).opacity(0.16)
        case .sunsetGlow: return Color(red: 0.94, green: 0.58, blue: 0.40).opacity(0.16)
        case .emeraldGlass: return Color(red: 0.24, green: 0.78, blue: 0.60).opacity(0.16)
        case .titanium: return Color.white.opacity(0.13)
        case .frostedGlass: return Color.white.opacity(0.13)
        default: return Color.white.opacity(0.085)
        }
    }

    var specularTopOpacity: Double {
        switch style {
        case .titanium: return 0.30
        case .frostedGlass, .emeraldGlass: return 0.26
        case .cyberNeon, .sunsetGlow: return 0.20
        case .aurora: return 0.18
        case .minimal: return 0.08
        case .obsidian: return 0.14
        }
    }

    var rimLineWidth: CGFloat {
        switch style {
        case .aurora, .cyberNeon, .sunsetGlow: return 1.15
        case .titanium, .emeraldGlass, .frostedGlass: return 1.05
        case .obsidian, .minimal: return 1.0
        }
    }

    var supportsAnimatedRim: Bool {
        switch style {
        case .aurora, .cyberNeon, .sunsetGlow, .emeraldGlass: return true
        default: return false
        }
    }
}

/// Static iridescent specular edge highlight (0% idle CPU/GPU — replaces 20fps periodic polling).
struct NotchAnimatedRimView<S: Shape>: View {
    let shape: S
    let colors: [Color]
    let lineWidth: CGFloat

    var body: some View {
        shape.stroke(
            LinearGradient(
                colors: colors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: lineWidth
        )
    }
}

/// Animated 3-bar mini equalizer indicator during FIFO Paste Queue recording (0% CPU when idle or Reduce Motion).
struct NotchQueueWaveformView: View {
    let reduceMotion: Bool
    @State private var phase: Bool = false

    var body: some View {
        HStack(spacing: 1.5) {
            Capsule()
                .fill(Color(hex: "#FB7185") ?? .red)
                .frame(width: 2, height: phase ? 9 : 4)
            Capsule()
                .fill(Color(hex: "#EF4444") ?? .red)
                .frame(width: 2, height: phase ? 5 : 10)
            Capsule()
                .fill(Color(hex: "#F59E0B") ?? .orange)
                .frame(width: 2, height: phase ? 8 : 3.5)
        }
        .frame(width: 10, height: 11, alignment: .center)
        .accessibilityHidden(true)
        .onAppear { syncEqualizer(reduced: reduceMotion) }
        .onDisappear { phase = false }
        .onChange(of: reduceMotion) { _, reduced in syncEqualizer(reduced: reduced) }
    }

    private func syncEqualizer(reduced: Bool) {
        if reduced {
            withAnimation(nil) {
                phase = false
            }
        } else {
            phase = false
            withAnimation(KlipraMotion.equalizerPulse) {
                phase = true
            }
        }
    }
}

struct NotchTactileButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.94
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(KlipraMotion.detent(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

enum NotchDropAction: String, CaseIterable, Identifiable {
    case stash
    case queue
    case ocr

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .stash: return "tray.and.arrow.down"
        case .queue: return "list.number"
        case .ocr: return "text.viewfinder"
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .stash: return .notchDropStash
        case .queue: return .notchDropQueue
        case .ocr: return .notchDropOCR
        }
    }
}

// MARK: - Notch Shelf ViewModel

@MainActor
final class NotchShelfModel: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isHoveringPill: Bool = false
    @Published var isMagneticNear: Bool = false
    @Published var isDragWakeActive: Bool = false
    @Published var activeDropSlot: NotchDropAction? = nil
    @Published var isPinnedOpen: Bool = false
    @Published var isDropTargeted: Bool = false
    var isStashPickerPresented: Bool = false
    @Published var dropSucceeded: Bool = false
    @Published var hasHardwareNotch: Bool = false
    @Published var hardwareNotchWidth: CGFloat = 186
    @Published var isFloatingBelowMenuBar: Bool = false
    @Published var isWhisperEdgeMode: Bool = false
    @Published var notchBaseHeight: CGFloat = 32
    @Published var expandedShellWidth: CGFloat = 680
    @Published var activeTab: NotchTab = .recent
    @Published var selectedItemID: UUID?
    @Published var selectionScrollTick: Int = 0
    @Published var searchQuery: String = ""
    @Published var quickTypeFilter: ClipType?
    @Published var showSearchField: Bool = false
    @Published var showStyleDrawer: Bool = false
    @Published var showInlineInspector: Bool = false
    @Published var tabTransitionDirection: Int = 1
    @Published var carouselEdgeBounceX: CGFloat = 0
    @Published var pinnedSparkleID: UUID?
    @Published var searchFocusTick: Int = 0
    @Published var capturePulseClip: ClipItem?
    @Published var collapsedPeekLabel: String?
    @Published var recentlyPastedID: UUID?
    @Published var pillPastedFeedback: Bool = false
    @Published var styleSwitchBanner: String?

    nonisolated(unsafe) private var pasteFeedbackTask: DispatchWorkItem?
    nonisolated(unsafe) private var dropSuccessTask: DispatchWorkItem?
    nonisolated(unsafe) private var pillPasteTask: DispatchWorkItem?
    nonisolated(unsafe) private var styleBannerTask: DispatchWorkItem?
    nonisolated(unsafe) private var edgeBounceTask: DispatchWorkItem?
    nonisolated(unsafe) private var pinSparkleTask: DispatchWorkItem?

    deinit {
        pasteFeedbackTask?.cancel()
        dropSuccessTask?.cancel()
        pillPasteTask?.cancel()
        styleBannerTask?.cancel()
        edgeBounceTask?.cancel()
        pinSparkleTask?.cancel()
    }

    private struct ItemsCacheKey: Equatable {
        let storeID: ObjectIdentifier
        let clipsVersion: UInt64
        let activeTab: NotchTab
        let quickTypeFilter: ClipType?
        let searchQuery: String
        let dayBucket: Date?
    }

    private var itemsCache: (key: ItemsCacheKey, items: [ClipItem])?
    private var tabCountsCache: (storeID: ObjectIdentifier, clipsVersion: UInt64, recent: Int, visuals: Int, pinned: Int)?

    func selectItemIfNeeded(_ id: UUID?) {
        guard selectedItemID != id else { return }
        selectedItemID = id
    }

    func items(from store: ClipboardStore) -> [ClipItem] {
        let parsed = ParsedSearchQuery.parse(searchQuery)
        let hasQuery = !parsed.isEmpty
        let matchContext = parsed.hasDateFilter ? ParsedSearchQuery.MatchContext() : nil
        let cacheable = parsed.dateWindow != .last7Days && !parsed.excludedDateWindows.contains(.last7Days)
        let key = ItemsCacheKey(
            storeID: ObjectIdentifier(store),
            clipsVersion: store.clipsVersion,
            activeTab: activeTab,
            quickTypeFilter: quickTypeFilter,
            searchQuery: searchQuery,
            dayBucket: matchContext?.startOfToday
        )
        if cacheable, let cached = itemsCache, cached.key == key {
            return cached.items
        }
        var result: [ClipItem] = []
        result.reserveCapacity(36)
        for clip in store.clips {
            switch activeTab {
            case .recent:
                break
            case .visuals:
                switch clip.type {
                case .image, .screenshot, .color, .svg: break
                default: continue
                }
            case .pinned:
                if !clip.isPinned { continue }
            }
            if let quickTypeFilter {
                if quickTypeFilter == .image {
                    switch clip.type {
                    case .image, .screenshot, .svg: break
                    default: continue
                    }
                } else if clip.type != quickTypeFilter {
                    continue
                }
            }
            if hasQuery && !parsed.matches(clip, context: matchContext) { continue }
            result.append(clip)
            if result.count == 36 { break }
        }
        if cacheable {
            itemsCache = (key, result)
        }
        return result
    }

    func bentoPageInfo(in store: ClipboardStore, pageSize: Int = 6) -> (page: Int, totalPages: Int, pageItems: [ClipItem], pageStart: Int) {
        let all = items(from: store)
        guard !all.isEmpty else { return (0, 1, [], 0) }
        let totalPages = max(1, (all.count + pageSize - 1) / pageSize)
        let selectedIdx = all.firstIndex(where: { $0.id == selectedItemID }) ?? 0
        let page = min(totalPages - 1, max(0, selectedIdx / pageSize))
        let start = page * pageSize
        let end = min(all.count, start + pageSize)
        return (page, totalPages, Array(all[start..<end]), start)
    }

    func jumpToBentoPage(_ targetPage: Int, in store: ClipboardStore, pageSize: Int = 6) {
        let all = items(from: store)
        guard !all.isEmpty else { return }
        let totalPages = max(1, (all.count + pageSize - 1) / pageSize)
        let clampedPage = min(totalPages - 1, max(0, targetPage))
        let start = clampedPage * pageSize
        if start < all.count {
            selectItemIfNeeded(all[start].id)
        }
    }

    func count(for tab: NotchTab, in store: ClipboardStore) -> Int {
        let storeID = ObjectIdentifier(store)
        let version = store.clipsVersion
        let counts: (storeID: ObjectIdentifier, clipsVersion: UInt64, recent: Int, visuals: Int, pinned: Int)
        if let cached = tabCountsCache, cached.storeID == storeID, cached.clipsVersion == version {
            counts = cached
        } else {
            var visuals = 0
            var pinned = 0
            for clip in store.clips {
                switch clip.type {
                case .image, .screenshot, .color, .svg: visuals += 1
                default: break
                }
                if clip.isPinned { pinned += 1 }
            }
            counts = (storeID, version, store.clips.count, visuals, pinned)
            tabCountsCache = counts
        }
        switch tab {
        case .recent: return counts.recent
        case .visuals: return counts.visuals
        case .pinned: return counts.pinned
        }
    }

    /// - Parameter previousClips: `store.clips` before the change. When the selected clip was deleted (or left
    ///   the current tab, e.g. unpinned in Pinned), selection moves to its nearest still-visible neighbour and
    ///   scrolls there, instead of jumping to the first clip, which may be off-screen and get deleted next.
    func ensureValidSelection(from store: ClipboardStore, previousClips: [ClipItem]? = nil) {
        let list = items(from: store)
        if let id = selectedItemID, list.contains(where: { $0.id == id }) {
            return
        }
        if let id = selectedItemID,
           let previousClips,
           let oldIndex = previousClips.firstIndex(where: { $0.id == id }) {
            let visibleIDs = Set(list.map(\.id))
            let neighbour = previousClips[(oldIndex + 1)...].first(where: { visibleIDs.contains($0.id) })
                ?? previousClips[..<oldIndex].last(where: { visibleIDs.contains($0.id) })
            if let neighbour {
                selectAndScroll(to: neighbour.id)
                return
            }
        }
        selectAndScroll(to: list.first?.id)
    }

    func selectAndScroll(to id: UUID?) {
        selectItemIfNeeded(id)
        if id != nil {
            selectionScrollTick += 1
        }
    }

    /// Triggers a scroll-into-view for the current selection when its position may have shifted (e.g. tab/filter change).
    func ensureValidSelectionAndScroll(from store: ClipboardStore) {
        let before = selectedItemID
        ensureValidSelection(from: store)
        if selectedItemID == before, selectedItemID != nil {
            selectionScrollTick += 1
        }
    }

    /// Moves Notch Shelf focus to a newly captured, promoted, or duplicated clip when visible in the active tab/filter.
    func focusNewlyCapturedClip(_ id: UUID, in store: ClipboardStore) {
        let list = items(from: store)
        if list.contains(where: { $0.id == id }) {
            selectAndScroll(to: id)
        } else {
            ensureValidSelection(from: store)
        }
    }

    func moveSelection(by delta: Int, in store: ClipboardStore) {
        let list = items(from: store)
        guard !list.isEmpty else {
            selectedItemID = nil
            return
        }
        if let currentID = selectedItemID, let idx = list.firstIndex(where: { $0.id == currentID }) {
            let nextIdx = max(0, min(list.count - 1, idx + delta))
            selectedItemID = list[nextIdx].id
        } else {
            selectedItemID = list.first?.id
        }
        selectionScrollTick += 1
    }

    func selectedItem(in store: ClipboardStore) -> ClipItem? {
        let list = items(from: store)
        if let id = selectedItemID, let match = list.first(where: { $0.id == id }) {
            return match
        }
        return list.first
    }

    func triggerPastedFeedback(for itemID: UUID) {
        pasteFeedbackTask?.cancel()
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
            recentlyPastedID = itemID
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.contentSwitch) {
                self?.recentlyPastedID = nil
            }
        }
        pasteFeedbackTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
    }

    func triggerDropSuccess() {
        dropSuccessTask?.cancel()
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(KlipraMotion.gentle(reduceMotion: reduceMotion)) {
            dropSucceeded = true
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.contentSwitch) {
                self?.dropSucceeded = false
            }
        }
        dropSuccessTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25, execute: work)
    }

    func triggerPillPastedFeedback() {
        pillPasteTask?.cancel()
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
            pillPastedFeedback = true
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.contentSwitch) {
                self?.pillPastedFeedback = false
            }
        }
        pillPasteTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    func triggerStyleSwitchBanner(_ message: String) {
        styleBannerTask?.cancel()
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
            styleSwitchBanner = message
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.contentSwitch) {
                self?.styleSwitchBanner = nil
            }
        }
        styleBannerTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    func triggerEdgeBounce(direction: CGFloat) {
        edgeBounceTask?.cancel()
        guard !KlipraMotion.systemReduceMotion else {
            carouselEdgeBounceX = 0
            return
        }
        withAnimation(KlipraMotion.detentSpring) {
            carouselEdgeBounceX = direction * 6.5
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.snappySpring) {
                self?.carouselEdgeBounceX = 0
            }
        }
        edgeBounceTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: work)
    }

    func triggerPinSparkle(for itemID: UUID) {
        pinSparkleTask?.cancel()
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
            pinnedSparkleID = itemID
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(KlipraMotion.contentSwitch) {
                self?.pinnedSparkleID = nil
            }
        }
        pinSparkleTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72, execute: work)
    }
}

// MARK: - Animatable Dynamic Island / Hardware Notch Shape (G2 Smooth Cubic Ears)

/// Seamless macOS hardware-notch silhouette with smooth G2-like concave cubic top ears
/// that flare into the top bezel and continuous bottom corners.
struct NotchShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let ear = min(topEarRadius, rect.width * 0.12, rect.height * 0.45)
        let bottom = min(bottomCornerRadius, (rect.width - ear * 2) * 0.45, rect.height - ear)

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control1: CGPoint(x: rect.minX + ear * 0.68, y: rect.minY),
            control2: CGPoint(x: rect.minX + ear, y: rect.minY + ear * 0.32)
        )
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        p.addCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control1: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom * 0.38),
            control2: CGPoint(x: rect.minX + ear + bottom * 0.38, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        p.addCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control1: CGPoint(x: rect.maxX - ear - bottom * 0.38, y: rect.maxY),
            control2: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom * 0.38)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rect.maxX - ear, y: rect.minY + ear * 0.32),
            control2: CGPoint(x: rect.maxX - ear * 0.68, y: rect.minY)
        )
        p.closeSubpath()
        return p
    }
}

/// Open bottom/side rim stroke matching `NotchShape` without drawing a top bezel edge line.
struct NotchOutlineShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let ear = min(topEarRadius, rect.width * 0.12, rect.height * 0.45)
        let bottom = min(bottomCornerRadius, (rect.width - ear * 2) * 0.45, rect.height - ear)

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control1: CGPoint(x: rect.minX + ear * 0.68, y: rect.minY),
            control2: CGPoint(x: rect.minX + ear, y: rect.minY + ear * 0.32)
        )
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        p.addCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control1: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom * 0.38),
            control2: CGPoint(x: rect.minX + ear + bottom * 0.38, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        p.addCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control1: CGPoint(x: rect.maxX - ear - bottom * 0.38, y: rect.maxY),
            control2: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom * 0.38)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rect.maxX - ear, y: rect.minY + ear * 0.32),
            control2: CGPoint(x: rect.maxX - ear * 0.68, y: rect.minY)
        )
        return p
    }
}
