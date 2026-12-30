import AppKit
import Foundation

/// Pure screen geometry snapshot used by `NotchGeometryEngine` so every multi-display
/// placement, menu-bar collision avoidance, narrow-screen clamp, and full-screen rule
/// is deterministic and unit-testable without requiring live physical monitors.
struct NotchScreenMetrics: Equatable {
    let frame: NSRect
    let visibleFrame: NSRect
    let safeAreaTop: CGFloat
    /// Measured physical camera notch width when available from macOS auxiliary top areas.
    let hardwareNotchWidth: CGFloat
    /// Whether a normal app window covers the whole screen. A hidden menu bar alone is not enough: users with
    /// "automatically hide the menu bar" and a hidden or side Dock have `visibleFrame == frame` all the time,
    /// and would otherwise never see the collapsed pill. Defaults to true for pure-geometry callers and tests.
    var hasScreenCoveringAppWindow: Bool = true
    /// On hardware-notched MacBooks, native full-screen Spaces still reserve `safeAreaTop` (or cover the full
    /// frame), so a separate flag tracks whether an actual full-screen app window covers the display.
    var hasNotchFullScreenWindow: Bool = false

    var hasHardwareNotch: Bool { safeAreaTop > 0 }

    /// The menu bar is absent from this screen's visible area (auto-hidden or a full-screen Space).
    var isMenuBarHidden: Bool {
        let topDelta = abs(frame.maxY - visibleFrame.maxY)
        return topDelta < 1.0 && visibleFrame.height >= frame.height - 2.0
    }

    /// True when the Dock is not reserving space on this notched display (prerequisite for a native full-screen Space).
    private var isNotchFullScreenCandidate: Bool {
        guard hasHardwareNotch else { return false }
        let noDock = abs(visibleFrame.minY - frame.minY) < 1.0 && abs(visibleFrame.width - frame.width) < 1.0
        let coversFull = abs(frame.maxY - visibleFrame.maxY) < 1.0
        let coversBelowNotch = abs((frame.maxY - safeAreaTop) - visibleFrame.maxY) < 2.0
        return noDock && (coversFull || coversBelowNotch)
    }

    /// Detects native macOS full-screen apps / video players:
    /// - Non-notch displays: menu bar is hidden AND an app window fills the screen.
    /// - Hardware-notched displays: Dock is absent AND an app window fills the full or below-notch region.
    var isLikelyFullScreen: Bool {
        if hasHardwareNotch {
            return isNotchFullScreenCandidate && hasNotchFullScreenWindow
        }
        return isMenuBarHidden && hasScreenCoveringAppWindow
    }

    @MainActor
    static func from(screen: NSScreen) -> NotchScreenMetrics {
        let frame = screen.frame
        let visibleFrame = screen.visibleFrame
        let safeTop = screen.safeAreaInsets.top

        let notchWidth: CGFloat
        if safeTop > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea,
           leftArea.width > 0,
           rightArea.width > 0 {
            let computed = frame.width - leftArea.width - rightArea.width
            notchWidth = min(max(computed, 148), 236)
        } else {
            notchWidth = safeTop > 0 ? 186 : 0
        }

        var metrics = NotchScreenMetrics(
            frame: frame,
            visibleFrame: visibleFrame,
            safeAreaTop: safeTop,
            hardwareNotchWidth: notchWidth
        )
        // Only pay for the window-list query when the cheap geometry test already suggests full screen.
        if !metrics.hasHardwareNotch && metrics.isMenuBarHidden {
            metrics.hasScreenCoveringAppWindow = screenHasCoveringAppWindow(screen, safeAreaTop: 0)
        } else if metrics.hasHardwareNotch && metrics.isNotchFullScreenCandidate {
            metrics.hasNotchFullScreenWindow = screenHasCoveringAppWindow(screen, safeAreaTop: safeTop)
        }
        return metrics
    }

    @MainActor private static var coveringWindowCache: [CGDirectDisplayID: (time: CFAbsoluteTime, value: Bool)] = [:]

