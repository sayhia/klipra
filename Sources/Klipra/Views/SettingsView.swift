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

    var iconColor: Color {
        switch self {
        case .general: return Color(hex: "#6366F1") ?? .indigo
        case .notch: return Color(hex: "#8B5CF6") ?? .purple
        case .shortcuts: return Color(hex: "#3B82F6") ?? .blue
        case .privacy: return Color(hex: "#F59E0B") ?? .orange
        case .ocrStorage: return Color(hex: "#10B981") ?? .green
        case .insights: return Color(hex: "#EC4899") ?? .pink
        case .about: return Color(hex: "#0EA5E9") ?? .cyan
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject private var updater = UpdateService.shared
    @Namespace private var sidebarNamespace
    @State private var selectedSection: SettingsSection
    @State private var hoveredSection: SettingsSection? = nil
    @State private var newIgnoredBundleID: String = ""
    @State private var accessibilityGranted: Bool = PasteService.hasAccessibilityPermission
    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State private var diskUsageText: String = "—"
    @State private var copiedBrewCommand: Bool = false
    @State private var updateDotPulse: Bool = false

    init(initialSectionRawValue: String? = nil) {
        let initial = initialSectionRawValue.flatMap(SettingsSection.init(rawValue:)) ?? .general
        _selectedSection = State(initialValue: initial)
    }

    private var appVersionLabel: String {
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
            .animation(.easeOut(duration: 0.14), value: selectedSection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 700, height: 520)
        .onAppear {
            accessibilityGranted = PasteService.hasAccessibilityPermission
            launchAtLogin = LaunchAtLoginService.isEnabled
            refreshDiskUsage()
        }
        .onReceive(NotificationCenter.default.publisher(for: AppCoordinator.selectSettingsSectionNotification)) { note in
            if let raw = note.object as? String,
               let target = SettingsSection(rawValue: raw) {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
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
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                        selectedSection = section
                    }
                } label: {
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(section.iconColor.opacity(isSelected ? 1.0 : 0.16))
                            Image(systemName: section.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : section.iconColor)
                        }
                        .frame(width: 22, height: 22)

                        Text(store.t(section.l10nKey))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(Color.primary.opacity(isSelected ? 1.0 : 0.80))
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        if section == .about && updater.status.hasUpdateAvailable {
                            ZStack {
                                Circle()
                                    .fill((Color(hex: "#10B981") ?? .green).opacity(updateDotPulse ? 0.08 : 0.42))
                                    .frame(width: updateDotPulse ? 14 : 7, height: updateDotPulse ? 14 : 7)
                                Circle()
                                    .fill(Color(hex: "#10B981") ?? .green)
                                    .frame(width: 7, height: 7)
                                    .shadow(color: (Color(hex: "#10B981") ?? .green).opacity(0.65), radius: 3)
                            }
                            .frame(width: 14, height: 14)
                            .onAppear {
                                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                                    updateDotPulse = true
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6.5)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor.opacity(0.16))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 0.8)
                                )
                                .matchedGeometryEffect(id: "settingsSidebarSelection", in: sidebarNamespace)
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredSection = hovering ? section : (hoveredSection == section ? nil : hoveredSection)
                }
                .padding(.horizontal, 8)
            }

            Spacer()

            HStack(spacing: 5) {
                Circle()
                    .fill(store.isPaused ? Color.orange : (Color(hex: "#10B981") ?? .green))
                    .frame(width: 6, height: 6)
                Text(store.tf(.clipsCountFormat, store.clips.count))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .padding(.top, 12)
    }

    private func refreshDiskUsage() {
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

    // MARK: - Notch Shelf

    private var notchTab: some View {
        let mode = store.settings.notchShelfMode
        let style = store.settings.notchVisualStyle
        let displayMode = store.settings.notchExternalDisplayMode
        let enabled = store.settings.notchShelfEnabled
        let modeColumns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        return Form {
            // 1. Live Mode + External Display Preview Studio
            Section {
                VStack(spacing: 8) {
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: notchStudioBackdropColors(for: style, enabled: enabled),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(height: 112)

                        // Simulated macOS menu bar
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "apple.logo").font(.system(size: 9))
                                Text("Finder").font(.system(size: 8.5, weight: .semibold))
                                Text("File").font(.system(size: 8.5))
                                Text("Edit").font(.system(size: 8.5))
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                Image(systemName: "wifi")
                                Image(systemName: "battery.100")
                                Text("12:55").font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            }
                            .font(.system(size: 8.5))
                        }
                        .foregroundStyle(.white.opacity(0.74))
                        .padding(.horizontal, 12)
                        .frame(height: 22)
                        .background(Color.black.opacity(0.24))
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12))

                        // Live miniature wireframe of the selected Notch Form Mode
                        notchLiveModePreview(mode: mode, style: style, enabled: enabled)
                            .padding(.top, displayMode == .belowMenuBar ? 26 : 0)
                            .shadow(color: .black.opacity(enabled ? 0.36 : 0.12), radius: 8, y: 4)
                    }
                    .animation(.spring(response: 0.28, dampingFraction: 0.80), value: mode)
                    .animation(.easeInOut(duration: 0.22), value: style)
                    .animation(.spring(response: 0.26, dampingFraction: 0.82), value: displayMode)
                    .animation(.easeOut(duration: 0.18), value: enabled)
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        guard enabled else { return }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        let all = NotchShelfMode.allCases
                        if let idx = all.firstIndex(of: store.settings.notchShelfMode) {
                            store.settings.notchShelfMode = all[(idx + 1) % all.count]
                        }
                    }

                    HStack {
                        Text(store.t(displayMode.descriptionL10nKey))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Button {
                            NotificationCenter.default.post(name: .klipraTestExpandNotch, object: nil)
                        } label: {
                            Label(store.t(.notchTestExpandButton), systemImage: "arrow.up.and.down.and.sparkles")
                                .font(.caption.weight(.semibold))
                        }
                        .controlSize(.small)
                        .disabled(!enabled)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }

            // 2. Clean 3-Choice Core Setup (Mode · Material · External Display)
            Section(store.t(.sectionMacBookNotch)) {
                Toggle(store.t(.enableNotchToggle), isOn: $store.settings.notchShelfEnabled)

                // Choice 1: 3 Differentiated Form & Interaction Modes (crisp 3-column cards)
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t(.notchModeSectionLabel))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: modeColumns, spacing: 8) {
                        ForEach(NotchShelfMode.allCases) { item in
                            let selected = store.settings.notchShelfMode == item
                            NotchModeOptionCard(
                                title: store.t(item.l10nKey),
                                subtitle: store.t(item.subtitleL10nKey),
                                selected: selected,
                                wireframe: notchModeMiniWireframe(for: item, selected: selected)
                            ) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                store.settings.notchShelfMode = item
                            }
                        }
                    }
                }
                .disabled(!enabled)
                .padding(.vertical, 2)

                // Choice 2: 4 Curated Visual Materials
                VStack(alignment: .leading, spacing: 7) {
                    Text(store.t(.notchVisualStyleLabel))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(NotchVisualStyle.curatedPrimary) { item in
                            let selected = store.settings.notchVisualStyle == item
                            NotchMaterialOptionCard(
                                title: store.t(item.l10nKey),
                                selected: selected,
                                fill: notchPreviewBackground(for: item, enabled: true),
                                border: notchPreviewBorder(for: item, enabled: true),
                                borderWidth: item == .aurora ? 1.4 : 0.9
                            ) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                store.settings.notchVisualStyle = item
                            }
                        }
                    }
                }
                .disabled(!enabled)
                .padding(.vertical, 2)

                // Choice 3: External Display Strategy
                Picker(store.t(.notchExternalDisplayLabel), selection: $store.settings.notchExternalDisplayMode) {
                    ForEach(NotchExternalDisplayMode.allCases) { mode in
                        Text(store.t(mode.l10nKey)).tag(mode)
                    }
                }
                .disabled(!enabled)
            }

            // 3. Collapsed Advanced Options (zero clutter by default)
            Section {
                DisclosureGroup(store.t(.notchAdvancedOptionsLabel)) {
                    Picker(store.t(.notchTriggerModeLabel), selection: Binding(
                        get: { store.settings.notchTriggerMode },
                        set: { newMode in
                            store.settings.notchTriggerMode = newMode
                            store.settings.notchHoverToOpen = (newMode != .clickOnly)
                        }
                    )) {
                        ForEach(NotchTriggerMode.allCases) { mode in
                            Text(store.t(mode.l10nKey)).tag(mode)
                        }
                    }

                    Picker(store.t(.notchAnimationStyleLabel), selection: $store.settings.notchAnimationStyle) {
                        ForEach(NotchAnimationStyle.allCases) { anim in
                            Text(store.t(anim.l10nKey)).tag(anim)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle(store.t(.notchDoubleClickPasteToggle), isOn: $store.settings.notchDoubleClickPastesLatest)
                    Toggle(store.t(.notchShowCapturePulseToggle), isOn: $store.settings.notchShowCapturePulse)
                    Toggle(store.t(.notchHideInFullScreenToggle), isOn: $store.settings.notchHideInFullScreen)
                }
                .disabled(!enabled)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func notchLiveModePreview(mode: NotchShelfMode, style: NotchVisualStyle, enabled: Bool) -> some View {
        let shape = NotchShape(topEarRadius: 8, bottomCornerRadius: 12)
        let outline = NotchOutlineShape(topEarRadius: 8, bottomCornerRadius: 12)

        Group {
            switch mode {
            case .carousel:
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.30), style: StrokeStyle(lineWidth: 0.8, dash: [3, 2]))
                        .frame(width: 28, height: 34)
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.white.opacity(i == 0 ? 0.24 : 0.12))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(i == 0 ? Color.indigo.opacity(0.85) : Color.clear, lineWidth: 1))
                            .frame(width: 42, height: 34)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(width: 248, height: 64)

            case .commandList:
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4.5)
                        .fill(Color.white.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 4.5).strokeBorder(Color.indigo.opacity(0.55), lineWidth: 0.7))
                        .frame(height: 12)
                    ForEach(0..<4, id: \.self) { i in
                        HStack(spacing: 4) {
                            Capsule()
                                .fill(i == 0 ? Color.indigo : Color.clear)
                                .frame(width: 2, height: 8)
                            RoundedRectangle(cornerRadius: 3).fill(i == 0 ? Color.indigo : Color.white.opacity(0.28)).frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 1.5) {
                                RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(i == 0 ? 0.78 : 0.30)).frame(width: i == 0 ? 78 : 62, height: 3.5)
                                RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.20)).frame(width: 42, height: 2)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(i == 0 ? Color.indigo.opacity(0.28) : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(width: 174, height: 86)

            case .bentoGrid:
                VStack(spacing: 4) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 5) {
                            ForEach(0..<3, id: \.self) { col in
                                let active = row == 0 && col == 0
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(Color.white.opacity(active ? 0.24 : 0.12))
                                    .overlay(RoundedRectangle(cornerRadius: 4.5).strokeBorder(active ? Color.indigo.opacity(0.85) : Color.clear, lineWidth: 1))
                                    .frame(width: 50, height: 24)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(width: 196, height: 74)
            }
        }
        .background(shape.fill(notchPreviewBackground(for: style, enabled: enabled)))
        .overlay(outline.stroke(notchPreviewBorder(for: style, enabled: enabled), lineWidth: style == .aurora ? 1.4 : 0.9))
    }

    @ViewBuilder
    private func notchModeMiniWireframe(for mode: NotchShelfMode, selected: Bool) -> some View {
        let tint: Color = selected ? Color.accentColor : Color.primary.opacity(0.45)
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(tint.opacity(selected ? 0.55 : 0.20), lineWidth: 0.8)
                )

            switch mode {
            case .carousel:
                HStack(spacing: 2.5) {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(tint.opacity(0.55), style: StrokeStyle(lineWidth: 0.7, dash: [2, 1.5])).frame(width: 7, height: 14)
                    RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 10, height: 14)
                    RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.45)).frame(width: 10, height: 14)
                    RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.28)).frame(width: 6, height: 14)
                }

            case .commandList:
                VStack(spacing: 2.5) {
                    Capsule().fill(tint).frame(width: 24, height: 3.5)
                    Capsule().fill(tint.opacity(0.55)).frame(width: 24, height: 3)
                    Capsule().fill(tint.opacity(0.38)).frame(width: 24, height: 3)
                    Capsule().fill(tint.opacity(0.24)).frame(width: 24, height: 3)
                }

            case .bentoGrid:
                VStack(spacing: 2.5) {
                    HStack(spacing: 2.5) {
                        RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 10, height: 8)
                        RoundedRectangle(cornerRadius: 1.5).fill(tint.opacity(0.48)).frame(width: 10, height: 8)
                        RoundedRectangle(cornerRadius: 1.5).fill(tint.opacity(0.34)).frame(width: 10, height: 8)
                    }
                    HStack(spacing: 2.5) {
                        RoundedRectangle(cornerRadius: 1.5).fill(tint.opacity(0.34)).frame(width: 10, height: 8)
                        RoundedRectangle(cornerRadius: 1.5).fill(tint.opacity(0.28)).frame(width: 10, height: 8)
                        RoundedRectangle(cornerRadius: 1.5).fill(tint.opacity(0.22)).frame(width: 10, height: 8)
                    }
                }
            }
        }
    }

    private func notchStudioBackdropColors(for style: NotchVisualStyle, enabled: Bool) -> [Color] {
        guard enabled else {
            return [(Color(hex: "#6366F1") ?? .indigo).opacity(0.08), (Color(hex: "#06B6D4") ?? .cyan).opacity(0.04)]
        }
        switch style {
        case .cyberNeon:
            return [(Color(hex: "#06B6D4") ?? .cyan).opacity(0.32), (Color(hex: "#E879F9") ?? .pink).opacity(0.24)]
        case .aurora:
            return [(Color(hex: "#6366F1") ?? .indigo).opacity(0.34), (Color(hex: "#EC4899") ?? .pink).opacity(0.24)]
        case .sunsetGlow:
            return [(Color(hex: "#F97316") ?? .orange).opacity(0.34), (Color(hex: "#EC4899") ?? .pink).opacity(0.26)]
        case .emeraldGlass:
            return [(Color(hex: "#10B981") ?? .green).opacity(0.30), (Color(hex: "#0D9488") ?? .teal).opacity(0.22)]
        default:
            return [(Color(hex: "#6366F1") ?? .indigo).opacity(0.22), (Color(hex: "#06B6D4") ?? .cyan).opacity(0.16)]
        }
    }

    private func notchPreviewBackground(for style: NotchVisualStyle, enabled: Bool) -> AnyShapeStyle {
        let alpha: Double = enabled ? 1.0 : 0.50
        switch style {
        case .obsidian:
            return AnyShapeStyle(Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.96 * alpha))
        case .frostedGlass:
            return AnyShapeStyle(Color(red: 0.20, green: 0.22, blue: 0.28).opacity(0.68 * alpha))
        case .aurora:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.09, green: 0.07, blue: 0.22).opacity(0.96 * alpha),
                        Color(red: 0.20, green: 0.08, blue: 0.24).opacity(0.96 * alpha)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .minimal:
            return AnyShapeStyle(Color(red: 0.09, green: 0.095, blue: 0.105).opacity(0.96 * alpha))
        case .titanium:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.20, green: 0.21, blue: 0.24).opacity(0.96 * alpha),
                        Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.96 * alpha)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .cyberNeon:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.06, blue: 0.14).opacity(0.98 * alpha),
                        Color(red: 0.10, green: 0.06, blue: 0.20).opacity(0.98 * alpha)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .sunsetGlow:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.22, green: 0.09, blue: 0.10).opacity(0.96 * alpha),
                        Color(red: 0.14, green: 0.06, blue: 0.16).opacity(0.96 * alpha)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .emeraldGlass:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.20, blue: 0.16).opacity(0.84 * alpha),
                        Color(red: 0.04, green: 0.12, blue: 0.13).opacity(0.88 * alpha)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
    }

    private func notchPreviewBorder(for style: NotchVisualStyle, enabled: Bool) -> AnyShapeStyle {
        guard enabled else { return AnyShapeStyle(Color.white.opacity(0.08)) }
        switch style {
        case .aurora:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#818CF8") ?? .indigo, Color(hex: "#EC4899") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .cyberNeon:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#22D3EE") ?? .cyan, Color(hex: "#E879F9") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .sunsetGlow:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#FBBF24") ?? .yellow, Color(hex: "#F97316") ?? .orange, Color(hex: "#EC4899") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .emeraldGlass:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#34D399") ?? .green, Color(hex: "#14B8A6") ?? .teal],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .titanium:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.white.opacity(0.55), Color(white: 0.65).opacity(0.35)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .frostedGlass:
            return AnyShapeStyle(Color.white.opacity(0.38))
        case .minimal:
            return AnyShapeStyle(Color.white.opacity(0.16))
        case .obsidian:
            return AnyShapeStyle(Color.white.opacity(0.22))
        }
    }

    // MARK: - Shortcuts

    private var shortcutsTab: some View {
        Form {
            Section(store.t(.sectionGlobalHotkeys)) {
                Picker(store.t(.shortcutToggleTimeline), selection: $store.settings.timelineHotkey) {
                    ForEach(TimelineHotkeyPreset.allCases) { preset in
                        Text(preset.displayKeys).tag(preset)
                    }
                }

                Picker(store.t(.shortcutToggleNotch), selection: $store.settings.notchHotkey) {
                    ForEach(NotchHotkeyPreset.allCases) { preset in
                        Text(preset.displayKeys).tag(preset)
                    }
                }

                shortcutRow(store.t(.shortcutPasteQueue), keys: "⌘ V / ⌃ ⌘ P")
                shortcutRow(store.t(.shortcutQuickPasteSlots), keys: "⌃ ⌘ 1 … 9")

                HStack {
                    Spacer()
                    Button(store.t(.resetDefaultShortcuts)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.settings.timelineHotkey = .ctrlCmdV
                        store.settings.notchHotkey = .ctrlCmdN
                        store.showToast(store.t(.toastShortcutsReset))
                    }
                    .disabled(store.settings.timelineHotkey == .ctrlCmdV && store.settings.notchHotkey == .ctrlCmdN)
                }
            }

            Section(store.t(.sectionInsideTimeline)) {
                shortcutRow(store.t(.shortcutNavigateCards), keys: "← / → / Scroll")
                shortcutRow(store.t(.shortcutJumpEdge), keys: "⌘ ← / ⌘ →")
                shortcutRow(store.t(.shortcutCycleTabs), keys: "Tab / ⇧ Tab")
                shortcutRow("\(store.t(.sortRecent)) / \(store.t(.sortMostUsed))", keys: "⌘ ⇧ S")
                shortcutRow(store.t(.shortcutPasteSelected), keys: "Return")
                shortcutRow(store.t(.shortcutPastePlainOCR), keys: "⇧ Return")
                shortcutRow(store.t(.shortcutQuickPreview), keys: "Space")
                shortcutRow(store.t(.shortcutCopyPlainOnly), keys: "⌘ ⇧ C")
                shortcutRow(store.t(.shortcutResetFilters), keys: "⌘ ⇧ R")
                shortcutRow(store.t(.shortcutPreviewSave), keys: "⌘ S")
                shortcutRow(store.t(.shortcutNewSnippet), keys: "⌘ N")
                shortcutRow(store.t(.shortcutFocusSearch), keys: "⌘ F")
                shortcutRow(store.t(.shortcutPinSelected), keys: "⌘ P")
                shortcutRow(store.t(.shortcutDeleteSelected), keys: "⌘ ⌫")
                shortcutRow(store.t(.shortcutUndoDelete), keys: "⌘ Z")
                shortcutRow(store.t(.shortcutSelectAll), keys: "⌘ A / ⌘Click / ⇧Click")
                shortcutRow(store.t(.settings), keys: "⌘ ,")
            }

            Section(store.t(.tabNotchShelf)) {
                shortcutRow(store.t(.notchModeSectionLabel), keys: "⌘ M")
                shortcutRow(store.t(.notchKeepOpenActive), keys: "L")
                shortcutRow(store.t(.pinToTop), keys: "P")
                shortcutRow(store.t(.shortcutFocusSearch), keys: "⌘ F")
                shortcutRow(store.t(.shortcutQuickPasteSlots), keys: "⌘ 1 … 9")
            }
        }
        .formStyle(.grouped)
    }

    private func shortcutRow(_ title: String, keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.24), Color.primary.opacity(0.14)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                )
                .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        }
    }

    // MARK: - Privacy

    private var privacyTab: some View {
        Form {
            Section(store.t(.tabPrivacy)) {
                Toggle(store.t(.ignoreConcealedToggle), isOn: $store.settings.ignoreConcealedContent)
                Toggle(store.t(.maskSensitiveToggle), isOn: $store.settings.maskSensitiveTokens)

                Picker(store.t(.secretExpireLabel), selection: $store.settings.secretAutoExpireMinutes) {
                    Text(store.t(.secretExpireNever)).tag(0)
                    Text(store.tf(.secretExpireMinutesFormat, 5)).tag(5)
                    Text(store.tf(.secretExpireMinutesFormat, 15)).tag(15)
                    Text(store.tf(.secretExpireMinutesFormat, 60)).tag(60)
                }
            }

            Section(store.t(.ignoredAppsTitle)) {
                ForEach(store.settings.ignoredBundleIDs, id: \.self) { bundleID in
                    HStack(spacing: 8) {
                        if let appIcon = store.sourceAppIcon(for: bundleID) {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: 18, height: 18)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        } else {
                            Image(systemName: "hand.raised.app.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(width: 18, height: 18)
                        }
                        Text(bundleID)
                            .font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.easeOut(duration: 0.16)) {
                                store.settings.ignoredBundleIDs.removeAll { $0 == bundleID }
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.red.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    TextField(store.t(.bundleIDPlaceholder), text: $newIgnoredBundleID)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            addIgnoredBundleID()
                        }
                    Button(store.t(.add)) {
                        addIgnoredBundleID()
                    }
                    .disabled(newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func addIgnoredBundleID() {
        let trimmed = newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !store.settings.ignoredBundleIDs.contains(trimmed) else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(.easeOut(duration: 0.16)) {
            store.settings.ignoredBundleIDs.append(trimmed)
        }
        newIgnoredBundleID = ""
    }

    // MARK: - OCR & Storage

    private var ocrAndStorageTab: some View {
        Form {
            Section(store.t(.sectionScreenshotsOCR)) {
                Toggle(store.t(.watchScreenshotsToggle), isOn: $store.settings.watchScreenshotsFolder)
                Toggle(store.t(.autoOCRToggle), isOn: $store.settings.autoOCREnabled)
                LabeledContent(store.t(.watchedFolderLabel)) {
                    Text(ScreenshotWatcher.resolveMacOSScreenshotDirectory().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Section(store.t(.sectionLocalStorage)) {
                LabeledContent(store.t(.storedClipsLabel)) {
                    Text(store.tf(.clipsCountFormat, store.clips.count))
                }
                LabeledContent(store.t(.collectionsCountLabel)) {
                    Text("\(store.collections.count)")
                }
                LabeledContent(store.t(.mediaClipsCountLabel)) {
                    let mediaCount = store.clips.filter { $0.type == .image || $0.type == .screenshot }.count
                    Text("\(mediaCount)")
                }
                LabeledContent(store.t(.storageDiskUsageLabel)) {
                    Text(diskUsageText)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .contentTransition(.numericText())
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button(store.t(.revealDataFolder)) {
                            NSWorkspace.shared.open(store.storage.baseDirectory)
                        }
                        Button(store.t(.exportBackup)) {
                            store.presentExportBackupPanel()
                        }
                        Button(store.t(.importBackup)) {
                            store.presentImportBackupPanel()
                        }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        Button(store.t(.exportMarkdownReport)) {
                            store.exportFilteredClipsAsMarkdown()
                        }
                        .disabled(store.clips.isEmpty)
                        Button(store.t(.cleanOrphanCache)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            store.pruneOrphanedMediaFiles()
                            refreshDiskUsage()
                        }
                        Button(store.t(.removeDuplicateClips)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            store.removeDuplicateClips()
                            refreshDiskUsage()
                        }
                        .disabled(store.clips.count < 2)
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        Button(store.t(.clearUnpinned)) {
                            store.clearHistory(keepPinned: true)
                            refreshDiskUsage()
                        }
                        Button(store.t(.clearAll), role: .destructive) {
                            store.clearHistory(keepPinned: false)
                            refreshDiskUsage()
                        }
                        Spacer()
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Insights Dashboard

    private var insightsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 4 KPI Cards
                HStack(spacing: 10) {
                    kpiCard(title: store.t(.insightsTotalClips), value: "\(store.clips.count)", icon: "tray.full.fill", tint: .accentColor)
                    kpiCard(title: store.t(.insightsTotalReuses), value: "\(store.totalCopyInteractions)", icon: "arrow.triangle.2.circlepath", tint: Color(hex: "#10B981") ?? .green)
                    kpiCard(title: store.t(.insightsPinnedCount), value: "\(store.count(for: .pinned))", icon: "pin.fill", tint: .orange)
                    kpiCard(title: store.t(.insightsOCRIndexed), value: "\(store.ocrIndexedCount)", icon: "text.viewfinder", tint: Color(hex: "#8B5CF6") ?? .purple)
                }

                // Last 7 Days Activity Bar Chart
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t(.insightsLast7Days))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    let days = store.last7DaysActivityBreakdown
                    let maxCount = max(1, days.map(\.count).max() ?? 1)
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(days) { point in
                            InsightsActivityBar(point: point, maxCount: maxCount)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }

                // Content Type Breakdown Bar Chart
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t(.insightsTypeBreakdown))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    let total = max(1, store.clips.count)
                    VStack(spacing: 6) {
                        ForEach(ClipType.allCases) { type in
                            let c = store.count(for: .type(type))
                            if c > 0 {
                                HStack(spacing: 8) {
                                    Image(systemName: type.systemImage)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(type.accentColor)
                                        .frame(width: 16)
                                    Text(type.localizedName(in: store.language))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .frame(width: 82, alignment: .leading)
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.primary.opacity(0.06))
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [type.accentColor.opacity(0.85), type.accentColor],
                                                        startPoint: .leading,
                                                        endPoint: .trailing
                                                    )
                                                )
                                                .frame(width: max(8, geo.size.width * CGFloat(c) / CGFloat(total)))
                                                .animation(.spring(response: 0.45, dampingFraction: 0.82), value: c)
                                        }
                                    }
                                    .frame(height: 8)
                                    Text("\(c)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 30, alignment: .trailing)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }

                // Top Source Apps
                let topApps = store.topSourceAppsBreakdown
                if !topApps.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t(.insightsTopApps))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        VStack(spacing: 5) {
                            let totalClips = max(1, store.clips.count)
                            ForEach(Array(topApps.enumerated()), id: \.element.app) { idx, entry in
                                let pct = Int(round(Double(entry.count) / Double(totalClips) * 100))
                                InsightsSourceAppRow(
                                    rank: idx + 1,
                                    appName: entry.app,
                                    icon: store.sourceAppIcon(for: entry.bundleID),
                                    countText: store.tf(.clipsCountFormat, entry.count),
                                    sharePercent: pct
                                )
                            }
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
            }
            .padding(6)
        }
    }

    private func kpiCard(title: String, value: String, icon: String, tint: Color) -> some View {
        InsightsKPICard(title: title, value: value, icon: icon, tint: tint)
    }

    // MARK: - About & Software Updates

    private var aboutTab: some View {
        Form {
            // Relocated Brand Hero Card (Icon + Name + Version + Architecture)
            Section {
                HStack(spacing: 14) {
                    aboutAppIconView
                        .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(store.t(.appName))
                                .font(.system(size: 19, weight: .bold, design: .rounded))

                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                store.copyRawValue("\(store.t(.appName)) \(appVersionLabel) (\(updater.architectureLabel))", label: appVersionLabel)
                            } label: {
                                Text(appVersionLabel)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                            .help(store.t(.copy))

                            Text(updater.architectureLabel)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }

                        Text(store.t(.aboutTagline))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            }

            // Software Update Section (Auto-Check + Live GitHub Releases Self-Updater)
            Section(store.t(.sectionSoftwareUpdate)) {
                Toggle(store.t(.autoCheckUpdatesToggle), isOn: $store.settings.autoCheckUpdates)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        updateStatusLabel
                        Spacer()
                        updatePrimaryActionControls
                    }

                    if case .available(let release) = updater.status, !release.releaseNotes.isEmpty {
                        ScrollView {
                            Text(release.releaseNotes)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxHeight: 88)
                        .padding(9)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if case .downloading(let progress, _) = updater.status {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: progress)
                                .progressViewStyle(.linear)
                            HStack {
                                Text(store.tf(.updateDownloadingFormat, Int(round(progress * 100))))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button(store.t(.cancel)) {
                                    updater.cancelActiveDownload()
                                }
                                .controlSize(.mini)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)

                // Convenient 1-click copy Homebrew upgrade command
                HStack(spacing: 8) {
                    Text(store.t(.updateHomebrewHint))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("brew upgrade --cask sayhia/tap/klipra")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue("brew update && brew upgrade --cask sayhia/tap/klipra", label: "Homebrew")
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                            copiedBrewCommand = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                copiedBrewCommand = false
                            }
                        }
                    } label: {
                        Image(systemName: copiedBrewCommand ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: copiedBrewCommand ? .bold : .regular))
                            .foregroundStyle(copiedBrewCommand ? (Color(hex: "#10B981") ?? .green) : .primary)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(store.t(.copy))
                }
            }

            // Links & Open Source Info
            Section {
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.open(UpdateService.repoWebURL)
                    } label: {
                        Label(store.t(.aboutGitHubRepo), systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        NSWorkspace.shared.open(UpdateService.issuesWebURL)
                    } label: {
                        Label(store.t(.aboutReportIssue), systemImage: "exclamationmark.bubble")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button {
                        NSWorkspace.shared.open(UpdateService.licenseWebURL)
                    } label: {
                        Text(store.t(.aboutLicenseLabel))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: updater.status)
    }

    @ViewBuilder
    private var aboutAppIconView: some View {
        if let appIcon = NSApp.applicationIconImage, updater.isRunningFromAppBundle {
            Image(nsImage: appIcon)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "#6366F1") ?? .indigo,
                                Color(hex: "#A855F7") ?? .purple,
                                Color(hex: "#EC4899") ?? .pink
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }
            .shadow(color: (Color(hex: "#6366F1") ?? .indigo).opacity(0.32), radius: 8, y: 3)
        }
    }

    @ViewBuilder
    private var updateStatusLabel: some View {
        switch updater.status {
        case .idle:
            Label(appVersionLabel, systemImage: "sparkles")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.t(.updateCheckingStatus))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        case .upToDate:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color(hex: "#10B981") ?? .green)
                Text("\(store.t(.updateUpToDateStatus)) (\(appVersionLabel))")
                    .font(.system(size: 12, weight: .medium))
            }
        case .available(let release):
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Color(hex: "#10B981") ?? .green)
                Text(store.tf(.updateAvailableFormat, release.version))
                    .font(.system(size: 12.5, weight: .semibold))
            }
        case .downloading(let progress, _):
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.tf(.updateDownloadingFormat, Int(round(progress * 100))))
                    .font(.system(size: 12, weight: .medium))
            }
        case .installing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.t(.updateInstallingStatus))
                    .font(.system(size: 12, weight: .medium))
            }
        case .failed(let message):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    @ViewBuilder
    private var updatePrimaryActionControls: some View {
        switch updater.status {
        case .available(let release):
            HStack(spacing: 6) {
                Button(store.t(.updateViewOnGitHub)) {
                    NSWorkspace.shared.open(release.htmlURL)
                }
                .controlSize(.small)

                Button(store.t(.updateInstallNowButton)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    updater.downloadAndInstallUpdate {
                        store.flushPendingPersistence()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        case .checking, .downloading, .installing:
            EmptyView()
        default:
            Button(store.t(.checkForUpdatesButton)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                updater.checkForUpdates(userInitiated: true)
            }
            .controlSize(.small)
        }
    }
}

private struct InsightsKPICard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Circle()
                    .fill(tint.opacity(isHovering ? 0.24 : 0.16))
                    .frame(width: 24, height: 24)
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
            }
            Text(value)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(isHovering ? 0.12 : 0.07), Color.primary.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(isHovering ? 0.34 : 0.16), lineWidth: isHovering ? 1.1 : 0.9)
        )
        .scaleEffect(isHovering ? 1.02 : 1.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHovering)
        .onHover { isHovering = $0 }
    }
}

