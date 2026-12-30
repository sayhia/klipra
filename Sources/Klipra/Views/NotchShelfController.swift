import AppKit
import Combine
import SwiftUI

extension Notification.Name {
    static let klipraTestExpandNotch = Notification.Name("klipra.testExpandNotch")
}

final class NotchPanel: NSPanel {
    var allowKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowKeyFocus }
    override var canBecomeMain: Bool { false }
}

/// Plain `NSView` container that handles top-bezel hit-testing, hover tracking, scroll wheel,
/// and middle-click while isolating the embedded `NSHostingView` from becoming `panel.contentView`.
/// This prevents macOS 27+ `NSHostingView.windowDidLayout() -> updateAnimatedWindowSize(_:)`
/// from resizing the borderless panel inside AppKit's `layoutIfNeeded()` display cycle.
final class NotchHoverContainerView: NSView {
    override var isFlipped: Bool { true }

    var onHoverChanged: ((Bool) -> Void)?
    var onScrollWheel: ((NSEvent) -> Bool)?
    var onMiddleClick: (() -> Void)?
    /// Active interactive region measured from the top edge of the view.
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
        // Allow ultra-slim 8-9pt top-bezel whisper strips so menu bar icons below receive 100% of clicks.
        let clampedH = min(bounds.height, max(8, activeHeightFromTop))
        return NSRect(x: 0, y: 0, width: bounds.width, height: clampedH)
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
            options: [.mouseEnteredAndExited, .activeAlways],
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

    override func scrollWheel(with event: NSEvent) {
        if onScrollWheel?(event) == true {
            return
        }
        super.scrollWheel(with: event)
    }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2, let onMiddleClick {
            onMiddleClick()
            return
        }
        super.otherMouseDown(with: event)
    }
}

