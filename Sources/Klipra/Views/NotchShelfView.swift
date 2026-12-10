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
}

// MARK: - Notch Shelf ViewModel

@MainActor
final class NotchShelfModel: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isHoveringPill: Bool = false
    @Published var isPinnedOpen: Bool = false
    @Published var isDropTargeted: Bool = false
    @Published var dropSucceeded: Bool = false
    @Published var hasHardwareNotch: Bool = false
    @Published var isFloatingBelowMenuBar: Bool = false
    @Published var isWhisperEdgeMode: Bool = false
    @Published var notchBaseHeight: CGFloat = 32
    @Published var activeTab: NotchTab = .recent
    @Published var selectedItemID: UUID?
    @Published var searchQuery: String = ""
    @Published var quickTypeFilter: ClipType?
    @Published var showSearchField: Bool = false
    @Published var searchFocusTick: Int = 0
    @Published var capturePulseClip: ClipItem?
    @Published var recentlyPastedID: UUID?

    private var pasteFeedbackTask: DispatchWorkItem?
    private var dropSuccessTask: DispatchWorkItem?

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
        return Array(filtered.prefix(24))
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
}

// MARK: - Animatable Dynamic Island / Hardware Notch Shape

/// Seamless macOS hardware-notch silhouette with concave top ears that flare into the top bezel
/// and continuous bottom corners. Animates smoothly between collapsed pill and expanded shelf.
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
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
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
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )
        return p
    }
}

// MARK: - Main Morphing Notch Shelf View

