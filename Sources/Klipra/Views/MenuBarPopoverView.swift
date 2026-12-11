import AppKit
import SwiftUI

private enum MenuBarTab: String, CaseIterable, Identifiable {
    case recent
    case pinned
    case visuals

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .recent: return .notchTabRecent
        case .pinned: return .notchTabPinned
        case .visuals: return .notchTabVisuals
        }
    }

    var systemImage: String {
        switch self {
        case .recent: return "clock"
        case .pinned: return "pin"
        case .visuals: return "photo.on.rectangle"
        }
    }
}

struct MenuBarPopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject private var updater = UpdateService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onOpenTimeline: () -> Void
    let onToggleNotch: () -> Void
    let onOpenSettings: (String?) -> Void

    @Namespace private var tabNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var quickSearch: String = ""
    @State private var activeTab: MenuBarTab = .recent
    @State private var confirmingClearUnpinned: Bool = false
    @State private var clearConfirmToken: Int = 0
    @State private var isHoveringTimelineBtn: Bool = false
    @State private var isHoveringUpdateBanner: Bool = false
    @State private var isHoveringStatusBtn: Bool = false
    @State private var isHoveringGlobeBtn: Bool = false

    private var isDark: Bool { colorScheme == .dark }

    private var primaryInk: Color {
        isDark ? Color.white.opacity(0.94) : Color.black.opacity(0.88)
    }

    private var secondaryInk: Color {
        isDark ? Color.white.opacity(0.58) : Color.black.opacity(0.52)
    }

    private var tertiaryInk: Color {
        isDark ? Color.white.opacity(0.36) : Color.black.opacity(0.32)
    }

    private var backdropTint: Color {
        isDark
            ? Color(red: 0.115, green: 0.12, blue: 0.135).opacity(0.88)
            : Color(white: 0.985).opacity(0.92)
    }

    private var surfaceFill: Color {
        isDark ? Color.white.opacity(0.075) : Color.black.opacity(0.045)
    }

    private var surfaceHoverFill: Color {
        isDark ? Color.white.opacity(0.125) : Color.black.opacity(0.08)
    }

    private var hairlineColor: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    private var activeSegmentFill: Color {
        isDark ? Color.white.opacity(0.17) : Color.white
    }

    private var activeSegmentBorder: Color {
        isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.08)
    }

    private func tabCount(for tab: MenuBarTab) -> Int {
        switch tab {
        case .recent: return store.clips.count
        case .pinned: return store.clips.filter(\.isPinned).count
        case .visuals: return store.clips.filter { [.image, .screenshot, .color, .svg].contains($0.type) }.count
        }
    }

    private var recentItems: [ClipItem] {
        let parsed = ParsedSearchQuery.parse(quickSearch)
        let base: [ClipItem]
        switch activeTab {
        case .recent:
            base = store.clips
        case .pinned:
            base = store.clips.filter(\.isPinned)
        case .visuals:
            base = store.clips.filter { [.image, .screenshot, .color, .svg].contains($0.type) }
        }
        let filtered = parsed.isEmpty ? base : base.filter { parsed.matches($0) }
        return Array(filtered.prefix(18))
    }

    /// Constant list height across all tabs & empty states so `MenuBarExtra(.window)` never shrinks or shows black bars.
    private let fixedListHeight: CGFloat = 288

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            updateBannerSection
            searchAndTabsSection
            hairlineDivider
            quickActionsSection
            pasteQueueBannerSection
            hairlineDivider
            clipListSection
            hairlineDivider
            footerSection
        }
        .frame(width: 374)
        .background {
            ZStack {
                VisualEffectBackground(material: .popover, blendingMode: .behindWindow, state: .active)
                backdropTint
            }
            .ignoresSafeArea()
        }
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(hairlineColor)
            .frame(height: 0.6)
    }

    // MARK: - Header

    private var headerSection: some View {
        let statusTint: Color = store.isPaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)

        return HStack(spacing: 8) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(surfaceFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(hairlineColor, lineWidth: 0.6)
                        )
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(primaryInk)
                }
                .frame(width: 22, height: 22)

                Text(store.t(.appName))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(primaryInk)

                Text(store.tf(.todayStatsFormat, store.todayClipCount))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(secondaryInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(surfaceFill, in: Capsule())
            }

            Spacer(minLength: 6)

            Menu {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        store.settings.language = lang
                    } label: {
                        Label(lang.nativeDisplayName, systemImage: store.settings.language == lang ? "checkmark" : "globe")
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondaryInk)
                    .frame(width: 24, height: 24)
                    .background(isHoveringGlobeBtn ? surfaceHoverFill : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isHoveringGlobeBtn = $0 }
            .help(store.t(.languageTooltip))

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.togglePause()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusTint)
                        .frame(width: 6, height: 6)
                    Text(store.t(store.isPaused ? .paused : .active))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(statusTint)
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(
                    statusTint.opacity(isHoveringStatusBtn ? 0.22 : 0.14),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(statusTint.opacity(0.32), lineWidth: 0.65)
                )
                .animation(.easeOut(duration: 0.12), value: isHoveringStatusBtn)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringStatusBtn = $0 }
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 9)
    }

    // MARK: - Inline Update Banner

    @ViewBuilder
    private var updateBannerSection: some View {
        if let release = updater.status.availableRelease {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                dismiss()
                onOpenSettings("about")
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(nsColor: .systemGreen))
                        .frame(width: 6.5, height: 6.5)
                    Text(store.tf(.updateAvailableFormat, release.version))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .fill(isHoveringUpdateBanner ? surfaceHoverFill : surfaceFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .strokeBorder(hairlineColor, lineWidth: 0.6)
                )
                .animation(.easeOut(duration: 0.12), value: isHoveringUpdateBanner)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringUpdateBanner = $0 }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .transition(.opacity)
        }
    }

    // MARK: - Search & Segmented Tabs

    private var searchAndTabsSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6.5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isSearchFocused ? Color.accentColor : secondaryInk)

                TextField(store.t(.quickFilterPlaceholder), text: $quickSearch)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(primaryInk)
                    .focused($isSearchFocused)
                    .onSubmit {
                        if let top = recentItems.first {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            dismiss()
                            store.pasteClip(top)
                        }
                    }

                if !quickSearch.isEmpty {
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            quickSearch = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(secondaryInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSearchFocused ? surfaceHoverFill : surfaceFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSearchFocused ? Color.accentColor.opacity(0.65) : hairlineColor,
                        lineWidth: isSearchFocused ? 1.0 : 0.65
                    )
            )
            .animation(.easeOut(duration: 0.12), value: isSearchFocused)

            HStack(spacing: 2) {
                ForEach(MenuBarTab.allCases) { tab in
                    menuBarTabButton(for: tab)
                }
            }
            .padding(2.5)
            .background(surfaceFill, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .strokeBorder(hairlineColor, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func menuBarTabButton(for tab: MenuBarTab) -> some View {
        let selected = activeTab == tab
        let count = tabCount(for: tab)
        let labelColor: Color = selected ? primaryInk : secondaryInk
        let countColor: Color = selected ? secondaryInk : tertiaryInk

        return Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            let anim: Animation = reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.24, dampingFraction: 0.88)
            withAnimation(anim) {
                activeTab = tab
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                Text(store.t(tab.l10nKey))
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(countColor)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .foregroundStyle(labelColor)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(activeSegmentFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .strokeBorder(activeSegmentBorder, lineWidth: 0.6)
                        )
                        .shadow(color: Color.black.opacity(isDark ? 0.28 : 0.08), radius: 2, y: 1)
                        .matchedGeometryEffect(id: "menuBarActiveTab", in: tabNamespace)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quick Actions Bar

    private var quickActionsSection: some View {
        HStack(spacing: 6) {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                onOpenTimeline()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(store.t(.visualTimeline))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(store.settings.shortcuts.toggleTimeline.compactKeys)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(secondaryInk)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(surfaceFill, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(hairlineColor, lineWidth: 0.5)
                        )
                }
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .fill(isHoveringTimelineBtn ? surfaceHoverFill : surfaceFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .strokeBorder(hairlineColor, lineWidth: 0.6)
                )
                .animation(.easeOut(duration: 0.12), value: isHoveringTimelineBtn)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringTimelineBtn = $0 }

            HStack(spacing: 4) {
                MenuBarToolbarIconButton(
                    systemName: store.isQueueRecording ? "record.circle.fill" : "list.number",
                    tint: store.isQueueRecording ? Color(nsColor: .systemRed) : (!store.pasteQueueIDs.isEmpty ? Color(nsColor: .systemGreen) : primaryInk),
                    activeTint: store.isQueueRecording ? Color(nsColor: .systemRed) : (!store.pasteQueueIDs.isEmpty ? Color(nsColor: .systemGreen) : nil),
                    isDark: isDark,
                    tooltip: "\(store.t(.queueRecordTooltip)) (\(store.settings.shortcuts.togglePasteQueue.compactKeys))"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.toggleQueueRecording()
                }

                MenuBarToolbarIconButton(
                    systemName: "eyedropper",
                    tint: primaryInk,
                    isDark: isDark,
                    tooltip: store.t(.eyedropperTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.pickColorFromScreen()
                }

                MenuBarToolbarIconButton(
                    systemName: "camera.viewfinder",
                    tint: primaryInk,
                    isDark: isDark,
                    tooltip: store.t(.takeScreenshotTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.captureInteractiveScreenshot()
                }

                MenuBarToolbarIconButton(
                    systemName: "menubar.dock.rectangle",
                    tint: primaryInk,
                    isDark: isDark,
                    tooltip: "\(store.t(.tabNotchShelf)) (\(store.settings.shortcuts.toggleNotch.compactKeys))"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    onToggleNotch()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: - Inline Paste Queue Banner

    @ViewBuilder
    private var pasteQueueBannerSection: some View {
        if !store.pasteQueueIDs.isEmpty || store.isQueueRecording {
            HStack(spacing: 8) {
                if store.isQueueRecording {
                    Circle()
                        .fill(Color(nsColor: .systemRed))
                        .frame(width: 6.5, height: 6.5)
                } else {
                    Image(systemName: "list.number")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                }
                Text(store.tf(.pasteQueueLabel, store.pasteQueueIDs.count))
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(primaryInk)
                if store.isQueueRecording {
                    Text(store.t(.queueRecordingBadge))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemRed))
                }
                Spacer()
                if !store.pasteQueueIDs.isEmpty {
                    Button(store.t(.pasteNextQueue)) {
                        dismiss()
                        store.pasteNextFromQueue()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }

                Button {
                    store.clearPasteQueue()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(surfaceFill)
        }
    }

    // MARK: - Recent Clips List (Fixed Height — Zero Popover Resizing or Black Bars)

    @ViewBuilder
    private var clipListSection: some View {
        if recentItems.isEmpty {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(surfaceFill)
                        .frame(width: 38, height: 38)
                    Image(systemName: quickSearch.isEmpty ? activeTab.systemImage : "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(secondaryInk)
                }
                Text(store.t(.noRecentClips))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondaryInk)
                if !quickSearch.isEmpty {
                    Button(store.t(.resetFilters)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.easeOut(duration: 0.14)) {
                            quickSearch = ""
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: fixedListHeight)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(Array(recentItems.enumerated()), id: \.element.id) { index, item in
                        MenuBarClipRow(
                            item: item,
                            slotNumber: activeTab == .recent && quickSearch.isEmpty && index < 9 ? index + 1 : nil,
                            isDark: isDark,
                            onSelect: {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                dismiss()
                                store.pasteClip(item)
                            },
                            onPreview: {
                                store.selectedClipID = item.id
                                store.previewClipID = item.id
                            }
                        )
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
            }
            .frame(height: fixedListHeight)
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 4) {
            MenuBarFooterButton(
                title: store.t(.settingsEllipsis),
                systemImage: "gearshape",
                tint: secondaryInk,
                hoverTint: primaryInk,
                showUpdateDot: updater.status.hasUpdateAvailable
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                dismiss()
                onOpenSettings(nil)
            }

            Spacer(minLength: 4)

            MenuBarFooterButton(
                title: confirmingClearUnpinned ? "\(store.t(.clearUnpinned))?" : store.t(.clearUnpinned),
                systemImage: confirmingClearUnpinned ? "exclamationmark.triangle.fill" : "trash",
                tint: confirmingClearUnpinned ? Color(nsColor: .systemOrange) : secondaryInk,
                hoverTint: confirmingClearUnpinned ? Color(nsColor: .systemOrange) : primaryInk,
                isEmphasized: confirmingClearUnpinned,
                disabled: store.clips.allSatisfy(\.isPinned)
            ) {
                if confirmingClearUnpinned {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    clearConfirmToken += 1
                    confirmingClearUnpinned = false
                    store.clearHistory(keepPinned: true)
                } else {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    clearConfirmToken += 1
                    let expectedToken = clearConfirmToken
                    withAnimation(.easeOut(duration: 0.14)) {
                        confirmingClearUnpinned = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        guard clearConfirmToken == expectedToken else { return }
                        withAnimation(.easeOut(duration: 0.14)) {
                            confirmingClearUnpinned = false
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            MenuBarFooterButton(
                title: store.t(.quit),
                systemImage: "power",
                tint: secondaryInk,
                hoverTint: Color(nsColor: .systemRed)
            ) {
                NSApp.terminate(nil)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(isDark ? Color.white.opacity(0.035) : Color.black.opacity(0.025))
    }
}

private struct MenuBarClipRow: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let slotNumber: Int?
    let isDark: Bool
    let onSelect: () -> Void
    let onPreview: () -> Void
    @State private var isHovered = false
    @State private var didCopyFlash = false
    @State private var copyFlashToken = 0

    private var primaryInk: Color {
        isDark ? Color.white.opacity(0.94) : Color.black.opacity(0.88)
    }

    private var secondaryInk: Color {
        isDark ? Color.white.opacity(0.56) : Color.black.opacity(0.52)
    }

    private var tertiaryInk: Color {
        isDark ? Color.white.opacity(0.32) : Color.black.opacity(0.30)
    }

    private var safeTitle: String {
        if store.settings.maskSensitiveTokens,
           (item.type == .text || item.type == .code),
           let raw = item.textContent,
           SensitiveContentDetector.isLikelySecret(raw) {
            return SensitiveContentDetector.maskedPreview(for: raw)
        }
        return item.displayTitle
    }

    private var hoverFill: Color {
        isDark ? Color.white.opacity(0.095) : Color.black.opacity(0.055)
    }

    private var actionPillFill: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.06)
    }

    var body: some View {
        HStack(spacing: 9) {
            leadingThumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(safeTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                HStack(spacing: 4.5) {
                    Text(item.type.localizedName(in: store.language))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(secondaryInk)
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text("·")
                            .foregroundStyle(tertiaryInk)
                        Text(app)
                            .font(.system(size: 10))
                            .foregroundStyle(secondaryInk)
                            .lineLimit(1)
                    }
                    Text("·")
                        .foregroundStyle(tertiaryInk)
                    Text(item.localizedRelativeTimestamp(in: store.language))
                        .font(.system(size: 10))
                        .foregroundStyle(secondaryInk)
                }
            }

            Spacer(minLength: 4)

            if isHovered {
                hoverActionStrip
                    .transition(.opacity)
            } else {
                restingBadges
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(isHovered ? hoverFill : Color.clear)
        )
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture { onSelect() }
    }

    private var hoverActionStrip: some View {
        HStack(spacing: 3) {
            rowActionButton(
                icon: didCopyFlash ? "checkmark" : "doc.on.doc",
                tint: didCopyFlash ? Color(nsColor: .systemGreen) : primaryInk.opacity(0.86),
                fill: didCopyFlash ? Color(nsColor: .systemGreen).opacity(0.18) : actionPillFill,
                help: store.t(.copy)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.copyClipWithoutClosing(item)
                copyFlashToken += 1
                let expected = copyFlashToken
                withAnimation(.easeOut(duration: 0.12)) {
                    didCopyFlash = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    guard copyFlashToken == expected else { return }
                    withAnimation(.easeOut(duration: 0.14)) {
                        didCopyFlash = false
                    }
                }
            }

            rowActionButton(
                icon: "eye",
                tint: primaryInk.opacity(0.86),
                fill: actionPillFill,
                help: store.t(.quickPreview)
            ) {
                onPreview()
            }

            let inQueue = store.queuePosition(for: item.id) != nil
            rowActionButton(
                icon: inQueue ? "checkmark.circle.fill" : "list.number",
                tint: inQueue ? Color(nsColor: .systemGreen) : primaryInk.opacity(0.86),
                fill: actionPillFill,
                help: store.t(inQueue ? .removeFromQueue : .addToQueue)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.toggleInPasteQueue(item)
            }

            rowActionButton(
                icon: item.isPinned ? "pin.slash.fill" : "pin",
                tint: item.isPinned ? Color(nsColor: .systemOrange) : primaryInk.opacity(0.86),
                fill: actionPillFill,
                help: store.t(item.isPinned ? .unpin : .pin)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.togglePin(item)
            }

            rowActionButton(
                icon: "trash",
                tint: Color(nsColor: .systemRed).opacity(0.92),
                fill: Color(nsColor: .systemRed).opacity(0.13),
                help: store.t(.delete)
            ) {
                store.deleteClip(item)
            }
        }
    }

    private func rowActionButton(icon: String, tint: Color, fill: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(fill, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private var restingBadges: some View {
        HStack(spacing: 5) {
            if let qPos = store.queuePosition(for: item.id) {
                Text("#\(qPos)")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color(nsColor: .systemGreen), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            }

            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            }

            if let slot = slotNumber, let prefix = store.settings.shortcuts.quickPasteSlotsModifier.compactPrefix {
                Text("\(prefix)\(slot)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.045),
                        in: RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    )
            }
        }
    }

    @ViewBuilder
    private var leadingThumbnail: some View {
        let thumbBg = isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.055)
        let thumbBorder = isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)

        if item.type == .color, let hex = item.colorHex, let c = Color(hex: hex) {
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(c)
                .frame(width: 28, height: 28)
                .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(thumbBorder, lineWidth: 0.7))
        } else if (item.type == .image || item.type == .screenshot),
                  let thumb = store.storage.loadThumbnail(item: item) {
            Image(nsImage: thumb)
                .resizable()
                .scaledToFill()
                .frame(width: 28, height: 28)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(thumbBorder, lineWidth: 0.6))
        } else if item.type == .file, let path = item.filePaths?.first {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(thumbBg)
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 19, height: 19)
            }
            .frame(width: 28, height: 28)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(thumbBg)
                    .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(thumbBorder, lineWidth: 0.5))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(secondaryInk)
            }
            .frame(width: 28, height: 28)
        }
    }
}

private struct MenuBarToolbarIconButton: View {
    let systemName: String
    let tint: Color
    var activeTint: Color? = nil
    let isDark: Bool
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    private var buttonFill: Color {
        if let activeTint {
            return activeTint.opacity(isHovering ? 0.22 : 0.14)
        }
        if isDark {
            return Color.white.opacity(isHovering ? 0.14 : 0.075)
        }
        return Color.black.opacity(isHovering ? 0.085 : 0.045)
    }

    private var buttonBorder: Color {
        if let activeTint {
            return activeTint.opacity(0.30)
        }
        return isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .fill(buttonFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .strokeBorder(buttonBorder, lineWidth: 0.6)
                )
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(tooltip)
    }
}

private struct MenuBarFooterButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    var hoverTint: Color? = nil
    var isEmphasized: Bool = false
    var showUpdateDot: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    @State private var isHovering = false

    private var activeTint: Color {
        if isHovering && !disabled, let hoverTint {
            return hoverTint
        }
        return tint
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: isEmphasized ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 11, weight: isEmphasized ? .semibold : .medium))
                if showUpdateDot {
                    Circle()
                        .fill(Color(nsColor: .systemGreen))
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .foregroundStyle(activeTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering && !disabled ? activeTint.opacity(0.12) : Color.clear)
            )
            .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.38 : 1.0)
        .onHover { isHovering = $0 }
    }
}
