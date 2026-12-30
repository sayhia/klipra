import AppKit
import Combine
import SwiftUI

final class QuickPreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class QuickPreviewPanelController: NSObject {
    private let store: ClipboardStore
    private var panel: QuickPreviewPanel?
    nonisolated(unsafe) private var keyMonitor: Any?
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    private var visibilityToken: Int = 0
    private var isDismissing: Bool = false
    private var cancellables: Set<AnyCancellable> = []

    nonisolated static let cancelEditingNotification = Notification.Name("klipra.quickPreviewCancelEditing")

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    init(store: ClipboardStore) {
        self.store = store
        super.init()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let target = self.computeTargetFrame()
                guard !NSEqualRects(panel.frame, target) else { return }
                if KlipraMotion.systemReduceMotion {
                    panel.setFrame(target, display: true, animate: false)
                } else {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.20
                        ctx.timingFunction = KlipraMotion.panelTimingFunction()
                        panel.animator().setFrame(target, display: true)
                    }
                }
            }
        }

        store.$previewClipID
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] clipID in
                if clipID != nil {
                    self?.show()
                } else if self?.store.previewClipID == nil {
                    self?.hide()
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func show() {
        guard store.previewClip != nil else {
            hide()
            return
        }
        visibilityToken += 1
        let wasDismissing = isDismissing
        isDismissing = false
        let panel = ensurePanel()
        let finalFrame = computeTargetFrame()

        let reduceMotion = KlipraMotion.systemReduceMotion
        if !panel.isVisible {
            var startFrame = finalFrame
            if !reduceMotion {
                startFrame.origin.y -= 12
            }
            panel.setFrame(startFrame, display: true)
            panel.alphaValue = 0.01
            panel.orderFrontRegardless()
            panel.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = reduceMotion ? 0.10 : 0.20
                ctx.timingFunction = KlipraMotion.panelTimingFunction()
                if !reduceMotion {
                    panel.animator().setFrame(finalFrame, display: true)
                }
                panel.animator().alphaValue = 1.0
            }
        } else {
            let activeScreen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            let switchedScreen = activeScreen != nil && panel.screen != activeScreen
            let needsRestoreAlpha = wasDismissing || panel.alphaValue < 0.99
            if switchedScreen || needsRestoreAlpha {
                let needsMove = switchedScreen || !NSEqualRects(panel.frame, finalFrame)
                if needsMove && reduceMotion {
                    panel.setFrame(finalFrame, display: true)
                }
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = reduceMotion ? 0.10 : 0.18
                    ctx.timingFunction = KlipraMotion.panelTimingFunction()
                    if needsMove && !reduceMotion {
                        panel.animator().setFrame(finalFrame, display: true)
                    }
                    panel.animator().alphaValue = 1.0
                }
            }
            panel.makeKeyAndOrderFront(nil)
        }
        installKeyMonitor()
    }

    func hide(instantForPaste: Bool = false) {
        visibilityToken += 1
        let expectedToken = visibilityToken
        removeKeyMonitor()
        guard let panel, panel.isVisible else {
            isDismissing = false
            return
        }
        if instantForPaste {
            isDismissing = false
            panel.alphaValue = 0.0
            panel.orderOut(nil)
            return
        }
        restoreFocusAfterDismiss()
        isDismissing = true
        let reduceMotion = KlipraMotion.systemReduceMotion
        var endFrame = panel.frame
        if !reduceMotion {
            endFrame.origin.y -= 8
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = reduceMotion ? KlipraMotion.panelReduceMotionDuration : KlipraMotion.panelCancelDismissDuration
            ctx.timingFunction = KlipraMotion.panelDismissTimingFunction()
            panel.animator().alphaValue = 0.0
            if !reduceMotion {
                panel.animator().setFrame(endFrame, display: true)
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken, self.store.previewClipID == nil else { return }
                self.isDismissing = false
                self.panel?.orderOut(nil)
            }
        })
    }

    private func restoreFocusAfterDismiss() {
        if let timelinePanel = NSApp.windows.first(where: { $0 is QuickPastePanel && $0.isVisible }) {
            timelinePanel.makeKeyAndOrderFront(nil)
            return
        }
        let otherKeyWindowVisible = NSApp.windows.contains {
            $0 !== panel && $0.isVisible && $0.canBecomeKey
        }
        if !otherKeyWindowVisible,
           NSApp.isActive,
           let prev = store.previouslyActiveApp,
           !prev.isTerminated,
           prev.bundleIdentifier != Bundle.main.bundleIdentifier {
            prev.activate(options: [])
        }
    }

    private func ensurePanel() -> QuickPreviewPanel {
        if let panel { return panel }

        let rootView = QuickPreviewHostView()
            .environmentObject(store)

        let initialRect = NSRect(x: 0, y: 0, width: 720, height: 480)
        let newPanel = QuickPreviewPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = makeIsolatedHostingContainer(rootView: rootView, frame: initialRect)

        self.panel = newPanel
        return newPanel
    }

    private func computeTargetFrame() -> NSRect {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = screen?.visibleFrame else {
            return NSRect(x: 200, y: 200, width: 720, height: 480)
        }

        let maxSafeWidth = max(420, visibleFrame.width - 32)
        let width = min(max(visibleFrame.width - 120, min(560, maxSafeWidth)), min(maxSafeWidth, 760))
        let height: CGFloat
        let y: CGFloat

        // Reserve space for the bottom Quick Paste timeline ONLY when it is actually visible on this screen
        let visibleTimeline = NSApp.windows.first { win in
            win is QuickPastePanel && win.isVisible && win.frame.intersects(visibleFrame)
        }
        if let timeline = visibleTimeline {
            let timelineReserve = (timeline.frame.maxY - visibleFrame.minY) + 18
            let topMargin: CGFloat = 40
            let availableAboveTimeline = visibleFrame.height - timelineReserve - topMargin
            if availableAboveTimeline >= 360 {
                height = min(availableAboveTimeline, 500)
                y = visibleFrame.minY + timelineReserve + (availableAboveTimeline - height) / 2
            } else {
                height = min(visibleFrame.height - 80, 480)
                y = visibleFrame.midY - height / 2
            }
        } else {
            height = min(visibleFrame.height - 96, 520)
            y = visibleFrame.midY - height / 2
        }

        let x = visibleFrame.midX - width / 2
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible, let panel = self.panel, panel.isKeyWindow else {
                return event
            }
            return self.handleKeyDown(event)
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        if let textView = panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
            return event
        }
        let isEditingText = (panel?.firstResponder is NSTextView)
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let shortcuts = store.settings.shortcuts

        if shortcuts.quickPreview.matches(event), (!isEditingText || shortcuts.quickPreview.carbonModifiers != 0) {
            store.previewClipID = nil
            return nil
        }
        let actionAnim = KlipraMotion.snappy(reduceMotion: KlipraMotion.systemReduceMotion)
        if shortcuts.pinClip.matches(event), (!isEditingText || shortcuts.pinClip.carbonModifiers != 0), let item = store.previewClip {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(actionAnim) {
                store.togglePin(item)
            }
            return nil
        }
        if shortcuts.enqueueClip.matches(event), (!isEditingText || shortcuts.enqueueClip.carbonModifiers != 0), let item = store.previewClip {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(actionAnim) {
                store.toggleInPasteQueue(item)
            }
            return nil
        }
        if shortcuts.copyPlainText.matches(event), !isEditingText, let item = store.previewClip {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            store.copyClipWithoutClosing(item, asPlainText: true)
            return nil
        }
        if shortcuts.deleteClip.matches(event), !isEditingText, let item = store.previewClip {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(actionAnim) {
                store.deleteClip(item)
                store.ensureValidSelection()
                store.previewClipID = store.selectedClipID
            }
            return nil
        }
        if shortcuts.undoDelete.matches(event), !isEditingText, store.canUndoDelete {
            var restored = false
            withAnimation(actionAnim) {
                restored = store.undoLastDelete()
                if restored {
                    store.previewClipID = store.selectedClipID
                }
            }
            if restored {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                return nil
            }
        }

        switch event.keyCode {
        case 53: // Escape -> Exit inline editing first (even if text editor lost focus), otherwise close preview
            if isEditingText || store.isPreviewInlineEditing {
                NotificationCenter.default.post(name: Self.cancelEditingNotification, object: nil)
                panel?.makeFirstResponder(nil)
            } else {
                store.previewClipID = nil
            }
            return nil

        case 13: // Cmd+W -> Close preview panel
            if modifiers == .command {
                store.previewClipID = nil
                return nil
            }

        case 123: // Left arrow (Cmd+Left jumps to first)
            if !isEditingText {
                let prev = store.selectedClipID
                if modifiers == .command {
                    store.jumpToEdge(first: true)
                } else {
                    store.moveSelection(by: -1)
                }
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 124: // Right arrow (Cmd+Right jumps to last)
            if !isEditingText {
                let prev = store.selectedClipID
                if modifiers == .command {
                    store.jumpToEdge(first: false)
                } else {
                    store.moveSelection(by: 1)
                }
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 115: // Home -> Jump to first clip in preview
            if !isEditingText {
                let prev = store.selectedClipID
                store.jumpToEdge(first: true)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 119: // End -> Jump to last clip in preview
            if !isEditingText {
                let prev = store.selectedClipID
                store.jumpToEdge(first: false)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 36, 76: // Return -> Paste currently previewed clip (unless editing text)
            if !isEditingText, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                let plain = modifiers.contains(.shift)
                store.pasteClip(item, asPlainText: plain)
                return nil
            }

        case 8: // Cmd+C -> Copy previewed clip (copyPlainText handled dynamically above)
            if !isEditingText, modifiers == .command, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.copyClipWithoutClosing(item, asPlainText: false)
                return nil
            }

        case 1: // Cmd+S -> Save / Export previewed clip to disk
            if modifiers == .command && !isEditingText, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                if item.type == .image || item.type == .screenshot {
                    store.saveImageToDisk(item)
                } else {
                    store.exportSingleClipToFile(item)
                }
                return nil
            }

        case 2: // Cmd+D -> Duplicate previewed clip & switch preview to the new copy
            if modifiers == .command && !isEditingText, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.snappy(reduceMotion: KlipraMotion.systemReduceMotion)) {
                    store.duplicateClip(item)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 24, 69: // Cmd+= / Cmd++ / Numpad + -> Zoom In (images/screenshots only)
            if (modifiers == .command || modifiers == [.command, .shift]) && !isEditingText,
               let type = store.previewClip?.type, type == .image || type == .screenshot {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.previewZoomEvent = (UUID(), 0.25)
                return nil
            }

        case 27, 78: // Cmd+- / Numpad - -> Zoom Out (images/screenshots only)
            if modifiers == .command && !isEditingText,
               let type = store.previewClip?.type, type == .image || type == .screenshot {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.previewZoomEvent = (UUID(), -0.25)
                return nil
            }

        case 29, 82: // Cmd+0 / Numpad 0 -> Reset Zoom (images/screenshots only)
            if modifiers == .command && !isEditingText,
               let type = store.previewClip?.type, type == .image || type == .screenshot {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.previewZoomEvent = (UUID(), 0)
                return nil
            }

        default:
            break
        }

        return event
    }
}

private struct QuickPreviewHostView: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let item = store.previewClip {
                ClipPreviewOverlay(item: item) {
                    store.previewClipID = nil
                }
                .id(item.id)
                .transition(.opacity)
            } else {
                Color.clear
            }
        }
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: store.previewClipID)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
