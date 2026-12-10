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
    let onOpenSettings: () -> Void

    @Namespace private var tabNamespace
    @State private var quickSearch: String = ""
    @State private var activeTab: MenuBarTab = .recent
    @State private var confirmingClearUnpinned: Bool = false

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

            // Quick Search + Segmented Tabs
            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField(store.t(.quickFilterPlaceholder), text: $quickSearch)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !quickSearch.isEmpty {
                        Button {
                            quickSearch = ""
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
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 3) {
                    ForEach(MenuBarTab.allCases) { tab in
                        let selected = activeTab == tab
                        let count = tabCount(for: tab)
                        Button {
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
                    onOpenTimeline()
                } label: {
                    HStack {
                        Image(systemName: "rectangle.stack.fill")
                        Text(store.t(.visualTimeline))
                        Spacer()
                        Text(store.settings.timelineHotkey.compactKeys)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    store.toggleQueueRecording()
                } label: {
                    Image(systemName: store.isQueueRecording ? "record.circle.fill" : "list.number")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.isQueueRecording ? .red : (!store.pasteQueueIDs.isEmpty ? (Color(hex: "#10B981") ?? .green) : .primary))
                        .frame(width: 28, height: 28)
                        .background(
                            (store.isQueueRecording ? Color.red.opacity(0.14) : Color.primary.opacity(0.07)),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                }
                .buttonStyle(.plain)
                .help(store.t(.queueRecordTooltip))

                Button {
                    store.pickColorFromScreen()
                } label: {
                    Image(systemName: "eyedropper")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help(store.t(.eyedropperTooltip))

                Button {
                    store.captureInteractiveScreenshot()
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help(store.t(.takeScreenshotTooltip))

                Button {
                    onToggleNotch()
                } label: {
                    Image(systemName: "menubar.dock.rectangle")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help("\(store.t(.tabNotchShelf)) (\(store.settings.notchHotkey.compactKeys))")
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
                Button {
                    onOpenSettings()
                } label: {
                    HStack(spacing: 5) {
                        Label(store.t(.settingsEllipsis), systemImage: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                        if updater.status.hasUpdateAvailable {
                            Circle()
                                .fill(Color(hex: "#10B981") ?? .green)
                                .frame(width: 6, height: 6)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    if confirmingClearUnpinned {
                        confirmingClearUnpinned = false
                        store.clearHistory(keepPinned: true)
                    } else {
                        withAnimation(.easeOut(duration: 0.16)) {
                            confirmingClearUnpinned = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                confirmingClearUnpinned = false
                            }
                        }
                    }
                } label: {
                    Label(
                        confirmingClearUnpinned ? "\(store.t(.clearUnpinned))?" : store.t(.clearUnpinned),
                        systemImage: confirmingClearUnpinned ? "exclamationmark.triangle.fill" : "trash"
                    )
                    .font(.system(size: 11.5, weight: confirmingClearUnpinned ? .semibold : .regular))
                    .foregroundStyle(confirmingClearUnpinned ? .orange : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(store.clips.allSatisfy(\.isPinned))

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Label(store.t(.quit), systemImage: "power")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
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
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(.primary.opacity(0.82))
                            .frame(width: 21, height: 21)
                            .background(Color.primary.opacity(0.08), in: Circle())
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
                .fill(isHovered ? Color.accentColor.opacity(0.14) : Color.clear)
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
