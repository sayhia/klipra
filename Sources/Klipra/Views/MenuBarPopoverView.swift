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
        case .recent: return "clock.fill"
        case .pinned: return "pin.fill"
        case .visuals: return "photo.on.rectangle.angled"
        }
    }
}

struct MenuBarPopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject private var updater = UpdateService.shared
    @Environment(\.dismiss) private var dismiss
    let onOpenTimeline: () -> Void
    let onToggleNotch: () -> Void
    let onOpenSettings: (String?) -> Void

    @Namespace private var tabNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var quickSearch: String = ""
    @State private var activeTab: MenuBarTab = .recent
    @State private var confirmingClearUnpinned: Bool = false
    @State private var isHoveringTimelineBtn: Bool = false
    @State private var isHoveringUpdateBanner: Bool = false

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
        return Array(filtered.prefix(14))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill((Color(hex: "#6366F1") ?? .accentColor).opacity(0.18))
                            .frame(width: 22, height: 22)
                        Image(systemName: "doc.on.clipboard.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: "#6366F1") ?? .accentColor)
                    }
                    Text(store.t(.appName))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text(store.tf(.todayStatsFormat, store.todayClipCount))
                        .font(.system(size: 10, weight: .medium))
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }

                Spacer()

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
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(store.t(.languageTooltip))

                Button {
                    store.togglePause()
                } label: {
                    Label(store.t(store.isPaused ? .paused : .active),
                          systemImage: store.isPaused ? "pause.circle.fill" : "record.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(store.isPaused ? .orange : .green)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            // Inline Update Available Banner (when a newer GitHub release is detected)
            if let release = updater.status.availableRelease {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    dismiss()
                    onOpenSettings("about")
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: "#10B981") ?? .green)
                        Text(store.tf(.updateAvailableFormat, release.version))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#10B981") ?? .green)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill((Color(hex: "#10B981") ?? .green).opacity(isHoveringUpdateBanner ? 0.18 : 0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder((Color(hex: "#10B981") ?? .green).opacity(0.32), lineWidth: 0.75)
                    )
                    .animation(.easeOut(duration: 0.14), value: isHoveringUpdateBanner)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringUpdateBanner = $0 }
                .padding(.horizontal, 12)
                .padding(.bottom, 7)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Quick Search + Segmented Tabs
            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(isSearchFocused ? Color.accentColor : .secondary)
                    TextField(store.t(.quickFilterPlaceholder), text: $quickSearch)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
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
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
                .background(Color.primary.opacity(isSearchFocused ? 0.09 : 0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSearchFocused ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.06), lineWidth: isSearchFocused ? 1.0 : 0.6)
                )
                .animation(.easeOut(duration: 0.14), value: isSearchFocused)

                HStack(spacing: 3) {
                    ForEach(MenuBarTab.allCases) { tab in
                        let selected = activeTab == tab
                        let count = tabCount(for: tab)
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                activeTab = tab
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.systemImage)
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(store.t(tab.l10nKey))
                                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .opacity(selected ? 0.85 : 0.55)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4.5)
                            .foregroundStyle(selected ? .white : .secondary)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(Color.accentColor)
                                        .matchedGeometryEffect(id: "menuBarActiveTab", in: tabNamespace)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Divider()

            // Quick Action Buttons
            HStack(spacing: 6) {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    onOpenTimeline()
                } label: {
                    HStack {
                        Image(systemName: "rectangle.stack.fill")
                            .foregroundStyle(Color.accentColor)
                        Text(store.t(.visualTimeline))
                        Spacer()
                        Text(store.settings.timelineHotkey.compactKeys)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(isHoveringTimelineBtn ? 0.22 : 0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(isHoveringTimelineBtn ? 0.38 : 0.16), lineWidth: 0.8)
                    )
                    .scaleEffect(isHoveringTimelineBtn ? 1.01 : 1.0)
                    .animation(.easeOut(duration: 0.13), value: isHoveringTimelineBtn)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringTimelineBtn = $0 }

                MenuBarToolbarIconButton(
                    systemName: store.isQueueRecording ? "record.circle.fill" : "list.number",
                    tint: store.isQueueRecording ? .red : (!store.pasteQueueIDs.isEmpty ? (Color(hex: "#10B981") ?? .green) : .primary),
                    activeTint: store.isQueueRecording ? .red : nil,
                    tooltip: store.t(.queueRecordTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.toggleQueueRecording()
                }

                MenuBarToolbarIconButton(
                    systemName: "eyedropper",
                    tint: .primary,
                    tooltip: store.t(.eyedropperTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.pickColorFromScreen()
                }

                MenuBarToolbarIconButton(
                    systemName: "camera.viewfinder",
                    tint: .primary,
                    tooltip: store.t(.takeScreenshotTooltip)
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.captureInteractiveScreenshot()
                }

                MenuBarToolbarIconButton(
                    systemName: "menubar.dock.rectangle",
                    tint: .primary,
                    tooltip: "\(store.t(.tabNotchShelf)) (\(store.settings.notchHotkey.compactKeys))"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    onToggleNotch()
                }
            }
            .padding(10)

            if !store.pasteQueueIDs.isEmpty || store.isQueueRecording {
                HStack(spacing: 8) {
                    if store.isQueueRecording {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 7, height: 7)
                    } else {
                        Image(systemName: "list.number")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: "#10B981") ?? .green)
                    }
                    Text(store.tf(.pasteQueueLabel, store.pasteQueueIDs.count))
                        .font(.system(size: 11.5, weight: .semibold))
                    if store.isQueueRecording {
                        Text(store.t(.queueRecordingBadge))
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.red)
                    }
                    Spacer()
                    if !store.pasteQueueIDs.isEmpty {
                        Button(store.t(.pasteNextQueue)) {
                            dismiss()
                            store.pasteNextFromQueue()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#10B981") ?? .green)
                        .controlSize(.mini)
                    }

                    Button {
                        store.clearPasteQueue()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background((Color(hex: "#10B981") ?? .green).opacity(0.10))
            }

            Divider()

            // Recent Clips List
            if recentItems.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: activeTab.systemImage)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary.opacity(0.5))
                    Text(store.t(.noRecentClips))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(recentItems.enumerated()), id: \.element.id) { index, item in
                            MenuBarClipRow(
                                item: item,
                                slotNumber: activeTab == .recent && quickSearch.isEmpty && index < 9 ? index + 1 : nil,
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
                    .padding(6)
                }
                .frame(maxHeight: 290)
            }

            Divider()

            // Footer controls
            HStack {
                MenuBarFooterButton(
                    title: store.t(.settingsEllipsis),
                    systemImage: "gearshape",
                    tint: .primary,
                    showUpdateDot: updater.status.hasUpdateAvailable
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    dismiss()
                    onOpenSettings(nil)
                }

                Spacer()

                MenuBarFooterButton(
                    title: confirmingClearUnpinned ? "\(store.t(.clearUnpinned))?" : store.t(.clearUnpinned),
                    systemImage: confirmingClearUnpinned ? "exclamationmark.triangle.fill" : "trash",
                    tint: confirmingClearUnpinned ? .orange : .secondary,
                    isEmphasized: confirmingClearUnpinned,
                    disabled: store.clips.allSatisfy(\.isPinned)
                ) {
                    if confirmingClearUnpinned {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        confirmingClearUnpinned = false
                        store.clearHistory(keepPinned: true)
                    } else {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.easeOut(duration: 0.16)) {
                            confirmingClearUnpinned = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                confirmingClearUnpinned = false
                            }
                        }
                    }
                }

                Spacer()

                MenuBarFooterButton(
                    title: store.t(.quit),
                    systemImage: "power",
                    tint: .red
                ) {
                    NSApp.terminate(nil)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .frame(width: 364)
    }
}

