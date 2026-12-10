import AppKit
import Combine
import SwiftUI

final class QuickPastePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class QuickPastePanelController: NSObject {
    private let store: ClipboardStore
    private let onToggleNotch: () -> Void
    private let onOpenSettings: () -> Void
    private var panel: QuickPastePanel?
    nonisolated(unsafe) private var keyMonitor: Any?
    nonisolated(unsafe) private var scrollMonitor: Any?
    nonisolated(unsafe) private var globalClickMonitor: Any?
    private var lastShownAt: Date = .distantPast
    private var scrollAccumulator: CGFloat = 0
    private var lastDiscreteScrollAt: Date = .distantPast
    private var visibilityToken: Int = 0
    private var cancellables: Set<AnyCancellable> = []
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    init(
        store: ClipboardStore,
        onToggleNotch: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.store = store
        self.onToggleNotch = onToggleNotch
        self.onOpenSettings = onOpenSettings
        super.init()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                self.positionOnActiveScreen(panel)
            }
        }

        store.$settings
            .map(\.cardDensity)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                self.positionOnActiveScreen(panel, animated: true)
            }
            .store(in: &cancellables)
    }

    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = scrollMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = globalClickMonitor { NSEvent.removeMonitor(monitor) }
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        visibilityToken += 1
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            store.previouslyActiveApp = front
        }

        let panel = ensurePanel()
        positionOnActiveScreen(panel)

        store.ensureValidSelection()
        lastShownAt = Date()

        let finalFrame = panel.frame
        var startFrame = finalFrame
        startFrame.origin.y -= 16
        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0.01
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.21
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().alphaValue = 1.0
            panel.animator().setFrame(finalFrame, display: true)
        }

        installMonitors()
    }

    func hide() {
        visibilityToken += 1
        let expectedToken = visibilityToken
        removeMonitors()
        store.previewClipID = nil
        store.clearMultiSelection()
        guard let panel, panel.isVisible else { return }
        var endFrame = panel.frame
        endFrame.origin.y -= 8
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.13
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityToken == expectedToken, let panel = self.panel else { return }
                panel.orderOut(nil)
            }
        })
    }

    private func ensurePanel() -> QuickPastePanel {
        if let panel { return panel }

        let rootView = QuickPasteTimelineView(
            onToggleNotch: onToggleNotch,
            onOpenSettings: { [weak self] in
                self?.hide()
                self?.onOpenSettings()
            },
            onDismiss: { [weak self] in
                self?.hide()
            }
        )
        .environmentObject(store)

        let initialRect = NSRect(x: 0, y: 0, width: 1180, height: 360)
        let newPanel = QuickPastePanel(
            contentRect: initialRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovableByWindowBackground = false
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = makeIsolatedHostingContainer(rootView: rootView, frame: initialRect)

        self.panel = newPanel
        return newPanel
    }

    private func positionOnActiveScreen(_ panel: NSPanel, animated: Bool = false) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = screen?.visibleFrame else { return }

        let horizontalMargin: CGFloat = 18
        let bottomMargin: CGFloat = 16
        let maxSafeWidth = max(480, visibleFrame.width - 16)
        let width = min(max(visibleFrame.width - horizontalMargin * 2, min(760, maxSafeWidth)), min(maxSafeWidth, 1560))
        let height: CGFloat = min(store.settings.cardDensity.cardHeight + 132, max(260, visibleFrame.height - bottomMargin - 24))

        let x = visibleFrame.midX - width / 2
        let y = visibleFrame.minY + bottomMargin
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true, animate: animated)
    }

    // MARK: - Event Monitors (Keyboard, Scroll Wheel & Click-Outside)

    private func installMonitors() {
        removeMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible, let panel = self.panel, panel.isKeyWindow else { return event }
            return self.handleKeyDown(event)
        }

        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.isVisible else { return event }
            return self.handleScrollWheel(event)
        }

        // Dismiss when clicking outside Klipra's panels (after a brief grace period so launch clicks don't dismiss it)
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible, let panel = self.panel else { return }
                guard Date().timeIntervalSince(self.lastShownAt) > 0.6 else { return }
                let mouse = NSEvent.mouseLocation
                let insideAnyVisibleKlipraWindow = NSApp.windows.contains {
                    $0.isVisible && $0.frame.contains(mouse)
                }
                if !panel.frame.contains(mouse) && !insideAnyVisibleKlipraWindow {
                    self.hide()
                }
            }
        }
    }

    private func removeMonitors() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let sMonitor = scrollMonitor {
            NSEvent.removeMonitor(sMonitor)
            scrollMonitor = nil
        }
        if let clickMonitor = globalClickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            globalClickMonitor = nil
        }
        scrollAccumulator = 0
    }

    private func handleScrollWheel(_ event: NSEvent) -> NSEvent? {
        guard let panel, event.window === panel else { return event }
        // Don't hijack scrolling when Quick Preview modal is open
        guard store.previewClipID == nil else { return event }

        // Keep top toolbar horizontal filter bar scrollable independently
        let topToolbarHeight: CGFloat = 54
        if event.locationInWindow.y >= panel.frame.height - topToolbarHeight {
            return event
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let dominantDelta = abs(dx) > abs(dy) ? dx : dy

        if event.phase == .ended || event.phase == .cancelled {
            scrollAccumulator = 0
            return nil
        }

        guard abs(dominantDelta) > 0.01 else { return nil }

        if !event.hasPreciseScrollingDeltas {
            // Discrete mouse scroll wheel: each notch switches one card left/right
            let now = Date()
            guard now.timeIntervalSince(lastDiscreteScrollAt) >= 0.055 else {
                return nil
            }
            lastDiscreteScrollAt = now
            let step = dominantDelta < 0 ? 1 : -1
            let prev = store.selectedClipID
            store.moveSelection(by: step)
            if store.selectedClipID != prev {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            return nil
        }

        // Continuous trackpad / Magic Mouse: ignore momentum tail to prevent overshooting
        if !event.momentumPhase.isEmpty {
            return nil
        }

        scrollAccumulator += dominantDelta
        let threshold: CGFloat = 38
        if abs(scrollAccumulator) >= threshold {
            let step = scrollAccumulator < 0 ? 1 : -1
            let prev = store.selectedClipID
            store.moveSelection(by: step)
            if store.selectedClipID != prev {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            scrollAccumulator = 0
        }
        return nil
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let isEditingTextField = (panel?.firstResponder is NSTextView)
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        switch event.keyCode {
        case 53: // Escape: close preview -> clear multi-select -> clear search -> hide timeline
            if store.previewClipID != nil {
                store.previewClipID = nil
            } else if !store.multiSelectedClipIDs.isEmpty {
                store.clearMultiSelection()
            } else if !store.searchQuery.isEmpty {
                store.searchQuery = ""
            } else {
                hide()
            }
            return nil

        case 13: // Cmd+W -> Close timeline panel
            if modifiers == .command {
                hide()
                return nil
            }

        case 125: // Down arrow while typing in Search -> focus card deck for immediate keyboard navigation
            if isEditingTextField {
                panel?.makeFirstResponder(nil)
                return nil
            }

        case 0: // Cmd+A -> Select all visible cards (when not editing search text)
            if modifiers == .command && !isEditingTextField {
                store.selectAllFiltered()
                return nil
            }

        case 48: // Tab / Shift+Tab -> Cycle filter tabs
            if !isEditingTextField {
                let isReverse = modifiers.contains(.shift)
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.cycleFilter(forward: !isReverse)
                return nil
            }

        case 123: // Left arrow (Cmd+Left jumps to first)
            if !isEditingTextField || store.searchQuery.isEmpty {
                let prev = store.selectedClipID
                if modifiers == .command {
                    store.jumpToEdge(first: true)
                } else {
                    store.moveSelection(by: -1)
                }
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 124: // Right arrow (Cmd+Right jumps to last)
            if !isEditingTextField || store.searchQuery.isEmpty {
                let prev = store.selectedClipID
                if modifiers == .command {
                    store.jumpToEdge(first: false)
                } else {
                    store.moveSelection(by: 1)
                }
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 115: // Home -> first card
            if !isEditingTextField {
                let prev = store.selectedClipID
                store.jumpToEdge(first: true)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 119: // End -> last card
            if !isEditingTextField {
                let prev = store.selectedClipID
                store.jumpToEdge(first: false)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 116: // PageUp -> Jump 4 cards left
            if !isEditingTextField {
                let prev = store.selectedClipID
                store.moveSelection(by: -4)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 121: // PageDown -> Jump 4 cards right
            if !isEditingTextField {
                let prev = store.selectedClipID
                store.moveSelection(by: 4)
                if store.selectedClipID != prev {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                return nil
            }

        case 8: // Cmd+C -> Copy selected clip without closing Timeline; Cmd+Shift+C -> Copy as Plain Text / OCR
            if !isEditingTextField, let selected = store.selectedClip {
                if modifiers == .command {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyClipWithoutClosing(selected, asPlainText: false)
                    return nil
                } else if modifiers == [.command, .shift] {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyClipWithoutClosing(selected, asPlainText: true)
                    return nil
                }
            }

        case 15: // Cmd+Shift+R -> Reset all active filters cleanly
            if modifiers == [.command, .shift] {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.resetAllFilters()
                store.showToast(store.t(.toastFiltersReset))
                return nil
            }

        case 1: // Cmd+Shift+S -> Cycle sort order
            if modifiers == [.command, .shift] {
                let allOrders = ClipSortOrder.allCases
                if let idx = allOrders.firstIndex(of: store.sortOrder) {
                    let next = allOrders[(idx + 1) % allOrders.count]
                    store.sortOrder = next
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.showToast(store.t(next.l10nKey))
                }
                return nil
            }

        case 2: // Cmd+D -> Duplicate selected clip
            if modifiers == .command && !isEditingTextField, let selected = store.selectedClip {
                store.duplicateClip(selected)
                return nil
            }

        case 43: // Cmd+, -> Open Settings
            if modifiers == .command {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                hide()
                onOpenSettings()
                return nil
            }

        case 44: // Cmd+/ -> Toggle Shortcut Cheat Sheet
            if modifiers == .command {
                store.cheatSheetTrigger = UUID()
                return nil
            }

        case 45: // Cmd+N -> New snippet
            if modifiers == .command {
                store.newSnippetTrigger = UUID()
                return nil
            }

        case 6: // Cmd+Z -> Undo last delete (when not typing in search field)
            if modifiers == .command && !isEditingTextField && store.canUndoDelete {
                store.undoLastDelete()
                return nil
            }

        case 14: // Cmd+E -> Toggle selected clip in Paste Queue
            if modifiers == .command, let selected = store.selectedClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.toggleInPasteQueue(selected)
                return nil
            }

        case 36, 76: // Return / Enter
            if store.previewClipID == nil, let selected = store.selectedClip {
                let plain = modifiers.contains(.shift)
                store.pasteClip(selected, asPlainText: plain)
                return nil
            }

        case 49: // Spacebar -> Quick Preview toggle
            if !isEditingTextField {
                if store.previewClipID != nil {
                    store.previewClipID = nil
                } else if let selected = store.selectedClip {
                    store.previewClipID = selected.id
                }
                return nil
            }

        case 3, 37: // Cmd+F / Cmd+L -> Focus search field
            if modifiers == .command {
                store.searchFocusTrigger = UUID()
                return nil
            }

        case 18, 19, 20, 21, 23, 22, 26, 28, 25: // Cmd+1..9 -> Paste slot from filtered view
            if modifiers == .command {
                let map: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]
                if let idx = map[event.keyCode] {
                    let list = store.filteredClips
                    if idx < list.count {
                        store.pasteClip(list[idx])
                        return nil
                    }
                }
            }

        case 35: // Cmd+P -> Pin/Unpin
            if modifiers == .command, let selected = store.selectedClip {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.togglePin(selected)
                return nil
            }

        case 51: // Cmd+Backspace -> Delete selected (or multi-selected) clips (only when not editing search text)
            if modifiers == .command && !isEditingTextField {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                if store.hasMultiSelection {
                    store.deleteMultiSelected()
                    return nil
                } else if let selected = store.selectedClip {
                    store.deleteClip(selected)
                    return nil
                }
            }

        default:
            break
        }

        return event
    }
}
