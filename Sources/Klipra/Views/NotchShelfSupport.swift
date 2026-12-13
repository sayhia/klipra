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

// MARK: - Style-Aware Surface Token Palette (8 Curated Visual Styles)

struct NotchStylePalette {
    let style: NotchVisualStyle

    var cardFill: Color {
        switch style {
        case .obsidian: return Color.white.opacity(0.055)
        case .frostedGlass: return Color.white.opacity(0.115)
        case .aurora: return Color(red: 0.14, green: 0.11, blue: 0.24).opacity(0.56)
        case .minimal: return Color.white.opacity(0.05)
        case .titanium: return Color(red: 0.24, green: 0.26, blue: 0.30).opacity(0.46)
        case .cyberNeon: return Color(red: 0.08, green: 0.12, blue: 0.22).opacity(0.72)
        case .sunsetGlow: return Color(red: 0.24, green: 0.12, blue: 0.16).opacity(0.56)
        case .emeraldGlass: return Color(red: 0.06, green: 0.22, blue: 0.18).opacity(0.48)
        }
    }

    var tabContainerFill: Color {
        switch style {
        case .frostedGlass: return Color.white.opacity(0.12)
        case .titanium: return Color.white.opacity(0.10)
        case .cyberNeon: return (Color(hex: "#22D3EE") ?? .cyan).opacity(0.08)
        case .sunsetGlow: return (Color(hex: "#FB923C") ?? .orange).opacity(0.10)
        case .emeraldGlass: return (Color(hex: "#34D399") ?? .green).opacity(0.10)
        default: return Color.white.opacity(0.07)
        }
    }

    var activeTabFill: Color {
        switch style {
        case .aurora: return (Color(hex: "#818CF8") ?? .indigo).opacity(0.32)
        case .cyberNeon: return (Color(hex: "#06B6D4") ?? .cyan).opacity(0.28)
        case .sunsetGlow: return (Color(hex: "#F97316") ?? .orange).opacity(0.34)
        case .emeraldGlass: return (Color(hex: "#10B981") ?? .green).opacity(0.32)
        case .titanium: return Color.white.opacity(0.22)
        case .frostedGlass: return Color.white.opacity(0.24)
        default: return Color.white.opacity(0.18)
        }
    }

    var dividerTint: Color {
        switch style {
        case .aurora: return (Color(hex: "#C084FC") ?? .purple).opacity(0.24)
        case .cyberNeon: return (Color(hex: "#22D3EE") ?? .cyan).opacity(0.26)
        case .sunsetGlow: return (Color(hex: "#FDBA74") ?? .orange).opacity(0.26)
        case .emeraldGlass: return (Color(hex: "#34D399") ?? .green).opacity(0.24)
        case .titanium: return Color.white.opacity(0.18)
        case .frostedGlass: return Color.white.opacity(0.16)
        default: return Color.white.opacity(0.10)
        }
    }

    var specularTopOpacity: Double {
        switch style {
        case .titanium: return 0.38
        case .frostedGlass, .emeraldGlass: return 0.34
        case .cyberNeon, .sunsetGlow: return 0.25
        case .aurora: return 0.22
        case .minimal: return 0.10
        case .obsidian: return 0.16
        }
    }

    var rimLineWidth: CGFloat {
        switch style {
        case .aurora, .cyberNeon, .sunsetGlow: return 1.55
        case .titanium, .emeraldGlass: return 1.35
        case .frostedGlass: return 1.25
        case .obsidian, .minimal: return 1.1
        }
    }

    var supportsAnimatedRim: Bool {
        switch style {
        case .aurora, .cyberNeon, .sunsetGlow, .emeraldGlass: return true
        default: return false
        }
    }
}

/// Isolates the periodic border rotation clock so ticks only redraw the stroked outline.
struct NotchAnimatedRimView<S: Shape>: View {
    let shape: S
    let colors: [Color]
    let lineWidth: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 20.0)) { context in
            let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7.0) / 7.0 * 360.0)
            shape.stroke(
                AngularGradient(colors: colors, center: .center, angle: angle),
                lineWidth: lineWidth
            )
        }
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
        let matchContext = parsed.dateWindow != nil ? ParsedSearchQuery.MatchContext() : nil
        let cacheable = parsed.dateWindow != .last7Days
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
        selectItemIfNeeded(list.first?.id)
    }

    func selectAndScroll(to id: UUID?) {
        selectItemIfNeeded(id)
        if id != nil {
            selectionScrollTick += 1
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
