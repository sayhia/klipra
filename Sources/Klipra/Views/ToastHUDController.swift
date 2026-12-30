import AppKit
import Combine
import SwiftUI

final class ToastHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ToastHUDController: NSObject {
    private let toastState: KlipraToastState
    private var panel: ToastHUDPanel?
    private var cancellables: Set<AnyCancellable> = []
    private var visibilityToken: Int = 0
    private var isDismissing: Bool = false

    init(store: ClipboardStore) {
        self.toastState = store.toastState
        super.init()

        toastState.$message
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                if let message, !message.isEmpty {
                    self?.show(message: message)
                } else {
                    self?.hide()
                }
            }
            .store(in: &cancellables)
    }

    private func show(message: String) {
        visibilityToken += 1
        let wasDismissing = isDismissing
        isDismissing = false
        let panel = ensurePanel()
        let finalFrame = computeTargetFrame()
        let reduceMotion = KlipraMotion.systemReduceMotion

        if !panel.isVisible {
            var startFrame = finalFrame
            if !reduceMotion { startFrame.origin.y -= 10 }
            panel.setFrame(startFrame, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = reduceMotion ? 0.12 : 0.22
                ctx.timingFunction = KlipraMotion.panelTimingFunction()
                if !reduceMotion {
                    panel.animator().setFrame(finalFrame, display: true)
                }
                panel.animator().alphaValue = 1
            }
        } else {
            let needsMove = !NSEqualRects(panel.frame, finalFrame)
            let needsFade = wasDismissing || panel.alphaValue < 0.99
            guard needsMove || needsFade else { return }
            if needsMove && reduceMotion {
                panel.setFrame(finalFrame, display: true)
                guard needsFade else { return }
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = reduceMotion ? 0.10 : 0.16
                ctx.timingFunction = KlipraMotion.panelTimingFunction()
                if needsMove && !reduceMotion {
                    panel.animator().setFrame(finalFrame, display: true)
                }
                if needsFade {
                    panel.animator().alphaValue = 1
                }
            }
        }
    }

    private func hide() {
        visibilityToken += 1
        let expectedToken = visibilityToken
        guard let panel, panel.isVisible else {
            isDismissing = false
            return
        }
        isDismissing = true
        let reduceMotion = KlipraMotion.systemReduceMotion
        var endFrame = panel.frame
        if !reduceMotion { endFrame.origin.y -= 6 }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = reduceMotion ? 0.10 : 0.16
            ctx.timingFunction = KlipraMotion.panelDismissTimingFunction()
            panel.animator().alphaValue = 0
            if !reduceMotion {
                panel.animator().setFrame(endFrame, display: true)
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken, self.toastState.message == nil else { return }
                self.isDismissing = false
                self.panel?.orderOut(nil)
            }
        })
    }

    private func ensurePanel() -> ToastHUDPanel {
        if let panel { return panel }

        let initialRect = NSRect(x: 0, y: 0, width: 480, height: 68)
        let newPanel = ToastHUDPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.ignoresMouseEvents = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = makeIsolatedHostingContainer(
            rootView: ToastHUDView(toastState: toastState),
            frame: initialRect
        )

        self.panel = newPanel
        return newPanel
    }

    private func computeTargetFrame() -> NSRect {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = screen?.visibleFrame else {
            return NSRect(x: 200, y: 80, width: 480, height: 68)
        }

        let width: CGFloat = min(480, max(280, visibleFrame.width - 32))
        let height: CGFloat = 68
        let x = visibleFrame.midX - width / 2

        let timelineOnSameScreen = NSApp.windows.first { win in
            win is QuickPastePanel && win.isVisible && win.frame.intersects(visibleFrame)
        }
        let targetY: CGFloat
        if let timeline = timelineOnSameScreen {
            targetY = timeline.frame.maxY + 14
        } else {
            targetY = visibleFrame.minY + 38
        }
        let y = min(targetY, visibleFrame.maxY - height - 24)
        return NSRect(x: x, y: y, width: width, height: height)
    }
}

