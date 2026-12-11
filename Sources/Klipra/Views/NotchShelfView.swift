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

/// Animated 3-bar mini equalizer indicator during FIFO Paste Queue recording (0% CPU when idle or Reduce Motion).
private struct NotchQueueWaveformView: View {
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
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.48).repeatForever(autoreverses: true)) {
                phase = true
            }
        }
    }
}

private struct NotchTactileButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(.spring(response: 0.16, dampingFraction: 0.72), value: configuration.isPressed)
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

    private var pasteFeedbackTask: DispatchWorkItem?
    private var dropSuccessTask: DispatchWorkItem?
    private var pillPasteTask: DispatchWorkItem?
    private var styleBannerTask: DispatchWorkItem?
    private var edgeBounceTask: DispatchWorkItem?
    private var pinSparkleTask: DispatchWorkItem?

    func items(from store: ClipboardStore) -> [ClipItem] {
        var base: [ClipItem]
        switch activeTab {
        case .recent:
            base = store.clips
        case .visuals:
            base = store.clips.filter { [.image, .screenshot, .color, .svg].contains($0.type) }
        case .pinned:
            base = store.clips.filter(\.isPinned)
        }
        if let quickTypeFilter {
            if quickTypeFilter == .image {
                base = base.filter { $0.type == .image || $0.type == .screenshot || $0.type == .svg }
            } else {
                base = base.filter { $0.type == quickTypeFilter }
            }
        }
        let parsed = ParsedSearchQuery.parse(searchQuery)
        let filtered = parsed.isEmpty ? base : base.filter { parsed.matches($0) }
        return Array(filtered.prefix(36))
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
            selectedItemID = all[start].id
        }
    }

    func count(for tab: NotchTab, in store: ClipboardStore) -> Int {
        switch tab {
        case .recent: return store.clips.count
        case .visuals: return store.clips.filter { [.image, .screenshot, .color, .svg].contains($0.type) }.count
        case .pinned: return store.clips.filter(\.isPinned).count
        }
    }

    func ensureValidSelection(from store: ClipboardStore) {
        let list = items(from: store)
        if let id = selectedItemID, list.contains(where: { $0.id == id }) {
            return
        }
        selectedItemID = list.first?.id
    }

    func selectAndScroll(to id: UUID?) {
        selectedItemID = id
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
        withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
            recentlyPastedID = itemID
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.22)) {
                self?.recentlyPastedID = nil
            }
        }
        pasteFeedbackTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
    }

    func triggerDropSuccess() {
        dropSuccessTask?.cancel()
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
            dropSucceeded = true
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.28)) {
                self?.dropSucceeded = false
            }
        }
        dropSuccessTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25, execute: work)
    }

    func triggerPillPastedFeedback() {
        pillPasteTask?.cancel()
        withAnimation(.spring(response: 0.22, dampingFraction: 0.74)) {
            pillPastedFeedback = true
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.22)) {
                self?.pillPastedFeedback = false
            }
        }
        pillPasteTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    func triggerStyleSwitchBanner(_ message: String) {
        styleBannerTask?.cancel()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            styleSwitchBanner = message
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.22)) {
                self?.styleSwitchBanner = nil
            }
        }
        styleBannerTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    func triggerEdgeBounce(direction: CGFloat) {
        edgeBounceTask?.cancel()
        withAnimation(.spring(response: 0.14, dampingFraction: 0.65)) {
            carouselEdgeBounceX = direction * 6.5
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) {
                self?.carouselEdgeBounceX = 0
            }
        }
        edgeBounceTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: work)
    }

    func triggerPinSparkle(for itemID: UUID) {
        pinSparkleTask?.cancel()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
            pinnedSparkleID = itemID
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.28)) {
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

// MARK: - Main Morphing Notch Shelf View

struct NotchShelfView: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var notchModel: NotchShelfModel
    let onOpenTimeline: () -> Void
    let onExpandRequest: () -> Void
    let onCollapseRequest: () -> Void
    let onHoverChanged: (Bool) -> Void

    @Namespace private var tabNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var pulseBreath: Bool = false
    @State private var isHoveringCarousel: Bool = false
    @State private var cursorSpotlight: CGPoint? = nil
    @State private var cardsRevealed: Bool = false

    private var shelfItems: [ClipItem] {
        notchModel.items(from: store)
    }

    private var selectedItem: ClipItem? {
        notchModel.selectedItem(in: store)
    }

    private var shelfMode: NotchShelfMode {
        store.settings.notchShelfMode
    }

    private var shelfSize: NotchShelfSize {
        store.settings.notchShelfSize
    }

    private var palette: NotchStylePalette {
        NotchStylePalette(style: visualStyle)
    }

    private var hasInlineQueueBar: Bool {
        !store.pasteQueueIDs.isEmpty
    }

    private var shellWidth: CGFloat {
        if notchModel.isExpanded {
            return notchModel.expandedShellWidth
        }
        if notchModel.capturePulseClip != nil {
            return notchModel.hasHardwareNotch
                ? max(448, notchModel.hardwareNotchWidth + 244)
                : 376
        }
        let magneticExtraW: CGFloat = notchModel.isHoveringPill ? 16 : (notchModel.isMagneticNear ? 10 : 0)
        if notchModel.hasHardwareNotch {
            let base = max(312, notchModel.hardwareNotchWidth + 136)
            return base + magneticExtraW
        }
        return 204 + magneticExtraW
    }

    private var shellHeight: CGFloat {
        if notchModel.isExpanded {
            if (notchModel.isDragWakeActive || notchModel.isDropTargeted) && shelfMode == .wingTabs {
                let baseH = notchModel.hasHardwareNotch ? (notchModel.notchBaseHeight + 58) : shelfMode.baseExpandedHeight
                return max(baseH, notchModel.notchBaseHeight + 96)
            }
            let queueExtra: CGFloat = hasInlineQueueBar ? 32 : 0
            let notchHeightDelta = NotchGeometryEngine.expandedNotchHeightDelta(
                hasHardwareNotch: notchModel.hasHardwareNotch,
                notchBaseHeight: notchModel.notchBaseHeight,
                mode: shelfMode
            )
            switch shelfMode {
            case .carousel:
                let baseExpanded = shelfSize.expandedBaseHeight + notchHeightDelta
                let searchExtra: CGFloat = notchModel.showSearchField ? 38 : 0
                let styleExtra: CGFloat = notchModel.showStyleDrawer ? 42 : 0
                let inspectorExtra: CGFloat = notchModel.showInlineInspector ? 124 : 0
                return baseExpanded + searchExtra + styleExtra + inspectorExtra + queueExtra
            case .commandList:
                return shelfMode.baseExpandedHeight + notchHeightDelta + queueExtra
            case .wingTabs:
                let baseH = notchModel.hasHardwareNotch ? (notchModel.notchBaseHeight + 58) : shelfMode.baseExpandedHeight
                let searchExtra: CGFloat = notchModel.showSearchField ? 38 : 0
                return baseH + searchExtra + queueExtra
            }
        }
        if notchModel.capturePulseClip != nil {
            return max(38, notchModel.notchBaseHeight + 4)
        }
        let magneticExtraH: CGFloat = notchModel.isHoveringPill ? 3.5 : (notchModel.isMagneticNear ? 2.5 : 0)
        return notchModel.notchBaseHeight + magneticExtraH
    }

    private var effectiveTileWidth: CGFloat {
        round(shelfSize.tileWidth * store.settings.notchCardStyle.widthMultiplier)
    }

    private var motionAnim: Animation {
        store.settings.notchAnimationStyle.selectionAnimation(reduceMotion: reduceMotion)
    }

    private var topEarRadius: CGFloat {
        if !notchModel.isExpanded { return 10 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 12 : 15
    }

    private var bottomCornerRadius: CGFloat {
        if !notchModel.isExpanded { return 15 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 18 : 26
    }

    private var ambientAccent: Color {
        if notchModel.dropSucceeded {
            return Color(nsColor: .systemGreen)
        }
        if notchModel.isDropTargeted {
            return store.settings.notchAccentTint.fixedColor ?? Color.accentColor
        }
        if store.isQueueRecording {
            return Color(nsColor: .systemRed)
        }
        if notchModel.isPinnedOpen && notchModel.isExpanded {
            return Color(nsColor: .systemOrange)
        }
        if let fixedAccent = store.settings.notchAccentTint.fixedColor {
            return fixedAccent
        }
        if let pulseClip = notchModel.capturePulseClip, !notchModel.isExpanded {
            return accentColor(for: pulseClip)
        }
        if let selected = selectedItem {
            return accentColor(for: selected)
        }
        return Color.accentColor
    }

    private func accentColor(for item: ClipItem) -> Color {
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return item.type.accentColor
    }

    private var notchShape: NotchShape {
        NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
    }

    private var notchOutlineShape: NotchOutlineShape {
        NotchOutlineShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
    }

    private var visualStyle: NotchVisualStyle {
        store.settings.notchVisualStyle
    }

    private var ambientGlowOpacity: Double {
        switch visualStyle {
        case .minimal, .obsidian, .frostedGlass, .titanium:
            return 0.0
        case .aurora, .sunsetGlow:
            if notchModel.isExpanded { return 0.18 }
            if notchModel.capturePulseClip != nil { return 0.24 }
            return 0.10
        case .cyberNeon:
            if notchModel.isExpanded { return 0.18 }
            if notchModel.capturePulseClip != nil { return 0.24 }
            return 0.10
        case .emeraldGlass:
            if notchModel.isExpanded { return 0.15 }
            if notchModel.capturePulseClip != nil { return 0.20 }
            return 0.08
        }
    }

    private func rimColors(phase: Double = 0) -> [Color] {
        if notchModel.isDropTargeted {
            return [ambientAccent.opacity(0.95), Color.white.opacity(0.80), ambientAccent.opacity(0.95)]
        }
        switch visualStyle {
        case .aurora:
            return [
                (Color(hex: "#818CF8") ?? .indigo).opacity(0.88),
                (Color(hex: "#C084FC") ?? .purple).opacity(0.78),
                (Color(hex: "#F472B6") ?? .pink).opacity(0.88),
                (Color(hex: "#818CF8") ?? .indigo).opacity(0.88)
            ]
        case .cyberNeon:
            return [
                (Color(hex: "#22D3EE") ?? .cyan).opacity(0.95),
                (Color(hex: "#6366F1") ?? .indigo).opacity(0.75),
                (Color(hex: "#E879F9") ?? .pink).opacity(0.92),
                (Color(hex: "#22D3EE") ?? .cyan).opacity(0.95)
            ]
        case .sunsetGlow:
            return [
                (Color(hex: "#FBBF24") ?? .yellow).opacity(0.90),
                (Color(hex: "#F97316") ?? .orange).opacity(0.84),
                (Color(hex: "#EC4899") ?? .pink).opacity(0.88),
                (Color(hex: "#FBBF24") ?? .yellow).opacity(0.90)
            ]
        case .emeraldGlass:
            return [
                (Color(hex: "#34D399") ?? .green).opacity(0.84),
                (Color(hex: "#14B8A6") ?? .teal).opacity(0.68),
                Color.white.opacity(0.36),
                (Color(hex: "#34D399") ?? .green).opacity(0.84)
            ]
        case .titanium:
            return [
                Color.white.opacity(0.42),
                Color(white: 0.72).opacity(0.24),
                Color.white.opacity(0.32)
            ]
        case .frostedGlass:
            return [Color.white.opacity(0.34), Color.white.opacity(0.18), Color.white.opacity(0.30)]
        case .minimal:
            return [Color.white.opacity(0.12), Color.white.opacity(0.14)]
        case .obsidian:
            return [
                Color.white.opacity(0.03),
                Color.white.opacity(notchModel.isExpanded ? 0.14 : (notchModel.isHoveringPill ? 0.24 : 0.14)),
                Color.white.opacity(notchModel.isExpanded ? 0.20 : 0.18)
            ]
        }
    }

    private var rimStrokeGradient: LinearGradient {
        LinearGradient(
            colors: rimColors(),
            startPoint: palette.supportsAnimatedRim ? .leading : .top,
            endPoint: palette.supportsAnimatedRim ? .trailing : .bottom
        )
    }

    @ViewBuilder
    private func animatedRimOverlay<S: Shape>(shape: S, isClosed: Bool) -> some View {
        let shouldFlow = (notchModel.isExpanded || notchModel.isDropTargeted)
            && (palette.supportsAnimatedRim || notchModel.isDropTargeted)
            && !reduceMotion
            && store.settings.notchAnimationStyle != .minimal

        if shouldFlow {
            TimelineView(.periodic(from: .now, by: 1.0 / 24.0)) { context in
                let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7.0) / 7.0 * 360.0)
                let grad = AngularGradient(colors: rimColors(), center: .center, angle: angle)
                shape
                    .stroke(grad, lineWidth: notchModel.isDropTargeted ? 2.4 : palette.rimLineWidth)
            }
        } else {
            shape
                .stroke(
                    rimStrokeGradient,
                    lineWidth: notchModel.isDropTargeted ? 2.4 : palette.rimLineWidth
                )
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            morphingNotchShell
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onHover { hovering in
            onHoverChanged(hovering)
        }
        .onDrop(of: [.fileURL, .image, .utf8PlainText, .url], isTargeted: $notchModel.isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .onChange(of: notchModel.isDropTargeted) { _, targeted in
            if targeted && !notchModel.isExpanded {
                onExpandRequest()
            }
        }
        .onChange(of: notchModel.activeTab) { _, _ in
            notchModel.ensureValidSelection(from: store)
        }
        .onChange(of: notchModel.searchQuery) { _, _ in
            notchModel.ensureValidSelection(from: store)
        }
        .onChange(of: notchModel.quickTypeFilter) { _, _ in
            notchModel.ensureValidSelection(from: store)
        }
        .onChange(of: store.clips) { _, _ in
            notchModel.ensureValidSelection(from: store)
        }
        .onChange(of: notchModel.searchFocusTick) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isSearchFocused = true
            }
        }
        .onAppear {
            if store.isQueueRecording && !reduceMotion {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    pulseBreath = true
                }
            } else {
                pulseBreath = false
            }
        }
        .onChange(of: notchModel.isExpanded) { _, expanded in
            if expanded {
                cardsRevealed = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    cardsRevealed = true
                }
            } else {
                cardsRevealed = false
                cursorSpotlight = nil
            }
        }
        .onChange(of: store.isQueueRecording) { _, recording in
            if recording && !reduceMotion {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    pulseBreath = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.15)) {
                    pulseBreath = false
                }
            }
        }
    }

    // MARK: - Unified Morphing Shell (6 Visual Styles + Whisper Edge + Floating Island)

    private var morphingNotchShell: some View {
        Group {
            if notchModel.isWhisperEdgeMode && !notchModel.isExpanded && notchModel.capturePulseClip == nil {
                whisperEdgeHandle
            } else if notchModel.isFloatingBelowMenuBar {
                floatingIslandShell
            } else {
                topAttachedNotchShell
            }
        }
        .animation(motionAnim, value: notchModel.showSearchField)
        .animation(motionAnim, value: notchModel.showStyleDrawer)
        .animation(motionAnim, value: notchModel.showInlineInspector)
        .animation(motionAnim, value: notchModel.isHoveringPill)
        .animation(motionAnim, value: notchModel.isMagneticNear)
        .animation(motionAnim, value: notchModel.isDragWakeActive)
        .animation(motionAnim, value: notchModel.capturePulseClip?.id)
        .animation(.easeInOut(duration: 0.20), value: notchModel.isDropTargeted)
        .animation(.easeInOut(duration: 0.22), value: store.settings.notchVisualStyle)
        .animation(.easeInOut(duration: 0.20), value: store.settings.notchAccentTint)
        .animation(motionAnim, value: store.settings.notchShelfMode)
        .animation(motionAnim, value: store.settings.notchCardStyle)
        .animation(motionAnim, value: store.settings.notchShelfSize)
        .animation(motionAnim, value: hasInlineQueueBar)
    }

    /// Ultra-slim top-edge whisper trigger bar on external displays (3 selectable handle styles).
    private var whisperEdgeHandle: some View {
        let hovered = notchModel.isHoveringPill || notchModel.isDropTargeted
        let whisperStyle = store.settings.notchWhisperStyle
        let handleColor: Color = {
            if notchModel.pillPastedFeedback { return Color(hex: "#34D399") ?? .green }
            if store.isQueueRecording { return Color(hex: "#EF4444") ?? .red }
            if store.isPaused { return Color(hex: "#F59E0B") ?? .orange }
            if visualStyle == .minimal { return .white.opacity(0.68) }
            if visualStyle == .titanium { return Color(white: 0.84) }
            if visualStyle == .cyberNeon { return Color(hex: "#22D3EE") ?? .cyan }
            if visualStyle == .sunsetGlow { return Color(hex: "#FB923C") ?? .orange }
            if visualStyle == .emeraldGlass { return Color(hex: "#34D399") ?? .green }
            return ambientAccent
        }()

        let barColors: [Color] = {
            if notchModel.pillPastedFeedback {
                return [Color(hex: "#10B981") ?? .green, Color(hex: "#34D399") ?? .green]
            }
            switch visualStyle {
            case .aurora:
                return [Color(hex: "#818CF8") ?? .indigo, Color(hex: "#EC4899") ?? .pink]
            case .cyberNeon:
                return [Color(hex: "#22D3EE") ?? .cyan, Color(hex: "#E879F9") ?? .pink]
            case .sunsetGlow:
                return [Color(hex: "#FBBF24") ?? .yellow, Color(hex: "#EC4899") ?? .pink]
            case .emeraldGlass:
                return [Color(hex: "#34D399") ?? .green, Color(hex: "#14B8A6") ?? .teal]
            case .titanium:
                return [Color.white.opacity(hovered ? 0.92 : 0.65), Color(white: 0.62).opacity(hovered ? 0.85 : 0.50)]
            default:
                return [handleColor.opacity(hovered ? 0.96 : 0.68), handleColor.opacity(hovered ? 0.86 : 0.48)]
            }
        }()

        return VStack(spacing: 0) {
            ZStack {
                if !hovered && !notchModel.pillPastedFeedback && whisperStyle == .pillDot {
                    HStack(spacing: 4.5) {
                        Circle().fill(barColors.first ?? handleColor).frame(width: 3.5, height: 3.5)
                        Capsule()
                            .fill(LinearGradient(colors: barColors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: 18, height: 3.5)
                        Circle().fill(barColors.last ?? handleColor).frame(width: 3.5, height: 3.5)
                    }
                    .shadow(color: handleColor.opacity(0.45), radius: 3, y: 1)
                } else {
                    let idleW: CGFloat = whisperStyle == .minimalLine ? 46 : (notchModel.isMagneticNear ? 84 : 62)
                    let idleH: CGFloat = whisperStyle == .minimalLine ? (notchModel.isMagneticNear ? 3.2 : 2.2) : (notchModel.isMagneticNear ? 4.5 : 3.5)
                    Capsule()
                        .fill(LinearGradient(colors: barColors, startPoint: .leading, endPoint: .trailing))
                        .opacity(!hovered && whisperStyle == .minimalLine ? 0.55 : 1.0)
                        .frame(
                            width: notchModel.pillPastedFeedback ? 116 : (hovered ? 112 : idleW),
                            height: (hovered || notchModel.pillPastedFeedback) ? 10.5 : idleH
                        )
                        .scaleEffect(store.isQueueRecording && !hovered && pulseBreath ? 1.08 : 1.0)
                        .shadow(
                            color: handleColor.opacity(hovered ? 0.72 : (store.isQueueRecording && pulseBreath ? 0.68 : 0.32)),
                            radius: hovered ? 7 : (store.isQueueRecording && pulseBreath ? 6 : 3),
                            y: 1
                        )
                }

                if notchModel.pillPastedFeedback {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .black))
                        Text(store.t(.notchPastedBadge))
                            .font(.system(size: 7.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.black.opacity(0.88))
                    .transition(.opacity)
                } else if hovered {
                    HStack(spacing: 4) {
                        if store.isQueueRecording {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 4.5, height: 4.5)
                        } else {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 6.5, weight: .black))
                                .foregroundStyle(.white.opacity(0.95))
                        }
                        Text(store.t(.appName))
                            .font(.system(size: 7.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.96))
                        Text("\(store.clips.count)")
                            .font(.system(size: 7.2, weight: .heavy, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.86))
                    }
                    .transition(.opacity)
                }
            }
            .padding(.top, 1.5)
        }
        .frame(width: 164, height: 14, alignment: .top)
        .contentShape(Rectangle())
        .modifier(NotchCollapsedTapModifier(
            doubleClickEnabled: store.settings.notchDoubleClickPastesLatest,
            onSingleTap: onExpandRequest,
            onDoubleTap: performCollapsedDoubleClickPaste
        ))
        .contextMenu {
            collapsedContextMenuItems
        }
    }

    private func performCollapsedDoubleClickPaste() {
        let target = notchModel.capturePulseClip ?? store.clips.first
        if let target {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            store.pasteClip(target)
            notchModel.triggerPillPastedFeedback()
        } else {
            onExpandRequest()
        }
    }

    @ViewBuilder
    private var shellBackgroundFill: some View {
        switch visualStyle {
        case .frostedGlass:
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                Color.black.opacity(0.46)
                LinearGradient(
                    colors: [Color.white.opacity(0.10), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
        case .emeraldGlass:
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                LinearGradient(
                    colors: [
                        Color(red: 0.02, green: 0.14, blue: 0.11).opacity(0.76),
                        Color(red: 0.03, green: 0.09, blue: 0.09).opacity(0.84)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .sunsetGlow:
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.055, blue: 0.08),
                    Color(red: 0.095, green: 0.04, blue: 0.095),
                    Color(red: 0.055, green: 0.03, blue: 0.075)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .minimal:
            Color(red: 0.068, green: 0.072, blue: 0.084)
        case .titanium:
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.17, blue: 0.195),
                    Color(red: 0.10, green: 0.11, blue: 0.13),
                    Color(red: 0.135, green: 0.145, blue: 0.17)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .cyberNeon:
            LinearGradient(
                colors: [
                    Color(red: 0.025, green: 0.035, blue: 0.085),
                    Color(red: 0.055, green: 0.045, blue: 0.13)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .aurora:
            LinearGradient(
                colors: [
                    Color(red: 0.035, green: 0.03, blue: 0.075),
                    Color(red: 0.075, green: 0.055, blue: 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .obsidian:
            LinearGradient(
                colors: [
                    Color(red: 0.022, green: 0.022, blue: 0.036),
                    Color(red: 0.052, green: 0.056, blue: 0.082)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var shellAmbientAura: some View {
        ZStack {
            if ambientGlowOpacity > 0 {
                RadialGradient(
                    colors: [
                        ambientAccent.opacity(ambientGlowOpacity),
                        ambientAccent.opacity(0.03),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.5, y: 0.0),
                    startRadius: 14,
                    endRadius: notchModel.isExpanded ? 340 : 132
                )
                .animation(.easeInOut(duration: 0.35), value: ambientAccent)
            }
            if visualStyle == .aurora {
                RadialGradient(
                    colors: [
                        (Color(hex: "#EC4899") ?? .pink).opacity(notchModel.isExpanded ? 0.16 : 0.14),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.88, y: 0.9),
                    startRadius: 10,
                    endRadius: notchModel.isExpanded ? 240 : 110
                )
            } else if visualStyle == .cyberNeon {
                RadialGradient(
                    colors: [
                        (Color(hex: "#22D3EE") ?? .cyan).opacity(notchModel.isExpanded ? 0.18 : 0.14),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.12, y: 0.18),
                    startRadius: 8,
                    endRadius: notchModel.isExpanded ? 240 : 100
                )
                RadialGradient(
                    colors: [
                        (Color(hex: "#E879F9") ?? .pink).opacity(notchModel.isExpanded ? 0.14 : 0.12),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.88, y: 0.88),
                    startRadius: 8,
                    endRadius: notchModel.isExpanded ? 220 : 100
                )
            } else if visualStyle == .sunsetGlow {
                RadialGradient(
                    colors: [
                        (Color(hex: "#F97316") ?? .orange).opacity(notchModel.isExpanded ? 0.22 : 0.18),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.18, y: 0.14),
                    startRadius: 8,
                    endRadius: notchModel.isExpanded ? 260 : 110
                )
                RadialGradient(
                    colors: [
                        (Color(hex: "#EC4899") ?? .pink).opacity(notchModel.isExpanded ? 0.16 : 0.14),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.85, y: 0.88),
                    startRadius: 8,
                    endRadius: notchModel.isExpanded ? 240 : 100
                )
            } else if visualStyle == .emeraldGlass {
                RadialGradient(
                    colors: [
                        (Color(hex: "#34D399") ?? .green).opacity(notchModel.isExpanded ? 0.18 : 0.14),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.22, y: 0.10),
                    startRadius: 10,
                    endRadius: notchModel.isExpanded ? 260 : 110
                )
            } else if visualStyle == .titanium {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.12),
                        Color.clear,
                        Color.white.opacity(0.04)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            // Secondary subtle dynamic ambient orb tracking the selected clip's color
            if notchModel.isExpanded && visualStyle != .minimal {
                RadialGradient(
                    colors: [
                        ambientAccent.opacity(0.10),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.84, y: 0.92),
                    startRadius: 10,
                    endRadius: 230
                )
                .animation(.easeInOut(duration: 0.42), value: ambientAccent)
                .allowsHitTesting(false)
            }

            // Live cursor-tracking spotlight aura across expanded Notch glass (off in Minimal / Reduce Motion)
            if notchModel.isExpanded,
               visualStyle != .minimal,
               !reduceMotion,
               store.settings.notchAnimationStyle != .minimal,
               let spot = cursorSpotlight {
                RadialGradient(
                    colors: [
                        ambientAccent.opacity(0.18),
                        Color.white.opacity(0.05),
                        Color.clear
                    ],
                    center: UnitPoint(
                        x: max(0, min(1, spot.x / max(1, shellWidth))),
                        y: max(0, min(1, spot.y / max(1, shellHeight)))
                    ),
                    startRadius: 6,
                    endRadius: 155
                )
                .allowsHitTesting(false)
            }
        }
    }

    private var notchEarHorizontalInset: CGFloat {
        notchModel.isFloatingBelowMenuBar ? 0 : topEarRadius
    }

    private var shellInnerContent: some View {
        let isLinear = store.settings.notchAnimationStyle.isCrispLinear
        let focalBlur: CGFloat = (reduceMotion || isLinear || cardsRevealed) ? 0 : 3.5

        return ZStack(alignment: .top) {
            if notchModel.isExpanded {
                expandedShelfContent
                    .padding(.horizontal, notchEarHorizontalInset)
                    .blur(radius: focalBlur)
                    .animation(reduceMotion ? nil : .easeOut(duration: isLinear ? 0.14 : 0.20), value: cardsRevealed)
                    .transition(
                        isLinear || reduceMotion
                            ? .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: reduceMotion ? 0 : -4)).animation(.easeOut(duration: 0.14)),
                                removal: .opacity.animation(.easeIn(duration: 0.10))
                            )
                            : .asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.20).delay(0.03)),
                                removal: .opacity.animation(.easeIn(duration: 0.11))
                            )
                    )
            } else {
                collapsedPillContent
                    .transition(
                        .asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.08)),
                            removal: .opacity.animation(.easeIn(duration: 0.09))
                        )
                    )
            }
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
    }

    private var topAttachedNotchShell: some View {
        ZStack(alignment: .top) {
            shellBackgroundFill
                .clipShape(notchShape)

            shellAmbientAura
                .clipShape(notchShape)

            // Delicate hairline bottom glass bevel catching ambient light (Apple VisionOS craft)
            notchOutlineShape
                .stroke(
                    LinearGradient(
                        colors: [.clear, .clear, Color.white.opacity(notchModel.isExpanded ? 0.14 : 0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.7
                )
                .padding(0.8)
                .clipShape(notchShape)

            animatedRimOverlay(shape: notchOutlineShape, isClosed: false)
                .clipShape(notchShape)

            shellInnerContent
                .clipShape(notchShape)
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .onContinuousHover { phase in
            guard notchModel.isExpanded else { return }
            switch phase {
            case .active(let location):
                cursorSpotlight = location
            case .ended:
                cursorSpotlight = nil
            }
        }
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.56 : 0.42),
            radius: notchModel.isExpanded ? 20 : (notchModel.isHoveringPill ? 9 : 6),
            y: notchModel.isExpanded ? 9 : 3
        )
        .shadow(
            color: visualStyle == .minimal ? .clear : ambientAccent.opacity(notchModel.isExpanded ? 0.16 : (notchModel.capturePulseClip != nil ? 0.24 : 0)),
            radius: notchModel.isExpanded ? 14 : 9,
            y: 2
        )
    }

    private var floatingIslandShell: some View {
        let islandShape = RoundedRectangle(cornerRadius: notchModel.isExpanded ? 24 : 16, style: .continuous)
        return ZStack(alignment: .top) {
            shellBackgroundFill
                .clipShape(islandShape)

            shellAmbientAura
                .clipShape(islandShape)

            // Crisp top specular glass sheen for levitating island elevation
            islandShape
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(palette.specularTopOpacity), .clear, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )

            animatedRimOverlay(shape: islandShape, isClosed: true)
                .clipShape(islandShape)

            shellInnerContent
                .clipShape(islandShape)
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .onContinuousHover { phase in
            guard notchModel.isExpanded else { return }
            switch phase {
            case .active(let location):
                cursorSpotlight = location
            case .ended:
                cursorSpotlight = nil
            }
        }
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.54 : 0.38),
            radius: notchModel.isExpanded ? 22 : 11,
            y: notchModel.isExpanded ? 11 : 4
        )
        .shadow(
            color: visualStyle == .minimal ? .clear : ambientAccent.opacity(notchModel.isExpanded ? 0.16 : 0.10),
            radius: 14,
            y: 2
        )
    }

    // MARK: - Collapsed Notch Pill (Symmetrical Ears Around Real Hardware Notch Width)

    private var collapsedPillContent: some View {
        let notchGap: CGFloat = notchModel.hasHardwareNotch
            ? max(128, notchModel.hardwareNotchWidth - 18)
            : 20

        return HStack(spacing: 6) {
            // Left ear
            HStack(spacing: 5.5) {
                statusPulseDot

                if notchModel.pillPastedFeedback {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text(store.t(.notchPastedBadge))
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
                    .transition(.scale.combined(with: .opacity))
                } else if !store.pasteQueueIDs.isEmpty {
                    HStack(spacing: 2.5) {
                        Image(systemName: "list.number")
                            .font(.system(size: 8, weight: .bold))
                        Text("\(store.pasteQueueIDs.count)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background((Color(hex: "#10B981") ?? .green).opacity(0.20), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                } else if store.isPaused {
                    Text(store.t(.notchPausedIndicator))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        .lineLimit(1)
                } else {
                    Text(store.t(.appName))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(notchModel.isHoveringPill ? 0.98 : 0.86))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: notchGap)

            // Right ear: live thumbnail/color/secret-safe capture pulse & peek pill OR sleek count pill
            if let pulseClip = notchModel.capturePulseClip {
                let pulseIsSecret = store.settings.maskSensitiveTokens
                    && (pulseClip.type == .text || pulseClip.type == .code)
                    && SensitiveContentDetector.isLikelySecret(pulseClip.textContent ?? "")

                HStack(spacing: 5) {
                    if let peekLabel = notchModel.collapsedPeekLabel {
                        Text(peekLabel)
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.66))
                    }

                    if pulseIsSecret {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                    } else {
                        if let appIcon = store.sourceAppIcon(for: pulseClip.sourceAppBundleID),
                           notchModel.collapsedPeekLabel == nil {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: 13, height: 13)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        miniPulseMediaBadge(for: pulseClip)
                    }

                    Text(pulseIsSecret ? "••••••••" : pulseClip.displayTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .frame(maxWidth: notchModel.collapsedPeekLabel != nil ? 96 : 114, alignment: .trailing)

                    if notchModel.collapsedPeekLabel != nil {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.pasteClip(pulseClip)
                            notchModel.triggerPillPastedFeedback()
                        } label: {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(ambientAccent.opacity(0.75), in: Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .help(store.t(.notchPeekHint))
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(ambientAccent.opacity(0.22), in: Capsule())
                .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.48), lineWidth: 0.7))
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                HStack(spacing: 4.5) {
                    if notchModel.isHoveringPill {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.84))
                            .offset(y: 0.7)
                            .transition(.scale.combined(with: .opacity))
                    } else if let latest = store.clips.first {
                        Image(systemName: latest.type.systemImage)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(accentColor(for: latest).opacity(0.85))
                            .transition(.scale.combined(with: .opacity))
                    }

                    Text("\(store.clips.count)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .contentTransition(.numericText())
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(notchModel.isHoveringPill ? 0.22 : 0.14))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.white.opacity(notchModel.isHoveringPill ? 0.24 : 0.10), lineWidth: 0.6)
                        )
                }
            }
        }
        .padding(.horizontal, notchModel.hasHardwareNotch ? 22 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .modifier(NotchCollapsedTapModifier(
            doubleClickEnabled: store.settings.notchDoubleClickPastesLatest,
            onSingleTap: onExpandRequest,
            onDoubleTap: performCollapsedDoubleClickPaste
        ))
        .contextMenu {
            collapsedContextMenuItems
        }
    }

    @ViewBuilder
    private var collapsedContextMenuItems: some View {
        if let latest = store.clips.first {
            let previewTitle = String(latest.displayTitle.prefix(24))
            Button("\(store.t(.notchPasteLatestAction)) · \(previewTitle)") {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest)
                notchModel.triggerPillPastedFeedback()
            }
            Button(store.t(.notchPasteLatestPlainAction)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest, asPlainText: true)
                notchModel.triggerPillPastedFeedback()
            }
            Divider()
        }

        Button(store.t(.notchTimelineButton)) { onOpenTimeline() }

        Menu(store.t(.notchSwitchModeMenu)) {
            ForEach(NotchShelfMode.allCases) { mode in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchShelfMode = mode
                } label: {
                    Label(
                        store.t(mode.l10nKey),
                        systemImage: store.settings.notchShelfMode == mode ? "checkmark" : mode.systemImage
                    )
                }
            }
        }

        Menu(store.t(.notchSwitchStyleMenu)) {
            ForEach(NotchVisualStyle.curatedPrimary) { style in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchVisualStyle = style
                } label: {
                    Label(
                        store.t(style.l10nKey),
                        systemImage: store.settings.notchVisualStyle == style ? "checkmark" : style.systemImage
                    )
                }
            }
        }

        Menu(store.t(.notchSwitchDisplayModeMenu)) {
            ForEach(NotchExternalDisplayMode.allCases) { mode in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchExternalDisplayMode = mode
                } label: {
                    Label(
                        store.t(mode.l10nKey),
                        systemImage: store.settings.notchExternalDisplayMode == mode ? "checkmark" : "display"
                    )
                }
            }
        }

        Divider()
        Button(store.t(store.isQueueRecording ? .queueStopRecording : .queueStartRecording)) {
            store.toggleQueueRecording()
        }
        Button(store.t(.eyedropperTooltip)) { store.pickColorFromScreen() }
        Button(store.t(.takeScreenshotTooltip)) { store.captureInteractiveScreenshot() }
        Divider()
        Button(store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip)) {
            store.togglePause()
        }
    }

    private var statusPulseDot: some View {
        ZStack {
            if store.isQueueRecording {
                NotchQueueWaveformView(reduceMotion: reduceMotion)
            } else {
                if notchModel.isHoveringPill {
                    Circle()
                        .fill(ambientAccent.opacity(0.38))
                        .frame(width: 11, height: 11)
                }
                Circle()
                    .fill(
                        store.isPaused
                            ? AnyShapeStyle(Color.orange)
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [ambientAccent, (Color(hex: "#EC4899") ?? .pink)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .frame(width: 6.5, height: 6.5)
                    .shadow(color: ambientAccent.opacity(0.55), radius: 3)
            }
        }
        .frame(width: 12, height: 12)
    }

    @ViewBuilder
    private func miniPulseMediaBadge(for clip: ClipItem) -> some View {
        if (clip.type == .image || clip.type == .screenshot),
           let thumb = store.storage.loadThumbnail(item: clip) {
            Image(nsImage: thumb)
                .resizable()
                .scaledToFill()
                .frame(width: 17, height: 17)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(.white.opacity(0.42), lineWidth: 0.6)
                )
        } else if clip.type == .color,
                  let parsed = ParsedColor.parse(clip.colorHex ?? clip.textContent ?? "") {
            Circle()
                .fill(parsed.swiftUIColor)
                .frame(width: 11, height: 11)
                .overlay(Circle().strokeBorder(.white.opacity(0.70), lineWidth: 0.8))
        } else if clip.type == .file, let path = clip.filePaths?.first {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
        } else if clip.type == .code {
            let lang = String(SyntaxHighlighter.detectLanguage(clip.textContent ?? "").prefix(4)).uppercased()
            Text(lang)
                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(clip.type.accentColor.opacity(0.72), in: Capsule())
        } else {
            Image(systemName: clip.type.systemImage)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(clip.type.accentColor)
        }
    }

    // MARK: - Expanded Notch Shelf Content (4 Radically Differentiated Modes)

    private var expandedShelfContent: some View {
        let modeTransition: AnyTransition = .asymmetric(
            insertion: .opacity,
            removal: .opacity
        )
        let showDropOverlay = notchModel.isDropTargeted || notchModel.dropSucceeded || notchModel.isDragWakeActive

        return Group {
            switch shelfMode {
            case .commandList:
                commandPodExpandedLayout
                    .transition(modeTransition)
            case .carousel:
                carouselExpandedLayout
                    .transition(modeTransition)
            case .wingTabs:
                wingTabsExpandedLayout
                    .transition(modeTransition)
            }
        }
        .overlay {
            if showDropOverlay {
                notchUniversalDropOverlay
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let banner = notchModel.styleSwitchBanner {
                HStack(spacing: 6) {
                    Image(systemName: shelfMode.systemImage)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(ambientAccent)
                    Text(banner)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.black.opacity(0.86), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.28), ambientAccent.opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                )
                .shadow(color: .black.opacity(0.50), radius: 10, y: 4)
                .shadow(color: ambientAccent.opacity(0.26), radius: 8, y: 2)
                .padding(
                    .top,
                    notchModel.hasHardwareNotch
                        ? notchModel.notchBaseHeight + 8
                        : 42
                )
                .transition(.scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .animation(motionAnim, value: notchModel.isDropTargeted)
        .animation(motionAnim, value: notchModel.dropSucceeded)
    }

    private var notchUniversalDropOverlay: some View {
        let isDone = notchModel.dropSucceeded
        let topPad: CGFloat = notchModel.hasHardwareNotch ? notchModel.notchBaseHeight + 4 : 10

        return ZStack {
            Color.black.opacity(0.84)

            if isDone {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                    Text(store.t(.notchDroppedSaved))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(nsColor: .systemGreen).opacity(0.55), lineWidth: 0.8))
                .padding(.top, notchModel.hasHardwareNotch ? notchModel.notchBaseHeight * 0.45 : 0)
            } else {
                HStack(spacing: 10) {
                    ForEach(NotchDropAction.allCases) { slot in
                        notchDropSlotCard(for: slot)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, topPad)
                .padding(.bottom, 12)
            }
        }
    }

    private func notchDropSlotCard(for action: NotchDropAction) -> some View {
        let isActive = notchModel.activeDropSlot == action
        let strokeColor: Color = isActive ? Color.accentColor : Color.white.opacity(0.22)
        let bgColor: Color = isActive ? Color.accentColor.opacity(0.18) : Color.white.opacity(0.06)

        return VStack(spacing: 5) {
            Image(systemName: action.systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.82))
            Text(store.t(action.l10nKey))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.84))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: 54)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    strokeColor,
                    style: StrokeStyle(lineWidth: isActive ? 1.4 : 0.9, dash: isActive ? [] : [5, 3])
                )
        )
        .animation(.easeOut(duration: 0.12), value: isActive)
        .onDrop(
            of: [.fileURL, .image, .utf8PlainText, .url],
            isTargeted: Binding(
                get: { notchModel.activeDropSlot == action },
                set: { targeted in
                    if targeted {
                        notchModel.activeDropSlot = action
                    } else if notchModel.activeDropSlot == action {
                        notchModel.activeDropSlot = nil
                    }
                }
            )
        ) { providers in
            notchModel.activeDropSlot = nil
            notchModel.isDragWakeActive = false
            return handleDrop(providers: providers, action: action)
        }
    }

    private func cycleShelfModeLive() {
        let next = store.settings.notchShelfMode.next
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(motionAnim) {
            store.settings.notchShelfMode = next
            notchModel.showInlineInspector = false
            notchModel.showStyleDrawer = false
        }
        notchModel.triggerStyleSwitchBanner(
            store.tf(.notchModeSwitchedFormat, store.t(next.l10nKey))
        )
    }

    // MARK: - Mode 1: Visual Deck (Horizontal Carousel)

    private var carouselExpandedLayout: some View {
        let stripHeight = shelfSize.tileHeight + 16
        return VStack(spacing: 0) {
            // On notched MacBooks, put a whisper-clean Split-Wing status bar flanking the physical notch
            // so there is ZERO empty black forehead while the full rich toolbar sits cleanly below!
            if notchModel.hasHardwareNotch {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        notchCompactBrandOrb
                        Text(store.t(.appName))
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.90))
                        Text("\(store.clips.count)")
                            .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.50))
                            .contentTransition(.numericText())
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }

                    Spacer(minLength: notchModel.hardwareNotchWidth + 24)

                    HStack(spacing: 6) {
                        if !shelfItems.isEmpty,
                           let selID = notchModel.selectedItemID,
                           let idx = shelfItems.firstIndex(where: { $0.id == selID }) {
                            Text("\(idx + 1)/\(shelfItems.count)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.56))
                                .contentTransition(.numericText())
                                .padding(.horizontal, 6.5)
                                .frame(height: 21)
                                .background(Color.white.opacity(0.075), in: Capsule())
                        }
                        notchUnifiedGlassSegmentButton(
                            systemName: "chevron.up",
                            tooltip: "Esc"
                        ) {
                            onCollapseRequest()
                        }
                        .background(Color.white.opacity(0.075), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: notchModel.notchBaseHeight)
            }

            expandedHeaderBar
                .padding(.horizontal, 14)
                .padding(.top, notchModel.hasHardwareNotch ? 4 : 11)
                .padding(.bottom, 6)

            // Smooth slide-down search & quick-type filter bar (never crowds header!)
            if notchModel.showSearchField {
                slideDownSearchDrawer
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Live In-Notch Quick Style, Accent & Card Style Ribbon Drawer
            if notchModel.showStyleDrawer {
                inlineStyleRibbonDrawer
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Sleek inline FIFO Paste Queue control bar when queue has items
            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 14)
                    .padding(.bottom, 5)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity
                        )
                    )
            }

            // Main Shelf Strip: Drop/Click-to-Stash Zone + Visual Tiles Carousel
            HStack(alignment: .center, spacing: 10) {
                NotchDropZoneTile(
                    width: shelfSize.dropZoneWidth,
                    height: shelfSize.tileHeight,
                    isTargeted: notchModel.isDropTargeted,
                    dropSucceeded: notchModel.dropSucceeded,
                    onClickToPickFiles: openStashFilePicker
                )

                if shelfItems.isEmpty {
                    emptyShelfPlaceholder
                        .frame(height: shelfSize.tileHeight)
                } else {
                    shelfCarousel
                }
            }
            .frame(height: stripHeight)
            .padding(.horizontal, 14)

            // In-Notch Quick Inspect Strip (Space toggles right inside Notch without leaving!)
            if notchModel.showInlineInspector, let inspectClip = selectedItem {
                inlineQuickInspectorDrawer(for: inspectClip)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity
                        )
                    )
            }

            Spacer(minLength: 2)

            // Subtle micro-footer with live metadata, context smart action & interactive shortcut pills
            expandedFooterBar
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
        }
    }

    // MARK: - Shared Refined Wing & Control Primitives (Command Pod & Mini Strip)

    private var notchCompactBrandOrb: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.11))
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.6))
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
        }
    }

    private var notchCompactTabCyclerPill: some View {
        let count = notchModel.count(for: notchModel.activeTab, in: store)
        return Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(motionAnim) {
                notchModel.activeTab = notchModel.activeTab.next
            }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: notchModel.activeTab.systemImage)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(ambientAccent)
                Text(store.t(notchModel.activeTab.l10nKey))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.54))
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 8.5)
            .frame(height: 22)
            .background(Color.white.opacity(0.085), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
        }
        .buttonStyle(NotchTactileButtonStyle())
        .help("Tab")
    }

    private func notchUnifiedGlassSegmentButton(
        systemName: String,
        tint: Color = .white.opacity(0.80),
        isHighlighted: Bool = false,
        tooltip: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isHighlighted ? tint : .white.opacity(0.76))
                .frame(width: 24, height: 22)
                .background(
                    Capsule().fill(isHighlighted ? tint.opacity(0.22) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.90))
        .help(tooltip)
    }

    // MARK: - Mode 2: Command Pod (Spotlight × Raycast Elevated Glass Command Palette)

    private var commandPodExpandedLayout: some View {
        let items = shelfItems
        let selectedIndex = items.firstIndex(where: { $0.id == notchModel.selectedItemID }) ?? 0

        return VStack(spacing: 0) {
            // Top Split-Wing Header (flanks physical camera notch cleanly on notched MacBooks)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    notchCompactBrandOrb
                    if notchModel.hasHardwareNotch {
                        notchCompactTabCyclerPill
                    } else {
                        // Non-notched displays have full top width -> show liquid segmented tabs
                        HStack(spacing: 2) {
                            ForEach(NotchTab.allCases) { tab in
                                let active = notchModel.activeTab == tab
                                Button {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(motionAnim) {
                                        notchModel.activeTab = tab
                                    }
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: tab.systemImage)
                                            .font(.system(size: 8, weight: .semibold))
                                        Text(store.t(tab.l10nKey))
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(active ? .white : .white.opacity(0.52))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 3.5)
                                    .background {
                                        if active {
                                            Capsule()
                                                .fill(palette.activeTabFill)
                                                .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
                                                .matchedGeometryEffect(id: "cmdPodTab", in: tabNamespace)
                                        }
                                    }
                                }
                                .buttonStyle(NotchTactileButtonStyle())
                            }
                        }
                        .padding(2)
                        .background(palette.tabContainerFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                    }
                }

                Spacer(minLength: notchModel.hasHardwareNotch ? notchModel.hardwareNotchWidth + 18 : 10)

                // Unified frosted glass control pill (zero detached button clutter)
                HStack(spacing: 0) {
                    notchUnifiedGlassSegmentButton(
                        systemName: shelfMode.systemImage,
                        tint: ambientAccent,
                        isHighlighted: true,
                        tooltip: store.t(.notchCycleModeTooltip)
                    ) {
                        cycleShelfModeLive()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                        tint: Color(hex: "#FBBF24") ?? .orange,
                        isHighlighted: notchModel.isPinnedOpen,
                        tooltip: "\(store.t(.notchKeepOpenTooltip)) (L)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            notchModel.isPinnedOpen.toggle()
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "chevron.up",
                        tooltip: "Esc"
                    ) {
                        onCollapseRequest()
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
            }
            .padding(.horizontal, 18)
            .frame(height: notchModel.hasHardwareNotch ? notchModel.notchBaseHeight : 34)

            // Recessed Spotlight / Raycast Glass Search Capsule (100% below physical notch!)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSearchFocused ? ambientAccent : .white.opacity(0.55))

                TextField(store.t(.notchCommandSearchPlaceholder), text: $notchModel.searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)

                if !items.isEmpty {
                    Text("\(selectedIndex + 1)/\(items.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.48))
                        .contentTransition(.numericText())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.07), in: Capsule())
                }

                if !notchModel.searchQuery.isEmpty {
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            notchModel.searchQuery = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(isSearchFocused ? 0.105 : 0.075))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSearchFocused
                            ? LinearGradient(
                                colors: [ambientAccent.opacity(0.75), ambientAccent.opacity(0.30)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.15), Color.white.opacity(0.06)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                        lineWidth: isSearchFocused ? 1.0 : 0.75
                    )
            )
            .shadow(color: isSearchFocused ? ambientAccent.opacity(0.16) : .clear, radius: 8, y: 2)
            .padding(.horizontal, 16)
            .padding(.top, 4)

            // Whisper Quick-Type Filter Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4.5) {
                    quickFilterChip(title: store.t(.notchSearchAllTypes), icon: nil, type: nil)
                    quickFilterChip(title: store.t(.typeImage), icon: "photo.fill", type: .image)
                    quickFilterChip(title: store.t(.typeLink), icon: "link", type: .link)
                    quickFilterChip(title: store.t(.typeCode), icon: "chevron.left.forwardslash.chevron.right", type: .code)
                    quickFilterChip(title: store.t(.typeColor), icon: "paintpalette.fill", type: .color)
                    quickFilterChip(title: store.t(.typeFile), icon: "doc.fill", type: .file)
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 7)
            .padding(.bottom, 5)

            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 16)
                    .padding(.bottom, 5)
            }

            // Two-Column Raycast-Style Split Inspector (Left 38% List | 1px Hairline | Right 62% Live Preview)
            if items.isEmpty {
                if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.white.opacity(0.40))
                        Text(store.t(.noRecentClips))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) {
                                notchModel.searchQuery = ""
                                notchModel.quickTypeFilter = nil
                            }
                        } label: {
                            Text(store.t(.resetFilters))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 4.5)
                                .background(Color.accentColor.opacity(0.32), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.60), lineWidth: 0.7))
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(16)
                } else {
                    emptyShelfPlaceholder
                        .frame(maxHeight: .infinity)
                        .padding(16)
                }
            } else {
                HStack(spacing: 0) {
                    // Left Column (38%): High-Density Minimal List with Hover Micro-Actions
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: 2.5) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    SplitInspectorListRow(
                                        item: item,
                                        index: index,
                                        isSelected: notchModel.selectedItemID == item.id,
                                        isPasted: notchModel.recentlyPastedID == item.id,
                                        isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                        queuePos: store.queuePosition(for: item.id),
                                        searchQuery: notchModel.searchQuery,
                                        accent: accentColor(for: item),
                                        onSelect: { notchModel.selectedItemID = item.id },
                                        onPaste: { plain in
                                            notchModel.selectedItemID = item.id
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.pasteClip(item, asPlainText: plain)
                                        },
                                        onCopy: {
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            store.copyClipWithoutClosing(item)
                                        },
                                        onTogglePin: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) { store.togglePin(item) }
                                            notchModel.triggerPinSparkle(for: item.id)
                                        },
                                        onToggleQueue: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                                        },
                                        onPreview: {
                                            store.selectedClipID = item.id
                                            store.previewClipID = item.id
                                        },
                                        dragProvider: { notchItemDragProvider(for: item) }
                                    )
                                    .id(item.id)
                                }
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 8)
                            .padding(.vertical, 6)
                        }
                        .mask(
                            VStack(spacing: 0) {
                                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 6)
                                Color.black
                                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 8)
                            }
                        )
                        .onChange(of: notchModel.selectionScrollTick) { _, _ in
                            if let newID = notchModel.selectedItemID {
                                withAnimation(motionAnim) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }
                    .frame(width: 254)

                    // 1px Native Hairline Divider
                    Rectangle()
                        .fill(Color.white.opacity(0.09))
                        .frame(width: 0.75)
                        .padding(.vertical, 8)

                    // Right Column (62%): Live High-Fidelity Preview Inspector
                    if let active = selectedItem {
                        splitInspectorDetailPane(for: active)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Spacer()
                    }
                }
            }

            Rectangle()
                .fill(palette.dividerTint)
                .frame(height: 0.6)
                .padding(.horizontal, 16)

            // Refined Command Pod Footer
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    shortcutHintBadge(key: "↑↓", label: store.t(.notchFooterSwitch)) {
                        stepSelection(by: 1)
                    }
                    shortcutHintBadge(key: "⏎", label: store.t(.notchFooterPaste)) {
                        if let item = selectedItem {
                            notchModel.triggerPastedFeedback(for: item.id)
                            store.pasteClip(item)
                        }
                    }
                    shortcutHintBadge(key: "Space", label: store.t(.quickPreview)) {
                        if let item = selectedItem {
                            store.selectedClipID = item.id
                            store.previewClipID = item.id
                        }
                    }
                    shortcutHintBadge(key: "⌘M", label: store.t(shelfMode.next.l10nKey)) {
                        cycleShelfModeLive()
                    }
                }
                Spacer(minLength: 6)
                NotchTimelineActionButton(title: store.t(.notchTimelineButton), accent: ambientAccent) {
                    onOpenTimeline()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func commandPodRow(item: ClipItem, index: Int) -> some View {
        let isSelected = notchModel.selectedItemID == item.id
        let isPasted = notchModel.recentlyPastedID == item.id
        let isPinSparkling = notchModel.pinnedSparkleID == item.id
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
        let rowAccent = accentColor(for: item)
        let queuePos = store.queuePosition(for: item.id)
        let hasOCR = (item.type == .image || item.type == .screenshot) && !(item.ocrText ?? "").isEmpty

        return HStack(spacing: 10) {
            // Crisp monochrome active indicator bar
            ZStack {
                if isSelected {
                    Capsule()
                        .fill(Color.white.opacity(0.78))
                        .frame(width: 2.5, height: 20)
                        .matchedGeometryEffect(id: "commandActiveBar", in: tabNamespace)
                }
            }
            .frame(width: 2.5, height: 20)

            // Leading 32×32 Crisp Squircle Preview Tile
            notchSquircleIconTile(item: item, size: 32, cornerRadius: 8, isSecret: isSecret, isPasted: isPasted, accent: rowAccent)

            // Title (with live Spotlight search-match highlighting) + refined metadata hierarchy
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    if isPasted {
                        Text(store.t(.notchPastedBadge))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#34D399") ?? .green)
                            .lineLimit(1)
                    } else if isSecret {
                        Text("••••••••••••")
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    } else if !notchModel.searchQuery.isEmpty {
                        Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: notchModel.searchQuery))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    } else {
                        Text(item.displayTitle)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    }

                    if hasOCR {
                        Text("OCR")
                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else if item.type == .color,
                              let hex = item.colorHex ?? ParsedColor.parse(item.textContent ?? "")?.hexString {
                        Text(hex.uppercased())
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.76))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                }

                HStack(spacing: 4.5) {
                    Circle()
                        .fill(rowAccent.opacity(0.92))
                        .frame(width: 4.5, height: 4.5)
                    Text(item.type.localizedName(in: store.settings.language))
                        .foregroundStyle(.white.opacity(isSelected ? 0.72 : 0.50))
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(app)
                            .lineLimit(1)
                    }
                    Text("·")
                        .foregroundStyle(.white.opacity(0.28))
                    Text(item.localizedRelativeTimestamp(in: store.settings.language))
                    if let res = item.resolutionText {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(res)
                    } else if let chars = item.characterCount, chars > 0 {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(store.tf(.charsCountFormat, chars))
                    }
                }
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
            }

            Spacer(minLength: 6)

            // Trailing badges & selected quick actions
            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
            } else {
                HStack(spacing: 4) {
                    if let qPos = queuePos {
                        Text("#\(qPos)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background((Color(hex: "#10B981") ?? .green).opacity(0.85), in: Capsule())
                    }

                    if isSelected {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                        } label: {
                            Image(systemName: queuePos != nil ? "checkmark.circle.fill" : "text.badge.plus")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(queuePos != nil ? (Color(hex: "#34D399") ?? .green) : .white.opacity(0.70))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.09), in: Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .help(store.t(queuePos != nil ? .removeFromQueue : .addToQueue))

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) { store.togglePin(item) }
                            notchModel.triggerPinSparkle(for: item.id)
                        } label: {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(item.isPinned ? (Color(hex: "#FBBF24") ?? .orange) : .white.opacity(0.68))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.09), in: Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .help(store.t(item.isPinned ? .unpin : .pinToTop))

                        Button {
                            store.selectedClipID = item.id
                            store.previewClipID = item.id
                        } label: {
                            Image(systemName: "eye")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.09), in: Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .help(store.t(.quickPreview))

                        Text("⏎")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.95))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(rowAccent.opacity(0.42), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.6)
                            )
                    } else {
                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        }
                        if index < 9 {
                            Text("⌘\(index + 1)")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.36))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2.5)
                                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isSelected
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [rowAccent.opacity(0.24), rowAccent.opacity(0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isPinSparkling
                        ? LinearGradient(colors: [Color(hex: "#FBBF24") ?? .orange, Color(hex: "#F59E0B") ?? .orange], startPoint: .top, endPoint: .bottom)
                        : (isSelected
                            ? LinearGradient(
                                colors: [.white.opacity(0.22), rowAccent.opacity(0.48)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(colors: [.clear], startPoint: .top, endPoint: .bottom)),
                    lineWidth: isPinSparkling ? 1.2 : 0.85
                )
        )
        .shadow(color: isSelected ? rowAccent.opacity(0.14) : .clear, radius: 8, y: 2)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: isPinSparkling)
        .onHover { hovering in
            if hovering {
                notchModel.selectedItemID = item.id
            }
        }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                store.toggleInPasteQueue(item)
                return
            }
            if flags.contains(.command) {
                notchModel.triggerPastedFeedback(for: item.id)
                store.copyClipWithoutClosing(item)
                return
            }
            notchModel.selectedItemID = item.id
            notchModel.triggerPastedFeedback(for: item.id)
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            store.pasteClip(item, asPlainText: flags.contains(.shift))
        }
        .onDrag {
            notchItemDragProvider(for: item)
        }
        .contextMenu {
            notchItemContextMenu(for: item)
        }
    }

    @ViewBuilder
    private func notchItemContextMenu(for item: ClipItem) -> some View {
        let inQueue = store.queuePosition(for: item.id) != nil
        Button(store.t(.paste)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.pasteClip(item)
        }
        Button(store.t(.pastePlainText)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.pasteClip(item, asPlainText: true)
        }
        Button(store.t(.copy)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.copyClipWithoutClosing(item)
        }
        Button(store.t(.quickPreview)) {
            store.selectedClipID = item.id
            store.previewClipID = item.id
        }
        Divider()
        Button(store.t(item.isPinned ? .unpin : .pinToTop)) {
            withAnimation(motionAnim) { store.togglePin(item) }
            notchModel.triggerPinSparkle(for: item.id)
        }
        Button(store.t(inQueue ? .removeFromQueue : .addToQueue)) {
            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
        }
        Divider()
        Button(store.t(.delete), role: .destructive) {
            store.deleteClip(item)
        }
    }

    private func notchItemDragProvider(for item: ClipItem) -> NSItemProvider {
        if (item.type == .image || item.type == .screenshot),
           let filename = item.imageFilename {
            let url = store.storage.imageURL(for: filename)
            if FileManager.default.fileExists(atPath: url.path) {
                return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: item.displayTitle as NSString)
            }
        }
        if item.type == .file, let path = item.filePaths?.first {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: path as NSString)
            }
        }
        if item.type == .link,
           let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: raw) {
            return NSItemProvider(object: url as NSURL)
        }
        return NSItemProvider(object: (item.textContent ?? item.displayTitle) as NSString)
    }

    @ViewBuilder
    private func notchSquircleIconTile(
        item: ClipItem,
        size: CGFloat,
        cornerRadius: CGFloat,
        isSecret: Bool,
        isPasted: Bool,
        accent: Color
    ) -> some View {
        ZStack {
            if isPasted {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((Color(hex: "#10B981") ?? .green).opacity(0.24))
                    .frame(width: size, height: size)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
            } else if isSecret {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((Color(hex: "#F59E0B") ?? .orange).opacity(0.20))
                    .frame(width: size, height: size)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
            } else if (item.type == .image || item.type == .screenshot),
                      let thumb = store.storage.loadThumbnail(item: item) {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.28), lineWidth: 0.65)
                    )
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.45), lineWidth: 0.8)
                    )
                    .shadow(color: parsed.swiftUIColor.opacity(0.45), radius: 4, y: 1)
            } else if item.type == .file, let path = item.filePaths?.first {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .frame(width: size, height: size)
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.78, height: size * 0.78)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.28), accent.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(accent.opacity(0.32), lineWidth: 0.65)
                    )
                if item.type == .code {
                    let lang = String(SyntaxHighlighter.detectLanguage(item.textContent ?? "").prefix(4)).uppercased()
                    Text(lang)
                        .font(.system(size: max(7, size * 0.24), weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                } else {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
        }
    }

    // MARK: - Split Inspector Right-Column Live Preview Pane

    private func splitInspectorDetailPane(for item: ClipItem) -> some View {
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
        let inQueue = store.queuePosition(for: item.id) != nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let appIcon = store.sourceAppIcon(for: item.sourceAppBundleID) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 14, height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                } else {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                }

                Text(item.type.localizedName(in: store.settings.language))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))

                if let app = item.sourceAppName, !app.isEmpty {
                    Text("· \(app)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(item.localizedRelativeTimestamp(in: store.settings.language))
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.44))
            }

            splitInspectorContentCanvas(for: item, isSecret: isSecret)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 6) {
                Button {
                    notchModel.triggerPastedFeedback(for: item.id)
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(item)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(store.t(.paste))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.82), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchTactileButtonStyle())

                if item.type == .text || item.type == .code || item.type == .link {
                    Button {
                        notchModel.triggerPastedFeedback(for: item.id)
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.pasteClip(item, asPlainText: true)
                    } label: {
                        Text(store.t(.pastePlainText))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.82))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(NotchTactileButtonStyle())
                }

                Spacer(minLength: 4)

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) { store.togglePin(item) }
                    notchModel.triggerPinSparkle(for: item.id)
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.68))
                        .frame(width: 24, height: 22)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchTactileButtonStyle())
                .help(store.t(item.isPinned ? .unpin : .pinToTop))

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                } label: {
                    Image(systemName: inQueue ? "checkmark.circle.fill" : "list.number")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(inQueue ? Color(nsColor: .systemGreen) : .white.opacity(0.68))
                        .frame(width: 24, height: 22)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchTactileButtonStyle())
                .help(store.t(inQueue ? .removeFromQueue : .addToQueue))

                Button {
                    store.selectedClipID = item.id
                    store.previewClipID = item.id
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 24, height: 22)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchTactileButtonStyle())
                .help("\(store.t(.quickPreview)) (Space)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func splitInspectorContentCanvas(for item: ClipItem, isSecret: Bool) -> some View {
        if isSecret {
            VStack(spacing: 6) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Color(nsColor: .systemOrange))
                Text("••••••••••••••••")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        } else if item.type == .color, let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            VStack(spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(parsed.swiftUIColor)
                        .frame(height: 68)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                    let isLight = (0.299 * parsed.red + 0.587 * parsed.green + 0.114 * parsed.blue) > 0.58
                    Text(parsed.hexString)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(isLight ? Color.black.opacity(0.84) : Color.white.opacity(0.95))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 7)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 5) {
                    inspectorCopyChip(label: parsed.hexString) { copyInspectorText(parsed.hexString) }
                    inspectorCopyChip(label: parsed.rgbString) { copyInspectorText(parsed.rgbString) }
                    inspectorCopyChip(label: parsed.hslString) { copyInspectorText(parsed.hslString) }
                    inspectorCopyChip(label: parsed.oklchString) { copyInspectorText(parsed.oklchString) }
                }
                Spacer(minLength: 0)
            }
        } else if (item.type == .image || item.type == .screenshot),
                  let thumb = store.storage.loadThumbnail(item: item) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: (item.ocrText?.isEmpty == false) ? 104 : 154)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .frame(maxWidth: .infinity)
                        .padding(6)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))

                    if let res = item.resolutionText {
                        Text(res)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .padding(6)
                    }
                }

                if let ocr = item.ocrText, !ocr.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(ocr)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.78))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        Button {
                            copyInspectorText(ocr)
                        } label: {
                            Text(store.t(.notchCopyOCR))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                    }
                    .padding(7)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                }
            }
        } else if item.type == .code {
            let code = item.textContent ?? item.displayTitle
            let lang = SyntaxHighlighter.detectLanguage(code)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(lang)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.62))
                    Spacer()
                    if let chars = item.characterCount, chars > 0 {
                        Text(store.tf(.charsCountFormat, chars))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.42))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05))

                ScrollView(.vertical, showsIndicators: false) {
                    Text(SyntaxHighlighter.highlight(String(code.prefix(1600))))
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .textSelection(.enabled)
                }
            }
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6))
        } else if item.type == .file, let path = item.filePaths?.first {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.94))
                            .lineLimit(2)
                        if let count = item.filePaths?.count, count > 1 {
                            Text("\(count) files")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                Text(path)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(3)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        } else {
            let fullText = item.textContent ?? item.displayTitle
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    if item.type == .link,
                       let url = URL(string: fullText.trimmingCharacters(in: .whitespacesAndNewlines)),
                       let host = url.host {
                        HStack(spacing: 5) {
                            Image(systemName: "globe")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.accentColor)
                            Text(host)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.86))
                            Spacer()
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.66))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.bottom, 2)
                    }
                    Text(String(fullText.prefix(2400)))
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .padding(10)
            }
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        }
    }

    // MARK: - Mode 3: Wing Tabs (Split-Wing Top Bar + Slim Horizontal Live Data Chips Strip)

    private var wingTabsExpandedLayout: some View {
        let items = shelfItems
        let active = selectedItem
        let activeIndex = active.flatMap { sel in items.firstIndex(where: { $0.id == sel.id }) } ?? 0

        return VStack(spacing: 0) {
            // Tier 1: True Split-Wing Control Header (flanks physical camera notch cleanly on MacBooks)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    notchCompactBrandOrb
                    notchCompactTabCyclerPill
                    if !items.isEmpty {
                        Text("\(activeIndex + 1)/\(items.count)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.56))
                            .contentTransition(.numericText())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.07), in: Capsule())
                    }
                }

                Spacer(minLength: notchModel.hasHardwareNotch ? notchModel.hardwareNotchWidth + 24 : 12)

                wingTrailingControls(item: active, activeIndex: activeIndex, totalCount: items.count)
            }
            .padding(.horizontal, 18)
            .frame(height: notchModel.hasHardwareNotch ? notchModel.notchBaseHeight : 32)

            if notchModel.showSearchField {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                    TextField(store.t(.notchSearchPlaceholder), text: $notchModel.searchQuery)
                        .textFieldStyle(.plain)
                        .focused($isSearchFocused)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                    if !notchModel.searchQuery.isEmpty {
                        Button {
                            notchModel.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.50))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.6))
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 6)
                .transition(.opacity)
            }

            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
            }

            // Tier 2: Ultra-Slim Horizontal Live Data Chips Strip (4–5 real clips visible at once, 100% below camera notch!)
            if items.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "clipboard")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.42))
                    Text(store.t(.noRecentClips))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 7) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                WingTabDataChip(
                                    item: item,
                                    index: index,
                                    isSelected: notchModel.selectedItemID == item.id,
                                    isPasted: notchModel.recentlyPastedID == item.id,
                                    isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                    queuePos: store.queuePosition(for: item.id),
                                    searchQuery: notchModel.searchQuery,
                                    onSelect: { notchModel.selectedItemID = item.id },
                                    onPaste: { plain in
                                        notchModel.selectedItemID = item.id
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.pasteClip(item, asPlainText: plain)
                                    },
                                    onCopy: {
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        store.copyClipWithoutClosing(item)
                                    },
                                    onTogglePin: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) { store.togglePin(item) }
                                        notchModel.triggerPinSparkle(for: item.id)
                                    },
                                    onToggleQueue: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                                    },
                                    onPreview: {
                                        store.selectedClipID = item.id
                                        store.previewClipID = item.id
                                    },
                                    dragProvider: { notchItemDragProvider(for: item) }
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 3)
                    }
                    .frame(height: 50)
                    .mask(
                        HStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 12)
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 16)
                        }
                    )
                    .onChange(of: notchModel.selectionScrollTick) { _, _ in
                        if let newID = notchModel.selectedItemID {
                            withAnimation(motionAnim) {
                                proxy.scrollTo(newID, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .padding(.bottom, 5)
    }

    private func wingTrailingControls(item: ClipItem?, activeIndex: Int, totalCount: Int) -> some View {
        HStack(spacing: 5) {
            if totalCount > 1 {
                HStack(spacing: 1) {
                    Button { stepSelection(by: -1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(activeIndex > 0 ? 0.86 : 0.28))
                            .frame(width: 19, height: 19)
                    }
                    .buttonStyle(.plain)
                    .disabled(activeIndex <= 0)

                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 10)

                    Button { stepSelection(by: 1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(activeIndex < totalCount - 1 ? 0.86 : 0.28))
                            .frame(width: 19, height: 19)
                    }
                    .buttonStyle(.plain)
                    .disabled(activeIndex >= totalCount - 1)
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                .help(store.t(.notchWingScrollHint))
            }

            HStack(spacing: 0) {
                notchUnifiedGlassSegmentButton(
                    systemName: "magnifyingglass",
                    tint: Color.accentColor,
                    isHighlighted: notchModel.showSearchField,
                    tooltip: "\(store.t(.notchSearchPlaceholder)) (/)"
                ) {
                    withAnimation(motionAnim) {
                        notchModel.showSearchField.toggle()
                        if notchModel.showSearchField { notchModel.searchFocusTick += 1 }
                    }
                }
                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                notchUnifiedGlassSegmentButton(
                    systemName: shelfMode.systemImage,
                    tint: Color.accentColor,
                    isHighlighted: true,
                    tooltip: store.t(.notchCycleModeTooltip)
                ) {
                    cycleShelfModeLive()
                }
                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                notchUnifiedGlassSegmentButton(
                    systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                    tint: Color(nsColor: .systemOrange),
                    isHighlighted: notchModel.isPinnedOpen,
                    tooltip: "\(store.t(.notchKeepOpenTooltip)) (L)"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) {
                        notchModel.isPinnedOpen.toggle()
                    }
                }
                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                notchUnifiedGlassSegmentButton(
                    systemName: "chevron.up",
                    tooltip: "Esc"
                ) {
                    onCollapseRequest()
                }
            }
            .padding(.horizontal, 2)
            .background(Color.white.opacity(0.075), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
        }
    }

    // MARK: - Live In-Notch Quick Style & Card Ribbon Drawer

    private var inlineStyleRibbonDrawer: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(NotchVisualStyle.allCases) { styleItem in
                        let active = store.settings.notchVisualStyle == styleItem
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.easeInOut(duration: 0.22)) {
                                store.settings.notchVisualStyle = styleItem
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: styleItem.systemImage)
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(store.t(styleItem.l10nKey))
                                    .font(.system(size: 9.5, weight: active ? .bold : .medium))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(active ? .white : .white.opacity(0.68))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill(active ? ambientAccent.opacity(0.36) : Color.white.opacity(0.08))
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    active ? ambientAccent.opacity(0.85) : Color.white.opacity(0.10),
                                    lineWidth: active ? 1.0 : 0.6
                                )
                            )
                        }
                        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
                    }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 18)

            // Quick Card Style switcher
            HStack(spacing: 3) {
                ForEach(NotchCardStyle.allCases) { cardStyle in
                    let active = store.settings.notchCardStyle == cardStyle
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            store.settings.notchCardStyle = cardStyle
                        }
                    } label: {
                        Image(systemName: cardStyle.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(active ? .white : .white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(
                                Circle().fill(active ? ambientAccent.opacity(0.36) : Color.white.opacity(0.07))
                            )
                            .overlay(
                                Circle().strokeBorder(active ? ambientAccent.opacity(0.75) : Color.clear, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.92))
                    .help(store.t(cardStyle.l10nKey))
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
    }

    // MARK: - In-Notch Quick Inspector Strip (Space Toggles Right Inside Notch!)

    private func inlineQuickInspectorDrawer(for item: ClipItem) -> some View {
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")

        return HStack(spacing: 12) {
            // Left: Rich Live Content Preview
            Group {
                switch item.type {
                case .image, .screenshot:
                    if let fullImg = item.imageFilename.flatMap({ store.storage.loadImage(filename: $0) })
                        ?? store.storage.loadThumbnail(item: item) {
                        HStack(spacing: 10) {
                            Image(nsImage: fullImg)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 180, maxHeight: 98)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                                )
                            if let ocr = item.ocrText, !ocr.isEmpty {
                                ScrollView {
                                    Text(ocr)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.white.opacity(0.86))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.displayTitle)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.92))
                                    if let res = item.resolutionText {
                                        Text(res)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.60))
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }

                case .color:
                    let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "#6366F1")
                        ?? ParsedColor(red: 0.39, green: 0.40, blue: 0.95, alpha: 1)
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(parsed.swiftUIColor)
                            .frame(width: 72, height: 72)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(.white.opacity(0.28), lineWidth: 1)
                            )
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                inspectorCopyChip(label: parsed.hexString) {
                                    copyInspectorText(parsed.hexString)
                                }
                                inspectorCopyChip(label: parsed.rgbString) {
                                    copyInspectorText(parsed.rgbString)
                                }
                                inspectorCopyChip(label: parsed.hslString) {
                                    copyInspectorText(parsed.hslString)
                                }
                            }
                            HStack(spacing: 6) {
                                inspectorCopyChip(label: parsed.swiftUIString) {
                                    copyInspectorText(parsed.swiftUIString)
                                }
                                inspectorCopyChip(label: parsed.oklchString) {
                                    copyInspectorText(parsed.oklchString)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }

                case .file:
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array((item.filePaths ?? []).prefix(4)), id: \.self) { path in
                            HStack(spacing: 6) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16, height: 16)
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .lineLimit(1)
                                Text(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.46))
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                default:
                    ScrollView {
                        if isSecret {
                            HStack(spacing: 8) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                                Text("••••••••••••")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 12)
                        } else if item.type == .code {
                            Text(SyntaxHighlighter.highlight(item.textContent ?? "", maxLines: 14))
                                .font(.system(size: 10.5, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        } else {
                            Text(item.textContent ?? item.displayTitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.90))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 96)

            // Right: Compact Inspector Action Column
            VStack(spacing: 5) {
                Button {
                    notchModel.triggerPastedFeedback(for: item.id)
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(item)
                } label: {
                    Label(store.t(.paste), systemImage: "doc.on.clipboard")
                        .font(.system(size: 9.5, weight: .semibold))
                        .frame(width: 84, height: 24)
                        .foregroundStyle(.white)
                        .background(ambientAccent.opacity(0.45), in: Capsule())
                        .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.78), lineWidth: 0.7))
                }
                .buttonStyle(NotchTactileButtonStyle())

                Button {
                    store.selectedClipID = item.id
                    store.previewClipID = item.id
                    onOpenTimeline()
                } label: {
                    Label(store.t(.notchOpenInTimelineAction), systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 9.5, weight: .medium))
                        .frame(width: 84, height: 24)
                        .foregroundStyle(.white.opacity(0.88))
                        .background(Color.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(NotchTactileButtonStyle())

                Button {
                    withAnimation(motionAnim) {
                        notchModel.showInlineInspector = false
                    }
                } label: {
                    Text(store.t(.close))
                        .font(.system(size: 9.5, weight: .medium))
                        .frame(width: 84, height: 22)
                        .foregroundStyle(.white.opacity(0.62))
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
                .buttonStyle(NotchTactileButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(height: 114)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(ambientAccent.opacity(0.32), lineWidth: 0.8)
        )
    }

    private func inspectorCopyChip(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Color.white.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
        }
        .buttonStyle(NotchTactileButtonStyle())
    }

    private func copyInspectorText(_ text: String) {
        PasteService.copyRawString(text)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        notchModel.triggerStyleSwitchBanner("\(store.t(.copied)): \(text)")
    }

    private var inlineQueueStrip: some View {
        let upNext = store.pasteQueueIDs.first.flatMap { id in
            store.clips.first(where: { $0.id == id })
        }
        return HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle()
                    .fill(store.isQueueRecording ? Color.red : (Color(hex: "#34D399") ?? .green))
                    .frame(width: 6, height: 6)
                Text(store.t(.notchQueueBarTitle))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                Text("\(store.pasteQueueIDs.count)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1)
                    .background((Color(hex: "#10B981") ?? .green).opacity(0.22), in: Capsule())
                    .contentTransition(.numericText())
            }

            if let upNext {
                Text("·")
                    .foregroundStyle(.white.opacity(0.30))
                Text("#1 \(upNext.displayTitle)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteNextFromQueue()
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8, weight: .bold))
                    Text(store.t(.notchQueuePasteNext))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((Color(hex: "#10B981") ?? .green).opacity(0.36), in: Capsule())
                .overlay(Capsule().strokeBorder((Color(hex: "#34D399") ?? .green).opacity(0.55), lineWidth: 0.7))
            }
            .buttonStyle(NotchTactileButtonStyle())

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                    store.clearPasteQueue()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 19, height: 19)
                    .background(Color.white.opacity(0.10), in: Circle())
            }
            .buttonStyle(NotchTactileButtonStyle())
            .help(store.t(.clearQueue))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background((Color(hex: "#10B981") ?? .green).opacity(0.10), in: Capsule())
        .overlay(Capsule().strokeBorder((Color(hex: "#34D399") ?? .green).opacity(0.28), lineWidth: 0.7))
    }

    private func openStashFilePicker() {
        let wasPinned = notchModel.isPinnedOpen
        notchModel.isPinnedOpen = true
        let openPanel = NSOpenPanel()
        openPanel.allowsMultipleSelection = true
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        openPanel.prompt = store.t(.notchDropPanelPrompt)
        openPanel.begin { response in
            Task { @MainActor in
                if response == .OK, !openPanel.urls.isEmpty {
                    store.addFilesClip(openPanel.urls, sourceAppName: "Notch Stash")
                    notchModel.triggerDropSuccess()
                }
                notchModel.isPinnedOpen = wasPinned
            }
        }
    }

    // MARK: - Split-Wing Hardware-Notch-Safe Header Bar

    private var expandedHeaderBar: some View {
        HStack(spacing: 8) {
            // Left Wing: Brand emblem + Liquid Segmented Tabs
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.11))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }

                if !notchModel.hasHardwareNotch && shellWidth >= 740 {
                    Text(store.t(.notchShelfTitle))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                // Liquid sliding segmented tabs (matchedGeometryEffect + directional slide)
                HStack(spacing: 2) {
                    ForEach(NotchTab.allCases) { tab in
                        let active = notchModel.activeTab == tab
                        let count = notchModel.count(for: tab, in: store)
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            notchModel.tabTransitionDirection = tab.orderIndex >= notchModel.activeTab.orderIndex ? 1 : -1
                            withAnimation(motionAnim) {
                                notchModel.activeTab = tab
                            }
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: tab.systemImage)
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(store.t(tab.l10nKey))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                                        .foregroundStyle(active ? .white.opacity(0.84) : .white.opacity(0.38))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 4)
                            .foregroundStyle(active ? .white : .white.opacity(0.56))
                            .background {
                                if active {
                                    Capsule()
                                        .fill(palette.activeTabFill)
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                                        )
                                        .matchedGeometryEffect(id: "activeNotchTab", in: tabNamespace)
                                }
                            }
                        }
                        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
                    }
                }
                .padding(2.5)
                .background(palette.tabContainerFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6))

                if store.isPaused {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.togglePause()
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 7.5, weight: .bold))
                            Text(store.t(.notchPausedIndicator))
                                .font(.system(size: 9.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background((Color(hex: "#F59E0B") ?? .orange).opacity(0.18), in: Capsule())
                        .overlay(Capsule().strokeBorder((Color(hex: "#FBBF24") ?? .orange).opacity(0.45), lineWidth: 0.7))
                    }
                    .buttonStyle(NotchTactileButtonStyle())
                    .help(store.t(.resumeCaptureTooltip))
                }
            }

            // Center Safe Zone (leaves clear space around MacBook camera notch without crowding right wing)
            Spacer(minLength: 10)

            // Right Wing: Grouped frosted glass utility capsule + mode/style capsule + Timeline
            HStack(spacing: 6) {
                if !notchModel.hasHardwareNotch,
                   !shelfItems.isEmpty,
                   shellWidth >= 720,
                   let selID = notchModel.selectedItemID,
                   let idx = shelfItems.firstIndex(where: { $0.id == selID }) {
                    Text("\(idx + 1)/\(shelfItems.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white.opacity(0.58))
                        .padding(.horizontal, 6.5)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.075), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                }

                // Group 1: Quick Capture & Search Tools
                HStack(spacing: 0) {
                    notchUnifiedGlassSegmentButton(
                        systemName: "magnifyingglass",
                        tint: ambientAccent,
                        isHighlighted: notchModel.showSearchField,
                        tooltip: "\(store.t(.notchSearchPlaceholder)) (⌘F /)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            notchModel.showSearchField.toggle()
                            if notchModel.showSearchField {
                                notchModel.searchFocusTick += 1
                            } else {
                                notchModel.searchQuery = ""
                                notchModel.quickTypeFilter = nil
                                isSearchFocused = false
                            }
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: store.isQueueRecording ? "record.circle.fill" : "list.number",
                        tint: store.isQueueRecording ? .red : (Color(hex: "#34D399") ?? .green),
                        isHighlighted: store.isQueueRecording || !store.pasteQueueIDs.isEmpty,
                        tooltip: store.t(.queueRecordTooltip)
                    ) {
                        store.toggleQueueRecording()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "eyedropper",
                        tint: ambientAccent,
                        tooltip: store.t(.eyedropperTooltip)
                    ) {
                        store.pickColorFromScreen()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "camera.viewfinder",
                        tint: ambientAccent,
                        tooltip: store.t(.takeScreenshotTooltip)
                    ) {
                        store.captureInteractiveScreenshot()
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))

                // Group 2: Layout Mode, Material Style & Pin Lock
                HStack(spacing: 0) {
                    notchUnifiedGlassSegmentButton(
                        systemName: shelfMode.systemImage,
                        tint: ambientAccent,
                        isHighlighted: true,
                        tooltip: store.t(.notchCycleModeTooltip)
                    ) {
                        cycleShelfModeLive()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: notchModel.showStyleDrawer ? "paintpalette.fill" : visualStyle.systemImage,
                        tint: ambientAccent,
                        isHighlighted: notchModel.showStyleDrawer || visualStyle != .obsidian,
                        tooltip: store.t(.notchStyleDrawerTooltip)
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            notchModel.showStyleDrawer.toggle()
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                        tint: Color(hex: "#FBBF24") ?? .orange,
                        isHighlighted: notchModel.isPinnedOpen,
                        tooltip: "\(store.t(.notchKeepOpenTooltip)) (L)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                            notchModel.isPinnedOpen.toggle()
                        }
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))

                NotchTimelineActionButton(title: store.t(.notchTimelineButton), accent: ambientAccent) {
                    onOpenTimeline()
                }

                if !notchModel.hasHardwareNotch {
                    NotchToolbarIconButton(
                        systemName: "chevron.up",
                        isActive: false,
                        activeTint: .white,
                        tooltip: "Esc",
                        isCircular: true
                    ) {
                        onCollapseRequest()
                    }
                }
            }
        }
        .frame(minHeight: 28)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(motionAnim) {
                notchModel.isPinnedOpen.toggle()
            }
        }
    }

    // MARK: - Slide-Down Search & Quick Filter Drawer

    private var slideDownSearchDrawer: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(ambientAccent)

                TextField(store.t(.notchSearchPlaceholder), text: $notchModel.searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)

                if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                    Text("\(shelfItems.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(ambientAccent)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(ambientAccent.opacity(0.18), in: Capsule())
                        .contentTransition(.numericText())
                }

                if !notchModel.searchQuery.isEmpty {
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            notchModel.searchQuery = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minWidth: 148, maxWidth: .infinity)
            .background(Color.white.opacity(0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.35), lineWidth: 0.8))

            // Quick type filter pills (always crisp single-line capsules, never wrap vertically!)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    quickFilterChip(title: store.t(.notchSearchAllTypes), icon: nil, type: nil)
                    quickFilterChip(title: store.t(.typeImage), icon: "photo.fill", type: .image)
                    quickFilterChip(title: store.t(.typeLink), icon: "link", type: .link)
                    quickFilterChip(title: store.t(.typeCode), icon: "chevron.left.forwardslash.chevron.right", type: .code)
                    quickFilterChip(title: store.t(.typeColor), icon: "paintpalette.fill", type: .color)
                    quickFilterChip(title: store.t(.typeFile), icon: "doc.fill", type: .file)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
    }

    private func quickFilterChip(title: String, icon: String?, type: ClipType?) -> some View {
        let selected = notchModel.quickTypeFilter == type
        return Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                notchModel.quickTypeFilter = selected ? nil : type
            }
        } label: {
            HStack(spacing: 3.5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 8.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(selected ? .white : .white.opacity(0.60))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.18) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(selected ? Color.white.opacity(0.28) : Color.white.opacity(0.08), lineWidth: 0.7)
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
    }

    // MARK: - Shelf Carousel & Empty State

    private var emptyShelfPlaceholder: some View {
        let isFiltered = !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil
        return VStack(spacing: 6) {
            Image(systemName: isFiltered ? "magnifyingglass" : notchModel.activeTab.systemImage)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.white.opacity(0.45))
            Text(store.tf(.notchEmptyTitle, store.t(notchModel.activeTab.l10nKey)))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.76))
            Text(store.t(.notchEmptySubtitle))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.42))
            if isFiltered {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) {
                        notchModel.searchQuery = ""
                        notchModel.quickTypeFilter = nil
                    }
                } label: {
                    Text(store.t(.notchResetFilters))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7))
                }
                .buttonStyle(NotchTactileButtonStyle())
                .padding(.top, 2)
            } else if notchModel.activeTab == .visuals {
                HStack(spacing: 6) {
                    emptyQuickActionPill(icon: "camera.viewfinder", title: store.t(.notchEmptyTakeScreenshot)) {
                        store.captureInteractiveScreenshot()
                    }
                    emptyQuickActionPill(icon: "eyedropper", title: store.t(.notchEmptyPickColor)) {
                        store.pickColorFromScreen()
                    }
                }
                .padding(.top, 2)
            } else if notchModel.activeTab == .pinned, let latest = store.clips.first {
                emptyQuickActionPill(icon: "pin.fill", title: store.t(.notchEmptyPinLatest)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) {
                        store.togglePin(latest)
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8)
        )
    }

    private func emptyQuickActionPill(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(ambientAccent.opacity(0.28), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.55), lineWidth: 0.7))
        }
        .buttonStyle(NotchTactileButtonStyle())
    }

    private var shelfCarousel: some View {
        let items = shelfItems
        let selectedIndex = items.firstIndex(where: { $0.id == notchModel.selectedItemID }) ?? 0
        let canStepLeft = items.count > 4 && selectedIndex > 0
        let canStepRight = items.count > 4 && selectedIndex < items.count - 1
        let fadeLeft: CGFloat = selectedIndex > 0 ? 16 : 0
        let fadeRight: CGFloat = (items.count > 4 && selectedIndex < items.count - 1) ? 26 : 0
        let scrollProgress: CGFloat = items.count > 1 ? CGFloat(selectedIndex) / CGFloat(items.count - 1) : 0

        return VStack(spacing: 2) {
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let shouldStagger = !reduceMotion && store.settings.notchAnimationStyle != .minimal && index < 7
                                NotchClipTile(
                                    item: item,
                                    tileWidth: effectiveTileWidth,
                                    tileHeight: shelfSize.tileHeight,
                                    cardStyle: store.settings.notchCardStyle,
                                    cardBaseFill: palette.cardFill,
                                    accentOverride: store.settings.notchAccentTint.fixedColor,
                                    searchHighlightQuery: notchModel.searchQuery,
                                    isSelected: notchModel.selectedItemID == item.id,
                                    isRecentlyPasted: notchModel.recentlyPastedID == item.id,
                                    isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                    queuePosition: store.queuePosition(for: item.id),
                                    quickSlotNumber: index < 9 ? (index + 1) : nil,
                                    onSelect: {
                                        withAnimation(motionAnim) {
                                            notchModel.selectedItemID = item.id
                                        }
                                    },
                                    onTap: {
                                        let flags = NSEvent.modifierFlags
                                        if flags.contains(.option) {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) {
                                                store.toggleInPasteQueue(item)
                                            }
                                            return
                                        }
                                        if flags.contains(.command) {
                                            notchModel.selectedItemID = item.id
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.copyClipWithoutClosing(item)
                                            return
                                        }
                                        let asPlain = flags.contains(.shift)
                                        notchModel.selectedItemID = item.id
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.pasteClip(item, asPlainText: asPlain)
                                    },
                                    onPastePlain: {
                                        notchModel.selectedItemID = item.id
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.pasteClip(item, asPlainText: true)
                                    },
                                    onPreview: {
                                        notchModel.selectedItemID = item.id
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            notchModel.showInlineInspector.toggle()
                                        }
                                    },
                                    onTogglePin: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            store.togglePin(item)
                                        }
                                        notchModel.triggerPinSparkle(for: item.id)
                                    },
                                    onToggleQueue: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            store.toggleInPasteQueue(item)
                                        }
                                    }
                                )
                                .opacity(shouldStagger ? (cardsRevealed ? 1.0 : 0.0) : 1.0)
                                .offset(y: shouldStagger ? (cardsRevealed ? 0 : 8) : 0)
                                .scaleEffect(shouldStagger ? (cardsRevealed ? 1.0 : 0.94) : 1.0)
                                .animation(
                                    shouldStagger
                                        ? motionAnim.delay(Double(index) * 0.018)
                                        : .none,
                                    value: cardsRevealed
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .offset(x: notchModel.carouselEdgeBounceX)
                    }
                    .mask(
                        HStack(spacing: 0) {
                            if fadeLeft > 0 {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: fadeLeft)
                            }
                            Color.black
                            if fadeRight > 0 {
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: fadeRight)
                            }
                        }
                    )
                    .id(notchModel.activeTab)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .offset(x: CGFloat(notchModel.tabTransitionDirection) * 18)),
                            removal: .opacity.combined(with: .offset(x: CGFloat(-notchModel.tabTransitionDirection) * 14))
                        )
                    )
                    .onChange(of: notchModel.selectionScrollTick) { _, _ in
                        if let newID = notchModel.selectedItemID {
                            withAnimation(motionAnim) {
                                proxy.scrollTo(newID, anchor: .center)
                            }
                        }
                    }
                }

                // Floating left/right navigation chevrons on carousel hover
                if isHoveringCarousel {
                    HStack {
                        if canStepLeft {
                            carouselNavButton(systemName: "chevron.left") {
                                stepSelection(by: -1)
                            }
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                        Spacer()
                        if canStepRight {
                            carouselNavButton(systemName: "chevron.right") {
                                stepSelection(by: 1)
                            }
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }

            // Sleek 2pt scroll-position micro-indicator rail when there are more cards than fit
            if items.count > 4 {
                GeometryReader { geo in
                    let trackW = max(60, min(140, geo.size.width * 0.26))
                    let thumbW = max(18, trackW / CGFloat(max(2, items.count - 2)))
                    let travel = max(0, trackW - thumbW)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: trackW, height: 2)
                        Capsule()
                            .fill(ambientAccent.opacity(0.80))
                            .frame(width: thumbW, height: 2)
                            .offset(x: travel * scrollProgress)
                            .animation(.spring(response: 0.24, dampingFraction: 0.82), value: scrollProgress)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(height: 3)
            }
        }
        .animation(.easeOut(duration: 0.18), value: isHoveringCarousel)
        .onHover { isHoveringCarousel = $0 }
    }

    private func stepSelection(by delta: Int) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            notchModel.moveSelection(by: delta, in: store)
        }
    }

    private func carouselNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 24, height: 24)
                .background(.black.opacity(0.76), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Subtle Footer Bar

    private var expandedFooterBar: some View {
        VStack(spacing: 6) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.clear, palette.dividerTint, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 0.7)

            HStack(spacing: 8) {
                if let item = selectedItem {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(accentColor(for: item))
                            .frame(width: 6, height: 6)

                        Text(item.type.localizedName(in: store.settings.language))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.86))

                        if let appName = item.sourceAppName, !appName.isEmpty {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(appName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }

                        Text("·")
                            .foregroundStyle(.white.opacity(0.30))

                        Text(item.localizedRelativeTimestamp(in: store.settings.language))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.50))

                        if let res = item.resolutionText {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(res)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.50))
                        } else if let chars = item.characterCount, chars > 0 {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(store.tf(.charsCountFormat, chars))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.50))
                        }
                    }
                    .id(item.id)
                    .transition(.opacity)
                } else {
                    Text(store.t(.notchDropHint))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }

                Spacer(minLength: 8)

                if notchModel.isPinnedOpen {
                    HStack(spacing: 3.5) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text(store.t(.notchKeepOpenActive))
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background((Color(hex: "#F59E0B") ?? .orange).opacity(0.18), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                } else if let item = selectedItem, shellWidth >= 740 {
                    contextSmartActionPill(for: item)
                        .transition(.opacity)
                }

                HStack(spacing: 7) {
                    shortcutHintBadge(key: "←→", label: store.t(.notchFooterSwitch)) {
                        stepSelection(by: 1)
                    }
                    shortcutHintBadge(key: "⏎", label: store.t(.notchFooterPaste)) {
                        if let item = selectedItem {
                            notchModel.triggerPastedFeedback(for: item.id)
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.pasteClip(item)
                        }
                    }
                    if shellWidth >= 700 {
                        shortcutHintBadge(key: store.settings.shortcuts.quickPreview.compactKeys, label: store.t(.quickPreview)) {
                            if let item = selectedItem {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                onCollapseRequest()
                                store.selectedClipID = item.id
                                store.previewClipID = item.id
                            }
                        }
                    }
                    shortcutHintBadge(key: "Tab", label: store.t(.notchFooterTab)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        notchModel.tabTransitionDirection = 1
                        withAnimation(motionAnim) {
                            notchModel.activeTab = notchModel.activeTab.next
                        }
                    }
                }
            }
            .animation(.easeOut(duration: 0.16), value: selectedItem?.id)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: notchModel.isPinnedOpen)
        }
    }

    @ViewBuilder
    private func contextSmartActionPill(for item: ClipItem) -> some View {
        switch item.type {
        case .link:
            if let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw) {
                footerSmartButton(icon: "safari.fill", title: store.t(.notchSmartOpenURL)) {
                    NSWorkspace.shared.open(url)
                }
            }
        case .image, .screenshot:
            if let ocr = item.ocrText, !ocr.isEmpty {
                footerSmartButton(icon: "doc.text.viewfinder", title: store.t(.notchSmartCopyOCR)) {
                    copyInspectorText(ocr)
                }
            }
        case .color:
            if let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                footerSmartButton(icon: "eyedropper", title: store.t(.notchSmartCopyRGB)) {
                    copyInspectorText(parsed.rgbString)
                }
            }
        case .file:
            if let path = item.filePaths?.first {
                footerSmartButton(icon: "folder.fill", title: store.t(.notchSmartRevealFinder)) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        case .code:
            if let raw = item.textContent,
               let pretty = TextTransformer.transform(raw, kind: .prettyJSON) {
                footerSmartButton(icon: "curlybraces", title: store.t(.notchSmartPrettyJSON)) {
                    copyInspectorText(pretty)
                }
            }
        case .text:
            footerSmartButton(icon: "doc.plaintext", title: store.t(.notchSmartPlainPaste)) {
                notchModel.triggerPastedFeedback(for: item.id)
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(item, asPlainText: true)
            }
        case .svg:
            EmptyView()
        }
    }

    private func footerSmartButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 8.2, weight: .bold))
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white.opacity(0.90))
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(ambientAccent.opacity(0.24), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.50), lineWidth: 0.7))
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.94))
    }

    private func shortcutHintBadge(key: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(key)
                    .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.76))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.46))
                    .lineLimit(1)
            }
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
    }

    // MARK: - Multi-Format Drop Handling (Stash, Queue, or Instant Vision OCR)

    private func applyPostDropAction(_ action: NotchDropAction) {
        guard let added = store.clips.first else { return }
        switch action {
        case .stash:
            break
        case .queue:
            if store.queuePosition(for: added.id) == nil {
                store.toggleInPasteQueue(added)
            }
        case .ocr:
            if let filename = added.imageFilename {
                let imageURL = store.storage.imageURL(for: filename)
                Task {
                    if let recognized = await OCRService.recognizeText(in: imageURL), !recognized.isEmpty {
                        store.updateOCRText(recognized, for: added.id)
                        copyInspectorText(recognized)
                    }
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider], action: NotchDropAction = .stash) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !fileProviders.isEmpty {
            let group = DispatchGroup()
            let lock = NSLock()
            var collectedURLs: [URL] = []

            for provider in fileProviders {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    let resolved: URL?
                    if let data = item as? Data {
                        resolved = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolved = url
                    } else {
                        resolved = nil
                    }
                    if let resolved {
                        lock.lock()
                        collectedURLs.append(resolved)
                        lock.unlock()
                    }
                }
            }

            group.notify(queue: .main) {
                guard !collectedURLs.isEmpty else { return }
                store.addFilesClip(collectedURLs, sourceAppName: "Notch Drop")
                applyPostDropAction(action)
                notchModel.triggerDropSuccess()
            }
            return true
        }

        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handled = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data, let image = NSImage(data: data) else { return }
                    let hash = ContentClassifier.sha256Hex(data)
                    Task { @MainActor in
                        store.addImageClip(image, dataHash: hash, isScreenshot: false, sourceAppName: "Notch Drop")
                        applyPostDropAction(action)
                        notchModel.triggerDropSuccess()
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    } else {
                        resolvedURL = nil
                    }
                    if let urlString = resolvedURL?.absoluteString, !urlString.isEmpty {
                        Task { @MainActor in
                            store.addTextClip(urlString, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { item, _ in
                    if let text = item as? String {
                        Task { @MainActor in
                            store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            }
        }
        return handled
    }
}

// MARK: - Single/Double Tap Disambiguation Modifier (Zero Delay When Double-Click Disabled)

private struct NotchCollapsedTapModifier: ViewModifier {
    let doubleClickEnabled: Bool
    let onSingleTap: () -> Void
    let onDoubleTap: () -> Void

    func body(content: Content) -> some View {
        if doubleClickEnabled {
            content
                .onTapGesture(count: 2) { onDoubleTap() }
                .onTapGesture { onSingleTap() }
        } else {
            content
                .onTapGesture { onSingleTap() }
        }
    }
}

// MARK: - Animated Drop Zone Tile (with Marching-Ants Dash)

private struct NotchDropZoneTile: View {
    @EnvironmentObject private var store: ClipboardStore
    let width: CGFloat
    let height: CGFloat
    let isTargeted: Bool
    let dropSucceeded: Bool
    let onClickToPickFiles: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var dashPhase: CGFloat = 0

    private var greenAccent: Color { Color(nsColor: .systemGreen) }

    private var circleFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.22) }
        if isTargeted { return Color.white.opacity(0.22) }
        return Color.white.opacity(0.08)
    }

    private var iconForegroundColor: Color {
        if dropSucceeded { return greenAccent }
        if isTargeted { return .white }
        return .white.opacity(0.78)
    }

    private var cardFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.14) }
        if isTargeted { return Color.white.opacity(0.13) }
        return Color.white.opacity(isHovered ? 0.085 : 0.045)
    }

    private var borderStrokeColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.75) }
        if isTargeted { return Color.white.opacity(0.60) }
        return Color.white.opacity(isHovered ? 0.30 : 0.18)
    }

    private var statusIconName: String {
        if dropSucceeded { return "checkmark.circle.fill" }
        if isTargeted { return "arrow.down.circle.fill" }
        return "tray.and.arrow.down"
    }

    private var statusTitleKey: L10nKey {
        if dropSucceeded { return .notchDroppedSaved }
        if isTargeted { return .notchReleaseToSave }
        return .notchDropAssets
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(circleFillColor)
                    .frame(width: 36, height: 36)

                Image(systemName: statusIconName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(iconForegroundColor)
            }

            VStack(spacing: 2) {
                Text(store.t(statusTitleKey))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(dropSucceeded ? greenAccent : .white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if !isTargeted && !dropSucceeded {
                    Text(store.t(.notchClickToStashHint))
                        .font(.system(size: 8.5))
                        .foregroundStyle(.white.opacity(isHovered ? 0.64 : 0.40))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cardFillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    style: StrokeStyle(
                        lineWidth: isTargeted || dropSucceeded ? 1.4 : 1.0,
                        dash: dropSucceeded ? [] : [4, 3.5],
                        dashPhase: isTargeted ? dashPhase : 0
                    )
                )
                .foregroundStyle(borderStrokeColor)
        )
        .animation(.easeOut(duration: 0.15), value: isTargeted)
        .animation(.easeOut(duration: 0.15), value: dropSucceeded)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onClickToPickFiles()
        }
        .onChange(of: isTargeted) { _, targeted in
            if targeted && !reduceMotion {
                dashPhase = 0
                withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                    dashPhase = -18
                }
            } else {
                withAnimation(.none) {
                    dashPhase = 0
                }
            }
        }
        .onHover { isHovered = $0 }
    }
}