    /// Looks for a visible, normal-level (layer 0) window of another app whose bounds fill the screen
    /// (or the below-notch region on a notched display). Window bounds and layers are readable without
    /// Screen Recording permission. Cached for 0.5 s because hover tracking evaluates screen metrics frequently.
    @MainActor
    private static func screenHasCoveringAppWindow(_ screen: NSScreen, safeAreaTop: CGFloat) -> Bool {
        let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let now = CFAbsoluteTimeGetCurrent()
        if let cached = coveringWindowCache[displayID], now - cached.time < 0.5 {
            return cached.value
        }
        // CG window bounds use a top-left origin relative to the primary display.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let screenRectCG = CGRect(
            x: screen.frame.minX,
            y: primaryHeight - screen.frame.maxY,
            width: screen.frame.width,
            height: screen.frame.height
        )
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let mainMenuLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]) ?? []

        // On notched displays, if a visible desktop menu bar exists at the top of this screen,
        // a window filling the below-notch region is a normal maximized/filled desktop window — not Full Screen.
        let hasVisibleMenuBarOnScreen: Bool = {
            guard safeAreaTop > 0 else { return false }
            return windows.contains { info in
                guard (info[kCGWindowLayer as String] as? Int) == mainMenuLayer,
                      (info[kCGWindowAlpha as String] as? Double ?? 1.0) > 0,
                      let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                      let bounds = CGRect(dictionaryRepresentation: boundsDict) else { return false }
                return bounds.width >= screenRectCG.width * 0.5
                    && bounds.height > 0
                    && bounds.height <= safeAreaTop + 12
                    && bounds.minX >= screenRectCG.minX - 2
                    && bounds.maxX <= screenRectCG.maxX + 2
                    && bounds.minY >= screenRectCG.minY - 2
                    && bounds.minY <= screenRectCG.minY + 4
            }
        }()

        // Windows are returned front-to-back; inspect only the topmost visible normal-level window
        // intersecting this display so a buried background maximized window never suppresses the Notch Shelf.
        var covered = false
        for info in windows {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? pid_t) != ownPID,
                  (info[kCGWindowAlpha as String] as? Double ?? 1.0) > 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width > 1,
                  bounds.height > 1,
                  bounds.intersects(screenRectCG) else { continue }
            let matchesFull = abs(bounds.minX - screenRectCG.minX) < 1
                && abs(bounds.minY - screenRectCG.minY) < 1
                && abs(bounds.width - screenRectCG.width) < 1
                && abs(bounds.height - screenRectCG.height) < 1
            if matchesFull {
                covered = true
            } else if safeAreaTop > 0 && !hasVisibleMenuBarOnScreen {
                let belowNotchHeight = screenRectCG.height - safeAreaTop
                covered = abs(bounds.minX - screenRectCG.minX) < 1
                    && abs(bounds.minY - (screenRectCG.minY + safeAreaTop)) < 2
                    && abs(bounds.width - screenRectCG.width) < 1
                    && abs(bounds.height - belowNotchHeight) < 2
            }
            break
        }
        coveringWindowCache[displayID] = (now, covered)
        return covered
    }
}

struct NotchLayoutRequest: Equatable {
    let isExpanded: Bool
    let isPulsing: Bool
    let showSearchField: Bool
    let showStyleDrawer: Bool
    let showInlineInspector: Bool
    let hasInlineQueueBar: Bool
    let isHoveringPill: Bool
    let isMagneticNear: Bool
    let isDragWakeActive: Bool
    let shelfMode: NotchShelfMode
    let externalDisplayMode: NotchExternalDisplayMode
    let shelfSize: NotchShelfSize
    let hideInFullScreen: Bool
    let forceShowInFullScreen: Bool

    init(
        isExpanded: Bool,
        isPulsing: Bool,
        showSearchField: Bool,
        showStyleDrawer: Bool = false,
        showInlineInspector: Bool = false,
        hasInlineQueueBar: Bool,
        isHoveringPill: Bool,
        isMagneticNear: Bool = false,
        isDragWakeActive: Bool = false,
        shelfMode: NotchShelfMode = .commandList,
        externalDisplayMode: NotchExternalDisplayMode,
        shelfSize: NotchShelfSize,
        hideInFullScreen: Bool,
        forceShowInFullScreen: Bool
    ) {
        self.isExpanded = isExpanded
        self.isPulsing = isPulsing
        self.showSearchField = showSearchField
        self.showStyleDrawer = showStyleDrawer
        self.showInlineInspector = showInlineInspector
        self.hasInlineQueueBar = hasInlineQueueBar
        self.isHoveringPill = isHoveringPill
        self.isMagneticNear = isMagneticNear
        self.isDragWakeActive = isDragWakeActive
        self.shelfMode = shelfMode
        self.externalDisplayMode = externalDisplayMode
        self.shelfSize = shelfSize
        self.hideInFullScreen = hideInFullScreen
        self.forceShowInFullScreen = forceShowInFullScreen
    }
}

struct NotchLayoutSolution: Equatable {
    let panelFrame: NSRect
    let hotZoneRect: NSRect
    let interactiveTopHeight: CGFloat
    let shellWidth: CGFloat
    let shellHeight: CGFloat
    let notchBaseHeight: CGFloat
    let hasHardwareNotch: Bool
    let hardwareNotchWidth: CGFloat
    let isFloatingBelowMenuBar: Bool
    let isWhisperEdgeMode: Bool
    let isSuppressedForFullScreen: Bool
    let usesFloatingLevel: Bool
}

