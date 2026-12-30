import AppKit
import SwiftUI

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case notch
    case shortcuts
    case privacy
    case ocrStorage
    case insights
    case about

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .general: return .tabGeneral
        case .notch: return .tabNotchShelf
        case .shortcuts: return .tabShortcuts
        case .privacy: return .tabPrivacy
        case .ocrStorage: return .tabOCRStorage
        case .insights: return .tabInsights
        case .about: return .tabAbout
        }
    }

    var systemImage: String {
        switch self {
        case .general: return "gearshape.fill"
        case .notch: return "menubar.dock.rectangle"
        case .shortcuts: return "command"
        case .privacy: return "hand.raised.fill"
        case .ocrStorage: return "text.viewfinder"
        case .insights: return "chart.bar.xaxis"
        case .about: return "info.circle.fill"
        }
    }

    var badgeTint: Color {
        switch self {
        case .general: return Color(nsColor: .systemGray)
        case .notch: return Color(nsColor: .systemIndigo)
        case .shortcuts: return Color(nsColor: .systemBlue)
        case .privacy: return Color(nsColor: .systemOrange)
        case .ocrStorage: return Color(nsColor: .systemTeal)
        case .insights: return Color(nsColor: .systemGreen)
        case .about: return Color(nsColor: .systemPurple)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: ClipboardStore
    @ObservedObject var updater = UpdateService.shared
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace private var sidebarNamespace
    @State private var selectedSection: SettingsSection
    @State private var hoveredSection: SettingsSection? = nil
    @State var newIgnoredBundleID: String = ""
    @State var bundleIDShakeTrigger: CGFloat = 0
    @State var activeRecorderID: String? = nil
    @State var conflictShakeCounts: [String: CGFloat] = [:]
    @State var confirmingClearUnpinned: Bool = false
    @State var clearUnpinnedConfirmToken: Int = 0
    @State var confirmingClearAll: Bool = false
    @State var clearAllConfirmToken: Int = 0
    @State private var accessibilityGranted: Bool = PasteService.hasAccessibilityPermission
    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State var diskUsageText: String = "—"
    @State var copiedBrewCommand: Bool = false
    @State var copiedBrewToken: Int = 0

    init(initialSectionRawValue: String? = nil) {
        let initial = initialSectionRawValue.flatMap(SettingsSection.init(rawValue:)) ?? .general
        _selectedSection = State(initialValue: initial)
    }

    var appVersionLabel: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "v\(ver)"
    }

    var body: some View {
        HStack(spacing: 0) {
            settingsSidebar
                .frame(width: 186)
                .background(Color.primary.opacity(0.03))

            Divider().opacity(0.6)

            Group {
                switch selectedSection {
                case .general:
                    generalTab
                case .notch:
                    notchTab
                case .shortcuts:
                    shortcutsTab
                case .privacy:
                    privacyTab
                case .ocrStorage:
                    ocrAndStorageTab
                case .insights:
                    insightsTab
                case .about:
                    aboutTab
                }
            }
            .id(selectedSection)
            .transition(.opacity)
            .animation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion), value: selectedSection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: selectedSection) { _, newSection in
                activeRecorderID = nil
                clearAllConfirmToken += 1
                confirmingClearAll = false
                if newSection == .ocrStorage {
                    refreshDiskUsage()
                }
            }
        }
        .frame(minWidth: 680, minHeight: 480)
        .onAppear {
            accessibilityGranted = PasteService.hasAccessibilityPermission
            launchAtLogin = LaunchAtLoginService.isEnabled
            refreshDiskUsage()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            accessibilityGranted = PasteService.hasAccessibilityPermission
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            activeRecorderID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: AppCoordinator.settingsWindowDidBecomeKeyNotification)) { _ in
            accessibilityGranted = PasteService.hasAccessibilityPermission
            launchAtLogin = LaunchAtLoginService.isEnabled
            if selectedSection == .ocrStorage {
                refreshDiskUsage()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AppCoordinator.settingsWindowWillCloseNotification)) { _ in
            // Ends any active recording: the recorder pill stops its key monitors when `isRecording` turns false.
            activeRecorderID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: AppCoordinator.selectSettingsSectionNotification)) { note in
            if let raw = note.object as? String,
               let target = SettingsSection(rawValue: raw) {
                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                    selectedSection = target
                }
            }
        }
    }

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsSection.allCases) { section in
                let isSelected = selectedSection == section
                let isHovered = hoveredSection == section
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        selectedSection = section
                    }
                } label: {
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? section.badgeTint : section.badgeTint.opacity(0.14))
                            Image(systemName: section.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isSelected ? Color.white : section.badgeTint)
                        }
                        .frame(width: 22, height: 22)

                        Text(store.t(section.l10nKey))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(Color.primary.opacity(isSelected ? 1.0 : 0.78))
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        if section == .about && updater.status.hasUpdateAvailable {
                            KlipraStatusDot(color: Color(nsColor: .systemGreen), size: 6.5, isPulsing: true)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .fill(Color.primary.opacity(0.085))
                                .matchedGeometryEffect(id: "settingsSidebarSelection", in: sidebarNamespace)
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        }
                    }
                    .contentShape(Rectangle())
                    .animation(KlipraMotion.hover, value: isHovered)
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.975))
                .onHover { hovering in
                    hoveredSection = hovering ? section : (hoveredSection == section ? nil : hoveredSection)
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .padding(.horizontal, 8)
            }

            Spacer()

            HStack(spacing: 5) {
                KlipraStatusDot(
                    color: store.isPaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen),
                    size: 6,
                    isPulsing: false
                )
                Text(store.tf(.clipsCountFormat, store.clips.count))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .padding(.top, 12)
        .onDisappear {
            hoveredSection = nil
        }
    }

    func refreshDiskUsage() {
        store.storage.calculateTotalStorageSizeAsync { bytes in
            diskUsageText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section(store.t(.sectionLanguage)) {
                Picker(store.t(.appLanguageLabel), selection: $store.settings.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeDisplayName).tag(lang)
                    }
                }

                Picker(store.t(.appearanceLabel), selection: $store.settings.appearance) {
                    ForEach(AppAppearance.allCases) { mode in
                        Text(store.t(mode.l10nKey)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker(store.t(.cardDensityLabel), selection: $store.settings.cardDensity) {
                    ForEach(CardDensity.allCases) { density in
                        Text(store.t(density.l10nKey)).tag(density)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section(store.t(.sectionHistoryBehavior)) {
                Picker(store.t(.unpinnedHistoryLimit), selection: $store.settings.historyLimit) {
                    Text(store.tf(.clipsUnit, 100)).tag(100)
                    Text(store.tf(.clipsUnit, 250)).tag(250)
                    Text(store.tf(.clipsUnit, 500)).tag(500)
                    Text(store.tf(.clipsUnit, 1000)).tag(1000)
                    Text(store.t(.limitUnlimited)).tag(0)
                }

                Toggle(store.t(.directPasteToggle), isOn: $store.settings.directPasteEnabled)
                Toggle(store.t(.pastePlainByDefaultToggle), isOn: $store.settings.pasteAsPlainTextByDefault)
                Toggle(store.t(.pinToTopFirstToggle), isOn: $store.settings.pinToTopFirst)
                Toggle(store.t(.playSoundToggle), isOn: $store.settings.playSoundOnCopy)
                Toggle(store.t(.showInDockToggle), isOn: $store.settings.showInDock)
                Toggle(store.t(.launchAtLoginToggle), isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        if LaunchAtLoginService.setEnabled(newValue) {
                            launchAtLogin = LaunchAtLoginService.isEnabled
                        }
                    }
                ))
            }

            Section(store.t(.sectionAccessibility)) {
                HStack {
                    Image(systemName: accessibilityGranted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(accessibilityGranted ? .green : .orange)
                        .contentTransition(.symbolEffect(.replace))
                    Text(store.t(accessibilityGranted ? .accessibilityGrantedText : .accessibilityMissingText))
                        .font(.callout)
                    Spacer()
                    if !accessibilityGranted {
                        Button(store.t(.grantAccess)) {
                            PasteService.requestAccessibilityPermissionPrompt()
                            PasteService.openAccessibilitySettings()
                        }
                    }
                    Button(store.t(.refresh)) {
                        accessibilityGranted = PasteService.hasAccessibilityPermission
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

}