@MainActor
final class NotchShelfController: NSObject {
    private let store: ClipboardStore
    private let notchModel = NotchShelfModel()
    private let onOpenTimeline: () -> Void
    private var panel: NotchPanel?
    nonisolated(unsafe) private var hoverWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var trailingHoverEvalWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var globalHoverDispatchPending: Bool = false
    nonisolated(unsafe) private var shrinkPanelWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var pulseDismissWorkItem: DispatchWorkItem?
    nonisolated(unsafe) private var keyMonitor: Any?
    nonisolated(unsafe) private var scrollMonitor: Any?
    nonisolated(unsafe) private var outsideClickMonitor: Any?
    nonisolated(unsafe) private var globalMouseMonitor: Any?
    nonisolated(unsafe) private var localMouseMonitor: Any?
    private var lastHoverEvalTime: CFAbsoluteTime = 0
    private var lastHoverEvalPoint: NSPoint = .zero
    private var lastHoverEvalButtons: Int = 0
    private var cachedCollapsedHotZones: (timestamp: CFAbsoluteTime, request: NotchLayoutRequest, builtInOnly: Bool, entries: [(screenID: CGDirectDisplayID, rect: NSRect, suppressed: Bool)])?
    private var lastCursorInsideHotZone: Bool = false
    private var suppressAutoExpandUntil: Date = .distantPast
    private var scrollAccumulator: CGFloat = 0
    private var lastDiscreteScrollAt: Date = .distantPast
    private var suppressFocusRestoreOnNextCollapse: Bool = false
    private var lastKnownTopClipID: UUID?
    private var collapsedPeekIndex: Int = 0
    private var forceShowInFullScreen: Bool = false
    /// Set when the shelf is opened by the hotkey with the cursor elsewhere. Hover-collapse stays off until the
    /// cursor has entered the shelf once; otherwise the first small mouse movement closed it within ~0.5 s.
    private var awaitingFirstHoverAfterKeyboardOpen: Bool = false
    private var lastHotZoneEntryTime: Date = .distantPast
    private var lastDisplaySwitchAt: Date = .distantPast
    private var cancellables: Set<AnyCancellable> = []
    private static let quickSlotKeyCodeMap: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]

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

        // Resize expanded panel smoothly when inline Style Ribbon, Quick Inspector, or Drag-to-Wake Drawer toggles
        notchModel.$showStyleDrawer
            .combineLatest(notchModel.$showInlineInspector, notchModel.$isDragWakeActive)
            .removeDuplicates { $0 == $1 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.notchModel.isExpanded else { return }
                self.updatePanelFrame(expanded: true, pulsing: false)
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

        // Keep Notch Shelf selection focused on the newest captured/promoted clip across rapid copies
        store.$latestCaptureEvent
            .compactMap { $0 }
            .removeDuplicates()
            .sink { [weak self] event in
                guard let self else { return }
                self.notchModel.focusNewlyCapturedClip(event.clipID, in: self.store)
            }
            .store(in: &cancellables)

        // Subtle Dynamic Island live pulse whenever a new clip is captured while collapsed
        store.$clips
            .map(\.first)
            .removeDuplicates { $0?.id == $1?.id }
            .receive(on: RunLoop.main)
            .sink { [weak self] topClip in
                guard let self else { return }
                let newID = topClip?.id
                defer { self.lastKnownTopClipID = newID }
                guard let clip = topClip,
                      newID != self.lastKnownTopClipID,
                      self.lastKnownTopClipID != nil,
                      self.store.settings.notchShelfEnabled,
                      self.store.settings.notchShowCapturePulse,
                      !self.notchModel.isExpanded else {
                    return
                }
                self.collapsedPeekIndex = 0
                self.triggerCapturePulse(for: clip, peekLabel: nil)
            }
            .store(in: &cancellables)

        // Resize expanded shelf smoothly when inline Paste Queue bar appears/disappears
        store.$pasteQueueIDs
            .map(\.isEmpty)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.notchModel.isExpanded else { return }
                self.updatePanelFrame(expanded: true, pulsing: false)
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

        // Recalculate geometry cleanly on Space transitions and display wake
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.store.settings.notchShelfEnabled || self.notchModel.isExpanded else { return }
                self.forceShowInFullScreen = false
                self.updatePanelFrame(
                    expanded: self.notchModel.isExpanded,
                    pulsing: self.notchModel.capturePulseClip != nil,
                    followCursorScreen: false
                )
            }
            .store(in: &cancellables)

        // Live "Test Expand Notch" trigger from Settings preview studio
        NotificationCenter.default.publisher(for: .klipraTestExpandNotch)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.store.settings.notchShelfEnabled else { return }
                if !(self.panel?.isVisible ?? false) {
                    self.show()
                }
                self.forceShowInFullScreen = true
                self.expandAnimated()
            }
            .store(in: &cancellables)

        struct NotchObservedSettings: Equatable {
            let mode: NotchShelfMode
            let displayMode: NotchExternalDisplayMode
            let visualStyle: NotchVisualStyle
            let triggerMode: NotchTriggerMode
            let shelfSize: NotchShelfSize
            let hideInFullScreen: Bool
            let whisperStyle: NotchWhisperStyle
        }

        // React instantaneously when user switches any Notch mode, appearance, display, size or trigger setting
        store.$settings
            .map {
                NotchObservedSettings(
                    mode: $0.notchShelfMode,
                    displayMode: $0.notchExternalDisplayMode,
                    visualStyle: $0.notchVisualStyle,
                    triggerMode: $0.notchTriggerMode,
                    shelfSize: $0.notchShelfSize,
                    hideInFullScreen: $0.notchHideInFullScreen,
                    whisperStyle: $0.notchWhisperStyle
                )
            }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.store.settings.notchShelfEnabled || self.notchModel.isExpanded else { return }
                if self.panel == nil { _ = self.ensurePanel() }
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
        trailingHoverEvalWorkItem?.cancel()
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
        _ = ensurePanel()
        updatePanelFrame(expanded: notchModel.isExpanded, pulsing: notchModel.capturePulseClip != nil)
        installPersistentHoverMonitors()
    }

    func hide() {
        hoverWorkItem?.cancel()
        shrinkPanelWorkItem?.cancel()
        pulseDismissWorkItem?.cancel()
        removeInteractionMonitors()
        removePersistentHoverMonitors()
        lastCursorInsideHotZone = false
        forceShowInFullScreen = false
        awaitingFirstHoverAfterKeyboardOpen = false
        notchModel.isPinnedOpen = false
        notchModel.isExpanded = false
        notchModel.isHoveringPill = false
        notchModel.isMagneticNear = false
        notchModel.isDragWakeActive = false
        notchModel.capturePulseClip = nil
        notchModel.collapsedPeekLabel = nil
        panel?.orderOut(nil)
    }

    func toggleExpanded() {
        if !(panel?.isVisible ?? false) {
            forceShowInFullScreen = true
            show()
            expandAnimated()
            awaitingFirstHoverAfterKeyboardOpen = !isCursorInsideCurrentHotZone()
        } else if notchModel.isExpanded {
            collapse(force: true)
        } else {
            forceShowInFullScreen = true
            expandAnimated()
            awaitingFirstHoverAfterKeyboardOpen = !isCursorInsideCurrentHotZone()
        }
    }

    func expandAnimated() {
        hoverWorkItem?.cancel()
        hoverWorkItem = nil
        shrinkPanelWorkItem?.cancel()
        pulseDismissWorkItem?.cancel()
        suppressAutoExpandUntil = .distantPast
        if let peekClip = notchModel.capturePulseClip, notchModel.collapsedPeekLabel != nil {
            notchModel.selectedItemID = peekClip.id
        }
        // Pre-size the transparent NSPanel canvas anchored at top-center BEFORE starting the SwiftUI spring,
        // so the shell unfolds organically from the exact hardware notch coordinates with zero frame jump.
        updatePanelFrame(expanded: true, pulsing: false, followCursorScreen: true)
        performHaptic(.generic)
        let reduceMotion = KlipraMotion.systemReduceMotion
        let expandAnim = store.settings.notchAnimationStyle.expandAnimation(reduceMotion: reduceMotion)
        withAnimation(expandAnim) {
            notchModel.capturePulseClip = nil
            notchModel.collapsedPeekLabel = nil
            notchModel.isExpanded = true
        }
        lastCursorInsideHotZone = isCursorInsideCurrentHotZone()
        lastHotZoneEntryTime = Date()
    }

    private var nextCollapseUsesInstantShrink: Bool = false

    func collapse(force: Bool = false, instantForPaste: Bool = false) {
        if !force && !instantForPaste && notchModel.isPinnedOpen {
            return
        }
        awaitingFirstHoverAfterKeyboardOpen = false
        hoverWorkItem?.cancel()
        hoverWorkItem = nil
        if force || instantForPaste {
            suppressAutoExpandUntil = Date().addingTimeInterval(0.65)
        }
        forceShowInFullScreen = false
        nextCollapseUsesInstantShrink = instantForPaste
        let reduceMotion = KlipraMotion.systemReduceMotion
        let collapseAnim: Animation? = instantForPaste
            ? (reduceMotion ? nil : .easeOut(duration: 0.06))
            : store.settings.notchAnimationStyle.collapseAnimation(reduceMotion: reduceMotion)
        // Reset every transient layout flag inside the single collapse transaction so no secondary animation
        // fires before the collapse spring and causes a double-step snap.
        withAnimation(collapseAnim) {
            notchModel.isPinnedOpen = false
            notchModel.isHoveringPill = false
            notchModel.isMagneticNear = false
            notchModel.isDragWakeActive = false
            notchModel.showStyleDrawer = false
            notchModel.showInlineInspector = false
            notchModel.showSearchField = false
            notchModel.isExpanded = false
        }
    }

    private func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    private func triggerCapturePulse(for clip: ClipItem, peekLabel: String? = nil) {
        guard panel?.isVisible == true else { return }
        pulseDismissWorkItem?.cancel()
        notchModel.collapsedPeekLabel = peekLabel
        updatePanelFrame(expanded: false, pulsing: true)
        let reduceMotion = KlipraMotion.systemReduceMotion
        withAnimation(
            reduceMotion
                ? KlipraMotion.micro
                : store.settings.notchAnimationStyle.expandAnimation(reduceMotion: false)
        ) {
            notchModel.capturePulseClip = clip
        }
        schedulePulseDismiss(after: peekLabel != nil ? 3.0 : 1.4)
    }

    private func schedulePulseDismiss(after delay: TimeInterval) {
        pulseDismissWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Keep peek/pulse alive while cursor is hovering over it so user can read or click-to-paste
            if self.notchModel.isHoveringPill || self.isCursorInsideCurrentHotZone() {
                self.schedulePulseDismiss(after: 1.2)
                return
            }
            withAnimation(KlipraMotion.gentle(reduceMotion: KlipraMotion.systemReduceMotion)) {
                self.notchModel.capturePulseClip = nil
                self.notchModel.collapsedPeekLabel = nil
            }
        }
        pulseDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func handleExpansionChanged(_ expanded: Bool) {
        invalidateHotZoneCache()
        panel?.allowKeyFocus = expanded

        if expanded {
            shrinkPanelWorkItem?.cancel()
            updatePanelFrame(expanded: true, pulsing: false)
            KlipraInputArbitrator.shared.registerKeyboardNavigation()
            notchModel.ensureValidSelection(from: store)

            // Capture frontmost app & take non-activating key focus (unless mid-drag into the notch)
            // so the user's underlying editor never flickers or switches Full-Screen Spaces.
            if NSEvent.pressedMouseButtons == 0 && !notchModel.isDropTargeted {
                if let front = NSWorkspace.shared.frontmostApplication,
                   front.bundleIdentifier != Bundle.main.bundleIdentifier {
                    store.previouslyActiveApp = front
                }
                panel?.makeKeyAndOrderFront(nil)
                if store.settings.notchShelfMode == .commandList {
                    notchModel.searchFocusTick += 1
                }
            }

            installInteractionMonitors()
        } else {
            removeInteractionMonitors()
            notchModel.showSearchField = false
            notchModel.searchQuery = ""
            notchModel.quickTypeFilter = nil
            let shrinkDelay: TimeInterval = nextCollapseUsesInstantShrink
                ? 0.06
                : (KlipraMotion.systemReduceMotion ? 0.10 : 0.24)
            nextCollapseUsesInstantShrink = false
            // Wait for the critically-damped collapse spring to settle before shrinking the transparent NSPanel
            scheduleCollapsedFrameShrink(delay: shrinkDelay)

            let shouldSuppress = suppressFocusRestoreOnNextCollapse || store.previewClipID != nil
            suppressFocusRestoreOnNextCollapse = false
            let anotherKlipraWindowVisible = NSApp.windows.contains {
                $0 !== self.panel && $0.isVisible && ($0 is QuickPastePanel || $0 is QuickPreviewPanel || $0.canBecomeMain)
            }
            if !shouldSuppress,
               !anotherKlipraWindowVisible,
               let prev = store.previouslyActiveApp,
               !prev.isTerminated,
               prev.bundleIdentifier != Bundle.main.bundleIdentifier,
               NSApp.isActive {
                prev.activate(options: [])
            } else if let preview = NSApp.windows.first(where: { $0 is QuickPreviewPanel && $0.isVisible }) {
                preview.makeKeyAndOrderFront(nil)
            } else if let timeline = NSApp.windows.first(where: { $0 is QuickPastePanel && $0.isVisible }) {
                // The expanded notch took key focus from the open timeline; hand it back so arrows/Return/Esc work.
                timeline.makeKeyAndOrderFront(nil)
            }

            // Summoned by hotkey while the Notch Shelf feature is off: remove the pill again once closed.
            if !store.settings.notchShelfEnabled {
                hide()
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
                    // Only arm the flag if a collapse will actually happen; when already collapsed nothing
                    // would clear it, and the next real collapse would skip restoring focus.
                    if self?.notchModel.isExpanded == true {
                        self?.suppressFocusRestoreOnNextCollapse = true
                    }
                    self?.collapse(force: true)
                    self?.onOpenTimeline()
                },
                onExpandRequest: { [weak self] in
                    self?.expandAnimated()
                },
                onCollapseRequest: { [weak self] in
                    self?.collapse(force: true)
                },
                onPreviewRequest: { [weak self] item in
                    guard let self else { return }
                    if self.notchModel.isExpanded {
                        self.suppressFocusRestoreOnNextCollapse = true
                        self.collapse(force: true)
                    }
                    self.store.selectClipIfNeeded(item.id)
                    self.store.previewClipID = item.id
                },
                onHoverChanged: { [weak self] _ in
                    DispatchQueue.main.async { [weak self] in
                        self?.scheduleCoalescedHoverEvaluation(immediate: true)
                    }
                }
            )
            .environmentObject(store)
        )

        let initialRect = NSRect(x: 0, y: 0, width: 356, height: 48)
        let container = NotchHoverContainerView(frame: initialRect)
        container.autoresizingMask = [.width, .height]

        let hosting = NSHostingView(rootView: rootView)
        // Isolate NSHostingView from window-level sizing and safe-area invalidation loops on macOS 15+/27.
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = container.bounds
        container.addSubview(hosting)

        container.onHoverChanged = { [weak self] _ in
            self?.scheduleCoalescedHoverEvaluation(immediate: true)
        }
        container.onScrollWheel = { [weak self] event in
            guard let self else { return false }
            return self.handleScrollWheelEvent(event)
        }
        container.onMiddleClick = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !self.notchModel.isExpanded {
                    let target = self.notchModel.capturePulseClip ?? self.store.clips.first
                    if let target {
                        self.performHaptic(.levelChange)
                        self.store.pasteClip(target)
                        self.notchModel.triggerPillPastedFeedback()
                    } else {
                        self.expandAnimated()
                    }
                } else {
                    self.collapse(force: true)
                }
            }
        }

        let newPanel = NotchPanel(
            contentRect: initialRect,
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
        newPanel.contentView = container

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

    private func makeLayoutRequest(expanded: Bool, pulsing: Bool) -> NotchLayoutRequest {
        NotchLayoutRequest(
            isExpanded: expanded,
            isPulsing: pulsing,
            showSearchField: notchModel.showSearchField,
            showStyleDrawer: notchModel.showStyleDrawer,
            showInlineInspector: notchModel.showInlineInspector,
            hasInlineQueueBar: !store.pasteQueueIDs.isEmpty,
            isHoveringPill: notchModel.isHoveringPill,
            isMagneticNear: notchModel.isMagneticNear,
            isDragWakeActive: notchModel.isDragWakeActive || notchModel.isDropTargeted,
            shelfMode: store.settings.notchShelfMode,
            externalDisplayMode: store.settings.notchExternalDisplayMode,
            shelfSize: store.settings.notchShelfSize,
            hideInFullScreen: store.settings.notchHideInFullScreen,
            forceShowInFullScreen: forceShowInFullScreen
        )
    }

    private func updatePanelFrame(expanded: Bool, pulsing: Bool = false, followCursorScreen: Bool = false) {
        invalidateHotZoneCache()
        guard let panel else { return }
        guard let screen = targetScreen(followCursor: followCursorScreen) else { return }

        let metrics = NotchScreenMetrics.from(screen: screen)
        let solution = NotchGeometryEngine.solve(
            screen: metrics,
            request: makeLayoutRequest(expanded: expanded, pulsing: pulsing)
        )

        if notchModel.hasHardwareNotch != solution.hasHardwareNotch {
            notchModel.hasHardwareNotch = solution.hasHardwareNotch
        }
        if abs(notchModel.hardwareNotchWidth - solution.hardwareNotchWidth) > 0.5 {
            notchModel.hardwareNotchWidth = solution.hardwareNotchWidth
        }
        if notchModel.isFloatingBelowMenuBar != solution.isFloatingBelowMenuBar {
            notchModel.isFloatingBelowMenuBar = solution.isFloatingBelowMenuBar
        }
        if notchModel.isWhisperEdgeMode != solution.isWhisperEdgeMode {
            notchModel.isWhisperEdgeMode = solution.isWhisperEdgeMode
        }
        if abs(notchModel.notchBaseHeight - solution.notchBaseHeight) > 0.5 {
            notchModel.notchBaseHeight = solution.notchBaseHeight
        }
        if expanded && abs(notchModel.expandedShellWidth - solution.shellWidth) > 0.5 {
            notchModel.expandedShellWidth = solution.shellWidth
        }

        // Auto-hide gracefully during full-screen video/presentation unless explicitly invoked
        if solution.isSuppressedForFullScreen {
            if panel.isVisible {
                panel.orderOut(nil)
            }
            return
        } else if (store.settings.notchShelfEnabled || expanded) && !panel.isVisible {
            panel.orderFrontRegardless()
        }

        let targetLevel: NSWindow.Level = solution.usesFloatingLevel ? .floating : .statusBar
        if panel.level != targetLevel {
            panel.level = targetLevel
        }

        if panel.frame != solution.panelFrame {
            panel.setFrame(solution.panelFrame, display: true)
        }
        if let container = panel.contentView as? NotchHoverContainerView {
            container.activeHeightFromTop = solution.interactiveTopHeight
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
        if let textView = panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
            return event
        }
        let isEditingText = (panel?.firstResponder is NSTextView)
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let shortcuts = store.settings.shortcuts
        let reduceMotion = KlipraMotion.systemReduceMotion
        let selAnim = store.settings.notchAnimationStyle.selectionAnimation(reduceMotion: reduceMotion)

        // Cmd+W -> Collapse Notch Shelf cleanly (standard macOS panel close)
        if modifiers == .command && event.keyCode == 13 {
            notchModel.isPinnedOpen = false
            collapse(force: true)
            return nil
        }

        // Custom Focus Search shortcut, Cmd+L, or '/' (when not typing) -> Toggle & focus inline Notch search bar
        if shortcuts.focusSearch.matches(event)
            || (modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "l")
            || (!isEditingText && modifiers.isEmpty && event.charactersIgnoringModifiers == "/") {
            withAnimation(selAnim) {
                if store.settings.notchShelfMode != .commandList {
                    notchModel.showSearchField = true
                }
                notchModel.searchFocusTick += 1
            }
            return nil
        }

        // Custom Cycle Notch Mode shortcut (default Cmd+M; Shift reverses any non-Shift binding)
        let isReverseModeCycle = shortcuts.cycleNotchMode.matchesWithAddedShift(event)
        if shortcuts.cycleNotchMode.matches(event) || isReverseModeCycle {
            let nextMode = isReverseModeCycle
                ? store.settings.notchShelfMode.previous
                : store.settings.notchShelfMode.next
            performHaptic(.alignment)
            withAnimation(store.settings.notchAnimationStyle.expandAnimation(reduceMotion: reduceMotion)) {
                store.settings.notchShelfMode = nextMode
                notchModel.showInlineInspector = false
                notchModel.showStyleDrawer = false
            }
            notchModel.triggerStyleSwitchBanner(
                store.tf(.notchModeSwitchedFormat, store.t(nextMode.l10nKey))
            )
            return nil
        }

        // Custom Reset Filters shortcut inside expanded Notch Shelf
        if shortcuts.resetFilters.matches(event),
           (!notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil) {
            performHaptic(.alignment)
            withAnimation(KlipraMotion.micro(reduceMotion: KlipraMotion.systemReduceMotion)) {
                notchModel.searchQuery = ""
                notchModel.quickTypeFilter = nil
            }
            return nil
        }

        // Custom Quick Preview shortcut (default Space) -> Unified Quick Preview across ALL 3 Notch modes!
        if shortcuts.quickPreview.matches(event) {
            let allowEmptyCommandPreview = store.settings.notchShelfMode == .commandList && notchModel.searchQuery.isEmpty
            let canTrigger = (!isEditingText || allowEmptyCommandPreview || shortcuts.quickPreview.carbonModifiers != 0)
            if canTrigger, let selected = notchModel.selectedItem(in: store) {
                suppressFocusRestoreOnNextCollapse = true
                collapse(force: true)
                store.selectClipIfNeeded(selected.id)
                store.previewClipID = selected.id
                return nil
            }
        }

        // Cmd+S / Shift+Cmd+S -> Cycle Notch Visual Style live with subtle confirmation banner
        if (modifiers == .command || modifiers == [.command, .shift]), event.charactersIgnoringModifiers?.lowercased() == "s" {
            let nextStyle = modifiers.contains(.shift)
                ? store.settings.notchVisualStyle.previous
                : store.settings.notchVisualStyle.next
            performHaptic(.alignment)
            withAnimation(KlipraMotion.styleSwitch(reduceMotion: reduceMotion)) {
                store.settings.notchVisualStyle = nextStyle
            }
            notchModel.triggerStyleSwitchBanner(
                store.tf(.notchStyleSwitchedFormat, store.t(nextStyle.l10nKey))
            )
            return nil
        }

        // Custom Undo Delete shortcut (default Cmd+Z)
        if (!isEditingText || notchModel.searchQuery.isEmpty), shortcuts.undoDelete.matches(event) {
            let restoredID = store.recentlyDeleted.last?.item.id
            var restored = false
            withAnimation(selAnim) {
                restored = store.undoLastDelete()
                if restored {
                    if let restoredID {
                        notchModel.focusNewlyCapturedClip(restoredID, in: store)
                    } else {
                        notchModel.ensureValidSelection(from: store)
                    }
                }
            }
            if restored {
                performHaptic(.levelChange)
                return nil
            }
        }

        // Custom Copy Plain Text / OCR shortcut (default Cmd+Shift+C)
        if (!isEditingText || notchModel.searchQuery.isEmpty),
           shortcuts.copyPlainText.matches(event),
           let selected = notchModel.selectedItem(in: store) {
            store.copyClipWithoutClosing(selected, asPlainText: true)
            notchModel.triggerPastedFeedback(for: selected.id)
            performHaptic(.levelChange)
            return nil
        }

        // Cmd+C -> Copy selected item without closing shelf (when not selecting text in search box)
        if (!isEditingText || notchModel.searchQuery.isEmpty),
           modifiers == .command,
           event.charactersIgnoringModifiers?.lowercased() == "c",
           let selected = notchModel.selectedItem(in: store) {
            store.copyClipWithoutClosing(selected)
            notchModel.triggerPastedFeedback(for: selected.id)
            performHaptic(.levelChange)
            return nil
        }

        // Cmd+D -> Duplicate selected item in place (consistent with Timeline & Quick Preview)
        if (!isEditingText || notchModel.searchQuery.isEmpty),
           modifiers == .command,
           event.charactersIgnoringModifiers?.lowercased() == "d",
           let selected = notchModel.selectedItem(in: store) {
            performHaptic(.alignment)
            withAnimation(selAnim) {
                store.duplicateClip(selected)
            }
            return nil
        }

        // Custom Pin/Unpin shortcut (default Cmd+P)
        if shortcuts.pinClip.matches(event),
           (!isEditingText || shortcuts.pinClip.carbonModifiers != 0),
           let selected = notchModel.selectedItem(in: store) {
            performHaptic(.alignment)
            withAnimation(selAnim) {
                store.togglePin(selected)
            }
            notchModel.triggerPinSparkle(for: selected.id)
            return nil
        }

        // Custom Enqueue shortcut (default Cmd+E)
        if shortcuts.enqueueClip.matches(event),
           (!isEditingText || shortcuts.enqueueClip.carbonModifiers != 0),
           let selected = notchModel.selectedItem(in: store) {
            performHaptic(.alignment)
            withAnimation(selAnim) {
                store.toggleInPasteQueue(selected)
            }
            return nil
        }

        // Custom Delete shortcut (default Cmd+Backspace)
        if shortcuts.deleteClip.matches(event),
           (!isEditingText || notchModel.searchQuery.isEmpty),
           let selected = notchModel.selectedItem(in: store) {
            performHaptic(.generic)
            let beforeDelete = store.clips
            withAnimation(selAnim) {
                store.deleteClip(selected)
                notchModel.ensureValidSelection(from: store, previousClips: beforeDelete)
            }
            return nil
        }

        switch event.keyCode {
        case 53: // Layered Escape: Inline Inspector -> Style Drawer -> Search -> Collapse Shelf
            if notchModel.showInlineInspector {
                withAnimation(selAnim) {
                    notchModel.showInlineInspector = false
                }
            } else if notchModel.showStyleDrawer {
                withAnimation(selAnim) {
                    notchModel.showStyleDrawer = false
                }
            } else if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                // Zero-Animation Filtering: clearing search/filter renders the list instantaneously.
                notchModel.searchQuery = ""
                notchModel.quickTypeFilter = nil
            } else if notchModel.showSearchField {
                withAnimation(selAnim) {
                    notchModel.showSearchField = false
                }
                panel?.makeFirstResponder(nil)
            } else {
                collapse(force: true)
            }
            return nil

        case 123: // Left arrow (Cmd+Left -> first)
            if !isEditingText {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                let prev = notchModel.selectedItemID
                if modifiers == .command {
                    notchModel.selectAndScroll(to: notchModel.items(from: store).first?.id)
                } else {
                    notchModel.moveSelection(by: -1, in: store)
                }
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                } else {
                    performHaptic(.alignment)
                    notchModel.triggerEdgeBounce(direction: 1)
                }
                return nil
            }

        case 124: // Right arrow (Cmd+Right -> last)
            if !isEditingText {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                let prev = notchModel.selectedItemID
                if modifiers == .command {
                    notchModel.selectAndScroll(to: notchModel.items(from: store).last?.id)
                } else {
                    notchModel.moveSelection(by: 1, in: store)
                }
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                } else {
                    performHaptic(.alignment)
                    notchModel.triggerEdgeBounce(direction: -1)
                }
                return nil
            }

        case 125: // Down arrow: Split Inspector & Wing Tabs step forward; otherwise blur search
            let mode = store.settings.notchShelfMode
            if mode == .commandList || (mode == .wingTabs && !isEditingText) {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                let prev = notchModel.selectedItemID
                notchModel.moveSelection(by: 1, in: store)
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                } else if mode == .wingTabs {
                    performHaptic(.alignment)
                    notchModel.triggerEdgeBounce(direction: -1)
                }
                return nil
            } else if isEditingText {
                panel?.makeFirstResponder(nil)
                notchModel.ensureValidSelection(from: store)
                return nil
            }

        case 126: // Up arrow: Split Inspector & Wing Tabs step backward
            let mode = store.settings.notchShelfMode
            if mode == .commandList || (mode == .wingTabs && !isEditingText) {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                let prev = notchModel.selectedItemID
                notchModel.moveSelection(by: -1, in: store)
                if notchModel.selectedItemID != prev {
                    performHaptic(.alignment)
                } else if mode == .wingTabs {
                    performHaptic(.alignment)
                    notchModel.triggerEdgeBounce(direction: 1)
                }
                return nil
            }

        case 115: // Home -> first
            if !isEditingText {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                notchModel.selectAndScroll(to: notchModel.items(from: store).first?.id)
                return nil
            }

        case 119: // End -> last
            if !isEditingText {
                KlipraInputArbitrator.shared.registerKeyboardNavigation()
                notchModel.selectAndScroll(to: notchModel.items(from: store).last?.id)
                return nil
            }

        case 18, 19, 20, 21, 23, 22, 26, 28, 25: // 1..9 (when not typing) or Cmd+1..9 -> Instant paste slot (Option+Cmd -> queue)
            let isBareDigit = !isEditingText && modifiers.isEmpty
            if isBareDigit || modifiers == .command || modifiers == [.command, .option] {
                if let idx = Self.quickSlotKeyCodeMap[event.keyCode] {
                    let list = notchModel.items(from: store)
                    if idx < list.count {
                        let target = list[idx]
                        notchModel.selectedItemID = target.id
                        if modifiers.contains(.option) {
                            performHaptic(.alignment)
                            withAnimation(selAnim) {
                                store.toggleInPasteQueue(target)
                            }
                        } else {
                            notchModel.triggerPastedFeedback(for: target.id)
                            performHaptic(.levelChange)
                            store.pasteClip(target)
                        }
                        return nil
                    }
                }
            }

        case 36, 76: // Return / Enter -> Paste selected tile (Shift+Enter -> Plain Text)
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

        case 48: // Tab / Shift+Tab -> Cycle Notch tabs with directional slide (works inside Command Pod too!)
            if !isEditingText || store.settings.notchShelfMode == .commandList {
                performHaptic(.alignment)
                let backward = modifiers.contains(.shift)
                notchModel.tabTransitionDirection = backward ? -1 : 1
                withAnimation(selAnim) {
                    notchModel.activeTab = backward
                        ? notchModel.activeTab.previous
                        : notchModel.activeTab.next
                }
                return nil
            }

        case 12: // Q -> Toggle selected item in/out of FIFO Paste Queue
            if !isEditingText, modifiers.isEmpty, let selected = notchModel.selectedItem(in: store) {
                performHaptic(.alignment)
                withAnimation(selAnim) {
                    store.toggleInPasteQueue(selected)
                }
                return nil
            }

        case 35: // P (bare key when not typing) -> Pin/Unpin selected item
            if !isEditingText, modifiers.isEmpty,
               let selected = notchModel.selectedItem(in: store) {
                performHaptic(.alignment)
                withAnimation(selAnim) {
                    store.togglePin(selected)
                }
                notchModel.triggerPinSparkle(for: selected.id)
                return nil
            }

        case 37: // L -> Toggle Keep Shelf Open lock
            if !isEditingText, modifiers.isEmpty {
                performHaptic(.alignment)
                withAnimation(selAnim) {
                    notchModel.isPinnedOpen.toggle()
                }
                return nil
            }

        case 51: // Bare Backspace (when not typing) -> Delete selected item
            if !isEditingText, modifiers.isEmpty, let selected = notchModel.selectedItem(in: store) {
                performHaptic(.generic)
                let beforeDelete = store.clips
                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                    store.deleteClip(selected)
                    notchModel.ensureValidSelection(from: store, previousClips: beforeDelete)
                }
                return nil
            }

        default:
            break
        }

        return event
    }

    private func handleScrollWheelEvent(_ event: NSEvent) -> Bool {
        // On collapsed pill: discrete mouse wheel or horizontal trackpad flick cycles recent clips like a watch crown;
        // decisive downward trackpad pull expands immediately.
        if !notchModel.isExpanded {
            if event.hasPreciseScrollingDeltas && event.scrollingDeltaY < -6.0 && abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) * 1.6 {
                expandAnimated()
                return true
            }
            let crownDelta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
            if (!event.hasPreciseScrollingDeltas && abs(crownDelta) > 0.1) || abs(event.scrollingDeltaX) > max(3.5, abs(event.scrollingDeltaY)), !store.clips.isEmpty {
                let now = Date()
                guard now.timeIntervalSince(lastDiscreteScrollAt) >= 0.14 else { return true }
                lastDiscreteScrollAt = now
                let step = crownDelta < 0 ? 1 : -1
                let count = min(store.clips.count, 12)
                collapsedPeekIndex = (collapsedPeekIndex + step + count) % count
                let peekClip = store.clips[collapsedPeekIndex]
                performHaptic(.alignment)
                triggerCapturePulse(for: peekClip, peekLabel: "\(collapsedPeekIndex + 1)/\(count)")
                return true
            }
            return false
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        // Allow native scrolling inside Inline Quick Inspector when open
        if notchModel.showInlineInspector && abs(dy) > abs(dx) {
            return false
        }

        // In Split Inspector mode, or during horizontal two-finger trackpad inertia in Filmstrip/Wing Tabs,
        // let native 120Hz NSScrollView handle inertial scrolling smoothly!
        let mode = store.settings.notchShelfMode
        if mode == .commandList && event.hasPreciseScrollingDeltas {
            return false
        }
        if mode != .commandList && event.hasPreciseScrollingDeltas && abs(dx) >= abs(dy) {
            return false
        }

        // Decisive upward two-finger trackpad flick collapses expanded shelf smoothly (in Filmstrip & Wing Tabs)
        if mode != .commandList,
           event.hasPreciseScrollingDeltas,
           event.momentumPhase.isEmpty,
           dy > 14,
           abs(dy) > abs(dx) * 2.2,
           !notchModel.isPinnedOpen {
            collapse(force: true)
            return true
        }

        let dominantDelta = mode == .commandList ? dy : (abs(dx) > abs(dy) ? dx : dy)

        if event.phase == .ended || event.phase == .cancelled {
            scrollAccumulator = 0
            return true
        }

        guard abs(dominantDelta) > 0.01 else { return true }

        let applyScrollStep: (Int) -> Void = { [weak self] step in
            guard let self else { return }
            KlipraInputArbitrator.shared.registerKeyboardNavigation()
            let prev = self.notchModel.selectedItemID
            self.notchModel.moveSelection(by: step, in: self.store)
            if self.notchModel.selectedItemID != prev {
                self.performHaptic(.alignment)
            }
        }

        if !event.hasPreciseScrollingDeltas {
            // Discrete mouse wheel: watch-crown detent step
            let now = Date()
            let minInterval: TimeInterval = (mode == .wingTabs) ? 0.075 : 0.055
            guard now.timeIntervalSince(lastDiscreteScrollAt) >= minInterval else {
                return true
            }
            lastDiscreteScrollAt = now
            applyScrollStep(dominantDelta < 0 ? 1 : -1)
            return true
        }

        // Continuous trackpad / Magic Mouse: ignore inertia tail for crisp detent stepping
        if !event.momentumPhase.isEmpty {
            return true
        }

        if scrollAccumulator != 0 && (scrollAccumulator > 0) != (dominantDelta > 0) {
            scrollAccumulator = 0
        }
        scrollAccumulator += dominantDelta
        let threshold: CGFloat = (mode == .wingTabs) ? 26 : 32
        if abs(scrollAccumulator) >= threshold {
            applyScrollStep(scrollAccumulator < 0 ? 1 : -1)
            scrollAccumulator = 0
        }
        return true
    }

    // MARK: - Unified Screen-Coordinate Hover Tracking (Zero-Drop, Zero-Race)

    private func invalidateHotZoneCache() {
        cachedCollapsedHotZones = nil
    }

    private func screenDisplayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }

    private func scheduleCoalescedHoverEvaluation(immediate: Bool = false) {
        guard store.settings.notchShelfEnabled || notchModel.isExpanded, panel != nil else { return }
        let now = CFAbsoluteTimeGetCurrent()
        let mouseLoc = NSEvent.mouseLocation
        let buttons = NSEvent.pressedMouseButtons
        let buttonsChanged = buttons != lastHoverEvalButtons

        if !immediate && !buttonsChanged {
            let dx = mouseLoc.x - lastHoverEvalPoint.x
            let dy = mouseLoc.y - lastHoverEvalPoint.y
            if (dx * dx + dy * dy) < 2.25 {
                return
            }
        }

        let minInterval: CFAbsoluteTime = 1.0 / 45.0
        let elapsed = now - lastHoverEvalTime
        if immediate || buttonsChanged || elapsed >= minInterval {
            trailingHoverEvalWorkItem?.cancel()
            trailingHoverEvalWorkItem = nil
            lastHoverEvalTime = now
            lastHoverEvalPoint = mouseLoc
            lastHoverEvalButtons = buttons
            evaluateCursorHoverState(mouseLoc: mouseLoc, isDraggingNow: buttons != 0)
            return
        }

        guard trailingHoverEvalWorkItem == nil else { return }
        let remaining = max(0.008, minInterval - elapsed)
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.trailingHoverEvalWorkItem = nil
            let loc = NSEvent.mouseLocation
            let btns = NSEvent.pressedMouseButtons
            self.lastHoverEvalTime = CFAbsoluteTimeGetCurrent()
            self.lastHoverEvalPoint = loc
            self.lastHoverEvalButtons = btns
            self.evaluateCursorHoverState(mouseLoc: loc, isDraggingNow: btns != 0)
        }
        trailingHoverEvalWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    private func installPersistentHoverMonitors() {
        guard globalMouseMonitor == nil, localMouseMonitor == nil else { return }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            guard let self else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self.scheduleCoalescedHoverEvaluation()
                }
            } else if !self.globalHoverDispatchPending {
                self.globalHoverDispatchPending = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.globalHoverDispatchPending = false
                    self.scheduleCoalescedHoverEvaluation()
                }
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.scheduleCoalescedHoverEvaluation()
            return event
        }
    }

    private func removePersistentHoverMonitors() {
        trailingHoverEvalWorkItem?.cancel()
        trailingHoverEvalWorkItem = nil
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
        let metrics = NotchScreenMetrics.from(screen: screen)
        let solution = NotchGeometryEngine.solve(
            screen: metrics,
            request: makeLayoutRequest(
                expanded: notchModel.isExpanded,
                pulsing: notchModel.capturePulseClip != nil
            )
        )
        return solution.hotZoneRect
    }

    private func collapsedHotZoneEntries(screens: [NSScreen], builtInOnly: Bool) -> [(screenID: CGDirectDisplayID, rect: NSRect, suppressed: Bool)] {
        let now = CFAbsoluteTimeGetCurrent()
        let request = makeLayoutRequest(expanded: false, pulsing: notchModel.capturePulseClip != nil)
        if let cached = cachedCollapsedHotZones,
           (now - cached.timestamp) < 0.25,
           cached.request == request,
           cached.builtInOnly == builtInOnly,
           cached.entries.count == screens.count {
            return cached.entries
        }
        let entries: [(screenID: CGDirectDisplayID, rect: NSRect, suppressed: Bool)] = screens.map { screen in
            let metrics = NotchScreenMetrics.from(screen: screen)
            let sol = NotchGeometryEngine.solve(screen: metrics, request: request)
            return (screenDisplayID(screen), sol.hotZoneRect, sol.isSuppressedForFullScreen)
        }
        cachedCollapsedHotZones = (now, request, builtInOnly, entries)
        return entries
    }

    private func resolveCurrentHotZone(mouseLoc: NSPoint) -> (inside: Bool, collapsedRect: NSRect?) {
        guard store.settings.notchShelfEnabled || notchModel.isExpanded, let panel else { return (false, nil) }
        if !notchModel.isExpanded {
            let screens = NSScreen.screens
            guard !screens.isEmpty else { return (false, nil) }
            let builtInOnly = store.settings.notchExternalDisplayMode == .builtInOnly
            let entries = collapsedHotZoneEntries(screens: screens, builtInOnly: builtInOnly)

            if builtInOnly {
                let targetIndex = screens.firstIndex(where: { $0.safeAreaInsets.top > 0 })
                    ?? screens.firstIndex(where: { $0 === NSScreen.main })
                    ?? 0
                let targetScreen = screens[targetIndex]
                let entry = entries[targetIndex]
                guard !entry.suppressed else { return (false, nil) }
                if panel.screen !== targetScreen || !panel.isVisible {
                    updatePanelFrame(expanded: false, pulsing: notchModel.capturePulseClip != nil, followCursorScreen: false)
                }
                return (entry.rect.contains(mouseLoc), entry.rect)
            }

            let cursorScreen = screens.first(where: { $0.frame.contains(mouseLoc) })
            let fallbackScreen = cursorScreen ?? panel.screen ?? NSScreen.main ?? screens.first
            let fallbackScreenID = fallbackScreen.map(screenDisplayID)
            let fallbackEntry = fallbackScreenID.flatMap { id in entries.first(where: { $0.screenID == id }) }
            let collapsedRect = (fallbackEntry.map { $0.suppressed ? nil : $0.rect }) ?? nil

            // Multi-monitor awareness: if the cursor enters the top-center notch zone of any non-fullscreen
            // screen, smoothly reposition & restore the collapsed shelf to that screen automatically.
            if let matchedIndex = entries.firstIndex(where: { !$0.suppressed && $0.rect.contains(mouseLoc) }) {
                let matchedScreen = screens[matchedIndex]
                if panel.screen !== matchedScreen || !panel.isVisible {
                    let now = Date()
                    if now.timeIntervalSince(lastDisplaySwitchAt) >= 0.12 {
                        lastDisplaySwitchAt = now
                        updatePanelFrame(expanded: false, pulsing: notchModel.capturePulseClip != nil, followCursorScreen: true)
                    }
                }
                return (true, entries[matchedIndex].rect)
            }
            return (false, collapsedRect)
        }
        guard panel.isVisible else { return (false, nil) }
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return (false, nil) }
        return (currentHotZoneRect(on: screen).contains(mouseLoc), nil)
    }

    private func isCursorInsideCurrentHotZone() -> Bool {
        resolveCurrentHotZone(mouseLoc: NSEvent.mouseLocation).inside
    }

    private func hasActivePopUpMenu() -> Bool {
        NSApp.windows.contains { win in
            win.isVisible && win !== panel && win.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
        }
    }

    private var isActivelySearchingInNotch: Bool {
        guard let panel else { return false }
        let editingText = panel.firstResponder is NSTextView
        if notchModel.showSearchField && editingText {
            return true
        }
        // In Command Pod mode, only block hover-collapse once user has actually typed a filter query
        return store.settings.notchShelfMode == .commandList && editingText && !notchModel.searchQuery.isEmpty
    }

    private func isPoint(_ point: NSPoint, insideExpandedHaloOf rect: NSRect?, expandX: CGFloat, expandY: CGFloat) -> Bool {
        guard let rect else { return false }
        let halo = NSRect(
            x: rect.minX - expandX,
            y: rect.minY - expandY,
            width: rect.width + expandX * 2,
            height: rect.height + expandY
        )
        return halo.contains(point)
    }

    private func evaluateCursorHoverState(
        mouseLoc: NSPoint = NSEvent.mouseLocation,
        isDraggingNow: Bool = NSEvent.pressedMouseButtons != 0
    ) {
        guard store.settings.notchShelfEnabled || notchModel.isExpanded, panel != nil else { return }
        let zone = resolveCurrentHotZone(mouseLoc: mouseLoc)
        let inside = zone.inside
        let collapsedRect = zone.collapsedRect

        // Reset Drag-to-Wake and internal outbound drag flags once mouse button is released
        if !isDraggingNow && store.draggingClipID != nil {
            store.draggingClipID = nil
        }
        if notchModel.isDragWakeActive && !isDraggingNow && !notchModel.isDropTargeted {
            withAnimation(store.settings.notchAnimationStyle.selectionAnimation(
                reduceMotion: KlipraMotion.systemReduceMotion
            )) {
                notchModel.isDragWakeActive = false
            }
        }

        // Magnetic Hover Pull: subtle 3pt expansion as cursor approaches the collapsed Notch halo
        if !notchModel.isExpanded {
            let nearMagnetic = inside || isPoint(mouseLoc, insideExpandedHaloOf: collapsedRect, expandX: 28, expandY: 18)
            if notchModel.isMagneticNear != nearMagnetic || notchModel.isHoveringPill != inside {
                let anim = store.settings.notchAnimationStyle.selectionAnimation(
                    reduceMotion: KlipraMotion.systemReduceMotion
                )
                withAnimation(anim) {
                    if notchModel.isMagneticNear != nearMagnetic {
                        notchModel.isMagneticNear = nearMagnetic
                    }
                    if notchModel.isHoveringPill != inside {
                        notchModel.isHoveringPill = inside
                    }
                }
            }
        }

        // Drag-to-Wake Fast-Path: dragging any file/image/text toward the top notch corridor opens Drop Drawer immediately!
        if !notchModel.isExpanded && isDraggingNow && (inside || isPoint(mouseLoc, insideExpandedHaloOf: collapsedRect, expandX: 54, expandY: 22)) {
            lastCursorInsideHotZone = true
            notchModel.isDragWakeActive = true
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
                awaitingFirstHoverAfterKeyboardOpen = false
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

            // Opened by hotkey and never hovered yet: the cursor "leaving" is just it being elsewhere.
            if awaitingFirstHoverAfterKeyboardOpen {
                lastCursorInsideHotZone = false
                return
            }

            // Left expanded hot zone -> schedule gentle collapse unless locked/searching/dragging/menu
            if lastCursorInsideHotZone || hoverWorkItem == nil {
                lastCursorInsideHotZone = false
                guard !notchModel.isDropTargeted,
                      !notchModel.isPinnedOpen,
                      NSEvent.pressedMouseButtons == 0,
                      !isActivelySearchingInNotch,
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
                          !self.isActivelySearchingInNotch,
                          !self.hasActivePopUpMenu() else {
                        return
                    }
                    self.collapse()
                }
                hoverWorkItem = closeWork
                // Give a brief grace boost right after opening so diagonal movement from pill to outer cards never collapses
                let baseDelay = store.settings.notchCollapseDelay.seconds
                let sinceOpen = Date().timeIntervalSince(lastHotZoneEntryTime)
                let effectiveDelay = sinceOpen < 0.75 ? max(baseDelay, 0.55) : baseDelay
                DispatchQueue.main.asyncAfter(deadline: .now() + effectiveDelay, execute: closeWork)
            }
        }
    }
}