enum NotchGeometryEngine {
    /// Top inset reserved inside the expanded shell so interactive content (headers, tabs,
    /// search inputs, pills, and cards) ALWAYS sits cleanly below the MacBook physical camera notch.
    static func expandedTopNotchClearance(
        hasHardwareNotch: Bool,
        notchBaseHeight: CGFloat,
        mode: NotchShelfMode
    ) -> CGFloat {
        guard hasHardwareNotch else { return 0 }
        return notchBaseHeight + 4
    }

    /// Extra expanded shell height needed to accommodate `expandedTopNotchClearance`
    /// without cramping cards, list rows, or footer controls.
    static func expandedNotchHeightDelta(
        hasHardwareNotch: Bool,
        notchBaseHeight: CGFloat,
        mode: NotchShelfMode
    ) -> CGFloat {
        guard hasHardwareNotch else { return 0 }
        switch mode {
        case .commandList:
            // Split-wing header lives inside top `notchBaseHeight` (replaces 32pt non-notch header cleanly)
            return max(8, notchBaseHeight - 24)
        case .carousel:
            return max(24, notchBaseHeight - 4)
        case .wingTabs:
            // Split-wing top header sits inside `notchBaseHeight`, horizontal data strip sits cleanly below camera notch!
            return max(4, notchBaseHeight - 30)
        }
    }