private struct MenuBarClipRow: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let slotNumber: Int?
    let onSelect: () -> Void
    let onPreview: () -> Void
    @State private var isHovered = false
    @State private var didCopyFlash = false

    private var safeTitle: String {
        if store.settings.maskSensitiveTokens,
           (item.type == .text || item.type == .code),
           let raw = item.textContent,
           SensitiveContentDetector.isLikelySecret(raw) {
            return SensitiveContentDetector.maskedPreview(for: raw)
        }
        return item.displayTitle
    }

    var body: some View {
        HStack(spacing: 9) {
            leadingThumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(safeTitle)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(item.type.localizedName(in: store.language))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(item.type.accentColor)
                    if let app = item.sourceAppName {
                        Text("• \(app)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text("• \(item.localizedRelativeTimestamp(in: store.language))")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            if isHovered {
                HStack(spacing: 3) {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyClipWithoutClosing(item)
                        withAnimation(.spring(response: 0.2, dampingFraction: 0.78)) {
                            didCopyFlash = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            withAnimation(.easeOut(duration: 0.15)) {
                                didCopyFlash = false
                            }
                        }
                    } label: {
                        Image(systemName: didCopyFlash ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: didCopyFlash ? .bold : .regular))
                            .foregroundStyle(didCopyFlash ? (Color(hex: "#10B981") ?? .green) : .primary.opacity(0.82))
                            .frame(width: 21, height: 21)
                            .background(
                                (didCopyFlash ? (Color(hex: "#10B981") ?? .green).opacity(0.16) : Color.primary.opacity(0.08)),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                    .help(store.t(.copy))
                    .accessibilityLabel(store.t(.copy))

                    Button {
                        onPreview()
                    } label: {
                        Image(systemName: "eye")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.primary.opacity(0.82))
                            .frame(width: 21, height: 21)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(store.t(.quickPreview))

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.toggleInPasteQueue(item)
                    } label: {
                        let inQueue = store.queuePosition(for: item.id) != nil
                        Image(systemName: inQueue ? "checkmark.circle.fill" : "text.badge.plus")
                            .font(.system(size: 10.5))
                            .foregroundStyle(inQueue ? (Color(hex: "#10B981") ?? .green) : .primary.opacity(0.82))
                            .frame(width: 21, height: 21)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(store.t(store.queuePosition(for: item.id) != nil ? .removeFromQueue : .addToQueue))

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.togglePin(item)
                    } label: {
                        Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                            .font(.system(size: 10.5))
                            .foregroundStyle(item.isPinned ? .orange : .primary.opacity(0.82))
                            .frame(width: 21, height: 21)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(store.t(item.isPinned ? .unpin : .pin))

                    Button {
                        store.deleteClip(item)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(.red.opacity(0.85))
                            .frame(width: 21, height: 21)
                            .background(Color.red.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(store.t(.delete))
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .trailing)))
            } else {
                if let qPos = store.queuePosition(for: item.id) {
                    Text("#\(qPos)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color(hex: "#10B981") ?? .green, in: Capsule())
                }

                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                }

                if let slot = slotNumber {
                    Text("⌃⌘\(slot)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.accentColor.opacity(0.13) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isHovered ? item.type.accentColor.opacity(0.24) : Color.clear, lineWidth: 0.7)
        )
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture { onSelect() }
    }

    @ViewBuilder
    private var leadingThumbnail: some View {
        if item.type == .color, let hex = item.colorHex, let c = Color(hex: hex) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(c)
                .frame(width: 26, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.8))
        } else if (item.type == .image || item.type == .screenshot),
                  let thumb = store.storage.loadThumbnail(item: item) {
            Image(nsImage: thumb)
                .resizable()
                .scaledToFill()
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(item.type.accentColor.opacity(0.14))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(item.type.accentColor)
            }
            .frame(width: 26, height: 26)
        }
    }
}

private struct MenuBarToolbarIconButton: View {
    let systemName: String
    let tint: Color
    var activeTint: Color? = nil
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            activeTint != nil
                                ? activeTint!.opacity(isHovering ? 0.22 : 0.14)
                                : Color.primary.opacity(isHovering ? 0.13 : 0.07)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isHovering ? (activeTint ?? Color.primary).opacity(0.18) : Color.clear,
                            lineWidth: 0.75
                        )
                )
                .scaleEffect(isHovering ? 1.05 : 1.0)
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
    var isEmphasized: Bool = false
    var showUpdateDot: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Label(title, systemImage: systemImage)
                    .font(.system(size: 11.5, weight: isEmphasized ? .semibold : .medium))
                    .foregroundStyle(tint)
                if showUpdateDot {
                    Circle()
                        .fill(Color(hex: "#10B981") ?? .green)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(isHovering && !disabled ? tint.opacity(0.11) : Color.clear)
            )
            .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovering = $0 }
    }
}
