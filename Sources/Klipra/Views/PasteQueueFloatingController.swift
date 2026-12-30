import AppKit
import Combine
import SwiftUI

final class PasteQueueFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PasteQueueWidgetState: ObservableObject {
    @Published var isCompact: Bool = false
}

@MainActor
final class PasteQueueFloatingController: NSObject {
    private let store: ClipboardStore
    private let widgetState = PasteQueueWidgetState()
    private let onOpenTimeline: () -> Void
    private var panel: PasteQueueFloatingPanel?
    private var hasPositionedOnce = false
    private var visibilityToken: Int = 0
    private var pendingHideOriginX: CGFloat? = nil
    private var cancellables: Set<AnyCancellable> = []

    init(store: ClipboardStore, onOpenTimeline: @escaping () -> Void) {
        self.store = store
        self.onOpenTimeline = onOpenTimeline
        super.init()

        struct QueuePanelLayoutState: Equatable {
            let shouldShow: Bool
            let targetHeight: CGFloat
        }

        Publishers.CombineLatest(
            Publishers.CombineLatest4(
                store.$pasteQueueIDs,
                store.$isQueueRecording,
                widgetState.$isCompact,
                store.$isQueueCommandVMonitorActive
            ),
            Publishers.CombineLatest(
                store.$isQueuePaused,
                store.$queueSessionCompleted
            )
        )
        .map { primary, secondary in
            let (ids, recording, compact, tapActive) = primary
            let (isPaused, completed) = secondary
            let hasItems = !ids.isEmpty
            let shouldShow = hasItems || recording
            let targetHeight = shouldShow
                ? Self.computeHeight(
                    isCompact: compact,
                    itemCount: ids.count,
                    tapActive: tapActive,
                    isPaused: isPaused,
                    hasProgress: completed > 0 && hasItems
                )
                : 0
            return QueuePanelLayoutState(shouldShow: shouldShow, targetHeight: targetHeight)
        }
        .removeDuplicates()
        .receive(on: RunLoop.main)
        .sink { [weak self] state in
            self?.syncVisibilityAndSize(shouldShow: state.shouldShow, targetHeight: state.targetHeight)
        }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let clamped = self.clampedFrame(panel.frame)
                guard !NSEqualRects(panel.frame, clamped) else { return }
                if KlipraMotion.systemReduceMotion {
                    panel.setFrame(clamped, display: true)
                } else {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.19
                        ctx.timingFunction = KlipraMotion.panelTimingFunction()
                        panel.animator().setFrame(clamped, display: true)
                    }
                }
            }
            .store(in: &cancellables)
    }

    private func syncVisibilityAndSize(shouldShow: Bool, targetHeight: CGFloat) {
        if shouldShow {
            visibilityToken += 1
            let restoredOriginX = pendingHideOriginX
            pendingHideOriginX = nil
            let panel = ensurePanel()
            resizePanelKeepingTopRight(panel, width: 312, height: targetHeight, overrideOriginX: restoredOriginX)
            if !panel.isVisible {
                let reduceMotion = KlipraMotion.systemReduceMotion
                let finalFrame = panel.frame
                var startFrame = finalFrame
                if !reduceMotion {
                    startFrame.origin.x += 12
                }
                panel.setFrame(startFrame, display: true)
                panel.alphaValue = 0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = reduceMotion ? 0.11 : 0.22
                    ctx.timingFunction = KlipraMotion.panelTimingFunction()
                    if !reduceMotion {
                        panel.animator().setFrame(finalFrame, display: true)
                    }
                    panel.animator().alphaValue = 1
                }
            } else if panel.alphaValue < 0.99 {
                let reduceMotion = KlipraMotion.systemReduceMotion
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = reduceMotion ? 0.10 : 0.18
                    ctx.timingFunction = KlipraMotion.panelTimingFunction()
                    panel.animator().alphaValue = 1
                }
            }
        } else {
            hide()
        }
    }

    private static func computeHeight(isCompact: Bool, itemCount: Int, tapActive: Bool, isPaused: Bool, hasProgress: Bool) -> CGFloat {
        if isCompact {
            return 56
        }
        let needsPermissionBanner = itemCount > 0 && !isPaused && !tapActive
        let permissionBonus: CGFloat = needsPermissionBanner ? 48 : 0
        let progressBonus: CGFloat = hasProgress ? 22 : 0
        if itemCount == 0 {
            return 162
        }
        let upcomingCount = max(0, min(itemCount - 1, 4))
        return min(176 + CGFloat(upcomingCount) * 38 + permissionBonus + progressBonus, 418)
    }

    private func hide() {
        visibilityToken += 1
        let expectedToken = visibilityToken
        guard let panel, panel.isVisible else { return }
        let reduceMotion = KlipraMotion.systemReduceMotion
        var originalFrame = panel.frame
        if let savedX = pendingHideOriginX {
            originalFrame.origin.x = savedX
        } else {
            pendingHideOriginX = originalFrame.origin.x
        }
        var endFrame = originalFrame
        if !reduceMotion {
            endFrame.origin.x += 10
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = reduceMotion ? 0.09 : 0.15
            ctx.timingFunction = KlipraMotion.panelDismissTimingFunction()
            panel.animator().alphaValue = 0
            if !reduceMotion {
                panel.animator().setFrame(endFrame, display: true)
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken,
                      self.store.pasteQueueIDs.isEmpty && !self.store.isQueueRecording else { return }
                self.pendingHideOriginX = nil
                self.panel?.orderOut(nil)
                self.panel?.setFrame(originalFrame, display: false)
            }
        })
    }

    private func ensurePanel() -> PasteQueueFloatingPanel {
        if let panel { return panel }

        let rootView = PasteQueueFloatingView(
            widgetState: widgetState,
            onOpenTimeline: onOpenTimeline
        )
        .environmentObject(store)

        let initialRect = NSRect(x: 0, y: 0, width: 312, height: 180)
        let newPanel = PasteQueueFloatingPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = makeIsolatedHostingContainer(rootView: rootView, frame: initialRect)

        self.panel = newPanel
        return newPanel
    }

    private func resizePanelKeepingTopRight(_ panel: NSPanel, width: CGFloat, height: CGFloat, overrideOriginX: CGFloat? = nil) {
        if !hasPositionedOnce {
            let mouseLoc = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
                ?? NSScreen.main
                ?? NSScreen.screens.first
            if let vf = screen?.visibleFrame {
                let x = vf.maxX - width - 22
                let y = vf.maxY - height - 56
                panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
                hasPositionedOnce = true
                return
            }
        }
        var frame = panel.frame
        if let overrideOriginX {
            frame.origin.x = overrideOriginX
        }
        let topY = frame.maxY
        frame.size = NSSize(width: width, height: height)
        frame.origin.y = topY - height
        let clamped = clampedFrame(frame)
        guard !NSEqualRects(panel.frame, clamped) else { return }
        if panel.isVisible {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = KlipraMotion.systemReduceMotion ? 0.10 : 0.19
                ctx.timingFunction = KlipraMotion.panelTimingFunction()
                panel.animator().setFrame(clamped, display: true)
            }
        } else {
            panel.setFrame(clamped, display: true, animate: false)
        }
    }

    private func clampedFrame(_ frame: NSRect) -> NSRect {
        let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return frame }
        var adjusted = frame
        let margin: CGFloat = 12
        adjusted.origin.x = min(max(adjusted.origin.x, vf.minX + margin), vf.maxX - adjusted.width - margin)
        adjusted.origin.y = min(max(adjusted.origin.y, vf.minY + margin), vf.maxY - adjusted.height - margin)
        return adjusted
    }
}

