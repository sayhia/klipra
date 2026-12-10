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
        let panel = ensurePanel()
        let finalFrame = computeTargetFrame()

        if !panel.isVisible {
            var startFrame = finalFrame
            startFrame.origin.y -= 10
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
            panel.setFrame(finalFrame, display: true)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                panel.animator().alphaValue = 1
            }
        }
    }

    private func hide() {
        guard let panel, panel.isVisible else { return }
        var endFrame = panel.frame
        endFrame.origin.y -= 6
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.store.toastMessage == nil else { return }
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

    private func toastStyle(for message: String) -> (icon: String, tint: Color) {
        if store.isPaused && message == store.t(.toastPaused) {
            return ("pause.circle.fill", Color(hex: "#F59E0B") ?? .orange)
        }
        if message == store.t(.toastQueueRecordingOn) {
            return ("record.circle.fill", Color(hex: "#EF4444") ?? .red)
        }
        if message == store.t(.toastTransformFailed) || message == store.t(.toastBackupFailed) || message == store.t(.toastInvalidJSON) {
            return ("exclamationmark.triangle.fill", Color(hex: "#F43F5E") ?? .red)
        }
        if message == store.t(.toastQueueCleared) || message == store.t(.toastRemovedFromQueue) || message == store.t(.toastOCRNoText) {
            return ("minus.circle.fill", Color(hex: "#F59E0B") ?? .orange)
        }
        if message == store.t(.toastClipDeletedUndoHint) || message == store.t(.toastClearedUnpinned) || message == store.t(.toastClearedAll) {
            return ("trash.circle.fill", Color(hex: "#FB7185") ?? .red)
        }
        if message == store.t(.toastUndoRestored) {
            return ("arrow.uturn.backward.circle.fill", Color(hex: "#6366F1") ?? .indigo)
        }
        if message == store.t(.toastFiltersReset) || message == store.t(.toastShortcutsReset) {
            return ("arrow.counterclockwise.circle.fill", Color(hex: "#0EA5E9") ?? .cyan)
        }
        return ("checkmark.circle.fill", Color(hex: "#34D399") ?? .green)
    }

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            if let message = store.toastMessage {
                let style = toastStyle(for: message)
                HStack(spacing: 8.5) {
                    ZStack {
                        Circle()
                            .fill(style.tint.opacity(0.20))
                            .frame(width: 20, height: 20)
                        Image(systemName: style.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(style.tint)
                    }

                    Text(message)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.leading, 11)
                .padding(.trailing, 16)
                .padding(.vertical, 8.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.05, green: 0.05, blue: 0.075).opacity(0.94),
                                    Color(red: 0.09, green: 0.095, blue: 0.13).opacity(0.94)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.26), style.tint.opacity(0.36), Color.white.opacity(0.10)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                )
                .shadow(color: Color.black.opacity(0.42), radius: 14, y: 6)
                .shadow(color: style.tint.opacity(0.20), radius: 8, y: 2)
                .id(message)
                .transition(.scale(scale: 0.93).combined(with: .opacity))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: store.toastMessage)
    }
}
