import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Main Morphing Notch Shelf View

struct NotchShelfView: View {
    @EnvironmentObject var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @ObservedObject var notchModel: NotchShelfModel
    let onOpenTimeline: () -> Void
    let onExpandRequest: () -> Void
    let onCollapseRequest: () -> Void
    let onHoverChanged: (Bool) -> Void

    @Namespace var tabNamespace
    @FocusState var isSearchFocused: Bool
    @State var pulseBreath: Bool = false
    @State var isHoveringCarousel: Bool = false
    /// Held in `@State` (not `@StateObject`) on purpose: this view does not observe it, so pointer moves only
    /// re-render `NotchCursorSpotlightLayer`, not the whole shelf with every tile, footer and badge.
    @State var spotlightTracker = NotchSpotlightTracker()
    @State var cardsRevealed: Bool = false
    @State var cardsRevealToken: Int = 0
    @State var searchFocusToken: Int = 0

    var shelfItems: [ClipItem] {
        notchModel.items(from: store)
    }

    var selectedItem: ClipItem? {
        notchModel.selectedItem(in: store)
    }

    var shelfMode: NotchShelfMode {
        store.settings.notchShelfMode
    }

    var shelfSize: NotchShelfSize {
        store.settings.notchShelfSize
    }

    var palette: NotchStylePalette {
        NotchStylePalette(style: visualStyle)
    }

    var hasInlineQueueBar: Bool {
        !store.pasteQueueIDs.isEmpty
    }

