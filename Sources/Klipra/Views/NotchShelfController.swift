import AppKit
import Combine
import SwiftUI

final class NotchPanel: NSPanel {
    var allowKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowKeyFocus }
    override var canBecomeMain: Bool { false }
}

final class HoverTrackingHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChanged: ((Bool) -> Void)?
    var onScrollWheel: ((NSEvent) -> Bool)?
    /// Active interactive region in view coordinates (flipped = false, origin bottom-left).
    /// Transparent shadow padding outside this rect passes mouse hits through cleanly.
    var activeHeightFromTop: CGFloat = 40 {
        didSet {
            if abs(oldValue - activeHeightFromTop) > 0.5 {
                updateTrackingAreas()
            }
        }
    }
    private var trackingArea: NSTrackingArea?

    private var activeTrackingRect: NSRect {
        let clampedH = min(bounds.height, max(24, activeHeightFromTop))
        // NSHostingView is flipped (origin at top-left), while standard NSView is bottom-left.
        let yOrigin: CGFloat = isFlipped ? 0 : (bounds.height - clampedH)
        return NSRect(x: 0, y: yOrigin, width: bounds.width, height: clampedH)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = superview?.convert(point, to: self) ?? point
        guard activeTrackingRect.contains(localPoint) else { return nil }
        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: activeTrackingRect,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onHoverChanged?(true)
    }

    override func scrollWheel(with event: NSEvent) {
        if onScrollWheel?(event) == true {
            return
        }
        super.scrollWheel(with: event)
    }
}

@MainActor
final class NotchShelfController: NSObject {
    private let store: ClipboardStore
    private let notchModel = NotchShelfModel()
    private let onOpenTimeline: () -> Void
    private var panel: NotchPanel?
    nonisolated(unsafe) private var hoverWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var shrinkPanelWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var pulseDismissWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var keyMonitor: Any?
    nonisolated(unsafe) private var scrollMonitor: Any?
    nonisolated(unsafe) private var outsideClickMonitor: Any?
    nonisolated(unsafe) private var globalMouseMonitor: Any?
    nonisolated(unsafe) private var localMouseMonitor: Any?
    private var lastCursorInsideHotZone: Bool = false
    private var suppressAutoExpandUntil: Date = .distantPast
    private var scrollAccumulator: CGFloat = 0
    private var lastDiscreteScrollAt: Date = .distantPast
    private var suppressFocusRestoreOnNextCollapse: Bool = false
    private var lastKnownTopClipID: UUID?
    private var collapsedPeekIndex: Int = 0
    private var cancellables: Set<AnyCancellable> = []

