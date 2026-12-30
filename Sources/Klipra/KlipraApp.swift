import AppKit
import Carbon
import Combine
import SwiftUI

/// Narrow status snapshot observed by the system MenuBarExtra icon so search typing, selection changes,
/// and clip edits never trigger redundant macOS status bar item redraws.
@MainActor
final class MenuBarStatusModel: ObservableObject {
    struct Snapshot: Equatable {
        let isQueueRecording: Bool
        let pasteQueueCount: Int
        let isQueuePaused: Bool
        let isPaused: Bool
        let language: AppLanguage
    }

    @Published private(set) var snapshot: Snapshot

    init(store: ClipboardStore, cancellables: inout Set<AnyCancellable>) {
        self.snapshot = Snapshot(
            isQueueRecording: store.isQueueRecording,
            pasteQueueCount: store.pasteQueueIDs.count,
            isQueuePaused: store.isQueuePaused,
            isPaused: store.isPaused,
            language: store.settings.language
        )

        Publishers.CombineLatest(
            Publishers.CombineLatest4(
                store.$isQueueRecording,
                store.$pasteQueueIDs.map(\.count),
                store.$isQueuePaused,
                store.$isPaused
            ),
            store.$settings.map(\.language)
        )
        .map { primary, lang in
            Snapshot(
                isQueueRecording: primary.0,
                pasteQueueCount: primary.1,
                isQueuePaused: primary.2,
                isPaused: primary.3,
                language: lang
            )
        }
        .removeDuplicates()
        .receive(on: RunLoop.main)
        .sink { [weak self] next in
            self?.snapshot = next
        }
        .store(in: &cancellables)
    }
}

@MainActor
final class AppCoordinator: ObservableObject {
    static let shared = AppCoordinator()

    let store: ClipboardStore
    let menuBarStatus: MenuBarStatusModel
    private let hotkeys = GlobalHotkeyManager()
    private var quickPasteController: QuickPastePanelController?
    private var quickPreviewController: QuickPreviewPanelController?
    private var notchShelfController: NotchShelfController?
    private var toastHUDController: ToastHUDController?
    private var pasteQueueFloatingController: PasteQueueFloatingController?
    private var settingsWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    private var hasStarted = false

    private init() {
        let store = ClipboardStore()
        self.store = store
        self.menuBarStatus = MenuBarStatusModel(store: store, cancellables: &cancellables)
    }