// MARK: - Interactive Toolbar Buttons

private struct NotchToolbarIconButton: View {
    let systemName: String
    let isActive: Bool
    let activeTint: Color
    let tooltip: String
    var isCircular: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isActive ? activeTint : .white.opacity(isHovered ? 0.98 : 0.80))
                .frame(width: 24, height: 24)
                .background {
                    if isCircular {
                        Circle()
                            .fill(isActive ? activeTint.opacity(0.22) : Color.white.opacity(isHovered ? 0.22 : 0.11))
                    } else {
                        Capsule()
                            .fill(isActive ? activeTint.opacity(0.22) : Color.white.opacity(isHovered ? 0.22 : 0.11))
                    }
                }
                .overlay {
                    if isCircular {
                        Circle()
                            .strokeBorder(isActive ? activeTint.opacity(0.42) : Color.white.opacity(isHovered ? 0.20 : 0.08), lineWidth: 0.7)
                    } else {
                        Capsule()
                            .strokeBorder(isActive ? activeTint.opacity(0.42) : Color.white.opacity(isHovered ? 0.20 : 0.08), lineWidth: 0.7)
                    }
                }
                .animation(.easeOut(duration: 0.12), value: isHovered)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .onHover { isHovered = $0 }
    }
}

private struct NotchTimelineActionButton: View {
    let title: String
    let accent: Color
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 9.5, weight: .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white.opacity(isHovered ? 1.0 : 0.90))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule()
                    .fill(Color.white.opacity(isHovered ? 0.20 : 0.12))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.12), lineWidth: 0.75)
            )
            .fixedSize(horizontal: true, vertical: false)
            .animation(.easeOut(duration: 0.12), value: isHovered)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
        .onHover { isHovered = $0 }
    }
}