    init(store: ClipboardStore, onOpenTimeline: @escaping () -> Void) {
        self.store = store
        self.onOpenTimeline = onOpenTimeline
        self.lastKnownTopClipID = store.clips.first?.id
        super.init()

        notchModel.$isExpanded
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] expanded in
                self?.handleExpansionChanged(expanded)
            }
            .store(in: &cancellables)

        notchModel.$showSearchField
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] showSearch in
                guard let self, self.notchModel.isExpanded else { return }
                self.updatePanelFrame(expanded: true, pulsing: false)
                if showSearch {
                    self.panel?.allowKeyFocus = true
                    NSApp.activate(ignoringOtherApps: true)
                    self.panel?.makeKeyAndOrderFront(nil)
                }
            }
            .store(in: &cancellables)

        notchModel.$capturePulseClip
            .map { $0 != nil }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] pulsing in
                guard let self, !self.notchModel.isExpanded else { return }
                if pulsing {
                    self.shrinkPanelWorkItem?.cancel()
                    self.updatePanelFrame(expanded: false, pulsing: true)
                } else {
                    self.scheduleCollapsedFrameShrink(delay: 0.38)
                }
            }
            .store(in: &cancellables)

        // Subtle Dynamic Island live pulse whenever a new clip is captured while collapsed
        store.$clips
            .map(\.first)
            .receive(on: RunLoop.main)
            .sink { [weak self] topClip in
                guard let self else { return }
                let newID = topClip?.id
                defer { self.lastKnownTopClipID = newID }
                guard let clip = topClip,
                      newID != self.lastKnownTopClipID,
                      self.lastKnownTopClipID != nil,
                      self.store.settings.notchShelfEnabled,
                      !self.notchModel.isExpanded else {
                    return
                }
                self.triggerCapturePulse(for: clip)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updatePanelFrame(
                    expanded: self.notchModel.isExpanded,
                    pulsing: self.notchModel.capturePulseClip != nil
                )
            }
            .store(in: &cancellables)

        // React instantaneously when user switches external display mode or visual style in Settings
        store.$settings
            .map { ($0.notchExternalDisplayMode, $0.notchVisualStyle, $0.notchTriggerMode) }
            .removeDuplicates { $0 == $1 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.panel?.isVisible == true else { return }
                self.updatePanelFrame(
                    expanded: self.notchModel.isExpanded,
                    pulsing: self.notchModel.capturePulseClip != nil,
                    followCursorScreen: false
                )
            }
            .store(in: &cancellables)
    }

    deinit {
        hoverWorkItem?.cancel()
        shrinkPanelWorkItem?.cancel()
        pulseDismissWorkItem?.cancel()
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = scrollMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = outsideClickMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = globalMouseMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = localMouseMonitor { NSEvent.removeMonitor(monitor) }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            show()
        } else {
            hide()
        }
    }

    func show() {
        let panel = ensurePanel()
        updatePanelFrame(expanded: notchModel.isExpanded, pulsing: notchModel.capturePulseClip != nil)
        panel.orderFrontRegardless()
        installPersistentHoverMonitors()
    }

    func hide() {
        hoverWorkItem?.cancel()
        shrinkPanelWorkItem?.cancel()
        pulseDismissWorkItem?.cancel()
        removeInteractionMonitors()
        removePersistentHoverMonitors()
        lastCursorInsideHotZone = false
        notchModel.isPinnedOpen = false
        notchModel.isExpanded = false
        notchModel.isHoveringPill = false
        notchModel.capturePulseClip = nil
        panel?.orderOut(nil)
    }

    func toggleExpanded() {
        if !(panel?.isVisible ?? false) {
            show()
            expandAnimated()
        } else if notchModel.isExpanded {
            collapse(force: true)
        } else {
            expandAnimated()
        }
    }

    func expandAnimated() {
        hoverWorkItem?.cancel()
        hoverWorkItem = nil
        shrinkPanelWorkItem?.cancel()
        pulseDismissWorkItem?.cancel()
        suppressAutoExpandUntil = .distantPast
        notchModel.capturePulseClip = nil
        updatePanelFrame(expanded: true, pulsing: false, followCursorScreen: true)
        performHaptic(.generic)
        withAnimation(.interpolatingSpring(mass: 0.90, stiffness: 255, damping: 23)) {
            notchModel.isExpanded = true
        }
        lastCursorInsideHotZone = isCursorInsideCurrentHotZone()
    }

    func collapse(force: Bool = false) {
        if !force && notchModel.isPinnedOpen {
            return
        }
        hoverWorkItem?.cancel()
        hoverWorkItem = nil
        if force {
            suppressAutoExpandUntil = Date().addingTimeInterval(0.65)
        }
        notchModel.isPinnedOpen = false
        notchModel.isHoveringPill = false
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88, blendDuration: 0.05)) {
            notchModel.isExpanded = false
        }
    }

    private func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    private func triggerCapturePulse(for clip: ClipItem) {
        guard panel?.isVisible == true else { return }
        pulseDismissWorkItem?.cancel()
        updatePanelFrame(expanded: false, pulsing: true)
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 22)) {
            notchModel.capturePulseClip = clip
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                self.notchModel.capturePulseClip = nil
            }
        }
        pulseDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    private func handleExpansionChanged(_ expanded: Bool) {
        panel?.allowKeyFocus = expanded

        if expanded {
            shrinkPanelWorkItem?.cancel()
            updatePanelFrame(expanded: true, pulsing: false)
            notchModel.ensureValidSelection(from: store)

            // Capture frontmost app & take key focus (unless the user is mid-drag into the notch)
            if NSEvent.pressedMouseButtons == 0 && !notchModel.isDropTargeted {
                if let front = NSWorkspace.shared.frontmostApplication,
                   front.bundleIdentifier != Bundle.main.bundleIdentifier {
                    store.previouslyActiveApp = front
                }
                NSApp.activate(ignoringOtherApps: true)
                panel?.makeKeyAndOrderFront(nil)
            }

            installInteractionMonitors()
        } else {
            removeInteractionMonitors()
            if notchModel.showSearchField {
                notchModel.showSearchField = false
                notchModel.searchQuery = ""
                notchModel.quickTypeFilter = nil
            }
            // Wait for the SwiftUI morphing collapse animation to finish before shrinking the NSPanel
            scheduleCollapsedFrameShrink(delay: 0.36)

            let shouldSuppress = suppressFocusRestoreOnNextCollapse
            suppressFocusRestoreOnNextCollapse = false
            let anotherKlipraWindowVisible = NSApp.windows.contains {
                $0 !== self.panel && $0.isVisible && ($0 is QuickPastePanel || $0.canBecomeMain)
            }
            if !shouldSuppress,
               !anotherKlipraWindowVisible,
               let prev = store.previouslyActiveApp,
               prev.bundleIdentifier != Bundle.main.bundleIdentifier,
               NSApp.isActive {
                prev.activate(options: [])
            }
        }
    }

    private func scheduleCollapsedFrameShrink(delay: TimeInterval) {
        shrinkPanelWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.notchModel.isExpanded else { return }
            self.updatePanelFrame(expanded: false, pulsing: self.notchModel.capturePulseClip != nil)
        }
        shrinkPanelWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func ensurePanel() -> NotchPanel {
        if let panel { return panel }

        let rootView = AnyView(
            NotchShelfView(
                notchModel: notchModel,
                onOpenTimeline: { [weak self] in
                    self?.suppressFocusRestoreOnNextCollapse = true
                    self?.collapse(force: true)
                    self?.onOpenTimeline()
                },
                onExpandRequest: { [weak self] in
                    self?.expandAnimated()
                },
                onCollapseRequest: { [weak self] in
                    self?.collapse(force: true)
                },
                onHoverChanged: { [weak self] _ in
                    self?.evaluateCursorHoverState()
                }
            )
            .environmentObject(store)
        )

        let hosting = HoverTrackingHostingView(rootView: rootView)
        // Prevent NSHostingView from mutating window min/max constraints inside updateConstraints(),
        // which triggers an infinite constraint-update exception on macOS 15+ when resizing custom panels.
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        hosting.onHoverChanged = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateCursorHoverState()
            }
        }
        hosting.onScrollWheel = { [weak self] event in
            guard let self else { return false }
            return self.handleScrollWheelEvent(event)
        }

        let newPanel = NotchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 356, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .statusBar
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = hosting

        self.panel = newPanel
        return newPanel
    }

    private func targetScreen(followCursor: Bool) -> NSScreen? {
        if store.settings.notchExternalDisplayMode == .builtInOnly {
            if let notchScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                return notchScreen
            }
            return NSScreen.main ?? NSScreen.screens.first
        }
        if followCursor {
            let loc = NSEvent.mouseLocation
            if let cursorScreen = NSScreen.screens.first(where: { $0.frame.contains(loc) }) {
                return cursorScreen
            }
        }
        if let panel, let current = panel.screen {
            return current
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func updatePanelFrame(expanded: Bool, pulsing: Bool = false, followCursorScreen: Bool = false) {
        guard let panel else { return }
        guard let screen = targetScreen(followCursor: followCursorScreen) else { return }
        let screenFrame = screen.frame

        let safeTop = screen.safeAreaInsets.top
        let hasNotch = safeTop > 0
        let externalMode = store.settings.notchExternalDisplayMode
        let isFloatingBelowMenuBar = !hasNotch && externalMode == .belowMenuBar
        let isWhisperEdge = !hasNotch && !expanded && !pulsing && externalMode == .autoHideEdge

        let baseHeight: CGFloat = hasNotch ? max(32, min(safeTop, 40)) : 32
        if notchModel.hasHardwareNotch != hasNotch {
            notchModel.hasHardwareNotch = hasNotch
        }
        if notchModel.isFloatingBelowMenuBar != isFloatingBelowMenuBar {
            notchModel.isFloatingBelowMenuBar = isFloatingBelowMenuBar
        }
        if notchModel.isWhisperEdgeMode != isWhisperEdge {
            notchModel.isWhisperEdgeMode = isWhisperEdge
        }
        if abs(notchModel.notchBaseHeight - baseHeight) > 0.5 {
            notchModel.notchBaseHeight = baseHeight
        }

        let collapsedHeight = max(62, baseHeight + 28)
        let width: CGFloat
        let height: CGFloat
        let interactiveTopHeight: CGFloat
        if expanded {
            width = 828
            height = notchModel.showSearchField ? 298 : 260
            interactiveTopHeight = notchModel.showSearchField ? 268 : 230
        } else if pulsing {
            width = hasNotch ? 432 : 380
            height = max(66, collapsedHeight)
            interactiveTopHeight = max(42, baseHeight + 8)
        } else if isWhisperEdge {
            // Ultra-slim top-bezel whisper trigger: NEVER occludes or intercepts menu bar icons below!
            width = 160
            height = 24
            interactiveTopHeight = 9
        } else {
            width = hasNotch ? 376 : 268
            height = collapsedHeight
            interactiveTopHeight = baseHeight + 8
        }

        // Below-menu-bar mode sits cleanly beneath visibleFrame.maxY so menu bar icons are 100% untouched
        let x = screenFrame.midX - width / 2
        let y: CGFloat
        if isFloatingBelowMenuBar {
            y = screen.visibleFrame.maxY - height - 6
            panel.level = .floating
        } else {
            y = screenFrame.maxY - height
            panel.level = .statusBar
        }

        let targetFrame = NSRect(x: x, y: y, width: width, height: height)
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
        if let hosting = panel.contentView as? HoverTrackingHostingView<AnyView> {
            hosting.activeHeightFromTop = interactiveTopHeight
        }
    }

    // MARK: - Keyboard, Click-Outside & Scroll Wheel Interaction

    private func installInteractionMonitors() {
        removeInteractionMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.notchModel.isExpanded, let panel = self.panel, panel.isKeyWindow else {
                return event
            }
            return self.handleKeyDown(event)
        }

        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let panel = self.panel, event.window === panel else {
                return event
            }
            return self.handleScrollWheelEvent(event) ? nil : event
        }

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      self.notchModel.isExpanded,
                      !self.notchModel.isDropTargeted,
                      !self.notchModel.isPinnedOpen else {
                    return
                }
                let mouseLoc = NSEvent.mouseLocation
                if let panel = self.panel, !panel.frame.contains(mouseLoc) {
                    self.collapse()
                }
            }
        }
    }

    private func removeInteractionMonitors() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let sMonitor = scrollMonitor {
            NSEvent.removeMonitor(sMonitor)
            scrollMonitor = nil
        }
        if let clickMonitor = outsideClickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            outsideClickMonitor = nil
        }
        scrollAccumulator = 0
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let isEditingText = (panel?.firstResponder is NSTextView)
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Cmd+F -> Toggle & focus inline Notch search bar
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "f" {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                notchModel.showSearchField = true
                notchModel.searchFocusTick += 1
            }
            return nil
        }

        // Cmd+C -> Copy selected item without closing shelf
        if !isEditingText, modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "c",
           let selected = notchModel.selectedItem(in: store) {
            store.copyClipWithoutClosing(selected)
            notchModel.triggerPastedFeedback(for: selected.id)
            performHaptic(.levelChange)
            return nil
        }

        switch event.keyCode {
        case 53: // Escape -> Clear Notch search or collapse shelf
            if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                withAnimation(.easeOut(duration: 0.16)) {
                    notchModel.searchQuery = ""
                    notchModel.quickTypeFilter = nil
                }
            } else if notchModel.showSearchField {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    notchModel.showSearchField = false
                }
                panel?.makeFirstResponder(nil)
            } else {
                collapse(force: true)
            }
            return nil

        case 123: // Left arrow (Cmd+Left -> first)
            if !isEditingText {
                let prev = notchModel.selectedItemID
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    if modifiers == .command {
                        notchModel.selectedItemID = notchModel.items(from: store).first?.id
                    } else {
                        notchModel.moveSelection(by: -1, in: store)
                    }
                }
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                }
                return nil
            }

        case 124: // Right arrow (Cmd+Right -> last)
            if !isEditingText {
                let prev = notchModel.selectedItemID
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    if modifiers == .command {
                        notchModel.selectedItemID = notchModel.items(from: store).last?.id
                    } else {
                        notchModel.moveSelection(by: 1, in: store)
                    }
                }
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                }
                return nil
            }

        case 125: // Down arrow while typing -> move focus to tiles
            if isEditingText {
                panel?.makeFirstResponder(nil)
                notchModel.ensureValidSelection(from: store)
                return nil
            }

        case 115: // Home -> first
            if !isEditingText {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    notchModel.selectedItemID = notchModel.items(from: store).first?.id
                }
                return nil
            }

        case 119: // End -> last
            if !isEditingText {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    notchModel.selectedItemID = notchModel.items(from: store).last?.id
                }
                return nil
            }

        case 18, 19, 20, 21, 23, 22, 26, 28, 25: // Cmd+1..9 -> Instant paste slot from Notch shelf
            if modifiers == .command {
                let map: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]
                if let idx = map[event.keyCode] {
                    let list = notchModel.items(from: store)
                    if idx < list.count {
                        let target = list[idx]
                        notchModel.selectedItemID = target.id
                        notchModel.triggerPastedFeedback(for: target.id)
                        performHaptic(.levelChange)
                        store.pasteClip(target)
                        return nil
                    }
                }
            }

        case 36, 76: // Return / Enter -> Paste selected tile
            if let selected = notchModel.selectedItem(in: store) {
                if isEditingText {
                    panel?.makeFirstResponder(nil)
                }
                let plain = modifiers.contains(.shift)
                notchModel.triggerPastedFeedback(for: selected.id)
                performHaptic(.levelChange)
                store.pasteClip(selected, asPlainText: plain)
                return nil
            }

        case 48: // Tab -> Cycle Notch tabs (Recent / Visuals / Pinned)
            if !isEditingText {
                performHaptic(.alignment)
                withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                    notchModel.activeTab = notchModel.activeTab.next
                }
                return nil
            }

        case 49: // Space -> Open in Timeline & Quick Preview
            if !isEditingText, let selected = notchModel.selectedItem(in: store) {
                suppressFocusRestoreOnNextCollapse = true
                collapse(force: true)
                store.selectedClipID = selected.id
                store.previewClipID = selected.id
                onOpenTimeline()
                return nil
            }

        case 35: // P -> Pin/Unpin selected item
            if !isEditingText, modifiers.isEmpty, let selected = notchModel.selectedItem(in: store) {
                performHaptic(.alignment)
                withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                    store.togglePin(selected)
                }
                return nil
            }

        case 37: // L -> Toggle Keep Shelf Open lock
            if !isEditingText, modifiers.isEmpty {
                performHaptic(.alignment)
                withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                    notchModel.isPinnedOpen.toggle()
                }
                return nil
            }

        case 51: // Delete / Backspace -> Delete selected item
            if !isEditingText, modifiers.isEmpty, let selected = notchModel.selectedItem(in: store) {
                performHaptic(.generic)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    store.deleteClip(selected)
                    notchModel.ensureValidSelection(from: store)
                }
                return nil
            }

        default:
            break
        }

        return event
    }

    private func handleScrollWheelEvent(_ event: NSEvent) -> Bool {
        // On collapsed pill: pull down expands; gentle sideways scroll peeks recent clips in the Dynamic Island!
        if !notchModel.isExpanded {
            if event.scrollingDeltaY < -3.5 {
                expandAnimated()
                return true
            }
            if abs(event.scrollingDeltaX) > max(3.5, abs(event.scrollingDeltaY)), !store.clips.isEmpty {
                let now = Date()
                guard now.timeIntervalSince(lastDiscreteScrollAt) >= 0.16 else { return true }
                lastDiscreteScrollAt = now
                let step = event.scrollingDeltaX < 0 ? 1 : -1
                let count = min(store.clips.count, 10)
                collapsedPeekIndex = (collapsedPeekIndex + step + count) % count
                let peekClip = store.clips[collapsedPeekIndex]
                performHaptic(.alignment)
                triggerCapturePulse(for: peekClip)
                return true
            }
            return false
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let dominantDelta = abs(dx) > abs(dy) ? dx : dy

        if event.phase == .ended || event.phase == .cancelled {
            scrollAccumulator = 0
            return true
        }

        guard abs(dominantDelta) > 0.01 else { return true }

        if !event.hasPreciseScrollingDeltas {
            // Discrete mouse wheel: each notch shifts one card left/right
            let now = Date()
            guard now.timeIntervalSince(lastDiscreteScrollAt) >= 0.055 else {
                return true
            }
            lastDiscreteScrollAt = now
            let step = dominantDelta < 0 ? 1 : -1
            let prev = notchModel.selectedItemID
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                notchModel.moveSelection(by: step, in: store)
            }
            if notchModel.selectedItemID != prev {
                performHaptic(.alignment)
            }
            return true
        }

        // Continuous trackpad / Magic Mouse: ignore inertia tail
        if !event.momentumPhase.isEmpty {
            return true
        }

        scrollAccumulator += dominantDelta
        let threshold: CGFloat = 32
        if abs(scrollAccumulator) >= threshold {
            let step = scrollAccumulator < 0 ? 1 : -1
            let prev = notchModel.selectedItemID
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                notchModel.moveSelection(by: step, in: store)
            }
            if notchModel.selectedItemID != prev {
                performHaptic(.alignment)
            }
            scrollAccumulator = 0
        }
        return true
    }

    // MARK: - Unified Screen-Coordinate Hover Tracking (Zero-Drop, Zero-Race)

    private func installPersistentHoverMonitors() {
        guard globalMouseMonitor == nil, localMouseMonitor == nil else { return }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateCursorHoverState()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.evaluateCursorHoverState()
            return event
        }
    }

    private func removePersistentHoverMonitors() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
    }

    private func currentHotZoneRect(on screen: NSScreen) -> NSRect {
        let frame = screen.frame
        let safeTop = screen.safeAreaInsets.top
        let hasNotch = safeTop > 0
        let externalMode = store.settings.notchExternalDisplayMode
        let isFloatingBelowMenuBar = !hasNotch && externalMode == .belowMenuBar
        let isWhisperEdge = !hasNotch && !notchModel.isExpanded && notchModel.capturePulseClip == nil && externalMode == .autoHideEdge
        let baseH: CGFloat = hasNotch ? max(32, min(safeTop, 40)) : 32
        let anchorMaxY: CGFloat = isFloatingBelowMenuBar ? (screen.visibleFrame.maxY - 4) : frame.maxY

        if notchModel.isExpanded {
            let width: CGFloat = 804
            let expandedH: CGFloat = (hasNotch ? 222 : 218) + (notchModel.showSearchField ? 38 : 0) + 14
            return NSRect(
                x: frame.midX - width / 2,
                y: anchorMaxY - expandedH,
                width: width,
                height: expandedH + 8
            )
        } else if isWhisperEdge {
            // Only the topmost 10pt screen bezel triggers on external monitors -> zero accidental menu bar collisions!
            let width: CGFloat = 148
            let edgeH: CGFloat = 10
            return NSRect(
                x: frame.midX - width / 2,
                y: frame.maxY - edgeH,
                width: width,
                height: edgeH + 6
            )
        } else {
            let width: CGFloat = notchModel.capturePulseClip != nil ? 392 : (hasNotch ? 326 : 220)
            let collapsedH: CGFloat = baseH + 10
            return NSRect(
                x: frame.midX - width / 2,
                y: anchorMaxY - collapsedH,
                width: width,
                height: collapsedH + 8
            )
        }
    }

    private func isCursorInsideCurrentHotZone() -> Bool {
        guard let panel, panel.isVisible else { return false }
        let mouseLoc = NSEvent.mouseLocation
        if !notchModel.isExpanded {
            let externalMode = store.settings.notchExternalDisplayMode
            if externalMode == .builtInOnly,
               let notchScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                if panel.screen !== notchScreen {
                    updatePanelFrame(expanded: false, pulsing: notchModel.capturePulseClip != nil, followCursorScreen: false)
                }
                return currentHotZoneRect(on: notchScreen).contains(mouseLoc)
            }
            // Multi-monitor awareness: if the cursor enters the top-center notch zone of another screen,
            // smoothly reposition the collapsed shelf to that screen automatically.
            if let matchedScreen = NSScreen.screens.first(where: { currentHotZoneRect(on: $0).contains(mouseLoc) }) {
                if panel.screen !== matchedScreen {
                    updatePanelFrame(expanded: false, pulsing: notchModel.capturePulseClip != nil, followCursorScreen: true)
                }
                return true
            }
            return false
        }
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return false }
        return currentHotZoneRect(on: screen).contains(mouseLoc)
    }

    private func hasActivePopUpMenu() -> Bool {
        NSApp.windows.contains { win in
            win.isVisible && win !== panel && win.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
        }
    }

    private func evaluateCursorHoverState() {
        guard let panel, panel.isVisible else { return }
        let inside = isCursorInsideCurrentHotZone()

        // Always keep collapsed pre-warm visual state synced with real cursor position
        if !notchModel.isExpanded && notchModel.isHoveringPill != inside {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                notchModel.isHoveringPill = inside
            }
        }

        // Fast-path: user is dragging a file/image/text into the top notch -> expand immediately
        if inside && !notchModel.isExpanded && NSEvent.pressedMouseButtons != 0 {
            lastCursorInsideHotZone = true
            expandAnimated()
            return
        }

        guard let hoverDelay = store.settings.notchTriggerMode.hoverDelaySeconds,
              store.settings.notchHoverToOpen else {
            lastCursorInsideHotZone = inside
            return
        }

        if inside {
            // Cancel any pending collapse immediately when cursor re-enters
            if notchModel.isExpanded {
                hoverWorkItem?.cancel()
                hoverWorkItem = nil
                lastCursorInsideHotZone = true
                return
            }

            // Schedule expand once when entering collapsed hot zone
            guard Date() >= suppressAutoExpandUntil else {
                lastCursorInsideHotZone = true
                return
            }
            if !lastCursorInsideHotZone || hoverWorkItem == nil {
                lastCursorInsideHotZone = true
                hoverWorkItem?.cancel()
                let expandWork = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.hoverWorkItem = nil
                    guard !self.notchModel.isExpanded, self.isCursorInsideCurrentHotZone() else { return }
                    self.expandAnimated()
                }
                hoverWorkItem = expandWork
                DispatchQueue.main.asyncAfter(deadline: .now() + hoverDelay, execute: expandWork)
            }
        } else {
            // Left collapsed hot zone before delay fired -> cancel pending expand
            if !notchModel.isExpanded {
                if lastCursorInsideHotZone || hoverWorkItem != nil {
                    hoverWorkItem?.cancel()
                    hoverWorkItem = nil
                }
                lastCursorInsideHotZone = false
                return
            }

            // Left expanded hot zone -> schedule gentle collapse unless locked/searching/dragging/menu
            if lastCursorInsideHotZone || hoverWorkItem == nil {
                lastCursorInsideHotZone = false
                guard !notchModel.isDropTargeted,
                      !notchModel.isPinnedOpen,
                      NSEvent.pressedMouseButtons == 0,
                      !(notchModel.showSearchField && (panel.firstResponder is NSTextView)),
                      !hasActivePopUpMenu() else {
                    return
                }
                hoverWorkItem?.cancel()
                let closeWork = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.hoverWorkItem = nil
                    guard self.notchModel.isExpanded,
                          !self.isCursorInsideCurrentHotZone(),
                          !self.notchModel.isDropTargeted,
                          !self.notchModel.isPinnedOpen,
                          NSEvent.pressedMouseButtons == 0,
                          !(self.notchModel.showSearchField && (self.panel?.firstResponder is NSTextView)),
                          !self.hasActivePopUpMenu() else {
                        return
                    }
                    self.collapse()
                }
                hoverWorkItem = closeWork
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: closeWork)
            }
        }
    }
}