    var shellWidth: CGFloat {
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

    var shellHeight: CGFloat {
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

    var effectiveTileWidth: CGFloat {
        round(shelfSize.tileWidth * store.settings.notchCardStyle.widthMultiplier)
    }

    var motionAnim: Animation {
        store.settings.notchAnimationStyle.selectionAnimation(reduceMotion: reduceMotion)
    }

    var topEarRadius: CGFloat {
        if !notchModel.isExpanded { return 10 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 12 : 15
    }

    var bottomCornerRadius: CGFloat {
        if !notchModel.isExpanded { return 15 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 18 : 26
    }

    var ambientAccent: Color {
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

    func accentColor(for item: ClipItem) -> Color {
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return item.type.accentColor
    }

    var notchShape: NotchShape {
        NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
    }

    var notchOutlineShape: NotchOutlineShape {
        NotchOutlineShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
    }

    var visualStyle: NotchVisualStyle {
        store.settings.notchVisualStyle
    }

    var ambientGlowOpacity: Double {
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

    func rimColors(phase: Double = 0) -> [Color] {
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

    var rimStrokeGradient: LinearGradient {
        LinearGradient(
            colors: rimColors(),
            startPoint: palette.supportsAnimatedRim ? .leading : .top,
            endPoint: palette.supportsAnimatedRim ? .trailing : .bottom
        )
    }

    @ViewBuilder
    func animatedRimOverlay<S: Shape>(shape: S, isClosed: Bool) -> some View {
        let shouldFlow = (notchModel.isExpanded || notchModel.isDropTargeted)
            && (palette.supportsAnimatedRim || notchModel.isDropTargeted)
            && !reduceMotion
            && store.settings.notchAnimationStyle != .minimal

        if shouldFlow {
            NotchAnimatedRimView(
                shape: shape,
                colors: rimColors(),
                lineWidth: notchModel.isDropTargeted ? 2.4 : palette.rimLineWidth
            )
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
        .onChange(of: store.clips) { oldClips, _ in
            notchModel.ensureValidSelection(from: store, previousClips: oldClips)
        }
        .onChange(of: notchModel.searchFocusTick) { _, _ in
            searchFocusToken += 1
            let expected = searchFocusToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                guard searchFocusToken == expected, notchModel.isExpanded else { return }
                isSearchFocused = true
            }
        }
        .onAppear {
            syncPulseBreath(recording: store.isQueueRecording, reduced: reduceMotion)
        }
        .onChange(of: notchModel.isExpanded) { _, expanded in
            cardsRevealToken += 1
            let expected = cardsRevealToken
            if expanded {
                cardsRevealed = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    guard cardsRevealToken == expected, notchModel.isExpanded else { return }
                    cardsRevealed = true
                }
            } else {
                searchFocusToken += 1
                cardsRevealed = false
                spotlightTracker.point = nil
            }
        }
        .onChange(of: store.isQueueRecording) { _, recording in
            syncPulseBreath(recording: recording, reduced: reduceMotion)
        }
        .onChange(of: reduceMotion) { _, reduced in
            syncPulseBreath(recording: store.isQueueRecording, reduced: reduced)
        }
        .onDisappear {
            cardsRevealToken += 1
            searchFocusToken += 1
            pulseBreath = false
            isHoveringCarousel = false
            spotlightTracker.point = nil
        }
    }

    // MARK: - Unified Morphing Shell (6 Visual Styles + Whisper Edge + Floating Island)

    var morphingNotchShell: some View {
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
        .animation(reduceMotion ? KlipraMotion.micro : KlipraMotion.contentSwitch, value: notchModel.isDropTargeted)
        .animation(KlipraMotion.styleSwitch(reduceMotion: reduceMotion), value: store.settings.notchVisualStyle)
        .animation(reduceMotion ? KlipraMotion.micro : KlipraMotion.contentSwitch, value: store.settings.notchAccentTint)
        .animation(motionAnim, value: store.settings.notchShelfMode)
        .animation(motionAnim, value: store.settings.notchCardStyle)
        .animation(motionAnim, value: store.settings.notchShelfSize)
        .animation(motionAnim, value: hasInlineQueueBar)
    }

    /// Ultra-slim top-edge whisper trigger bar on external displays (3 selectable handle styles).
    var whisperEdgeHandle: some View {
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
                        .scaleEffect(store.isQueueRecording && !hovered && pulseBreath && !reduceMotion ? 1.08 : 1.0)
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
                            .monospacedDigit()
                            .contentTransition(.numericText())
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

    func performCollapsedDoubleClickPaste() {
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
    var shellBackgroundFill: some View {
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

    var shellAmbientAura: some View {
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
                .animation(KlipraMotion.ambientGlow, value: ambientAccent)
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
                .animation(KlipraMotion.ambientAura, value: ambientAccent)
                .allowsHitTesting(false)
            }

            // Live cursor-tracking spotlight aura across expanded Notch glass (off in Minimal / Reduce Motion)
            if notchModel.isExpanded && isCursorSpotlightEnabled {
                NotchCursorSpotlightLayer(
                    tracker: spotlightTracker,
                    accent: ambientAccent,
                    shellSize: CGSize(width: shellWidth, height: shellHeight)
                )
                .allowsHitTesting(false)
            }
        }
    }

    var isCursorSpotlightEnabled: Bool {
        visualStyle != .minimal && !reduceMotion && store.settings.notchAnimationStyle != .minimal
    }

    var notchEarHorizontalInset: CGFloat {
        notchModel.isFloatingBelowMenuBar ? 0 : topEarRadius
    }

    var shellInnerContent: some View {
        let isLinear = store.settings.notchAnimationStyle.isCrispLinear

        return ZStack(alignment: .top) {
            if notchModel.isExpanded {
                expandedShelfContent
                    .padding(.horizontal, notchEarHorizontalInset)
                    .transition(KlipraMotion.shellExpandedTransition(isLinear: isLinear, reduceMotion: reduceMotion))
            } else {
                collapsedPillContent
                    .transition(KlipraMotion.shellCollapsedTransition(reduceMotion: reduceMotion))
            }
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
    }

    var topAttachedNotchShell: some View {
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
            // Skip the writes entirely when the spotlight is not drawn (Minimal style, Reduce Motion).
            guard notchModel.isExpanded, isCursorSpotlightEnabled else { return }
            switch phase {
            case .active(let location):
                spotlightTracker.update(location)
            case .ended:
                spotlightTracker.point = nil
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

    var floatingIslandShell: some View {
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
            // Skip the writes entirely when the spotlight is not drawn (Minimal style, Reduce Motion).
            guard notchModel.isExpanded, isCursorSpotlightEnabled else { return }
            switch phase {
            case .active(let location):
                spotlightTracker.update(location)
            case .ended:
                spotlightTracker.point = nil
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
}

/// Pointer position for the expanded shell's spotlight. Only `NotchCursorSpotlightLayer` observes it.
final class NotchSpotlightTracker: ObservableObject {
    @Published var point: CGPoint?

    /// Rounded to 2 pt so sub-pixel jitter does not publish a change.
    func update(_ location: CGPoint) {
        let rounded = CGPoint(x: (location.x / 2).rounded() * 2, y: (location.y / 2).rounded() * 2)
        if point != rounded {
            point = rounded
        }
    }
}

struct NotchCursorSpotlightLayer: View {
    @ObservedObject var tracker: NotchSpotlightTracker
    let accent: Color
    let shellSize: CGSize

    var body: some View {
        if let spot = tracker.point {
            RadialGradient(
                colors: [
                    accent.opacity(0.18),
                    Color.white.opacity(0.05),
                    Color.clear
                ],
                center: UnitPoint(
                    x: max(0, min(1, spot.x / max(1, shellSize.width))),
                    y: max(0, min(1, spot.y / max(1, shellSize.height)))
                ),
                startRadius: 6,
                endRadius: 155
            )
        }
    }
}