private struct NotchTileMiniActionButton: View {
    let icon: String
    let tint: Color
    let tooltip: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint.opacity(isHovered ? 1.0 : 0.84))
                .frame(width: 19, height: 19)
                .background(
                    Circle()
                        .fill(isHovered ? Color.white.opacity(0.18) : Color.clear)
                )
                .animation(.easeOut(duration: 0.11), value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Redesigned Interactive Notch Clip Tile

private struct NotchClipTile: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let cardStyle: NotchCardStyle
    let cardBaseFill: Color
    let accentOverride: Color?
    let searchHighlightQuery: String
    let isSelected: Bool
    let isRecentlyPasted: Bool
    let isPinSparkling: Bool
    let queuePosition: Int?
    let quickSlotNumber: Int?
    let onSelect: () -> Void
    let onTap: () -> Void
    let onPastePlain: () -> Void
    let onPreview: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void

    @State private var isHovered = false
    @State private var rippleExpand = false

    private var previewHeight: CGFloat {
        max(66, tileHeight - (cardStyle == .compactList ? 28 : 32))
    }

    private var footerHeight: CGFloat {
        cardStyle == .compactList ? 28 : 32
    }

    private var supportsPlainTextPaste: Bool {
        if item.type == .text || item.type == .code || item.type == .link { return true }
        if (item.type == .image || item.type == .screenshot), let ocr = item.ocrText, !ocr.isEmpty { return true }
        return false
    }

    private var tileAccent: Color {
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return accentOverride ?? item.type.accentColor
    }

    private var isSensitiveSecret: Bool {
        guard store.settings.maskSensitiveTokens,
              item.type == .text || item.type == .code,
              let raw = item.textContent else {
            return false
        }
        return SensitiveContentDetector.isLikelySecret(raw)
    }

    private var borderStrokeColor: Color {
        if isRecentlyPasted { return Color(nsColor: .systemGreen) }
        if isPinSparkling { return Color(nsColor: .systemOrange) }
        if isSelected { return Color.white.opacity(0.55) }
        if cardStyle == .glassMinimal {
            return Color.white.opacity(isHovered ? 0.24 : 0.08)
        }
        return Color.white.opacity(isHovered ? 0.28 : 0.11)
    }

    private var tileShadowColor: Color {
        if isSelected { return Color.black.opacity(0.32) }
        if isHovered { return Color.black.opacity(0.22) }
        return .clear
    }

    private var tileScale: CGFloat {
        if isRecentlyPasted { return 0.97 }
        return 1.0
    }

    private var tileBackgroundFill: Color {
        if cardStyle == .glassMinimal {
            return Color.white.opacity(isSelected ? 0.10 : (isHovered ? 0.08 : 0.04))
        }
        return cardBaseFill
    }

    private var footerGradient: LinearGradient {
        if isSelected {
            return LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.12)], startPoint: .leading, endPoint: .trailing)
        }
        if cardStyle == .glassMinimal {
            return LinearGradient(colors: [Color.white.opacity(0.04), Color.white.opacity(0.02)], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                tileCardBody
                if isRecentlyPasted {
                    pastedOverlay
                }
            }
            .frame(width: tileWidth, height: tileHeight)
            .background(tileBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderStrokeColor, lineWidth: (isSelected || isRecentlyPasted || isPinSparkling) ? 1.5 : 0.8)
            )
            .shadow(
                color: tileShadowColor,
                radius: isSelected ? 6 : (isHovered ? 4 : 0),
                y: isSelected ? 2 : 1
            )
        }
        .scaleEffect(tileScale)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.easeOut(duration: 0.14), value: isRecentlyPasted)
        .animation(.easeOut(duration: 0.14), value: isPinSparkling)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.type.localizedName(in: store.settings.language)): \(item.displayTitle)")
        .accessibilityHint(store.t(.notchModifierClickHint))
        .help("\(item.displayTitle)\n\(store.t(.notchModifierClickHint))")
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                onSelect()
            }
        }
        .onTapGesture { onTap() }
        .onDrag {
            dragProvider()
        }
        .contextMenu {
            Button(store.t(.paste)) { onTap() }
            Button(store.t(.pastePlainText)) { store.pasteClip(item, asPlainText: true) }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePosition != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) { store.deleteClip(item) }
        }
    }

    private var tileCardBody: some View {
        let rawText = (item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isShortSingleLineText = item.type == .text && !isSensitiveSecret
            && (item.title == nil || item.title?.isEmpty == true)
            && !rawText.contains("\n") && rawText.count <= 22
        let footerText: String = {
            if isSensitiveSecret { return "••••••••" }
            if isShortSingleLineText {
                if let app = item.sourceAppName, !app.isEmpty {
                    return app
                }
                return item.localizedRelativeTimestamp(in: store.settings.language)
            }
            return item.displayTitle
        }()

        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                tilePreview
                statusBadgesOverlay
                if isHovered && !isRecentlyPasted {
                    hoverQuickActionsOverlay
                }
            }
            .frame(width: tileWidth, height: previewHeight)
            .clipped()

            HStack(spacing: 4.5) {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(tileAccent)
                Text(footerText)
                    .font(.system(size: 10, weight: isShortSingleLineText ? .medium : .semibold))
                    .foregroundStyle(.white.opacity(isShortSingleLineText ? 0.74 : 0.92))
                    .lineLimit(1)
                Spacer(minLength: 2)
                if let slot = quickSlotNumber {
                    Text("⌘\(slot)")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(isSelected ? 0.86 : 0.42))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Color.white.opacity(isSelected ? 0.14 : 0.06),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                }
            }
            .padding(.horizontal, cardStyle == .compactList ? 6.5 : 8)
            .frame(width: tileWidth, height: footerHeight, alignment: .leading)
            .background(footerGradient)
        }
    }

    private var statusBadgesOverlay: some View {
        VStack {
            HStack(spacing: 4) {
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .yellow)
                        .padding(4)
                        .background(.black.opacity(0.60), in: Circle())
                }
                if let pos = queuePosition {
                    Text("#\(pos)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background((Color(hex: "#10B981") ?? .green).opacity(0.92), in: Capsule())
                } else if let ocr = item.ocrText, !ocr.isEmpty, (item.type == .image || item.type == .screenshot) {
                    Text("OCR")
                        .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(.black.opacity(0.60), in: Capsule())
                }
                Spacer()
            }
            Spacer()
        }
        .padding(5)
    }

    private var hoverQuickActionsOverlay: some View {
        VStack {
            HStack {
                Spacer()
                HStack(spacing: 1) {
                    NotchTileMiniActionButton(
                        icon: "eye.fill",
                        tint: .white,
                        tooltip: "\(store.t(.quickPreview)) (Space)",
                        action: onPreview
                    )
                    if supportsPlainTextPaste {
                        NotchTileMiniActionButton(
                            icon: "doc.plaintext",
                            tint: .white,
                            tooltip: "\(store.t(.pastePlainText)) (⇧⏎)",
                            action: onPastePlain
                        )
                    }
                    NotchTileMiniActionButton(
                        icon: item.isPinned ? "pin.slash.fill" : "pin.fill",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white,
                        tooltip: "\(store.t(item.isPinned ? .unpin : .pinToTop)) (P)",
                        action: onTogglePin
                    )
                    NotchTileMiniActionButton(
                        icon: queuePosition != nil ? "checkmark.circle.fill" : "list.number",
                        tint: queuePosition != nil ? Color(nsColor: .systemGreen) : .white,
                        tooltip: "\(store.t(queuePosition != nil ? .removeFromQueue : .addToQueue)) (Q)",
                        action: onToggleQueue
                    )
                }
                .padding(.horizontal, 3.5)
                .padding(.vertical, 2.5)
                .background(.black.opacity(0.80), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                .shadow(color: .black.opacity(0.40), radius: 4, y: 1.5)
            }
            Spacer()
        }
        .padding(5)
        .transition(.opacity)
    }

    private var pastedOverlay: some View {
        ZStack {
            Color.black.opacity(0.58)
            VStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text(store.t(.notchPastedBadge))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private var tilePreview: some View {
        switch item.type {
        case .color:
            let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "#6366F1")
                ?? ParsedColor(red: 0.39, green: 0.4, blue: 0.95, alpha: 1)
            let lighterTone = Color(
                red: min(1, parsed.red + 0.18),
                green: min(1, parsed.green + 0.18),
                blue: min(1, parsed.blue + 0.18)
            )
            let darkerTone = Color(
                red: max(0, parsed.red - 0.18),
                green: max(0, parsed.green - 0.18),
                blue: max(0, parsed.blue - 0.18)
            )
            ZStack {
                parsed.swiftUIColor
                LinearGradient(
                    colors: [.white.opacity(0.22), .clear, .black.opacity(0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(parsed.hexString)
                    .font(.system(size: cardStyle == .compactList ? 10 : 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(parsed.isLight ? .black.opacity(0.84) : .white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        (parsed.isLight ? Color.white.opacity(0.48) : Color.black.opacity(0.30)),
                        in: Capsule()
                    )

                // 3-dot tonal harmony strip in bottom-right corner
                VStack {
                    Spacer()
                    HStack(spacing: 3) {
                        Spacer()
                        Circle().fill(lighterTone).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        Circle().fill(parsed.swiftUIColor).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 0.5))
                        Circle().fill(darkerTone).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                    }
                    .padding(5)
                }
            }

        case .image, .screenshot:
            if let thumb = store.storage.loadThumbnail(item: item) {
                ZStack(alignment: .bottomLeading) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: tileWidth, height: previewHeight)
                        .clipped()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.38)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    if isHovered, let res = item.resolutionText {
                        Text(res)
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(5)
                            .transition(.opacity)
                    }
                }
            } else {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 20))
                    .foregroundStyle(.white.opacity(0.55))
            }

        case .svg:
            if let svg = item.textContent {
                ZStack {
                    Color.white.opacity(0.08)
                    CheckerboardBackground(squareSize: 8)
                    SVGPreviewView(svgMarkup: svg)
                        .padding(8)
                }
            }

        case .file:
            if let paths = item.filePaths, let path = paths.first {
                let ext = URL(fileURLWithPath: path).pathExtension.uppercased()
                let extraCount = max(0, paths.count - 1)
                if let fileThumb = NotchFileThumbnailCache.shared.thumbnail(for: path) {
                    ZStack(alignment: .bottomLeading) {
                        Image(nsImage: fileThumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: tileWidth, height: previewHeight)
                            .clipped()
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.45)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        HStack(spacing: 4) {
                            if !ext.isEmpty {
                                Text(ext)
                                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(.black.opacity(0.62), in: Capsule())
                            }
                            if extraCount > 0 {
                                Text("+\(extraCount)")
                                    .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(tileAccent.opacity(0.85), in: Capsule())
                            }
                        }
                        .padding(5)
                    }
                } else {
                    VStack(spacing: 4) {
                        ZStack {
                            if extraCount > 0 {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.white.opacity(0.10))
                                    .frame(width: 30, height: 34)
                                    .rotationEffect(.degrees(-8))
                                    .offset(x: -5, y: 1)
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.white.opacity(0.14))
                                    .frame(width: 30, height: 34)
                                    .rotationEffect(.degrees(7))
                                    .offset(x: 5, y: 1)
                            }
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 38, height: 38)
                        }
                        HStack(spacing: 4) {
                            if !ext.isEmpty {
                                Text(ext)
                                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.78))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.white.opacity(0.12), in: Capsule())
                            }
                            if extraCount > 0 {
                                Text("×\(paths.count)")
                                    .font(.system(size: 8.2, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(tileAccent.opacity(0.78), in: Capsule())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.03))
                }
            }

        case .link:
            let host = linkHost(from: item.textContent)
            let pathSummary = linkPathSummary(from: item.textContent)
            let badgeColor = deterministicDomainColor(for: host)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(String(host.prefix(1)).uppercased())
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(
                            LinearGradient(
                                colors: [badgeColor, badgeColor.opacity(0.68)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                    Text(host)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                }
                Text(pathSummary)
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(badgeColor.opacity(0.10))

        case .code:
            let codeRaw = item.textContent ?? ""
            let langTag = SyntaxHighlighter.detectLanguage(codeRaw).uppercased()
            let lineCount = max(1, codeRaw.split(separator: "\n", omittingEmptySubsequences: false).count)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 3.5) {
                    Circle().fill(Color(hex: "#FF5F56") ?? .red).frame(width: 5, height: 5)
                    Circle().fill(Color(hex: "#FFBD2E") ?? .yellow).frame(width: 5, height: 5)
                    Circle().fill(Color(hex: "#27C93F") ?? .green).frame(width: 5, height: 5)
                    Spacer()
                    Text("\(langTag) · \(lineCount)L")
                        .font(.system(size: 7.2, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.50))
                }
                if isSensitiveSecret {
                    secretPlaceholder
                } else if searchHighlightQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(SyntaxHighlighter.highlight(codeRaw, maxLines: 5))
                        .font(.system(size: 8.4, design: .monospaced))
                        .lineLimit(4)
                } else {
                    Text(highlightedPreviewText(codeRaw))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(Color(hex: "#C4B5FD") ?? .white.opacity(0.84))
                        .lineLimit(4)
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 0.08, green: 0.08, blue: 0.12))

        case .text:
            if isSensitiveSecret {
                secretPlaceholder
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.03))
            } else {
                let raw = (item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let isShortSingleLine = !raw.contains("\n") && raw.count <= 24
                let isSingleUnbrokenToken = !raw.contains(where: \.isWhitespace)
                Group {
                    if isShortSingleLine {
                        Text(highlightedPreviewText(raw))
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center)
                            .lineLimit(isSingleUnbrokenToken ? 1 : 2)
                            .minimumScaleFactor(isSingleUnbrokenToken ? 0.68 : 0.82)
                            .truncationMode(.middle)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        Text(highlightedPreviewText(raw))
                            .font(.system(size: 10.5, weight: .regular))
                            .lineSpacing(2.4)
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(4)
                            .padding(9)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .background(
                    LinearGradient(
                        colors: [
                            tileAccent.opacity(isSelected ? 0.14 : 0.06),
                            Color.white.opacity(0.03),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
        }
    }

    private func highlightedPreviewText(_ raw: String) -> AttributedString {
        let trimmedSnippet = String(raw.prefix(240))
        var attributed = AttributedString(trimmedSnippet)
        let q = searchHighlightQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return attributed }
        let terms = q.split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty && !$0.hasPrefix("-") && !$0.contains(":") }
        for term in terms {
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: term, options: .caseInsensitive) {
                attributed[range].backgroundColor = (Color(hex: "#FBBF24") ?? .yellow).opacity(0.32)
                attributed[range].foregroundColor = .white
                searchStart = range.upperBound
            }
        }
        return attributed
    }

    private func linkPathSummary(from raw: String?) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed) {
            let path = url.path
            if !path.isEmpty && path != "/" {
                let query = url.query.map { "?\($0)" } ?? ""
                return path + query
            }
        }
        return trimmed
    }

    private var secretPlaceholder: some View {
        VStack(spacing: 4) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
            Text("••••••••")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func linkHost(from raw: String?) -> String {
        guard let raw,
              let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host else {
            return "link"
        }
        return host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
    }

    private func deterministicDomainColor(for host: String) -> Color {
        let palette = ["#3B82F6", "#8B5CF6", "#EC4899", "#10B981", "#F59E0B", "#06B6D4", "#6366F1", "#EF4444"]
        let hash = host.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let hex = palette[abs(hash) % palette.count]
        return Color(hex: hex) ?? .blue
    }

    private func dragProvider() -> NSItemProvider {
        switch item.type {
        case .image, .screenshot:
            if let filename = item.imageFilename {
                let url = store.storage.imageURL(for: filename)
                if let p = NSItemProvider(contentsOf: url) { return p }
            }
            return NSItemProvider(object: item.displayTitle as NSString)
        case .file:
            if let path = item.filePaths?.first,
               let p = NSItemProvider(contentsOf: URL(fileURLWithPath: path)) {
                return p
            }
            return NSItemProvider(object: item.displayTitle as NSString)
        case .link:
            if let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw) {
                return NSItemProvider(object: url as NSURL)
            }
            return NSItemProvider(object: (item.textContent ?? "") as NSString)
        case .svg:
            let markup = item.textContent ?? ""
            let provider = NSItemProvider(object: markup as NSString)
            if let data = markup.data(using: .utf8) {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.svg.identifier, visibility: .all) { completion in
                    completion(data, nil)
                    return nil
                }
            }
            return provider
        case .color:
            return NSItemProvider(object: (item.colorHex ?? item.textContent ?? "") as NSString)
        default:
            return NSItemProvider(object: (item.textContent ?? "") as NSString)
        }
    }
}

