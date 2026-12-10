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
    private var cancellables: Set<AnyCancellable> = []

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
                panel.setFrame(target, display: true, animate: true)
            }
        }

        store.$previewClipID
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] clipID in
                if clipID != nil {
                    self?.show()
                } else {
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
        let panel = ensurePanel()
        let finalFrame = computeTargetFrame()

        if !panel.isVisible {
            var startFrame = finalFrame
            startFrame.origin.y -= 12
            panel.setFrame(startFrame, display: true)
            panel.alphaValue = 0.01
            panel.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().setFrame(finalFrame, display: true)
                panel.animator().alphaValue = 1.0
            }
        } else {
            panel.alphaValue = 1.0
            panel.makeKeyAndOrderFront(nil)
        }
        installKeyMonitor()
    }

    func hide() {
        visibilityToken += 1
        let expectedToken = visibilityToken
        removeKeyMonitor()
        guard let panel, panel.isVisible else { return }
        var endFrame = panel.frame
        endFrame.origin.y -= 8
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.13
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken, self.store.previewClipID == nil else { return }
                self.panel?.orderOut(nil)
                if let timelinePanel = NSApp.windows.first(where: { $0 is QuickPastePanel && $0.isVisible }) {
                    timelinePanel.makeKeyAndOrderFront(nil)
                }
            }
        })
    }

    private func ensurePanel() -> QuickPreviewPanel {
        if let panel { return panel }

        let rootView = QuickPreviewHostView()
            .environmentObject(store)

        let initialRect = NSRect(x: 0, y: 0, width: 720, height: 480)
        let newPanel = QuickPreviewPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .fullSizeContentView],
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
        let isEditingText = (panel?.firstResponder is NSTextView)
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        switch event.keyCode {
        case 53: // Escape -> Close preview
            store.previewClipID = nil
            return nil

        case 13: // Cmd+W -> Close preview panel
            if modifiers == .command {
                store.previewClipID = nil
                return nil
            }

        case 49: // Spacebar -> Toggle preview closed (unless typing title/text)
            if !isEditingText {
                store.previewClipID = nil
                return nil
            }

        case 123: // Left arrow -> Quick Look previous clip
            if !isEditingText {
                let prev = store.selectedClipID
                store.moveSelection(by: -1)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.previewClipID = store.selectedClipID
                }
                return nil
            }

        case 124: // Right arrow -> Quick Look next clip
            if !isEditingText {
                let prev = store.selectedClipID
                store.moveSelection(by: 1)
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

        case 8: // Cmd+C -> Copy previewed clip; Cmd+Shift+C -> Copy Plain Text / OCR
            if !isEditingText, let item = store.previewClip {
                if modifiers == .command {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyClipWithoutClosing(item, asPlainText: false)
                    return nil
                } else if modifiers == [.command, .shift] {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyClipWithoutClosing(item, asPlainText: true)
                    return nil
                }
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
                store.duplicateClip(item)
                store.previewClipID = store.selectedClipID
                return nil
            }

        case 14: // Cmd+E -> Toggle previewed clip in Paste Queue
            if modifiers == .command && !isEditingText, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.toggleInPasteQueue(item)
                return nil
            }

        case 24: // Cmd+= / Cmd++ -> Zoom In
            if modifiers == .command && !isEditingText {
                store.previewZoomEvent = (UUID(), 0.25)
                return nil
            }

        case 27: // Cmd+- -> Zoom Out
            if modifiers == .command && !isEditingText {
                store.previewZoomEvent = (UUID(), -0.25)
                return nil
            }

        case 29: // Cmd+0 -> Reset Zoom
            if modifiers == .command && !isEditingText {
                store.previewZoomEvent = (UUID(), 0)
                return nil
            }

        case 35: // Cmd+P -> Pin/Unpin
            if modifiers == .command, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.togglePin(item)
                return nil
            }

        case 51: // Cmd+Backspace -> Delete previewed clip and advance to next
            if modifiers == .command && !isEditingText, let item = store.previewClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                store.deleteClip(item)
                store.ensureValidSelection()
                store.previewClipID = store.selectedClipID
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

    var body: some View {
        Group {
            if let item = store.previewClip {
                ClipPreviewOverlay(item: item) {
                    store.previewClipID = nil
                }
                .id(item.id)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
