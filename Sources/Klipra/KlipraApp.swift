import AppKit
import Combine
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    static let shared = AppCoordinator()

    let store: ClipboardStore
    private let hotkeys = GlobalHotkeyManager()
    private var quickPasteController: QuickPastePanelController?
    private var quickPreviewController: QuickPreviewPanelController?
    private var notchShelfController: NotchShelfController?
    private var toastHUDController: ToastHUDController?
    private var pasteQueueFloatingController: PasteQueueFloatingController?
    private var settingsWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    private var workspaceObserver: NSObjectProtocol?
    private var hasStarted = false

    private init() {
        self.store = ClipboardStore()
    }

    /// Called once AppKit finishes launching (`applicationDidFinishLaunching`).
    func start() {
        guard !hasStarted else { return }
        hasStarted = true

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
            self?.quickPreviewController?.hide()
            self?.quickPasteController?.hide()
            self?.notchShelfController?.collapse()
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
            NSApp.appearance = appearance.nsAppearance
        }

        setupHotkeys()
        observeActiveApplications()
        observeLanguageForSettingsTitle()
        UpdateService.shared.startBackgroundScheduler { [weak self] in
            self?.store.settings.autoCheckUpdates ?? false
        }

        if store.settings.notchShelfEnabled {
            notchShelf.show()
        }

        // Immediately show the visual timeline on launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.showQuickPaste()
        }
    }

    private func observeActiveApplications() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            store.previouslyActiveApp = front
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if app.bundleIdentifier != Bundle.main.bundleIdentifier {
                    self.store.previouslyActiveApp = app
                }
            }
        }
    }

    private func observeLanguageForSettingsTitle() {
        store.$settings
            .map(\.language)
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self, let win = self.settingsWindow else { return }
                win.title = "\(self.store.t(.appName)) — \(self.store.t(.settings))"
            }
            .store(in: &cancellables)
    }

    private func applyActivationPolicy(showInDock: Bool) {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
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

    func openSettingsWindow(selecting sectionRawValue: String? = nil) {
        if let existing = settingsWindow {
            existing.title = "\(store.t(.appName)) — \(store.t(.settings))"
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
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(store.t(.appName)) — \(store.t(.settings))"
        centerWindowOnActiveScreen(window)
        window.isReleasedWhenClosed = false
        window.contentView = makeIsolatedHostingContainer(
            rootView: SettingsView(initialSectionRawValue: sectionRawValue).environmentObject(store),
            frame: initialRect
        )
        self.settingsWindow = window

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
        Task { @MainActor in
            AppCoordinator.shared.start()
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
            MenuBarStatusLabel(store: coordinator.store)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarStatusLabel: View {
    @ObservedObject var store: ClipboardStore

    var body: some View {
        if store.isQueueRecording {
            HStack(spacing: 3) {
                Image(systemName: "record.circle.fill")
                if !store.pasteQueueIDs.isEmpty {
                    Text("\(store.pasteQueueIDs.count)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                }
            }
        } else if !store.pasteQueueIDs.isEmpty {
            HStack(spacing: 3) {
                Image(systemName: "list.number")
                Text("\(store.pasteQueueIDs.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
            }
        } else if store.isPaused {
            Image(systemName: "pause.circle")
        } else {
            Image(systemName: "doc.on.clipboard.fill")
        }
    }
}
