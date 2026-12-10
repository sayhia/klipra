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
    private var cancellables: Set<AnyCancellable> = []

    init(store: ClipboardStore, onOpenTimeline: @escaping () -> Void) {
        self.store = store
        self.onOpenTimeline = onOpenTimeline
        super.init()

        Publishers.CombineLatest4(
            store.$pasteQueueIDs,
            store.$isQueueRecording,
            widgetState.$isCompact,
            store.$isQueueCommandVMonitorActive
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] ids, recording, compact, tapActive in
            self?.syncVisibilityAndSize(
                hasItems: !ids.isEmpty,
                isRecording: recording,
                isCompact: compact,
                itemCount: ids.count,
                tapActive: tapActive
            )
        }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let clamped = self.clampedFrame(panel.frame)
                panel.setFrame(clamped, display: true)
            }
            .store(in: &cancellables)
    }

    private func syncVisibilityAndSize(hasItems: Bool, isRecording: Bool, isCompact: Bool, itemCount: Int, tapActive: Bool) {
        let shouldShow = hasItems || isRecording
        if shouldShow {
            visibilityToken += 1
            let panel = ensurePanel()
            let targetHeight = computeHeight(isCompact: isCompact, itemCount: itemCount, tapActive: tapActive)
            resizePanelKeepingTopRight(panel, width: 312, height: targetHeight)
            if !panel.isVisible {
                let finalFrame = panel.frame
                var startFrame = finalFrame
                startFrame.origin.x += 12
                panel.setFrame(startFrame, display: true)
                panel.alphaValue = 0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.22
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    panel.animator().setFrame(finalFrame, display: true)
                    panel.animator().alphaValue = 1
                }
            } else {
                panel.alphaValue = 1
            }
        } else {
            hide()
        }
    }

    private func computeHeight(isCompact: Bool, itemCount: Int, tapActive: Bool) -> CGFloat {
        if isCompact {
            return 56
        }
        let needsPermissionBanner = itemCount > 0 && !tapActive
        let permissionBonus: CGFloat = needsPermissionBanner ? 48 : 0
        if itemCount == 0 {
            return 162
        }
        let upcomingCount = max(0, min(itemCount - 1, 4))
        return min(176 + CGFloat(upcomingCount) * 38 + permissionBonus, 396)
    }

    private func hide() {
        visibilityToken += 1
        let expectedToken = visibilityToken
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken,
                      self.store.pasteQueueIDs.isEmpty && !self.store.isQueueRecording else { return }
                self.panel?.orderOut(nil)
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

    private func resizePanelKeepingTopRight(_ panel: NSPanel, width: CGFloat, height: CGFloat) {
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
        let topY = frame.maxY
        frame.size = NSSize(width: width, height: height)
        frame.origin.y = topY - height
        let clamped = clampedFrame(frame)
        panel.setFrame(clamped, display: true, animate: true)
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
    @ObservedObject var widgetState: PasteQueueWidgetState
    let onOpenTimeline: () -> Void
    @State private var recPulse: Bool = false

    private var queued: [ClipItem] {
        store.queuedClips
    }

    private var borderTint: Color {
        if store.isQueueRecording { return .red }
        if store.isQueuePaused { return Color(hex: "#F59E0B") ?? .orange }
        return Color(hex: "#10B981") ?? .green
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)

            if widgetState.isCompact {
                compactPillView
            } else {
                expandedCardView
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), borderTint.opacity(0.45), borderTint.opacity(0.25)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.2
                )
        )
        .animation(.spring(response: 0.24, dampingFraction: 0.84), value: store.pasteQueueIDs)
        .animation(.easeOut(duration: 0.16), value: store.isQueueRecording)
        .animation(.easeOut(duration: 0.16), value: store.isQueuePaused)
        .onAppear {
            if store.isQueueRecording {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    recPulse = true
                }
            } else {
                recPulse = false
            }
        }
        .onChange(of: store.isQueueRecording) { _, recording in
            if recording {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    recPulse = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.15)) {
                    recPulse = false
                }
            }
        }
    }

    // MARK: - Compact Pill Mode

    private var compactPillView: some View {
        HStack(spacing: 8) {
            if store.isQueueRecording {
                ZStack {
                    Circle()
                        .fill(Color.red.opacity(recPulse ? 0.06 : 0.45))
                        .frame(width: recPulse ? 14 : 8, height: recPulse ? 14 : 8)
                    Circle()
                        .fill(Color.red)
                        .frame(width: 7.5, height: 7.5)
                }
                .frame(width: 14, height: 14)
            } else {
                Text("#1")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Color(hex: "#10B981") ?? .green, in: Capsule())
            }

            if let head = queued.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(head.displayTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text("\(store.t(.queueReadyCommandV)) • \(store.tf(.pasteQueueLabel, queued.count))")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Color(hex: "#10B981") ?? .green)
                }
            } else {
                Text(store.t(.queueRecordingBadge))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red)
            }

            Spacer(minLength: 4)

            if !queued.isEmpty {
                Button {
                    store.skipNextQueuedItem()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 10.5))
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(store.t(.queueSkipNext))
            }

            Button {
                widgetState.isCompact = false
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                store.clearPasteQueue()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .help(store.t(.clearQueue))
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
                        .fill(Color(hex: "#10B981") ?? .green)
                    Image(systemName: "list.number")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 22, height: 22)

                Text(store.tf(.pasteQueueLabel, queued.count))
                    .font(.system(size: 12.5, weight: .bold))
                    .contentTransition(.numericText())

                Spacer()

                // REC Toggle Pill
                Button {
                    store.toggleQueueRecording()
                } label: {
                    HStack(spacing: 4) {
                        ZStack {
                            if store.isQueueRecording {
                                Circle()
                                    .fill(Color.red.opacity(recPulse ? 0.05 : 0.45))
                                    .frame(width: recPulse ? 11 : 6, height: recPulse ? 11 : 6)
                            }
                            Circle()
                                .fill(store.isQueueRecording ? Color.red : Color.secondary.opacity(0.6))
                                .frame(width: 6, height: 6)
                        }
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
                }
                .buttonStyle(.plain)
                .help(store.t(.queueRecordTooltip))

                Button {
                    widgetState.isCompact = true
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    store.clearPasteQueue()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .help(store.t(.clearQueue))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                LinearGradient(
                    colors: [borderTint.opacity(0.10), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Divider().opacity(0.45)

            // Queue Session Progress Bar (visible once at least 1 item pasted in this session)
            if store.queueSessionCompleted > 0 && !queued.isEmpty {
                let total = store.queueSessionCompleted + queued.count
                let progress = Double(store.queueSessionCompleted) / Double(max(1, total))
                let percent = Int(round(progress * 100))
                HStack(spacing: 8) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(Color(hex: "#10B981") ?? .green)
                                .frame(width: max(4, geo.size.width * progress))
                        }
                    }
                    .frame(height: 4)

                    Text("\(store.queueSessionCompleted)/\(total) · \(percent)%")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#10B981") ?? .green)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
            }

            if let head = queued.first {
                // Hero UP NEXT (#1) Card
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("#1")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color(hex: "#10B981") ?? .green, in: Capsule())

                        Text(store.t(.queueUpNext))
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#10B981") ?? .green)

                        Spacer()

                        Text(store.isQueuePaused
                             ? store.t(.queuePausedBadge)
                             : (store.isQueueCommandVMonitorActive ? store.t(.queueReadyCommandV) : "⌃⌘P"))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(store.isQueuePaused ? .secondary : (store.isQueueCommandVMonitorActive ? (Color(hex: "#10B981") ?? .green) : .orange))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                (store.isQueuePaused ? Color.secondary : (store.isQueueCommandVMonitorActive ? (Color(hex: "#10B981") ?? .green) : Color.orange)).opacity(0.14),
                                in: Capsule()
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
                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                store.skipNextQueuedItem()
                            } label: {
                                Image(systemName: "forward.end.fill")
                                    .font(.system(size: 10))
                                    .frame(width: 24, height: 22)
                                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help(store.t(.queueSkipNext))
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill((Color(hex: "#10B981") ?? .green).opacity(0.11))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder((Color(hex: "#10B981") ?? .green).opacity(0.35), lineWidth: 1)
                )
                .padding(.horizontal, 10)
                .padding(.top, 9)
                .id(head.id)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                // Upcoming Items (#2, #3, ...)
                if queued.count > 1 {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(Array(queued.dropFirst().enumerated()), id: \.element.id) { offset, clip in
                                let displayIndex = offset + 2
                                HStack(spacing: 7) {
                                    Text("#\(displayIndex)")
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22)

                                    miniPreviewBadge(for: clip, size: 22)

                                    Text(safePreviewTitle(for: clip))
                                        .font(.system(size: 11.5))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    Button {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        store.promoteQueuedItemToFront(clip.id)
                                    } label: {
                                        Image(systemName: "arrow.up.to.line")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 20, height: 20)
                                    }
                                    .buttonStyle(.plain)
                                    .help(store.t(.queuePromoteFirst))

                                    Button {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        store.removeFromPasteQueue(clip.id)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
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
                        store.retryQueueCommandVMonitor()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(store.t(.refresh))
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
                    store.toggleQueuePause()
                } label: {
                    Label(store.t(store.isQueuePaused ? .queueResumeToggle : .queuePauseToggle),
                          systemImage: store.isQueuePaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(store.isQueuePaused ? Color.orange : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(queued.isEmpty)

                Menu {
                    ForEach(QueueAfterPasteKey.allCases) { mode in
                        Button {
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
                    store.reversePasteQueue()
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
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8))
        } else if (item.type == .image || item.type == .screenshot),
                  let thumb = store.storage.loadThumbnail(item: item) {
            Image(nsImage: thumb)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(isHovering && !disabled ? Color.primary.opacity(0.09) : Color.clear)
                )
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
        .onHover { isHovering = $0 }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}