private struct InsightsActivityBar: View {
    let point: ClipboardStore.DailyActivityPoint
    let maxCount: Int

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 4) {
            Text(point.count > 0 ? "\(point.count)" : "")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle((point.isToday || isHovering) ? Color.accentColor : .secondary)
                .scaleEffect(isHovering ? 1.1 : 1.0)
                .frame(height: 12)

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(
                    point.isToday
                        ? LinearGradient(
                            colors: [Color(hex: "#818CF8") ?? .accentColor, Color(hex: "#6366F1") ?? .accentColor],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(
                            colors: [
                                Color.accentColor.opacity(isHovering ? 0.72 : 0.45),
                                Color.accentColor.opacity(isHovering ? 0.45 : 0.25)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                )
                .frame(height: max(5, 58 * CGFloat(point.count) / CGFloat(maxCount)))
                .brightness(isHovering ? 0.07 : 0)
                .animation(.spring(response: 0.42, dampingFraction: 0.80), value: point.count)

            Text(point.label)
                .font(.system(size: 9.5, weight: (point.isToday || isHovering) ? .bold : .medium, design: .monospaced))
                .foregroundStyle((point.isToday || isHovering) ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .onHover { isHovering = $0 }
    }
}

private struct InsightsSourceAppRow: View {
    let rank: Int
    let appName: String
    let icon: NSImage?
    let countText: String
    let sharePercent: Int

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 9) {
            Text("\(rank)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(rank == 1 ? Color.accentColor : .secondary)
                .frame(width: 16, height: 16)
                .background(
                    Circle()
                        .fill(rank == 1 ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            Text(appName)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Text("\(sharePercent)%")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(rank == 1 ? Color.accentColor : .secondary)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background((rank == 1 ? Color.accentColor : Color.primary).opacity(0.08), in: Capsule())
            Text(countText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(minWidth: 52, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.055) : Color.clear)
        )
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .onHover { isHovering = $0 }
    }
}

private struct NotchModeOptionCard<Wireframe: View>: View {
    let title: String
    let subtitle: String
    let selected: Bool
    let wireframe: Wireframe
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                wireframe
                    .frame(width: 52, height: 32)
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Color.accentColor : .primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 9.2))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(isHovering ? 0.075 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(isHovering ? 0.18 : 0.08),
                        lineWidth: selected ? 1.4 : 0.8
                    )
            )
            .scaleEffect(isHovering ? 1.018 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct NotchMaterialOptionCard: View {
    let title: String
    let selected: Bool
    let fill: AnyShapeStyle
    let border: AnyShapeStyle
    let borderWidth: CGFloat
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .frame(height: 20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(border, lineWidth: borderWidth)
                    )
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(isHovering ? 0.075 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(isHovering ? 0.18 : 0.08),
                        lineWidth: selected ? 1.4 : 0.8
                    )
            )
            .scaleEffect(isHovering ? 1.02 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