// MARK: - Lightweight Local Image File Thumbnail Cache for Notch Shelf

@MainActor
private final class NotchFileThumbnailCache {
    static let shared = NotchFileThumbnailCache()
    private static let supportedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "gif", "tiff", "tif", "bmp"
    ]

    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 64
        return c
    }()
    private var missingPaths: Set<String> = []

    func thumbnail(for path: String) -> NSImage? {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        guard Self.supportedExtensions.contains(ext) else { return nil }
        if let cached = cache.object(forKey: path as NSString) {
            return cached
        }
        guard !missingPaths.contains(path), FileManager.default.fileExists(atPath: path) else {
            missingPaths.insert(path)
            return nil
        }

        let url = URL(fileURLWithPath: path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            missingPaths.insert(path)
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 260
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            missingPaths.insert(path)
            return nil
        }
        let image = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
        cache.setObject(image, forKey: path as NSString)
        return image
    }
}

// MARK: - Split Inspector Left-Column Row (Silent at Rest, Crisp 0.12s Hover Micro-Actions)

private struct SplitInspectorListRow: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let isPasted: Bool
    let isPinSparkling: Bool
    let queuePos: Int?
    let searchQuery: String
    let accent: Color
    let onSelect: () -> Void
    let onPaste: (Bool) -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void
    let onPreview: () -> Void
    let dragProvider: () -> NSItemProvider

    @State private var isHovered: Bool = false

    private var isSecret: Bool {
        store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
    }

    private var supportsPlainText: Bool {
        item.type == .text || item.type == .code || item.type == .link
    }

    private var rowBackground: Color {
        if isSelected { return Color.white.opacity(0.12) }
        if isHovered { return Color.white.opacity(0.06) }
        return Color.clear
    }

    private var rowBorder: Color {
        if isPinSparkling { return Color(nsColor: .systemOrange).opacity(0.85) }
        if isSelected { return Color.white.opacity(0.16) }
        return Color.clear
    }

    var body: some View {
        HStack(spacing: 8) {
            leadingThumbnail

            VStack(alignment: .leading, spacing: 1.5) {
                titleText
                HStack(spacing: 4) {
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text(app)
                            .lineLimit(1)
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                    }
                    Text(item.localizedRelativeTimestamp(in: store.settings.language))
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.56 : 0.40))
            }

            Spacer(minLength: 4)

            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemGreen))
            } else if isHovered {
                // Calm 0.12s Monochrome Hover Micro-Actions
                HStack(spacing: 2) {
                    hoverMicroButton(icon: "arrow.down.doc", help: store.t(.paste)) {
                        onPaste(false)
                    }
                    if supportsPlainText {
                        hoverMicroButton(icon: "text.alignleft", help: store.t(.pastePlainText)) {
                            onPaste(true)
                        }
                    }
                    hoverMicroButton(
                        icon: item.isPinned ? "pin.fill" : "pin",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.80),
                        help: store.t(item.isPinned ? .unpin : .pinToTop)
                    ) {
                        onTogglePin()
                    }
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 4) {
                    if let qPos = queuePos {
                        Text("#\(qPos)")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background(Color(nsColor: .systemGreen).opacity(0.85), in: Capsule())
                    } else if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Color(nsColor: .systemOrange))
                    }
                    if index < 9 {
                        Text("\(index + 1)")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(isSelected ? 0.62 : 0.30))
                            .frame(width: 15, height: 15)
                            .background(Color.white.opacity(isSelected ? 0.10 : 0.045), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5.5)
        .background(rowBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(rowBorder, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                onSelect()
            }
        }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                onToggleQueue()
                return
            }
            if flags.contains(.command) {
                onCopy()
                return
            }
            onPaste(flags.contains(.shift))
        }
        .onDrag { dragProvider() }
        .contextMenu {
            Button(store.t(.paste)) { onPaste(false) }
            Button(store.t(.pastePlainText)) { onPaste(true) }
            Button(store.t(.copy)) { onCopy() }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePos != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) { store.deleteClip(item) }
        }
    }

    @ViewBuilder
    private var leadingThumbnail: some View {
        ZStack {
            if isSecret {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color(nsColor: .systemOrange).opacity(0.18))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .overlay(RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 0.6))
            } else if (item.type == .image || item.type == .screenshot),
                      let thumb = store.storage.loadThumbnail(item: item) {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 24, height: 24)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.12 : 0.07))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.62))
            }
        }
        .frame(width: 24, height: 24)
    }

    @ViewBuilder
    private var titleText: some View {
        if isPasted {
            Text(store.t(.notchPastedBadge))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(1)
        } else if isSecret {
            Text("••••••••••")
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        } else if !searchQuery.isEmpty {
            Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: searchQuery))
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        } else {
            Text(item.displayTitle)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        }
    }

    private func hoverMicroButton(icon: String, tint: Color = .white.opacity(0.84), help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Wing Tabs Horizontal Live Data Chip

private struct WingTabDataChip: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let isPasted: Bool
    let isPinSparkling: Bool
    let queuePos: Int?
    let searchQuery: String
    let onSelect: () -> Void
    let onPaste: (Bool) -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void
    let onPreview: () -> Void
    let dragProvider: () -> NSItemProvider

    @State private var isHovered: Bool = false

    private var isSecret: Bool {
        store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
    }

    private var supportsPlainText: Bool {
        item.type == .text || item.type == .code || item.type == .link
    }

    private var chipBackground: Color {
        if isPasted { return Color(nsColor: .systemGreen).opacity(0.20) }
        if isSelected { return Color.white.opacity(0.14) }
        if isHovered { return Color.white.opacity(0.09) }
        return Color.white.opacity(0.055)
    }

    private var chipBorder: Color {
        if isPasted { return Color(nsColor: .systemGreen).opacity(0.85) }
        if isPinSparkling { return Color(nsColor: .systemOrange).opacity(0.85) }
        if isSelected { return Color.white.opacity(0.42) }
        if isHovered { return Color.white.opacity(0.22) }
        return Color.white.opacity(0.09)
    }

    private var subtitleText: String {
        if let res = item.resolutionText { return res }
        if let app = item.sourceAppName, !app.isEmpty {
            return "\(app) · \(item.localizedRelativeTimestamp(in: store.settings.language))"
        }
        return item.localizedRelativeTimestamp(in: store.settings.language)
    }

    var body: some View {
        HStack(spacing: 7.5) {
            leadingVisual

            VStack(alignment: .leading, spacing: 1.5) {
                titleLine
                Text(subtitleText)
                    .font(.system(size: 8.8, weight: .medium))
                    .foregroundStyle(.white.opacity(isSelected ? 0.56 : 0.40))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemGreen))
            } else if isHovered {
                HStack(spacing: 2) {
                    if supportsPlainText {
                        miniButton(icon: "text.alignleft", help: store.t(.pastePlainText)) {
                            onPaste(true)
                        }
                    }
                    miniButton(
                        icon: item.isPinned ? "pin.fill" : "pin",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.82),
                        help: store.t(item.isPinned ? .unpin : .pinToTop)
                    ) {
                        onTogglePin()
                    }
                }
                .transition(.opacity)
            } else {
                trailingBadge
            }
        }
        .padding(.horizontal, 8)
        .frame(width: 168, height: 42)
        .background(chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(chipBorder, lineWidth: isSelected ? 1.0 : 0.7)
        )
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                onSelect()
            }
        }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                onToggleQueue()
                return
            }
            if flags.contains(.command) {
                onCopy()
                return
            }
            onPaste(flags.contains(.shift))
        }
        .onDrag { dragProvider() }
        .contextMenu {
            Button(store.t(.paste)) { onPaste(false) }
            Button(store.t(.pastePlainText)) { onPaste(true) }
            Button(store.t(.copy)) { onCopy() }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePos != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) { store.deleteClip(item) }
        }
    }

    @ViewBuilder
    private var leadingVisual: some View {
        ZStack {
            if isSecret {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .systemOrange).opacity(0.18))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.38), lineWidth: 0.6))
            } else if (item.type == .image || item.type == .screenshot),
                      let thumb = store.storage.loadThumbnail(item: item) {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.6))
            } else if item.type == .file, let path = item.filePaths?.first {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.13 : 0.08))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.64))
            }
        }
        .frame(width: 28, height: 28)
    }

    @ViewBuilder
    private var titleLine: some View {
        if isPasted {
            Text(store.t(.notchPastedBadge))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(1)
        } else if isSecret {
            Text("••••••••••")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)
        } else if !searchQuery.isEmpty {
            Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: searchQuery))
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.84))
                .lineLimit(1)
        } else {
            Text(item.displayTitle)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.84))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if let qPos = queuePos {
            Text("#\(qPos)")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(Color(nsColor: .systemGreen).opacity(0.85), in: Capsule())
        } else if item.isPinned {
            Image(systemName: "pin.fill")
                .font(.system(size: 8.5))
                .foregroundStyle(Color(nsColor: .systemOrange))
        } else if index < 9 {
            Text("\(index + 1)")
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(isSelected ? 0.68 : 0.34))
                .frame(width: 15, height: 15)
                .background(Color.white.opacity(isSelected ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    private func miniButton(icon: String, tint: Color = .white.opacity(0.84), help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 19, height: 19)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