struct NotchShelfView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject var notchModel: NotchShelfModel
    let onOpenTimeline: () -> Void
    let onExpandRequest: () -> Void
    let onCollapseRequest: () -> Void
    let onHoverChanged: (Bool) -> Void

    @Namespace private var tabNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var pulseBreath: Bool = false
    @State private var isHoveringCarousel: Bool = false

    private var shelfItems: [ClipItem] {
        notchModel.items(from: store)
    }

    private var selectedItem: ClipItem? {
        notchModel.selectedItem(in: store)
    }

    private var shellWidth: CGFloat {
        if notchModel.isExpanded {
            return 788
        }
        if notchModel.capturePulseClip != nil {
            return notchModel.hasHardwareNotch ? 392 : 340
        }
        if notchModel.hasHardwareNotch {
            return notchModel.isHoveringPill ? 324 : 308
        }
        return notchModel.isHoveringPill ? 216 : 196
    }

    private var shellHeight: CGFloat {
        if notchModel.isExpanded {
            let baseExpanded: CGFloat = notchModel.hasHardwareNotch ? 222 : 218
            return notchModel.showSearchField ? baseExpanded + 38 : baseExpanded
        }
        if notchModel.capturePulseClip != nil {
            return max(38, notchModel.notchBaseHeight + 4)
        }
        return notchModel.isHoveringPill ? notchModel.notchBaseHeight + 3 : notchModel.notchBaseHeight
    }

    private var topEarRadius: CGFloat {
        notchModel.isExpanded ? 15 : 10
    }

    private var bottomCornerRadius: CGFloat {
        notchModel.isExpanded ? 26 : 15
    }

    private var ambientAccent: Color {
        if notchModel.dropSucceeded {
            return Color(hex: "#10B981") ?? .green
        }
        if notchModel.isDropTargeted {
            return Color(hex: "#818CF8") ?? .indigo
        }
        if store.isQueueRecording {
            return Color(hex: "#EF4444") ?? .red
        }
        if notchModel.isPinnedOpen && notchModel.isExpanded {
            return Color(hex: "#F59E0B") ?? .orange
        }
        if let pulseClip = notchModel.capturePulseClip, !notchModel.isExpanded {
            return accentColor(for: pulseClip)
        }
        if let selected = selectedItem {
            return accentColor(for: selected)
        }
        return Color(hex: "#818CF8") ?? .indigo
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
        case .minimal:
            return 0.0
        case .aurora:
            if notchModel.isExpanded { return 0.30 }
            if notchModel.capturePulseClip != nil { return 0.42 }
            if notchModel.isHoveringPill { return 0.28 }
            return 0.18
        case .frostedGlass:
            if notchModel.isExpanded { return 0.18 }
            if notchModel.capturePulseClip != nil { return 0.26 }
            return 0.10
        case .obsidian:
            if notchModel.isExpanded { return 0.20 }
            if notchModel.capturePulseClip != nil { return 0.30 }
            if notchModel.isHoveringPill { return 0.18 }
            return 0.08
        }
    }

    private var rimStrokeGradient: LinearGradient {
        if notchModel.isDropTargeted {
            return LinearGradient(
                colors: [ambientAccent.opacity(0.95), ambientAccent.opacity(0.65), ambientAccent.opacity(0.95)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        switch visualStyle {
        case .aurora:
            return LinearGradient(
                colors: [
                    (Color(hex: "#818CF8") ?? .indigo).opacity(0.85),
                    (Color(hex: "#C084FC") ?? .purple).opacity(0.75),
                    (Color(hex: "#F472B6") ?? .pink).opacity(0.85)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .frostedGlass:
            return LinearGradient(
                colors: [Color.white.opacity(0.32), Color.white.opacity(0.18), Color.white.opacity(0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .minimal:
            return LinearGradient(
                colors: [Color.white.opacity(0.12), Color.white.opacity(0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .obsidian:
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.03),
                    Color.white.opacity(notchModel.isExpanded ? 0.14 : (notchModel.isHoveringPill ? 0.24 : 0.14)),
                    Color.white.opacity(notchModel.isExpanded ? 0.20 : 0.18)
                ],
                startPoint: .top,
                endPoint: .bottom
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
            if store.isQueueRecording {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    pulseBreath = true
                }
            } else {
                pulseBreath = false
            }
        }
        .onChange(of: store.isQueueRecording) { _, recording in
            if recording {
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

    // MARK: - Unified Morphing Shell (4 Visual Styles + Whisper Edge + Floating Island)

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
        .animation(.spring(response: 0.30, dampingFraction: 0.80), value: notchModel.showSearchField)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: notchModel.isHoveringPill)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: notchModel.capturePulseClip?.id)
        .animation(.easeInOut(duration: 0.22), value: notchModel.isDropTargeted)
        .animation(.easeInOut(duration: 0.22), value: store.settings.notchVisualStyle)
    }

    /// Ultra-slim top-edge whisper trigger bar on external displays so menu bar icons are never blocked.
    private var whisperEdgeHandle: some View {
        let hovered = notchModel.isHoveringPill
        let handleColor: Color = store.isQueueRecording
            ? .red
            : (visualStyle == .minimal ? .white.opacity(0.68) : ambientAccent)
        return VStack(spacing: 0) {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: visualStyle == .aurora
                            ? [Color(hex: "#818CF8") ?? .indigo, Color(hex: "#EC4899") ?? .pink]
                            : [handleColor.opacity(hovered ? 0.95 : 0.65), handleColor.opacity(hovered ? 0.85 : 0.45)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: hovered ? 92 : 58, height: hovered ? 5 : 3.5)
                .shadow(color: handleColor.opacity(hovered ? 0.65 : 0.35), radius: hovered ? 6 : 3, y: 1)
                .padding(.top, 2)
        }
        .frame(width: 150, height: 14, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if store.settings.notchDoubleClickPastesLatest, let latest = store.clips.first {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest)
            } else {
                onExpandRequest()
            }
        }
        .onTapGesture {
            onExpandRequest()
        }
        .contextMenu {
            collapsedContextMenuItems
        }
    }

    @ViewBuilder
    private var shellBackgroundFill: some View {
        switch visualStyle {
        case .frostedGlass:
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                Color.black.opacity(0.46)
            }
        case .minimal:
            Color(red: 0.065, green: 0.068, blue: 0.08)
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
                    Color(red: 0.025, green: 0.025, blue: 0.04),
                    Color(red: 0.055, green: 0.06, blue: 0.085)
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
            }
        }
    }

    private var shellInnerContent: some View {
        ZStack(alignment: .top) {
            if notchModel.isExpanded {
                expandedShelfContent
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: -5)).animation(.easeOut(duration: 0.20).delay(0.05)),
                            removal: .opacity.animation(.easeIn(duration: 0.11))
                        )
                    )
            } else {
                collapsedPillContent
                    .transition(
                        .asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.10)),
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

            notchOutlineShape
                .stroke(
                    rimStrokeGradient,
                    lineWidth: notchModel.isDropTargeted ? 2.4 : (visualStyle == .aurora ? 1.6 : 1.15)
                )
                .clipShape(notchShape)

            shellInnerContent
                .clipShape(notchShape)
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.56 : 0.42),
            radius: notchModel.isExpanded ? 20 : (notchModel.isHoveringPill ? 9 : 6),
            y: notchModel.isExpanded ? 9 : 3
        )
        .shadow(
            color: visualStyle == .minimal ? .clear : ambientAccent.opacity(notchModel.isExpanded ? 0.15 : (notchModel.capturePulseClip != nil ? 0.24 : 0)),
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

            islandShape
                .strokeBorder(
                    rimStrokeGradient,
                    lineWidth: notchModel.isDropTargeted ? 2.4 : (visualStyle == .aurora ? 1.6 : 1.1)
                )

            shellInnerContent
                .clipShape(islandShape)
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.52 : 0.36),
            radius: notchModel.isExpanded ? 20 : 10,
            y: notchModel.isExpanded ? 10 : 4
        )
        .shadow(
            color: visualStyle == .minimal ? .clear : ambientAccent.opacity(notchModel.isExpanded ? 0.14 : 0.08),
            radius: 12,
            y: 2
        )
    }

    // MARK: - Collapsed Notch Pill (Symmetrical Ears Around Hardware Notch)

    private var collapsedPillContent: some View {
        HStack(spacing: 6) {
            // Left ear
            HStack(spacing: 5.5) {
                statusPulseDot

                if !store.pasteQueueIDs.isEmpty {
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
                } else {
                    Text(store.t(.appName))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(notchModel.isHoveringPill ? 0.98 : 0.86))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: notchModel.hasHardwareNotch ? 148 : 24)

            // Right ear: live thumbnail/color capture pulse OR sleek count pill
            if let pulseClip = notchModel.capturePulseClip {
                HStack(spacing: 5.5) {
                    miniPulseMediaBadge(for: pulseClip)
                    Text(pulseClip.displayTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                        .frame(maxWidth: 108, alignment: .trailing)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(ambientAccent.opacity(0.22), in: Capsule())
                .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.45), lineWidth: 0.7))
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                HStack(spacing: 4.5) {
                    if notchModel.isHoveringPill {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.76))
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
        .padding(.horizontal, notchModel.hasHardwareNotch ? 18 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if store.settings.notchDoubleClickPastesLatest {
                let target = notchModel.capturePulseClip ?? store.clips.first
                if let target {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(target)
                    return
                }
            }
            onExpandRequest()
        }
        .onTapGesture {
            onExpandRequest()
        }
        .contextMenu {
            collapsedContextMenuItems
        }
    }

    @ViewBuilder
    private var collapsedContextMenuItems: some View {
        if let latest = store.clips.first {
            Button(store.t(.notchPasteLatestAction)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest)
            }
            Divider()
        }
        Button(store.t(.notchTimelineButton)) { onOpenTimeline() }
        Menu(store.t(.notchSwitchStyleMenu)) {
            ForEach(NotchVisualStyle.allCases) { style in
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
                Circle()
                    .fill(Color.red.opacity(pulseBreath ? 0.05 : 0.45))
                    .frame(width: pulseBreath ? 13 : 7, height: pulseBreath ? 13 : 7)
            } else if notchModel.isHoveringPill {
                Circle()
                    .fill(ambientAccent.opacity(0.38))
                    .frame(width: 11, height: 11)
            }
            Circle()
                .fill(
                    store.isQueueRecording
                        ? AnyShapeStyle(Color.red)
                        : (store.isPaused
                            ? AnyShapeStyle(Color.orange)
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [Color(hex: "#818CF8") ?? .indigo, Color(hex: "#EC4899") ?? .pink],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            ))
                )
                .frame(width: 6.5, height: 6.5)
                .shadow(color: (store.isQueueRecording ? Color.red : (Color(hex: "#818CF8") ?? .indigo)).opacity(0.55), radius: 3)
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
        } else {
            Image(systemName: clip.type.systemImage)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(clip.type.accentColor)
        }
    }

    // MARK: - Expanded Notch Shelf Content

    private var expandedShelfContent: some View {
        VStack(spacing: 0) {
            expandedHeaderBar
                .padding(.horizontal, 26)
                .padding(.top, notchModel.hasHardwareNotch ? 10 : 11)
                .padding(.bottom, 6)

            // Smooth slide-down search & quick-type filter bar (never crowds header!)
            if notchModel.showSearchField {
                slideDownSearchDrawer
                    .padding(.horizontal, 24)
                    .padding(.bottom, 6)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Main Shelf Strip: Drop Zone + Visual Tiles Carousel
            HStack(alignment: .center, spacing: 11) {
                NotchDropZoneTile(
                    isTargeted: notchModel.isDropTargeted,
                    dropSucceeded: notchModel.dropSucceeded
                )

                if shelfItems.isEmpty {
                    emptyShelfPlaceholder
                        .frame(height: 118)
                } else {
                    shelfCarousel
                }
            }
            .frame(height: 134)
            .padding(.horizontal, 24)

            Spacer(minLength: 2)

            // Subtle micro-footer with live metadata & shortcut pills
            expandedFooterBar
                .padding(.horizontal, 26)
                .padding(.bottom, 10)
        }
    }

    // MARK: - Split-Wing Hardware-Notch-Safe Header Bar

    private var expandedHeaderBar: some View {
        HStack(spacing: 8) {
            // Left Wing: Brand emblem + Liquid Segmented Tabs
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    (Color(hex: "#6366F1") ?? .indigo).opacity(0.92),
                                    (Color(hex: "#EC4899") ?? .pink).opacity(0.82)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
                        .shadow(color: (Color(hex: "#6366F1") ?? .indigo).opacity(0.35), radius: 4, y: 1)
                    Image(systemName: "doc.on.clipboard.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }

                if !notchModel.hasHardwareNotch {
                    Text(store.t(.notchShelfTitle))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                }

                // Liquid sliding segmented tabs (matchedGeometryEffect)
                HStack(spacing: 2) {
                    ForEach(NotchTab.allCases) { tab in
                        let active = notchModel.activeTab == tab
                        let count = notchModel.count(for: tab, in: store)
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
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
                                        .foregroundStyle(active ? .white.opacity(0.80) : .white.opacity(0.38))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .foregroundStyle(active ? .white : .white.opacity(0.56))
                            .background {
                                if active {
                                    Capsule()
                                        .fill(Color.white.opacity(0.18))
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7)
                                        )
                                        .matchedGeometryEffect(id: "activeNotchTab", in: tabNamespace)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
            }

            // Center Safe Zone (leaves clear space around MacBook camera notch without crowding right wing)
            Spacer(minLength: 16)

            // Right Wing: Position counter + Quick Tools + Pin Open + Timeline + Collapse
            HStack(spacing: 4.5) {
                if !shelfItems.isEmpty,
                   let selID = notchModel.selectedItemID,
                   let idx = shelfItems.firstIndex(where: { $0.id == selID }) {
                    Text("\(idx + 1)/\(shelfItems.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white.opacity(0.58))
                        .padding(.horizontal, 7)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }

                NotchToolbarIconButton(
                    systemName: "magnifyingglass",
                    isActive: notchModel.showSearchField,
                    activeTint: ambientAccent,
                    tooltip: "\(store.t(.notchSearchPlaceholder)) (⌘F)"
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

                NotchToolbarIconButton(
                    systemName: store.isQueueRecording ? "record.circle.fill" : "list.number",
                    isActive: store.isQueueRecording || !store.pasteQueueIDs.isEmpty,
                    activeTint: store.isQueueRecording ? .red : (Color(hex: "#34D399") ?? .green),
                    tooltip: store.t(.queueRecordTooltip)
                ) {
                    store.toggleQueueRecording()
                }

                NotchToolbarIconButton(
                    systemName: "eyedropper",
                    isActive: false,
                    activeTint: ambientAccent,
                    tooltip: store.t(.eyedropperTooltip)
                ) {
                    store.pickColorFromScreen()
                }

                NotchToolbarIconButton(
                    systemName: "camera.viewfinder",
                    isActive: false,
                    activeTint: ambientAccent,
                    tooltip: store.t(.takeScreenshotTooltip)
                ) {
                    store.captureInteractiveScreenshot()
                }

                // Keep Shelf Open (Pin Lock) for effortless multi-drag workflows
                NotchToolbarIconButton(
                    systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                    isActive: notchModel.isPinnedOpen,
                    activeTint: Color(hex: "#FBBF24") ?? .orange,
                    tooltip: store.t(.notchKeepOpenTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                        notchModel.isPinnedOpen.toggle()
                    }
                }

                NotchTimelineActionButton(title: store.t(.notchTimelineButton), accent: ambientAccent) {
                    onOpenTimeline()
                }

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
        .frame(minHeight: 28)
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
            .background(Color.white.opacity(0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.35), lineWidth: 0.8))

            // Quick type filter pills
            HStack(spacing: 4) {
                quickFilterChip(title: store.t(.notchSearchAllTypes), icon: nil, type: nil)
                quickFilterChip(title: store.t(.typeImage), icon: "photo.fill", type: .image)
                quickFilterChip(title: store.t(.typeLink), icon: "link", type: .link)
                quickFilterChip(title: store.t(.typeCode), icon: "chevron.left.forwardslash.chevron.right", type: .code)
                quickFilterChip(title: store.t(.typeColor), icon: "paintpalette.fill", type: .color)
                quickFilterChip(title: store.t(.typeFile), icon: "doc.fill", type: .file)
            }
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
            }
            .foregroundStyle(selected ? .white : .white.opacity(0.62))
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(selected ? ambientAccent.opacity(0.32) : Color.white.opacity(0.07))
            )
            .overlay(
                Capsule()
                    .strokeBorder(selected ? ambientAccent.opacity(0.65) : Color.white.opacity(0.09), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Shelf Carousel & Empty State

    private var emptyShelfPlaceholder: some View {
        VStack(spacing: 6) {
            Image(systemName: notchModel.activeTab.systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white.opacity(0.32))
            Text(store.tf(.notchEmptyTitle, store.t(notchModel.activeTab.l10nKey)))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.68))
            Text(store.t(.notchEmptySubtitle))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.40))
            if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                        notchModel.searchQuery = ""
                        notchModel.quickTypeFilter = nil
                    }
                } label: {
                    Text(store.t(.notchResetFilters))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(ambientAccent.opacity(0.38), in: Capsule())
                        .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.65), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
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

    private var shelfCarousel: some View {
        let items = shelfItems
        let selectedIndex = items.firstIndex(where: { $0.id == notchModel.selectedItemID }) ?? 0
        let canStepLeft = items.count > 4 && selectedIndex > 0
        let canStepRight = items.count > 4 && selectedIndex < items.count - 1

        return ZStack {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            NotchClipTile(
                                item: item,
                                isSelected: notchModel.selectedItemID == item.id,
                                isRecentlyPasted: notchModel.recentlyPastedID == item.id,
                                queuePosition: store.queuePosition(for: item.id),
                                quickSlotNumber: index < 9 ? (index + 1) : nil,
                                onSelect: {
                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                                        notchModel.selectedItemID = item.id
                                    }
                                },
                                onTap: {
                                    if NSEvent.modifierFlags.contains(.option) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                                            store.toggleInPasteQueue(item)
                                        }
                                        return
                                    }
                                    notchModel.selectedItemID = item.id
                                    notchModel.triggerPastedFeedback(for: item.id)
                                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                    store.pasteClip(item)
                                },
                                onPreview: {
                                    notchModel.selectedItemID = item.id
                                    store.selectedClipID = item.id
                                    store.previewClipID = item.id
                                    onOpenTimeline()
                                },
                                onTogglePin: {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                                        store.togglePin(item)
                                    }
                                },
                                onToggleQueue: {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                                        store.toggleInPasteQueue(item)
                                    }
                                }
                            )
                            .id(item.id)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                }
                .mask(
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 14)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 28)
                    }
                )
                .id(notchModel.activeTab)
                .transition(.opacity.combined(with: .offset(y: 3)))
                .onChange(of: notchModel.selectedItemID) { _, newID in
                    if let newID {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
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
                        colors: [.clear, Color.white.opacity(0.10), .clear],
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
                }

                HStack(spacing: 8) {
                    shortcutHintBadge(key: "←→", label: store.t(.notchFooterSwitch))
                    shortcutHintBadge(key: "⏎", label: store.t(.notchFooterPaste))
                    shortcutHintBadge(key: "Space", label: store.t(.notchFooterPreview))
                    shortcutHintBadge(key: "Tab", label: store.t(.notchFooterTab))
                }
            }
            .animation(.easeOut(duration: 0.16), value: selectedItem?.id)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: notchModel.isPinnedOpen)
        }
    }

    private func shortcutHintBadge(key: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.74))
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.44))
        }
    }

    // MARK: - Drop Handling

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            store.addFilesClip([url], sourceAppName: "Notch Drop")
                            notchModel.triggerDropSuccess()
                        }
                    } else if let url = item as? URL {
                        Task { @MainActor in
                            store.addFilesClip([url], sourceAppName: "Notch Drop")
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
                            notchModel.triggerDropSuccess()
                        }
                    } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            store.addTextClip(text, sourceAppName: "Notch Drop")
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            }
        }
        return handled
    }
}

