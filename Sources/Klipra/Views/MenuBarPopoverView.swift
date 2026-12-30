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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    let onOpenTimeline: () -> Void
    let onToggleNotch: () -> Void
    let onOpenSettings: (String?) -> Void

    @Namespace private var tabNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var quickSearch: String = ""
    @State private var activeTab: MenuBarTab = .recent
    @State private var cachedRecentItems: [ClipItem] = []
    @State private var hasLoadedRecentItems: Bool = false
    @State private var hoveredTab: MenuBarTab? = nil
    @State private var highlightedClipID: UUID? = nil
    @State private var highlightScrollTick: Int = 0
    @State private var confirmingClearUnpinned: Bool = false
    @State private var clearConfirmToken: Int = 0
    @State private var isHoveringTimelineBtn: Bool = false
    @State private var isHoveringUpdateBanner: Bool = false
    @State private var isHoveringStatusBtn: Bool = false
    @State private var isHoveringGlobeBtn: Bool = false
    @State private var isHoveringClearSearch: Bool = false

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
        KlipraTheme.popoverBackdropTint(isDark: isDark, reduceTransparency: reduceTransparency)
    }

    private var surfaceFill: Color {
        KlipraTheme.subtleFill(isDark: isDark)
    }

    private var surfaceHoverFill: Color {
        KlipraTheme.hoverFill(isDark: isDark)
    }

    private var hairlineColor: Color {
        KlipraTheme.hairline(isDark: isDark, increasedContrast: colorSchemeContrast == .increased)
    }

    private var activeSegmentFill: Color {
        isDark ? Color.white.opacity(0.15) : Color.white
    }

    private var activeSegmentBorder: Color {
        isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.07)
    }

    private func tabCount(for tab: MenuBarTab) -> Int {
        switch tab {
        case .recent: return store.clips.count
        case .pinned: return store.count(for: .pinned)
        case .visuals:
            return store.count(for: .type(.image))
                + store.count(for: .type(.screenshot))
                + store.count(for: .type(.color))
                + store.count(for: .type(.svg))
        }
    }

    private static let undoKeyCharacters = CharacterSet(charactersIn: "zZ")

    private var recentItems: [ClipItem] {
        hasLoadedRecentItems ? cachedRecentItems : computeRecentItems()
    }

    private func computeRecentItems() -> [ClipItem] {
        let parsed = ParsedSearchQuery.parse(quickSearch)
        let hasQuery = !parsed.isEmpty
        let matchContext = parsed.hasDateFilter ? ParsedSearchQuery.MatchContext() : nil
        var matches: [ClipItem] = []
        matches.reserveCapacity(18)
        for item in store.clips {
            switch activeTab {
            case .recent:
                break
            case .pinned:
                if !item.isPinned { continue }
            case .visuals:
                switch item.type {
                case .image, .screenshot, .color, .svg: break
                default: continue
                }
            }
            if hasQuery && !parsed.matches(item, context: matchContext) { continue }
            matches.append(item)
            if matches.count == 18 { break }
        }
        return matches
    }

    private func refreshRecentItems(resetHighlight: Bool = false) {
        cachedRecentItems = computeRecentItems()
        hasLoadedRecentItems = true
        syncHighlightedClip(resetToFirst: resetHighlight)
        if resetHighlight {
            highlightScrollTick += 1
        }
    }

    private func handleNewlyCapturedClip(_ clipID: UUID) {
        cachedRecentItems = computeRecentItems()
        hasLoadedRecentItems = true
        if cachedRecentItems.contains(where: { $0.id == clipID }) {
            highlightedClipID = clipID
            highlightScrollTick += 1
        } else {
            syncHighlightedClip(resetToFirst: false)
        }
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
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: !store.pasteQueueIDs.isEmpty || store.isQueueRecording)
        .onAppear {
            KlipraInputArbitrator.shared.registerKeyboardNavigation()
            refreshRecentItems(resetHighlight: true)
        }
        .onDisappear {
            clearConfirmToken += 1
            confirmingClearUnpinned = false
            hoveredTab = nil
            isHoveringTimelineBtn = false
            isHoveringUpdateBanner = false
            isHoveringStatusBtn = false
            isHoveringGlobeBtn = false
            isHoveringClearSearch = false
        }
        .onChange(of: activeTab) { _, _ in
            refreshRecentItems(resetHighlight: true)
        }
        .onChange(of: quickSearch) { _, _ in
            refreshRecentItems(resetHighlight: true)
        }
        .onChange(of: store.latestCaptureEvent) { _, event in
            if let event {
                handleNewlyCapturedClip(event.clipID)
            }
        }
        .onChange(of: store.clipsVersion) { _, _ in
            refreshRecentItems()
        }
        .onKeyPress(.downArrow) {
            stepHighlight(by: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            stepHighlight(by: -1)
            return .handled
        }
        .onKeyPress(keys: [.return]) { press in
            guard let target = highlightedClip ?? recentItems.first else { return .ignored }
            let plain = press.modifiers.contains(.shift)
            pasteAndDismiss(target, asPlainText: plain)
            return .handled
        }
        .onKeyPress(.space) {
            guard !isSearchFocused, let target = highlightedClip ?? recentItems.first else { return .ignored }
            store.selectClipIfNeeded(target.id)
            store.previewClipID = target.id
            return .handled
        }
        .onKeyPress(.escape) {
            if confirmingClearUnpinned {
                clearConfirmToken += 1
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    confirmingClearUnpinned = false
                }
                return .handled
            }
            if !quickSearch.isEmpty {
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    quickSearch = ""
                }
                return .handled
            }
            return .ignored
        }
        .onKeyPress(characters: Self.undoKeyCharacters) { press in
            guard !isSearchFocused, press.modifiers == .command, store.canUndoDelete else {
                return .ignored
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                _ = store.undoLastDelete()
            }
            return .handled
        }
    }

    private var highlightedClip: ClipItem? {
        guard let id = highlightedClipID else { return nil }
        return recentItems.first(where: { $0.id == id })
    }

    private func syncHighlightedClip(resetToFirst: Bool = false) {
        let items = recentItems
        if resetToFirst || highlightedClipID == nil || !items.contains(where: { $0.id == highlightedClipID }) {
            highlightedClipID = items.first?.id
        }
    }

    private func stepHighlight(by delta: Int) {
        KlipraInputArbitrator.shared.registerKeyboardNavigation()
        let items = recentItems
        guard !items.isEmpty else {
            highlightedClipID = nil
            return
        }
        guard let currentID = highlightedClipID,
              let idx = items.firstIndex(where: { $0.id == currentID }) else {
            highlightedClipID = delta > 0 ? items.first?.id : items.last?.id
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            return
        }
        let nextIdx = max(0, min(items.count - 1, idx + delta))
        if nextIdx != idx {
            highlightedClipID = items[nextIdx].id
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func pasteAndDismiss(_ item: ClipItem, asPlainText: Bool = false) {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        dismiss()
        store.pasteClip(item, asPlainText: asPlainText)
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
                    .foregroundStyle(isHoveringGlobeBtn ? primaryInk : secondaryInk)
                    .frame(width: 24, height: 24)
                    .background(isHoveringGlobeBtn ? surfaceHoverFill : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringGlobeBtn)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isHoveringGlobeBtn = $0 }
            .help(store.t(.languageTooltip))
            .accessibilityLabel(store.t(.languageTooltip))

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                store.togglePause()
            } label: {
                HStack(spacing: 5) {
                    KlipraStatusDot(color: statusTint, size: 6, isPulsing: false)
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
                        .strokeBorder(statusTint.opacity(isHoveringStatusBtn ? 0.44 : 0.32), lineWidth: 0.65)
                )
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringStatusBtn)
                .animation(KlipraMotion.micro(reduceMotion: reduceMotion), value: store.isPaused)
            }
            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
            .onHover { isHoveringStatusBtn = $0 }
            .help(store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip))
            .accessibilityLabel(store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip))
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
                    KlipraStatusDot(color: Color(nsColor: .systemGreen), size: 6, isPulsing: true)
                    Text(store.tf(.updateAvailableFormat, release.version))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                        .offset(x: isHoveringUpdateBanner && !reduceMotion ? 1.5 : 0)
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
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringUpdateBanner)
            }
            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.985))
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
                        if let target = highlightedClip ?? recentItems.first {
                            pasteAndDismiss(target)
                        }
                    }

                if !quickSearch.isEmpty {
                    Button {
                        withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                            quickSearch = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(isHoveringClearSearch ? primaryInk : secondaryInk)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
                    .onHover { isHoveringClearSearch = $0 }
                    .accessibilityLabel(store.t(.resetFilters))
                    .transition(KlipraMotion.scaleFade(scale: 0.8, reduceMotion: reduceMotion))
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 31)
            .background(
                Capsule(style: .continuous)
                    .fill(isSearchFocused ? surfaceHoverFill : surfaceFill)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSearchFocused ? Color.accentColor.opacity(0.60) : hairlineColor,
                        lineWidth: isSearchFocused ? 1.0 : 0.65
                    )
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isSearchFocused)
            .animation(KlipraMotion.micro(reduceMotion: reduceMotion), value: quickSearch.isEmpty)

            HStack(spacing: 2) {
                ForEach(MenuBarTab.allCases) { tab in
                    menuBarTabButton(for: tab)
                }
            }
            .padding(2.5)
            .background(surfaceFill, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(hairlineColor, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func menuBarTabButton(for tab: MenuBarTab) -> some View {
        let selected = activeTab == tab
        let hovered = hoveredTab == tab && !selected
        let count = tabCount(for: tab)
        let labelColor: Color = selected ? primaryInk : (hovered ? primaryInk.opacity(0.84) : secondaryInk)
        let countColor: Color = selected ? secondaryInk : tertiaryInk

        return Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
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
                        .contentTransition(.numericText())
                        .foregroundStyle(countColor)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .foregroundStyle(labelColor)
            .background {
                if selected {
                    Capsule(style: .continuous)
                        .fill(activeSegmentFill)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(activeSegmentBorder, lineWidth: 0.6)
                        )
                        .shadow(color: Color.black.opacity(isDark ? 0.24 : 0.06), radius: 2, y: 1)
                        .matchedGeometryEffect(id: "menuBarActiveTab", in: tabNamespace)
                } else if hovered {
                    Capsule(style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.03))
                }
            }
            .contentShape(Rectangle())
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: hovered)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.975, pressedOpacity: 0.92))
        .onHover { isOver in
            hoveredTab = isOver ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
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
                        .strokeBorder(isHoveringTimelineBtn ? hairlineColor.opacity(1.5) : hairlineColor, lineWidth: 0.6)
                )
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringTimelineBtn)
            }
            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.98))
            .onHover { isHoveringTimelineBtn = $0 }

            HStack(spacing: 4) {
                let menuQueueTint = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
                MenuBarToolbarIconButton(
                    systemName: store.isQueueRecording ? "record.circle.fill" : (!store.pasteQueueIDs.isEmpty && store.isQueuePaused ? "pause.circle.fill" : "list.number"),
                    tint: store.isQueueRecording ? Color(nsColor: .systemRed) : (!store.pasteQueueIDs.isEmpty ? menuQueueTint : primaryInk),
                    activeTint: store.isQueueRecording ? Color(nsColor: .systemRed) : (!store.pasteQueueIDs.isEmpty ? menuQueueTint : nil),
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
            HStack(spacing: 7) {
                if store.isQueueRecording {
                    KlipraStatusDot(color: Color(nsColor: .systemRed), size: 6, isPulsing: true)
                } else {
                    Image(systemName: store.isQueuePaused ? "pause.circle.fill" : "list.number")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(store.tf(.pasteQueueLabel, store.pasteQueueIDs.count))
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(primaryInk)
                if store.isQueueRecording {
                    Text(store.t(.queueRecordingBadge))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemRed))
                } else if store.isQueuePaused {
                    Text(store.t(.queuePausedBadge))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemOrange))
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

                MenuBarRowActionButton(
                    icon: "xmark",
                    tint: secondaryInk,
                    hoverTint: primaryInk,
                    fill: Color.clear,
                    hoverFill: surfaceHoverFill,
                    size: 18,
                    iconSize: 9.5,
                    help: store.t(.clearQueue)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.clearPasteQueue()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(surfaceFill)
            .transition(KlipraMotion.slideFade(edge: .top, reduceMotion: reduceMotion))
        }
    }

    // MARK: - Recent Clips List (Fixed Height — Zero Popover Resizing or Black Bars)

    @ViewBuilder
    private var clipListSection: some View {
        let items = recentItems
        if items.isEmpty {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(surfaceFill)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(hairlineColor, lineWidth: 0.6))
                    Image(systemName: quickSearch.isEmpty ? activeTab.systemImage : "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(secondaryInk)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(store.t(.noRecentClips))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondaryInk)
                if !quickSearch.isEmpty {
                    Button(store.t(.resetFilters)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                            quickSearch = ""
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: fixedListHeight)
            .transition(.opacity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            MenuBarClipRow(
                                item: item,
                                slotNumber: activeTab == .recent && quickSearch.isEmpty && index < 9 ? index + 1 : nil,
                                isHighlighted: highlightedClipID == item.id,
                                isDark: isDark,
                                onHoverSelect: {
                                    if highlightedClipID != item.id {
                                        highlightedClipID = item.id
                                    }
                                },
                                onSelect: { plain in
                                    pasteAndDismiss(item, asPlainText: plain)
                                },
                                onPreview: {
                                    store.selectClipIfNeeded(item.id)
                                    store.previewClipID = item.id
                                }
                            )
                            .id(item.id)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
                .frame(height: fixedListHeight)
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: 5)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 7)
                    }
                )
                .onAppear {
                    if let currentID = highlightedClipID {
                        let anchor: UnitPoint? = (items.first?.id == currentID) ? .center : nil
                        proxy.scrollTo(currentID, anchor: anchor)
                    }
                }
                .onChange(of: highlightScrollTick) { _, _ in
                    if let currentID = highlightedClipID {
                        let anchor: UnitPoint? = (recentItems.first?.id == currentID) ? .center : nil
                        proxy.scrollTo(currentID, anchor: anchor)
                    }
                }
                .onChange(of: highlightedClipID) { _, newID in
                    guard let newID else { return }
                    let anchor: UnitPoint? = (recentItems.first?.id == newID) ? .center : nil
                    if reduceMotion {
                        proxy.scrollTo(newID, anchor: anchor)
                    } else {
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            proxy.scrollTo(newID, anchor: anchor)
                        }
                    }
                }
            }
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
                    withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                        confirmingClearUnpinned = false
                        store.clearHistory(keepPinned: true)
                    }
                } else {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    clearConfirmToken += 1
                    let expectedToken = clearConfirmToken
                    withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                        confirmingClearUnpinned = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        guard clearConfirmToken == expectedToken else { return }
                        withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let slotNumber: Int?
    let isHighlighted: Bool
    let isDark: Bool
    let onHoverSelect: () -> Void
    let onSelect: (Bool) -> Void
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

    private var isSecret: Bool {
        store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
    }

    private var safeTitle: String {
        if isSecret, let raw = item.textContent {
            return SensitiveContentDetector.maskedPreview(for: raw)
        }
        return item.displayTitle
    }

    private var rowFill: Color {
        if isHovered {
            return isDark ? Color.white.opacity(0.105) : Color.black.opacity(0.06)
        }
        if isHighlighted {
            return isDark ? Color.white.opacity(0.065) : Color.black.opacity(0.038)
        }
        return Color.clear
    }

    private var rowBorder: Color {
        if isHovered {
            return isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.07)
        }
        if isHighlighted {
            return isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.055)
        }
        return Color.clear
    }

    private var actionPillFill: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.055)
    }

    private var actionPillHoverFill: Color {
        isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.11)
    }

    var body: some View {
        HStack(spacing: 9) {
            leadingThumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(safeTitle)
                    .font(.system(size: 12, weight: (isHovered || isHighlighted) ? .semibold : .medium))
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
                        .monospacedDigit()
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
                .fill(rowFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .strokeBorder(rowBorder, lineWidth: 0.65)
        )
        .contentShape(Rectangle())
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
        .animation(KlipraMotion.selectionSnap(reduceMotion: reduceMotion), value: isHighlighted)
        .onHover { hovering in
            if hovering {
                guard KlipraInputArbitrator.shared.shouldAcceptPointerHover() else { return }
                if !isHovered { isHovered = true }
                onHoverSelect()
            } else if isHovered {
                isHovered = false
            }
        }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.toggleInPasteQueue(item)
                }
            } else if flags.contains(.command) {
                triggerInlineCopy()
            } else {
                onSelect(flags.contains(.shift))
            }
        }
        .contextMenu {
            Button(store.t(.paste)) { onSelect(false) }
            Button(store.t(.pastePlainText)) { onSelect(true) }
            Button(store.t(.copy)) { triggerInlineCopy() }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            let inQueue = store.queuePosition(for: item.id) != nil
            Button(store.t(inQueue ? .removeFromQueue : .addToQueue)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.toggleInPasteQueue(item)
                }
            }
            Button(store.t(item.isPinned ? .unpin : .pin)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                    store.togglePin(item)
                }
            }
            Divider()
            Button(store.t(.delete), role: .destructive) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                    store.deleteClip(item)
                }
            }
        }
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
        .onDisappear {
            copyFlashToken += 1
            didCopyFlash = false
            isHovered = false
        }
    }

    private func triggerInlineCopy() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        store.copyClipWithoutClosing(item)
        copyFlashToken += 1
        let expected = copyFlashToken
        withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
            didCopyFlash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) {
            guard copyFlashToken == expected else { return }
            withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
                didCopyFlash = false
            }
        }
    }

    private var hoverActionStrip: some View {
        HStack(spacing: 3) {
            MenuBarRowActionButton(
                icon: didCopyFlash ? "checkmark" : "doc.on.doc",
                tint: didCopyFlash ? Color(nsColor: .systemGreen) : primaryInk.opacity(0.84),
                hoverTint: didCopyFlash ? Color(nsColor: .systemGreen) : primaryInk,
                fill: didCopyFlash ? Color(nsColor: .systemGreen).opacity(0.18) : actionPillFill,
                hoverFill: didCopyFlash ? Color(nsColor: .systemGreen).opacity(0.24) : actionPillHoverFill,
                help: store.t(.copy),
                action: triggerInlineCopy
            )

            MenuBarRowActionButton(
                icon: "eye",
                tint: primaryInk.opacity(0.84),
                hoverTint: primaryInk,
                fill: actionPillFill,
                hoverFill: actionPillHoverFill,
                help: store.t(.quickPreview),
                action: onPreview
            )

            let inQueue = store.queuePosition(for: item.id) != nil
            let queueAccent = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
            MenuBarRowActionButton(
                icon: inQueue ? "checkmark.circle.fill" : "list.number",
                tint: inQueue ? queueAccent : primaryInk.opacity(0.84),
                hoverTint: inQueue ? queueAccent : primaryInk,
                fill: inQueue ? queueAccent.opacity(0.15) : actionPillFill,
                hoverFill: inQueue ? queueAccent.opacity(0.24) : actionPillHoverFill,
                help: store.t(inQueue ? .removeFromQueue : .addToQueue)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.toggleInPasteQueue(item)
                }
            }

            MenuBarRowActionButton(
                icon: item.isPinned ? "pin.slash.fill" : "pin",
                tint: item.isPinned ? Color(nsColor: .systemOrange) : primaryInk.opacity(0.84),
                hoverTint: item.isPinned ? Color(nsColor: .systemOrange) : primaryInk,
                fill: item.isPinned ? Color(nsColor: .systemOrange).opacity(0.15) : actionPillFill,
                hoverFill: item.isPinned ? Color(nsColor: .systemOrange).opacity(0.24) : actionPillHoverFill,
                help: store.t(item.isPinned ? .unpin : .pin)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.togglePin(item)
                }
            }

            MenuBarRowActionButton(
                icon: "trash",
                tint: Color(nsColor: .systemRed).opacity(0.88),
                hoverTint: Color(nsColor: .systemRed),
                fill: Color(nsColor: .systemRed).opacity(0.12),
                hoverFill: Color(nsColor: .systemRed).opacity(0.22),
                help: store.t(.delete)
            ) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.deleteClip(item)
                }
            }
        }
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
                    .background(store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            }

            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            }

            if let slot = slotNumber, let prefix = store.settings.shortcuts.quickPasteSlotsModifier.compactPrefix {
                Text("\(prefix)\(slot)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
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

        if isSecret {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(Color(nsColor: .systemOrange).opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(Color(nsColor: .systemOrange).opacity(0.32), lineWidth: 0.6))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            }
            .frame(width: 28, height: 28)
        } else if item.type == .color, let hex = item.colorHex, let c = Color(hex: hex) {
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(c)
                .frame(width: 28, height: 28)
                .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(thumbBorder, lineWidth: 0.7))
        } else if item.type == .image || item.type == .screenshot {
            ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(thumbBorder, lineWidth: 0.6))
            } placeholder: {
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
        } else if item.type == .file, let path = item.filePaths?.first {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(thumbBg)
                Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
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

private struct MenuBarRowActionButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let icon: String
    let tint: Color
    let hoverTint: Color
    let fill: Color
    let hoverFill: Color
    var size: CGFloat = 22
    var iconSize: CGFloat = 10
    let help: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isHovering ? hoverTint : tint)
                .frame(width: size, height: size)
                .background(isHovering ? hoverFill : fill, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct MenuBarToolbarIconButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let systemName: String
    let tint: Color
    var activeTint: Color? = nil
    let isDark: Bool
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    private var buttonFill: Color {
        if let activeTint {
            return activeTint.opacity(isHovering ? 0.24 : 0.14)
        }
        if isDark {
            return Color.white.opacity(isHovering ? 0.14 : 0.075)
        }
        return Color.black.opacity(isHovering ? 0.085 : 0.045)
    }

    private var buttonBorder: Color {
        if let activeTint {
            return activeTint.opacity(isHovering ? 0.44 : 0.30)
        }
        return isDark ? Color.white.opacity(isHovering ? 0.18 : 0.11) : Color.black.opacity(isHovering ? 0.14 : 0.08)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .fill(buttonFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                        .strokeBorder(buttonBorder, lineWidth: 0.6)
                )
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.93))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .accessibilityAddTraits(activeTint != nil ? .isSelected : [])
    }
}

private struct MenuBarFooterButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                    .contentTransition(.symbolEffect(.replace))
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
                    .fill(isHovering && !disabled ? activeTint.opacity(0.12) : (isEmphasized ? activeTint.opacity(0.10) : Color.clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
        .disabled(disabled)
        .opacity(disabled ? 0.38 : 1.0)
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
    }
}