    static func solve(screen: NotchScreenMetrics, request: NotchLayoutRequest) -> NotchLayoutSolution {
        let hasNotch = screen.hasHardwareNotch
        let baseHeight: CGFloat = hasNotch ? max(32, min(screen.safeAreaTop, 44)) : 32
        let suppressedFullScreen = !request.isExpanded
            && !request.forceShowInFullScreen
            && request.hideInFullScreen
            && screen.isLikelyFullScreen

        // On external/secondary monitors:
        // - `.belowMenuBar` always floats below `visibleFrame.maxY`.
        // - `.autoHideEdge` uses the ultra-slim whisper top-bezel handle when idle, AND when
        //   a capture pulse arrives while collapsed, floats the pulse BELOW the menu bar so
        //   menu bar icons are NEVER blocked even for a single millisecond!
        let floatPulseBelowMenuBar = !hasNotch
            && !request.isExpanded
            && request.isPulsing
            && request.externalDisplayMode == .autoHideEdge

        let isFloatingBelowMenuBar = (!hasNotch && request.externalDisplayMode == .belowMenuBar) || floatPulseBelowMenuBar
        let isWhisperEdge = !hasNotch
            && !request.isExpanded
            && !request.isPulsing
            && request.externalDisplayMode == .autoHideEdge

        // Clamp expanded width cleanly for narrow or portrait external monitors (e.g. 720px / 900px)
        let maxSafeShellWidth = max(400, screen.frame.width - 36)
        let desiredExpandedWidth: CGFloat = {
            if request.isDragWakeActive && request.shelfMode == .wingTabs {
                return max(560, request.shelfMode.preferredWidth)
            }
            switch request.shelfMode {
            case .carousel: return request.shelfSize.preferredShellWidth
            case .commandList: return request.shelfMode.preferredWidth
            case .wingTabs:
                return hasNotch ? max(724, screen.hardwareNotchWidth + 504) : request.shelfMode.preferredWidth
            }
        }()
        let preferredExpandedShellWidth = min(desiredExpandedWidth, maxSafeShellWidth)

        let queueExtra: CGFloat = request.hasInlineQueueBar ? 32 : 0
        let notchHeightDelta = expandedNotchHeightDelta(
            hasHardwareNotch: hasNotch,
            notchBaseHeight: baseHeight,
            mode: request.shelfMode
        )
        let expandedShellHeight: CGFloat = {
            if request.isDragWakeActive && request.shelfMode == .wingTabs {
                // Temporarily expand Wing Tabs just enough to host the 3-slot Drop Drawer below the notch
                let baseH = hasNotch ? (baseHeight + 58) : request.shelfMode.baseExpandedHeight
                return max(baseH, baseHeight + 96)
            }
            switch request.shelfMode {
            case .carousel:
                let searchExtra: CGFloat = request.showSearchField ? 38 : 0
                let styleExtra: CGFloat = request.showStyleDrawer ? 42 : 0
                let inspectorExtra: CGFloat = request.showInlineInspector ? 124 : 0
                return request.shelfSize.expandedBaseHeight + notchHeightDelta + searchExtra + styleExtra + inspectorExtra + queueExtra
            case .commandList:
                return request.shelfMode.baseExpandedHeight + notchHeightDelta + queueExtra
            case .wingTabs:
                let baseH = hasNotch ? (baseHeight + 58) : request.shelfMode.baseExpandedHeight
                let searchExtra: CGFloat = request.showSearchField ? 38 : 0
                return baseH + searchExtra + queueExtra
            }
        }()

        let shellWidth: CGFloat
        let shellHeight: CGFloat
        let panelWidth: CGFloat
        let panelHeight: CGFloat
        let interactiveTopHeight: CGFloat

        if request.isExpanded {
            shellWidth = preferredExpandedShellWidth
            shellHeight = expandedShellHeight
            panelWidth = min(screen.frame.width, shellWidth + 40)
            panelHeight = shellHeight + 42
            interactiveTopHeight = shellHeight + 12
        } else if request.isPulsing {
            let maxPulseWidth = min(hasNotch ? max(448, screen.hardwareNotchWidth + 244) : 376, maxSafeShellWidth)
            shellWidth = maxPulseWidth
            shellHeight = max(38, baseHeight + 4)
            panelWidth = min(screen.frame.width, shellWidth + 36)
            panelHeight = max(68, shellHeight + 28)
            interactiveTopHeight = shellHeight + 10
        } else if isWhisperEdge {
            // Ultra-slim top-bezel whisper bar: 9pt interactive height so menu bar icons below are 100% untouched!
            shellWidth = request.isHoveringPill ? 108 : (request.isMagneticNear ? 84 : 64)
            shellHeight = 14
            panelWidth = 172
            panelHeight = 26
            interactiveTopHeight = 9
        } else {
            let notchAwareWidth = hasNotch ? max(324, screen.hardwareNotchWidth + 152) : 212
            let magneticExtraW: CGFloat = request.isHoveringPill ? 16 : (request.isMagneticNear ? 10 : 0)
            let magneticExtraH: CGFloat = request.isHoveringPill ? 3.5 : (request.isMagneticNear ? 2.5 : 0)
            shellWidth = min(notchAwareWidth + magneticExtraW, maxSafeShellWidth)
            shellHeight = baseHeight + magneticExtraH
            panelWidth = min(screen.frame.width, shellWidth + 56)
            panelHeight = max(64, baseHeight + 28)
            interactiveTopHeight = baseHeight + 8
        }

        let panelX = round(screen.frame.midX - panelWidth / 2)
        let panelY: CGFloat
        if isFloatingBelowMenuBar {
            let menuBarBottom = min(screen.visibleFrame.maxY, screen.frame.maxY - 24)
            panelY = round(menuBarBottom - panelHeight - 6)
        } else {
            panelY = round(screen.frame.maxY - panelHeight)
        }
        let panelFrame = NSRect(x: panelX, y: panelY, width: panelWidth, height: panelHeight)

        // Compute hot zone for unified screen-coordinate hover & Fitts's Law corridor
        let anchorMaxY: CGFloat = isFloatingBelowMenuBar
            ? (min(screen.visibleFrame.maxY, screen.frame.maxY - 24) - 4)
            : screen.frame.maxY

        let hotZoneRect: NSRect
        if request.isExpanded {
            let hotW = min(screen.frame.width, shellWidth + 24)
            let hotH = shellHeight + 18
            hotZoneRect = NSRect(
                x: round(screen.frame.midX - hotW / 2),
                y: round(anchorMaxY - hotH),
                width: hotW,
                height: hotH + 10
            )
        } else if isWhisperEdge {
            // Strictly topmost 10pt edge strip on external displays -> zero menu bar collisions
            let hotW: CGFloat = 152
            let edgeH: CGFloat = 10
            hotZoneRect = NSRect(
                x: round(screen.frame.midX - hotW / 2),
                y: round(screen.frame.maxY - edgeH),
                width: hotW,
                height: edgeH + 6
            )
        } else {
            let hotW = min(screen.frame.width, shellWidth + 20)
            let hotH = shellHeight + 10
            hotZoneRect = NSRect(
                x: round(screen.frame.midX - hotW / 2),
                y: round(anchorMaxY - hotH),
                width: hotW,
                height: hotH + 8
            )
        }

        return NotchLayoutSolution(
            panelFrame: panelFrame,
            hotZoneRect: hotZoneRect,
            interactiveTopHeight: interactiveTopHeight,
            shellWidth: shellWidth,
            shellHeight: shellHeight,
            notchBaseHeight: baseHeight,
            hasHardwareNotch: hasNotch,
            hardwareNotchWidth: screen.hardwareNotchWidth,
            isFloatingBelowMenuBar: isFloatingBelowMenuBar,
            isWhisperEdgeMode: isWhisperEdge,
            isSuppressedForFullScreen: suppressedFullScreen,
            usesFloatingLevel: isFloatingBelowMenuBar
        )
    }
}