struct PasteQueueFloatingView: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @ObservedObject var widgetState: PasteQueueWidgetState
    let onOpenTimeline: () -> Void

    private var isDark: Bool { colorScheme == .dark }
    private var increasedContrast: Bool { colorSchemeContrast == .increased }

    private var queued: [ClipItem] {
        store.queuedClips
    }

    private var borderTint: Color {
        if store.isQueueRecording { return Color(nsColor: .systemRed) }
        if store.isQueuePaused { return Color(nsColor: .systemOrange) }
        return Color(nsColor: .systemGreen)
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            KlipraTheme.panelBackdropTint(isDark: isDark, reduceTransparency: reduceTransparency)

            if widgetState.isCompact {
                compactPillView
                    .transition(.opacity)
            } else {
                expandedCardView
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [borderTint.opacity(0.0), borderTint.opacity(0.55), borderTint.opacity(0.0)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1.5)
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous))
        .overlay(KlipraGlassRimOverlay(cornerRadius: KlipraTheme.Radius.card, lineWidth: 0.85))
        .overlay(
            RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(increasedContrast ? 0.30 : (isDark ? 0.11 : 0.08)),
                    lineWidth: increasedContrast ? 1.1 : 0.75
                )
        )
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.pasteQueueIDs)
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: widgetState.isCompact)
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: store.isQueueRecording)
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: store.isQueuePaused)
    }

    // MARK: - Compact Pill Mode

    private var compactPillView: some View {
        let badgeTint: Color = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
        let statusLabel: String = store.isQueuePaused
            ? store.t(.queuePausedBadge)
            : (store.isQueueCommandVMonitorActive ? store.t(.queueReadyCommandV) : store.settings.shortcuts.pasteNextQueue.compactKeys)
        let statusTint: Color = store.isQueuePaused || !store.isQueueCommandVMonitorActive
            ? Color(nsColor: .systemOrange)
            : Color(nsColor: .systemGreen)
        return HStack(spacing: 8) {
            if store.isQueueRecording {
                KlipraStatusDot(color: .red, size: 7.5, isPulsing: true)
                    .frame(width: 14, height: 14)
            } else {
                Text("#1")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(badgeTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            if let head = queued.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(safePreviewTitle(for: head))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text("\(statusLabel) • \(store.tf(.pasteQueueLabel, queued.count))")
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(statusTint)
                }
            } else {
                Text(store.t(.queueRecordingBadge))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red)
            }

            Spacer(minLength: 4)

            if !queued.isEmpty {
                QueueMiniIconButton(
                    systemName: "forward.end.fill",
                    tooltip: store.t(.queueSkipNext),
                    disabled: false
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.skipNextQueuedItem()
                    }
                }
            }

            QueueMiniIconButton(
                systemName: "chevron.down",
                tooltip: store.tf(.pasteQueueLabel, queued.count),
                disabled: false
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                widgetState.isCompact = false
            }

            QueueMiniIconButton(
                systemName: "xmark",
                tooltip: store.t(.clearQueue),
                disabled: false
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                    store.clearPasteQueue()
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Expanded Floating Card Mode

    private var expandedCardView: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                    Image(systemName: "list.number")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                }
                .frame(width: 22, height: 22)

                Text(store.tf(.pasteQueueLabel, queued.count))
                    .font(.system(size: 12.5, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Spacer()

                // REC Toggle Pill
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.toggleQueueRecording()
                } label: {
                    HStack(spacing: 4) {
                        KlipraStatusDot(
                            color: store.isQueueRecording ? .red : .secondary.opacity(0.6),
                            size: 6,
                            isPulsing: store.isQueueRecording
                        )
                        .frame(width: 10, height: 10)
                        Text(store.t(store.isQueueRecording ? .queueRecordingBadge : .queueStartRecording))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(store.isQueueRecording ? Color.red.opacity(0.16) : Color.primary.opacity(0.07))
                    )
                    .foregroundStyle(store.isQueueRecording ? .red : .secondary)
                    .contentShape(Capsule())
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
                .klipraHoverEffect(brightness: 0.06)
                .help(store.t(.queueRecordTooltip))
                .accessibilityLabel(store.t(.queueRecordTooltip))
                .accessibilityValue(store.t(store.isQueueRecording ? .queueRecordingBadge : .queueStartRecording))
                .accessibilityAddTraits(store.isQueueRecording ? .isSelected : [])

                QueueMiniIconButton(
                    systemName: "chevron.up",
                    tooltip: store.t(.queueCollapseToPill),
                    disabled: false
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    widgetState.isCompact = true
                }

                QueueMiniIconButton(
                    systemName: "xmark",
                    tooltip: store.t(.clearQueue),
                    disabled: false
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.clearPasteQueue()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.025))

            Divider().opacity(0.45)

            // Queue Session Progress Bar (visible once at least 1 item pasted in this session)
            if store.queueSessionCompleted > 0 && !queued.isEmpty {
                let total = store.queueSessionCompleted + queued.count
                let progress = Double(store.queueSessionCompleted) / Double(max(1, total))
                let percent = Int(round(progress * 100))
                let progressTint = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
                HStack(spacing: 8) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(progressTint)
                                .frame(width: max(4, geo.size.width * progress))
                                .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: progress)
                        }
                    }
                    .frame(height: 4)

                    Text("\(store.queueSessionCompleted)/\(total) · \(percent)%")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(progressTint)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
            }

            if let head = queued.first {
                // Hero UP NEXT (#1) Card
                let headAccent = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
                let statusAccent = (store.isQueueCommandVMonitorActive && !store.isQueuePaused) ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("#1")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(headAccent, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                        Text(store.t(.queueUpNext))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(headAccent)

                        Spacer()

                        Text(store.isQueuePaused
                             ? store.t(.queuePausedBadge)
                             : (store.isQueueCommandVMonitorActive ? store.t(.queueReadyCommandV) : store.settings.shortcuts.pasteNextQueue.compactKeys))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(statusAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                statusAccent.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                            )
                    }

                    HStack(spacing: 8) {
                        miniPreviewBadge(for: head, size: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(safePreviewTitle(for: head))
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(2)
                            if let app = head.sourceAppName {
                                Text(app)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 4)

                        VStack(spacing: 4) {
                            QueueSkipNextButton(tooltip: store.t(.queueSkipNext)) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                    store.skipNextQueuedItem()
                                }
                            }
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                )
                .padding(.horizontal, 10)
                .padding(.top, 9)
                .id(head.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                // Upcoming Items (#2, #3, ...)
                if queued.count > 1 {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(queued.dropFirst().enumerated()), id: \.element.id) { offset, clip in
                                let displayIndex = offset + 2
                                FloatingQueueUpcomingRow(
                                    displayIndex: displayIndex,
                                    title: safePreviewTitle(for: clip),
                                    promoteTooltip: store.t(.queuePromoteFirst),
                                    removeTooltip: store.t(.removeFromQueue),
                                    badge: { miniPreviewBadge(for: clip, size: 22) },
                                    onPromote: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                            store.promoteQueuedItemToFront(clip.id)
                                        }
                                    },
                                    onRemove: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                            store.removeFromPasteQueue(clip.id)
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                }
            } else {
                // Recording ON, waiting for first copy
                VStack(spacing: 6) {
                    Image(systemName: "record.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(.red)
                    Text(store.t(.queueWidgetEmptyHint))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }

            if !queued.isEmpty && !store.isQueuePaused && !store.isQueueCommandVMonitorActive {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                    Text(store.t(.queueNeedAccessibilityHint))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button(store.t(.grantAccess)) {
                        PasteService.requestAccessibilityPermissionPrompt()
                        PasteService.openAccessibilitySettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.retryQueueCommandVMonitor()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(store.t(.refresh))
                    .accessibilityLabel(store.t(.refresh))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.11))
            }

            Spacer(minLength: 0)
            Divider().opacity(0.4)

            // Bottom Mini Toolbar
            HStack(spacing: 8) {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.toggleQueuePause()
                    }
                } label: {
                    Label(store.t(store.isQueuePaused ? .queueResumeToggle : .queuePauseToggle),
                          systemImage: store.isQueuePaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(store.isQueuePaused ? Color.orange : .secondary)
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
                .klipraHoverEffect(idleOpacity: 0.86, hoverOpacity: 1.0)
                .disabled(queued.isEmpty)
                .opacity(queued.isEmpty ? 0.40 : 1.0)

                Menu {
                    ForEach(QueueAfterPasteKey.allCases) { mode in
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            store.queueAfterPasteKey = mode
                        } label: {
                            Label(mode.badge, systemImage: store.queueAfterPasteKey == mode ? "checkmark" : "return")
                        }
                    }
                } label: {
                    Text("\(store.t(.queueAfterPasteLabel)) \(store.queueAfterPasteKey.badge)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(store.queueAfterPasteKey == .none ? .secondary : Color.accentColor)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer()

                QueueMiniIconButton(
                    systemName: "doc.on.doc.fill",
                    tooltip: store.t(.queueCopyAllMerged),
                    disabled: queued.isEmpty
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyAllRemainingQueuedItemsMerged()
                }

                QueueMiniIconButton(
                    systemName: "arrow.up.arrow.down",
                    tooltip: store.t(.queueReverseOrder),
                    disabled: queued.count < 2
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.reversePasteQueue()
                    }
                }

                QueueMiniIconButton(
                    systemName: "rectangle.stack",
                    tooltip: store.t(.notchTimelineButton),
                    disabled: false
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    onOpenTimeline()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
    }

    private func safePreviewTitle(for item: ClipItem) -> String {
        if store.settings.maskSensitiveTokens,
           (item.type == .text || item.type == .code),
           let raw = item.textContent,
           SensitiveContentDetector.isLikelySecret(raw) {
            return SensitiveContentDetector.maskedPreview(for: raw)
        }
        return item.displayTitle
    }

    @ViewBuilder
    private func miniPreviewBadge(for item: ClipItem, size: CGFloat) -> some View {
        if item.type == .color, let hex = item.colorHex, let c = Color(hex: hex) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(c)
                .frame(width: size, height: size)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8))
        } else if item.type == .image || item.type == .screenshot {
            ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } placeholder: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(item.type.accentColor.opacity(0.16))
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(item.type.accentColor)
                }
                .frame(width: size, height: size)
            }
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(item.type.accentColor.opacity(0.16))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(item.type.accentColor)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct QueueMiniIconButton: View {
    let systemName: String
    let tooltip: String
    let disabled: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isHovering && !disabled ? .primary : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(isHovering && !disabled ? Color.primary.opacity(0.09) : Color.clear)
                )
                .contentShape(Circle())
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
        .onHover { isHovering = $0 }
        .onChange(of: disabled) { _, isDisabled in
            if isDisabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

private struct FloatingQueueUpcomingRow<Badge: View>: View {
    let displayIndex: Int
    let title: String
    let promoteTooltip: String
    let removeTooltip: String
    @ViewBuilder let badge: () -> Badge
    let onPromote: () -> Void
    let onRemove: () -> Void

    @State private var isHoveringRow = false
    @State private var isHoveringPromote = false
    @State private var isHoveringRemove = false

    var body: some View {
        HStack(spacing: 7) {
            Text("#\(displayIndex)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 22)

            badge()

            Text(title)
                .font(.system(size: 11.5))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onPromote) {
                Image(systemName: "arrow.up.to.line")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isHoveringPromote ? Color.accentColor : .secondary)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle().fill(isHoveringPromote ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Circle())
                    .animation(KlipraMotion.hover, value: isHoveringPromote)
            }
            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
            .onHover { isHoveringPromote = $0 }
            .help(promoteTooltip)
            .accessibilityLabel(promoteTooltip)

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isHoveringRemove ? Color.red : .secondary)
                    .frame(width: 19, height: 19)
                    .background(
                        Circle().fill(isHoveringRemove ? Color.red.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Circle())
                    .animation(KlipraMotion.hover, value: isHoveringRemove)
            }
            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
            .onHover { isHoveringRemove = $0 }
            .help(removeTooltip)
            .accessibilityLabel(removeTooltip)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Color.primary.opacity(isHoveringRow ? 0.085 : 0.05),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(KlipraMotion.hover, value: isHoveringRow)
        .onHover { isHoveringRow = $0 }
        .onDisappear {
            isHoveringRow = false
            isHoveringPromote = false
            isHoveringRemove = false
        }
    }
}

private struct QueueSkipNextButton: View {
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "forward.end.fill")
                .font(.system(size: 10))
                .foregroundStyle(isHovering ? .primary : .secondary)
                .frame(width: 24, height: 22)
                .background(
                    Color.primary.opacity(isHovering ? 0.14 : 0.08),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}