private struct ToastHUDView: View {
    @ObservedObject var toastState: KlipraToastState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private func t(_ key: L10nKey) -> String {
        L10n.string(key, language: toastState.language)
    }

    private func matchesFormatted(_ message: String, key: L10nKey) -> Bool {
        let template = t(key)
        let token = template.contains("%lld") ? "%lld" : (template.contains("%d") ? "%d" : nil)
        guard let token, let range = template.range(of: token) else { return false }
        let prefix = template[..<range.lowerBound]
        let suffix = template[range.upperBound...]
        guard message.hasPrefix(prefix), message.hasSuffix(suffix), message.count > prefix.count + suffix.count else {
            return false
        }
        let start = message.index(message.startIndex, offsetBy: prefix.count)
        let end = message.index(message.endIndex, offsetBy: -suffix.count)
        return message[start..<end].allSatisfy { $0.isASCII && $0.isNumber }
    }

    private func toastStyle(for message: String) -> (icon: String, tint: Color) {
        if message == t(.toastPaused) {
            return ("pause.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == t(.toastQueueRecordingOn) {
            return ("record.circle.fill", Color(nsColor: .systemRed))
        }
        if message == t(.shortcutConflictToast) {
            return ("exclamationmark.triangle.fill", Color(nsColor: .systemOrange))
        }
        if message == t(.toastTransformFailed) || message == t(.toastBackupFailed) || message == t(.toastInvalidJSON) {
            return ("exclamationmark.triangle.fill", Color(nsColor: .systemRed))
        }
        if message == t(.toastQueueRecordingOff) {
            return ("stop.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == t(.toastQueueEmpty) {
            return ("tray.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == t(.toastQueueCleared) || message == t(.toastRemovedFromQueue) || message == t(.toastOCRNoText) {
            return ("minus.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == t(.toastClipDeletedUndoHint) || message == t(.toastClearedUnpinned) || message == t(.toastClearedAll) || matchesFormatted(message, key: .toastBatchDeleted) {
            return ("trash.circle.fill", Color(nsColor: .systemRed))
        }
        if message == t(.toastUndoRestored) {
            return ("arrow.uturn.backward.circle.fill", Color(nsColor: .systemBlue))
        }
        if message == t(.toastFiltersReset) || message == t(.toastShortcutsReset) {
            return ("arrow.counterclockwise.circle.fill", Color(nsColor: .systemBlue))
        }
        if ClipSortOrder.allCases.contains(where: { message == t($0.l10nKey) }) {
            return ("arrow.up.arrow.down.circle.fill", Color(nsColor: .systemBlue))
        }
        if message == t(.toastNoDuplicatesFound) || message == t(.toastCacheAlreadyClean) {
            return ("info.circle.fill", Color(nsColor: .systemBlue))
        }
        return ("checkmark.circle.fill", Color(nsColor: .systemGreen))
    }

    var body: some View {
        let highContrast = colorSchemeContrast == .increased
        HStack {
            Spacer(minLength: 0)
            if let message = toastState.message {
                let style = toastStyle(for: message)
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(style.tint.opacity(0.18))
                            .frame(width: 20, height: 20)
                        Image(systemName: style.icon)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(style.tint)
                            .symbolEffect(.bounce, value: reduceMotion ? "" : message)
                    }
                    .accessibilityHidden(true)

                    Text(message)
                        .font(.system(size: 12.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.leading, 9)
                .padding(.trailing, 15)
                .padding(.vertical, 7.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(red: 0.075, green: 0.078, blue: 0.092).opacity(highContrast || reduceTransparency ? 1.0 : 0.94))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: highContrast
                                    ? [Color.white.opacity(0.45), Color.white.opacity(0.28)]
                                    : [Color.white.opacity(0.20), Color.white.opacity(0.06)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: highContrast ? 1.1 : 0.75
                        )
                )
                .shadow(color: Color.black.opacity(0.36), radius: 14, y: 5)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(message)
                .id(message)
                .transition(KlipraMotion.scaleFade(scale: 0.94, reduceMotion: reduceMotion))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: toastState.message)
    }
}
