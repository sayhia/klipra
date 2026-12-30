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
    let onPreviewRequest: (ClipItem) -> Void
    let onHoverChanged: (Bool) -> Void

    @Namespace var tabNamespace
    @FocusState var isSearchFocused: Bool
    @State var pulseBreath: Bool = false
    @State var isHoveringCarousel: Bool = false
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
            let base = max(324, notchModel.hardwareNotchWidth + 152)
            return base + magneticExtraW
        }
        return 212 + magneticExtraW
    }

    var expandedTargetHeight: CGFloat {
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

    var shellHeight: CGFloat {
        if notchModel.isExpanded {
            return expandedTargetHeight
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
        if !notchModel.isExpanded { return 11 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 13 : 16
    }

    var bottomCornerRadius: CGFloat {
        if !notchModel.isExpanded { return 15 }
        return shelfMode == .wingTabs && !notchModel.showSearchField && !notchModel.isDragWakeActive ? 18 : 24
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
            return [ambientAccent.opacity(0.90), Color.white.opacity(0.55), ambientAccent.opacity(0.85)]
        }
        switch visualStyle {
        case .aurora:
            return [
                Color.white.opacity(0.06),
                Color(red: 0.56, green: 0.60, blue: 0.96).opacity(0.36),
                Color(red: 0.72, green: 0.56, blue: 0.92).opacity(0.28)
            ]
        case .cyberNeon:
            return [
                Color.white.opacity(0.06),
                Color(red: 0.24, green: 0.78, blue: 0.88).opacity(0.42),
                Color(red: 0.48, green: 0.54, blue: 0.92).opacity(0.30)
            ]
        case .sunsetGlow:
            return [
                Color.white.opacity(0.06),
                Color(red: 0.94, green: 0.62, blue: 0.36).opacity(0.40),
                Color(red: 0.86, green: 0.42, blue: 0.54).opacity(0.28)
            ]
        case .emeraldGlass:
            return [
                Color.white.opacity(0.08),
                Color(red: 0.28, green: 0.80, blue: 0.62).opacity(0.36),
                Color.white.opacity(0.18)
            ]
        case .titanium:
            return [
                Color.white.opacity(0.08),
                Color.white.opacity(0.26),
                Color.white.opacity(0.18)
            ]
        case .frostedGlass:
            return [Color.white.opacity(0.08), Color.white.opacity(0.22), Color.white.opacity(0.14)]
        case .minimal:
            return [Color.white.opacity(0.05), Color.white.opacity(0.11)]
        case .obsidian:
            return [
                Color.white.opacity(0.02),
                Color.white.opacity(notchModel.isExpanded ? 0.11 : (notchModel.isHoveringPill ? 0.18 : 0.10)),
                Color.white.opacity(notchModel.isExpanded ? 0.16 : 0.13)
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
        .onDrop(
            of: [.fileURL, .image, .utf8PlainText, .url],
            isTargeted: Binding(
                get: { notchModel.isDropTargeted },
                set: { notchModel.isDropTargeted = (store.draggingClipID == nil) && $0 }
            )
        ) { providers in
            handleDrop(providers: providers)
        }
        .onChange(of: notchModel.isDropTargeted) { _, targeted in
            if targeted && !notchModel.isExpanded {
                onExpandRequest()
            }
        }
        .onChange(of: notchModel.activeTab) { _, _ in
            notchModel.ensureValidSelectionAndScroll(from: store)
        }
        .onChange(of: notchModel.searchQuery) { _, _ in
            notchModel.ensureValidSelectionAndScroll(from: store)
        }
        .onChange(of: notchModel.quickTypeFilter) { _, _ in
            notchModel.ensureValidSelectionAndScroll(from: store)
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
            if !expanded {
                searchFocusToken += 1
            }
        }
        .onChange(of: store.isQueueRecording) { _, recording in
            syncPulseBreath(recording: recording, reduced: reduceMotion)
        }
        .onChange(of: reduceMotion) { _, reduced in
            syncPulseBreath(recording: store.isQueueRecording, reduced: reduced)
        }
        .onDisappear {
            searchFocusToken += 1
            pulseBreath = false
            isHoveringCarousel = false
        }
    }

    // MARK: - Unified Morphing Shell (Zero-Conflict Fluid Spring Architecture)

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
        .animation(motionAnim, value: notchModel.isDragWakeActive)
        .animation(motionAnim, value: notchModel.capturePulseClip?.id)
        .animation(KlipraMotion.styleSwitch(reduceMotion: reduceMotion), value: store.settings.notchVisualStyle)
        .animation(reduceMotion ? KlipraMotion.micro : KlipraMotion.contentSwitch, value: notchModel.isDropTargeted)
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
                        Text(verbatim: Self.compactBadgeCount(store.clips.count))
                            .font(.system(size: 7.2, weight: .heavy, design: .monospaced))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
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
                LinearGradient(
                    colors: [
                        notchModel.hasHardwareNotch ? Color.black.opacity(0.88) : Color.black.opacity(0.56),
                        Color(red: 0.06, green: 0.065, blue: 0.08).opacity(0.62)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        case .emeraldGlass:
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                LinearGradient(
                    colors: [
                        Color(red: 0.015, green: 0.06, blue: 0.05).opacity(0.90),
                        Color(red: 0.03, green: 0.11, blue: 0.095).opacity(0.82)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        case .sunsetGlow:
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.025, blue: 0.035),
                    Color(red: 0.10, green: 0.048, blue: 0.062),
                    Color(red: 0.065, green: 0.035, blue: 0.055)
                ],
                startPoint: .top,
                endPoint: .bottomTrailing
            )
        case .minimal:
            Color(red: 0.045, green: 0.047, blue: 0.055)
        case .titanium:
            LinearGradient(
                colors: [
                    Color(red: 0.075, green: 0.080, blue: 0.092),
                    Color(red: 0.125, green: 0.132, blue: 0.150),
                    Color(red: 0.095, green: 0.102, blue: 0.118)
                ],
                startPoint: .top,
                endPoint: .bottomTrailing
            )
        case .cyberNeon:
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.028, blue: 0.052),
                    Color(red: 0.042, green: 0.062, blue: 0.105)
                ],
                startPoint: .top,
                endPoint: .bottomTrailing
            )
        case .aurora:
            LinearGradient(
                colors: [
                    Color(red: 0.022, green: 0.024, blue: 0.045),
                    Color(red: 0.058, green: 0.058, blue: 0.105)
                ],
                startPoint: .top,
                endPoint: .bottomTrailing
            )
        case .obsidian:
            // Pure OLED black at the physical camera seam gliding smoothly into deep matte carbon
            LinearGradient(
                colors: [
                    Color.black,
                    Color(red: 0.035, green: 0.037, blue: 0.045),
                    Color(red: 0.052, green: 0.055, blue: 0.066)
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
                        ambientAccent.opacity(ambientGlowOpacity * 0.65),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.5, y: 0.0),
                    startRadius: 12,
                    endRadius: notchModel.isExpanded ? 280 : 110
                )
                .animation(KlipraMotion.ambientGlow, value: ambientAccent)
            }
            if visualStyle == .titanium {
                LinearGradient(
                    colors: [Color.white.opacity(0.08), Color.clear, Color.white.opacity(0.03)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .allowsHitTesting(false)
    }

    var notchEarHorizontalInset: CGFloat {
        notchModel.isFloatingBelowMenuBar ? 0 : topEarRadius
    }

    /// Anti-squish decoupled content layer: expanded content renders at its final target width/height
    /// and is revealed smoothly through the single outer `NotchShape` mask, preventing mid-animation text
    /// re-wrapping, control squishing, and layout thrash.
    var shellInnerContent: some View {
        let isLinear = store.settings.notchAnimationStyle.isCrispLinear

        return ZStack(alignment: .top) {
            if notchModel.isExpanded {
                expandedShelfContent
                    .padding(.horizontal, notchEarHorizontalInset)
                    .frame(width: notchModel.expandedShellWidth, height: expandedTargetHeight, alignment: .top)
                    .transition(KlipraMotion.shellExpandedTransition(isLinear: isLinear, reduceMotion: reduceMotion))
            } else {
                collapsedPillContent
                    .frame(width: shellWidth, height: shellHeight, alignment: .top)
                    .transition(KlipraMotion.shellCollapsedTransition(reduceMotion: reduceMotion))
            }
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
    }

    var topAttachedNotchShell: some View {
        ZStack(alignment: .top) {
            shellBackgroundFill
            shellAmbientAura
            shellInnerContent
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .clipShape(notchShape)
        .overlay(animatedRimOverlay(shape: notchOutlineShape, isClosed: false))
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.50 : 0.32),
            radius: notchModel.isExpanded ? 22 : (notchModel.isHoveringPill ? 8 : 4),
            y: notchModel.isExpanded ? 10 : 2
        )
    }

    var floatingIslandShell: some View {
        let islandShape = RoundedRectangle(cornerRadius: notchModel.isExpanded ? 22 : 16, style: .continuous)
        return ZStack(alignment: .top) {
            shellBackgroundFill
            shellAmbientAura
            shellInnerContent
        }
        .frame(width: shellWidth, height: shellHeight, alignment: .top)
        .clipShape(islandShape)
        .overlay(
            islandShape
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(palette.specularTopOpacity), Color.white.opacity(0.05), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
        )
        .overlay(animatedRimOverlay(shape: islandShape, isClosed: true))
        .shadow(
            color: Color.black.opacity(notchModel.isExpanded ? 0.48 : 0.34),
            radius: notchModel.isExpanded ? 22 : 10,
            y: notchModel.isExpanded ? 10 : 4
        )
    }
}