// MARK: - Animated Drop Zone Tile (with Marching-Ants Dash)

private struct NotchDropZoneTile: View {
    @EnvironmentObject private var store: ClipboardStore
    let isTargeted: Bool
    let dropSucceeded: Bool
    @State private var isHovered: Bool = false
    @State private var dashPhase: CGFloat = 0

    private var greenAccent: Color { Color(hex: "#10B981") ?? .green }
    private var greenBright: Color { Color(hex: "#34D399") ?? .green }
    private var indigoAccent: Color { Color(hex: "#818CF8") ?? .indigo }
    private var indigoSoft: Color { Color(hex: "#A5B4FC") ?? .indigo }
    private var indigoDeep: Color { Color(hex: "#6366F1") ?? .indigo }

    private var accent: Color {
        if dropSucceeded { return greenAccent }
        if isTargeted { return indigoAccent }
        return .white
    }

    private var circleFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.24) }
        if isTargeted { return indigoAccent.opacity(0.28) }
        return Color.white.opacity(0.08)
    }

    private var iconForegroundColor: Color {
        if dropSucceeded { return greenBright }
        if isTargeted { return indigoSoft }
        return .white.opacity(0.80)
    }

    private var cardFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.16) }
        if isTargeted { return indigoDeep.opacity(0.24) }
        return Color.white.opacity(isHovered ? 0.09 : 0.055)
    }

    private var borderStrokeColor: Color {
        if dropSucceeded { return greenBright.opacity(0.85) }
        if isTargeted { return indigoAccent }
        return Color.white.opacity(isHovered ? 0.34 : 0.20)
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
                    .frame(width: 38, height: 38)
                    .scaleEffect(isTargeted || dropSucceeded ? 1.12 : 1.0)

                Image(systemName: statusIconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(iconForegroundColor)
                    .offset(y: isTargeted ? 2.5 : 0)
            }

            VStack(spacing: 2) {
                Text(store.t(statusTitleKey))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(dropSucceeded ? greenBright : .white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if !isTargeted && !dropSucceeded {
                    Text(store.t(.notchDropHint))
                        .font(.system(size: 8.5))
                        .foregroundStyle(.white.opacity(0.42))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(width: 98, height: 118)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(cardFillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    style: StrokeStyle(
                        lineWidth: isTargeted || dropSucceeded ? 1.6 : 1.1,
                        dash: dropSucceeded ? [] : [5, 4],
                        dashPhase: isTargeted ? dashPhase : 0
                    )
                )
                .foregroundStyle(borderStrokeColor)
        )
        .shadow(
            color: (isTargeted || dropSucceeded) ? accent.opacity(0.32) : .clear,
            radius: 10,
            y: 2
        )
        .scaleEffect(isTargeted ? 1.04 : (dropSucceeded ? 1.03 : 1.0))
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isTargeted)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: dropSucceeded)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onChange(of: isTargeted) { _, targeted in
            if targeted {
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
                            .strokeBorder(isActive ? activeTint.opacity(0.45) : Color.white.opacity(isHovered ? 0.24 : 0.08), lineWidth: 0.7)
                    } else {
                        Capsule()
                            .strokeBorder(isActive ? activeTint.opacity(0.45) : Color.white.opacity(isHovered ? 0.24 : 0.08), lineWidth: 0.7)
                    }
                }
                .scaleEffect(isHovered ? 1.07 : 1.0)
                .animation(.spring(response: 0.20, dampingFraction: 0.74), value: isHovered)
        }
        .buttonStyle(.plain)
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
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white.opacity(isHovered ? 1.0 : 0.92))
            .padding(.horizontal, 9.5)
            .frame(height: 24)
            .background(
                Capsule()
                    .fill(isHovered ? accent.opacity(0.36) : Color.white.opacity(0.13))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isHovered ? accent.opacity(0.65) : Color.white.opacity(0.14),
                        lineWidth: 0.8
                    )
            )
            .fixedSize(horizontal: true, vertical: false)
            .scaleEffect(isHovered ? 1.04 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.76), value: isHovered)
        }
        .buttonStyle(.plain)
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
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(tint.opacity(isHovered ? 1.0 : 0.86))
                .frame(width: 19, height: 19)
                .background(
                    Circle()
                        .fill(isHovered ? Color.white.opacity(0.20) : Color.clear)
                )
                .scaleEffect(isHovered ? 1.12 : 1.0)
                .animation(.spring(response: 0.18, dampingFraction: 0.72), value: isHovered)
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
    let isSelected: Bool
    let isRecentlyPasted: Bool
    let queuePosition: Int?
    let quickSlotNumber: Int?
    let onSelect: () -> Void
    let onTap: () -> Void
    let onPreview: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void

    @State private var isHovered = false

    private var tileAccent: Color {
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return item.type.accentColor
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
        if isRecentlyPasted { return Color(hex: "#34D399") ?? .green }
        if isSelected { return tileAccent.opacity(0.95) }
        return Color.white.opacity(isHovered ? 0.38 : 0.11)
    }

    private var tileShadowColor: Color {
        if isRecentlyPasted { return (Color(hex: "#10B981") ?? .green).opacity(0.45) }
        if isSelected { return tileAccent.opacity(0.38) }
        return .clear
    }

    private var tileScale: CGFloat {
        if isRecentlyPasted { return 0.96 }
        return (isHovered || isSelected) ? 1.03 : 1.0
    }

    private var footerGradient: LinearGradient {
        if isSelected {
            let secondary = (Color(hex: "#6366F1") ?? .indigo).opacity(0.24)
            return LinearGradient(colors: [tileAccent.opacity(0.32), secondary], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Color.white.opacity(0.08), Color.white.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                tileCardBody
                if isRecentlyPasted {
                    pastedOverlay
                }
            }
            .frame(width: 126, height: 118)
            .background(Color.white.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            // Subtle top specular glass reflection
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), .clear, .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(borderStrokeColor, lineWidth: isSelected || isRecentlyPasted ? 1.8 : 0.9)
            )
            .shadow(
                color: tileShadowColor,
                radius: isSelected || isRecentlyPasted ? 9 : 0,
                y: 3
            )

            // Crisp active focus anchor bar at the bottom of the selected tile
            if isSelected && !isRecentlyPasted {
                Capsule()
                    .fill(tileAccent)
                    .frame(width: 26, height: 2.5)
                    .shadow(color: tileAccent.opacity(0.9), radius: 4)
                    .offset(y: 1)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .scaleEffect(tileScale)
        .offset(y: isSelected ? -2 : 0)
        .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isHovered)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isSelected)
        .animation(.spring(response: 0.22, dampingFraction: 0.70), value: isRecentlyPasted)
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
            .frame(width: 126, height: 86)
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
            .padding(.horizontal, 8)
            .frame(width: 126, height: 32, alignment: .leading)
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
                    NotchTileMiniActionButton(
                        icon: item.isPinned ? "pin.slash.fill" : "pin.fill",
                        tint: item.isPinned ? (Color(hex: "#FBBF24") ?? .yellow) : .white,
                        tooltip: "\(store.t(item.isPinned ? .unpin : .pinToTop)) (P)",
                        action: onTogglePin
                    )
                    NotchTileMiniActionButton(
                        icon: queuePosition != nil ? "checkmark.circle.fill" : "text.badge.plus",
                        tint: queuePosition != nil ? (Color(hex: "#34D399") ?? .green) : .white,
                        tooltip: store.t(queuePosition != nil ? .removeFromQueue : .addToQueue),
                        action: onToggleQueue
                    )
                }
                .padding(.horizontal, 3.5)
                .padding(.vertical, 2.5)
                .background(.black.opacity(0.78), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.6))
                .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
            }
            Spacer()
        }
        .padding(5)
        .transition(.scale(scale: 0.85, anchor: .topTrailing).combined(with: .opacity))
    }

    private var pastedOverlay: some View {
        ZStack {
            Color.black.opacity(0.60)
            VStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
                Text(store.t(.notchPastedBadge))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    @ViewBuilder
    private var tilePreview: some View {
        switch item.type {
        case .color:
            let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "#6366F1")
                ?? ParsedColor(red: 0.39, green: 0.4, blue: 0.95, alpha: 1)
            ZStack {
                parsed.swiftUIColor
                LinearGradient(
                    colors: [.white.opacity(0.20), .clear, .black.opacity(0.20)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(parsed.hexString)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(parsed.isLight ? .black.opacity(0.84) : .white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        (parsed.isLight ? Color.white.opacity(0.48) : Color.black.opacity(0.30)),
                        in: Capsule()
                    )
            }

        case .image, .screenshot:
            if let thumb = store.storage.loadThumbnail(item: item) {
                ZStack(alignment: .bottom) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 126, height: 86)
                        .clipped()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.35)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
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
            if let path = item.filePaths?.first {
                let ext = URL(fileURLWithPath: path).pathExtension.uppercased()
                if let fileThumb = NotchFileThumbnailCache.shared.thumbnail(for: path) {
                    ZStack(alignment: .bottomLeading) {
                        Image(nsImage: fileThumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 126, height: 86)
                            .clipped()
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.42)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        if !ext.isEmpty {
                            Text(ext)
                                .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(.black.opacity(0.62), in: Capsule())
                                .padding(5)
                        }
                    }
                } else {
                    VStack(spacing: 4) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                        if !ext.isEmpty {
                            Text(ext)
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.76))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.03))
                }
            }

        case .link:
            let host = linkHost(from: item.textContent)
            let badgeColor = deterministicDomainColor(for: host)
            VStack(alignment: .leading, spacing: 6) {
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
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }
                Text(item.textContent ?? "")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(badgeColor.opacity(0.10))

        case .code:
            let codeRaw = item.textContent ?? ""
            let langTag = SyntaxHighlighter.detectLanguage(codeRaw).uppercased()
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 3.5) {
                    Circle().fill(Color(hex: "#FF5F56") ?? .red).frame(width: 5, height: 5)
                    Circle().fill(Color(hex: "#FFBD2E") ?? .yellow).frame(width: 5, height: 5)
                    Circle().fill(Color(hex: "#27C93F") ?? .green).frame(width: 5, height: 5)
                    Spacer()
                    Text(langTag)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.46))
                }
                if isSensitiveSecret {
                    secretPlaceholder
                } else {
                    Text(codeRaw)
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
                let isShortSingleLine = !raw.contains("\n") && raw.count <= 22
                Group {
                    if isShortSingleLine {
                        Text(raw)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        Text(raw)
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