    /// Detects whether macOS launched Klipra silently at login (`keyAELaunchedAsLogInItem`)
    /// so Login Item startup stays quietly resident in the Menu Bar & Notch without stealing focus.
    static func wasLaunchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else {
            return false
        }
        guard event.eventID == kAEOpenApplication else {
            return false
        }
        let prop = event.paramDescriptor(forKeyword: keyAEPropData)
        return prop?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Called once AppKit finishes launching (`applicationDidFinishLaunching`).
    func start(launchedAsLoginItem: Bool? = nil) {
        guard !hasStarted else { return }
        hasStarted = true
        let isLoginItem = launchedAsLoginItem ?? Self.wasLaunchedAsLoginItem()

        applyActivationPolicy(showInDock: store.settings.showInDock)
        NSApp.appearance = store.settings.appearance.nsAppearance

        let quickPaste = QuickPastePanelController(
            store: store,
            onToggleNotch: { [weak self] in
                self?.toggleNotchShelf()
            },
            onOpenSettings: { [weak self] in
                self?.openSettingsWindow()
            }
        )
        self.quickPasteController = quickPaste

        let quickPreview = QuickPreviewPanelController(store: store)
        self.quickPreviewController = quickPreview

        let toastHUD = ToastHUDController(store: store)
        self.toastHUDController = toastHUD

        let pasteQueueWidget = PasteQueueFloatingController(
            store: store,
            onOpenTimeline: { [weak self] in
                self?.showQuickPaste()
            }
        )
        self.pasteQueueFloatingController = pasteQueueWidget

        let notchShelf = NotchShelfController(
            store: store,
            onOpenTimeline: { [weak self] in
                self?.showQuickPaste()
            }
        )
        self.notchShelfController = notchShelf

        store.onRequestHideOverlays = { [weak self] in
            self?.store.previewClipID = nil
            self?.quickPreviewController?.hide(instantForPaste: true)
            self?.quickPasteController?.hide(instantForPaste: true)
            self?.notchShelfController?.collapse(force: false, instantForPaste: true)
        }

        store.onSettingsNotchChanged = { [weak self] enabled in
            self?.notchShelfController?.setEnabled(enabled)
        }

        store.onSettingsDockChanged = { [weak self] showInDock in
            self?.applyActivationPolicy(showInDock: showInDock)
        }

        store.onSettingsHotkeysChanged = { [weak self] shortcuts in
            self?.hotkeys.register(shortcuts: shortcuts)
        }

        store.onShortcutRecordingStateChanged = { [weak self] isRecording in
            self?.hotkeys.setSuspendedForRecording(isRecording)
        }

        store.onSettingsAppearanceChanged = { appearance in
            let target = appearance.nsAppearance
            if NSApp.appearance?.name != target?.name {
                NSApp.appearance = target
            }
        }

        // `store.previouslyActiveApp` is kept current by ClipboardStore's own workspace observer.
        installMainMenu()
        setupHotkeys()
        observeLanguageForSettingsTitle()
        UpdateService.shared.startBackgroundScheduler { [weak self] in
            self?.store.settings.autoCheckUpdates ?? false
        }

        if store.settings.notchShelfEnabled {
            notchShelf.show()
        }

        // Show visual timeline on manual launch, but stay quietly resident when auto-launched at macOS login.
        if !isLoginItem {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.showQuickPaste()
            }
        }
    }

    private func observeLanguageForSettingsTitle() {
        store.$settings
            .map(\.language)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                self.installMainMenu()
                if let win = self.settingsWindow {
                    win.title = "\(self.store.t(.appName)) — \(self.store.t(.settings))"
                }
            }
            .store(in: &cancellables)
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()
        let appName = store.t(.appName)

        // 1. Application Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: appName)
        let aboutItem = NSMenuItem(title: "\(store.t(.tabAbout)) \(appName)", action: #selector(menuOpenAbout), keyEquivalent: "")
        aboutItem.target = self
        appMenu.addItem(aboutItem)
        appMenu.addItem(.separator())

        let settingsItem = NSMenuItem(title: store.t(.settingsEllipsis), action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())

        appMenu.addItem(withTitle: store.tf(.menuHideAppFormat, appName), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: store.t(.menuHideOthers), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: store.t(.menuShowAll), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: store.t(.quit), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: store.t(.menuFile))
        let newSnippetItem = NSMenuItem(title: store.t(.newSnippet), action: #selector(menuNewSnippet), keyEquivalent: "n")
        newSnippetItem.target = self
        fileMenu.addItem(newSnippetItem)

        let timelineItem = NSMenuItem(title: store.t(.visualTimeline), action: #selector(menuShowTimeline), keyEquivalent: "")
        timelineItem.target = self
        fileMenu.addItem(timelineItem)

        let notchItem = NSMenuItem(title: store.t(.tabNotchShelf), action: #selector(menuToggleNotch), keyEquivalent: "")
        notchItem.target = self
        fileMenu.addItem(notchItem)
        fileMenu.addItem(.separator())

        fileMenu.addItem(withTitle: store.t(.close), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Edit Menu (standard responder chain for TextFields & Editors)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: store.t(.menuEdit))
        editMenu.addItem(withTitle: store.t(.menuUndo), action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: store.t(.menuRedo), action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: store.t(.menuCut), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: store.t(.copy), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: store.t(.paste), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: store.t(.menuSelectAll), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let findItem = NSMenuItem(title: store.t(.searchPlaceholder), action: #selector(menuFocusSearch), keyEquivalent: "f")
        findItem.target = self
        editMenu.addItem(findItem)
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 4. Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: store.t(.menuWindow))
        windowMenu.addItem(withTitle: store.t(.menuMinimize), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: store.t(.menuZoom), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: store.t(.menuBringAllToFront), action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func menuOpenSettings() {
        openSettingsWindow()
    }

    @objc private func menuOpenAbout() {
        openSettingsWindow(selecting: "about")
    }

    @objc private func menuShowTimeline() {
        showQuickPaste()
    }

    @objc private func menuToggleNotch() {
        toggleNotchShelf()
    }

    @objc private func menuNewSnippet() {
        showQuickPaste()
        store.newSnippetTrigger = UUID()
    }

    @objc private func menuFocusSearch() {
        showQuickPaste()
        store.searchFocusTrigger = UUID()
    }

    private func applyActivationPolicy(showInDock: Bool) {
        let target: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != target else { return }
        NSApp.setActivationPolicy(target)
    }

    private func setupHotkeys() {
        hotkeys.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleQuickPaste:
                self.toggleQuickPaste()
            case .toggleNotchShelf:
                self.toggleNotchShelf()
            case .togglePasteQueue:
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                self.store.togglePasteQueueMode()
            case .pasteNextFromQueue:
                if let front = NSWorkspace.shared.frontmostApplication,
                   front.bundleIdentifier != Bundle.main.bundleIdentifier {
                    self.store.previouslyActiveApp = front
                }
                self.store.pasteNextFromQueue()
            default:
                if let slot = action.quickSlotIndex {
                    if let front = NSWorkspace.shared.frontmostApplication,
                       front.bundleIdentifier != Bundle.main.bundleIdentifier {
                        self.store.previouslyActiveApp = front
                    }
                    self.store.quickPasteRecent(slotIndex: slot)
                }
            }
        }
        hotkeys.register(shortcuts: store.settings.shortcuts)
    }

    func showQuickPaste() {
        quickPasteController?.show()
    }

    func toggleQuickPaste() {
        quickPasteController?.toggle()
    }

    func toggleNotchShelf() {
        notchShelfController?.toggleExpanded()
    }

    nonisolated static let selectSettingsSectionNotification = Notification.Name("klipra.selectSettingsSection")
    /// Posted when the Settings window closes or loses key focus, so an active shortcut recorder stops capturing keys.
    nonisolated static let settingsWindowWillCloseNotification = Notification.Name("klipra.settingsWindowWillClose")
    /// Posted when the Settings window becomes key again so stale disk usage / login item state refreshes.
    nonisolated static let settingsWindowDidBecomeKeyNotification = Notification.Name("klipra.settingsWindowDidBecomeKey")

    func openSettingsWindow(selecting sectionRawValue: String? = nil) {
        if let existing = settingsWindow {
            existing.title = "\(store.t(.appName)) — \(store.t(.settings))"
            if existing.isMiniaturized {
                existing.deminiaturize(nil)
            }
            if !existing.isVisible {
                centerWindowOnActiveScreen(existing)
            }
            if let sectionRawValue {
                NotificationCenter.default.post(
                    name: Self.selectSettingsSectionNotification,
                    object: sectionRawValue
                )
            }
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let initialRect = NSRect(x: 0, y: 0, width: 700, height: 520)
        let window = NSWindow(
            contentRect: initialRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 680, height: 480)
        window.maxSize = NSSize(width: 960, height: 760)
        window.title = "\(store.t(.appName)) — \(store.t(.settings))"
        if !window.setFrameUsingName("KlipraSettingsWindow") {
            centerWindowOnActiveScreen(window)
        }
        window.setFrameAutosaveName("KlipraSettingsWindow")
        window.isReleasedWhenClosed = false
        window.contentView = makeIsolatedHostingContainer(
            rootView: SettingsView(initialSectionRawValue: sectionRawValue).environmentObject(store),
            frame: initialRect
        )
        self.settingsWindow = window
        // Track window lifecycle via Combine cancellables so observer tokens are deterministically managed.
        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: window)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: window))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                NotificationCenter.default.post(name: Self.settingsWindowWillCloseNotification, object: nil)
                self?.hotkeys.setSuspendedForRecording(false)
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification, object: window)
            .receive(on: RunLoop.main)
            .sink { _ in
                NotificationCenter.default.post(name: Self.settingsWindowDidBecomeKeyNotification, object: nil)
            }
            .store(in: &cancellables)

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func centerWindowOnActiveScreen(_ window: NSWindow) {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else {
            window.center()
            return
        }
        let size = window.frame.size
        let x = max(vf.minX, min(vf.maxX - size.width, vf.midX - size.width / 2))
        let y = max(vf.minY, min(vf.maxY - size.height, vf.midY - size.height / 2))
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

final class KlipraAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Read `currentAppleEvent` synchronously inside the launch callback before AppKit clears it.
        MainActor.assumeIsolated {
            let isLoginItem = AppCoordinator.wasLaunchedAsLoginItem()
            AppCoordinator.shared.start(launchedAsLoginItem: isLoginItem)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            AppCoordinator.shared.showQuickPaste()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            AppCoordinator.shared.store.flushPendingPersistence()
        }
    }
}

@main
struct KlipraApp: App {
    @NSApplicationDelegateAdaptor(KlipraAppDelegate.self) private var appDelegate
    @ObservedObject private var coordinator = AppCoordinator.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(
                onOpenTimeline: { coordinator.showQuickPaste() },
                onToggleNotch: { coordinator.toggleNotchShelf() },
                onOpenSettings: { section in coordinator.openSettingsWindow(selecting: section) }
            )
            .environmentObject(coordinator.store)
        } label: {
            MenuBarStatusLabel(model: coordinator.menuBarStatus)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarStatusLabel: View {
    @ObservedObject var model: MenuBarStatusModel

    private func t(_ key: L10nKey) -> String {
        L10n.string(key, language: model.snapshot.language)
    }

    private func tf(_ key: L10nKey, _ args: CVarArg...) -> String {
        String(format: L10n.string(key, language: model.snapshot.language), arguments: args)
    }

    var body: some View {
        let state = model.snapshot
        Group {
            if state.isQueueRecording {
                HStack(spacing: 3) {
                    Image(systemName: "record.circle.fill")
                    if state.pasteQueueCount > 0 {
                        Text(verbatim: "\(state.pasteQueueCount)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }
                .accessibilityLabel("\(t(.appName)) — \(t(.queueRecordingBadge)) (\(state.pasteQueueCount))")
            } else if state.pasteQueueCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: state.isQueuePaused ? "pause.circle.fill" : "list.number")
                        .contentTransition(.symbolEffect(.replace))
                    Text(verbatim: "\(state.pasteQueueCount)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .accessibilityLabel(
                    state.isQueuePaused
                        ? "\(t(.appName)) — \(tf(.pasteQueueLabel, state.pasteQueueCount)) (\(t(.queuePausedBadge)))"
                        : "\(t(.appName)) — \(tf(.pasteQueueLabel, state.pasteQueueCount))"
                )
            } else if state.isPaused {
                Image(systemName: "pause.circle")
                    .accessibilityLabel("\(t(.appName)) — \(t(.paused))")
            } else {
                Image(systemName: "doc.on.clipboard.fill")
                    .accessibilityLabel(t(.appName))
            }
        }
    }
}
