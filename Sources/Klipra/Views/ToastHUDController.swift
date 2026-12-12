import AppKit
import Combine
import SwiftUI

final class ToastHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ToastHUDController: NSObject {
    private let store: ClipboardStore
    private var panel: ToastHUDPanel?
    private var cancellables: Set<AnyCancellable> = []
    private var visibilityToken: Int = 0

    init(store: ClipboardStore) {
        self.store = store
        super.init()

        store.$toastMessage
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
            let needsFade = panel.alphaValue < 0.99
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
        guard let panel, panel.isVisible else { return }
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
                guard let self, self.visibilityToken == expectedToken, self.store.toastMessage == nil else { return }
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
            rootView: ToastHUDView().environmentObject(store),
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
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func matchesFormatted(_ message: String, key: L10nKey) -> Bool {
        let template = store.t(key)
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
        if message == store.t(.toastPaused) {
            return ("pause.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == store.t(.toastQueueRecordingOn) {
            return ("record.circle.fill", Color(nsColor: .systemRed))
        }
        if message == store.t(.shortcutConflictToast) {
            return ("exclamationmark.triangle.fill", Color(nsColor: .systemOrange))
        }
        if message == store.t(.toastTransformFailed) || message == store.t(.toastBackupFailed) || message == store.t(.toastInvalidJSON) {
            return ("exclamationmark.triangle.fill", Color(nsColor: .systemRed))
        }
        if message == store.t(.toastQueueRecordingOff) {
            return ("stop.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == store.t(.toastQueueEmpty) {
            return ("tray.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == store.t(.toastQueueCleared) || message == store.t(.toastRemovedFromQueue) || message == store.t(.toastOCRNoText) {
            return ("minus.circle.fill", Color(nsColor: .systemOrange))
        }
        if message == store.t(.toastClipDeletedUndoHint) || message == store.t(.toastClearedUnpinned) || message == store.t(.toastClearedAll) || matchesFormatted(message, key: .toastBatchDeleted) {
            return ("trash.circle.fill", Color(nsColor: .systemRed))
        }
        if message == store.t(.toastUndoRestored) {
            return ("arrow.uturn.backward.circle.fill", Color(nsColor: .systemBlue))
        }
        if message == store.t(.toastFiltersReset) || message == store.t(.toastShortcutsReset) {
            return ("arrow.counterclockwise.circle.fill", Color(nsColor: .systemBlue))
        }
        if ClipSortOrder.allCases.contains(where: { message == store.t($0.l10nKey) }) {
            return ("arrow.up.arrow.down.circle.fill", Color(nsColor: .systemBlue))
        }
        if message == store.t(.toastNoDuplicatesFound) || message == store.t(.toastCacheAlreadyClean) {
            return ("info.circle.fill", Color(nsColor: .systemBlue))
        }
        return ("checkmark.circle.fill", Color(nsColor: .systemGreen))
    }

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            if let message = store.toastMessage {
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
                .padding(.trailing, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(white: 0.11).opacity(0.94))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.22), Color.white.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                )
                .shadow(color: Color.black.opacity(0.32), radius: 12, y: 4)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(message)
                .id(message)
                .transition(KlipraMotion.scaleFade(scale: 0.94, reduceMotion: reduceMotion))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.toastMessage)
    }
}
