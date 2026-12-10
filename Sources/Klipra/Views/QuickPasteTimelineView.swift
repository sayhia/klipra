import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct QuickPasteTimelineView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject private var updater = UpdateService.shared
    let onToggleNotch: () -> Void
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @Namespace private var filterPillNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var showNewCollectionPopover: Bool = false
    @State private var editingCollection: ClipCollection? = nil
    @State private var dropTargetedCollectionID: UUID? = nil
    @State private var showNewSnippetPopover: Bool = false
    @State private var showPasteQueuePopover: Bool = false
    @State private var showCheatSheetPopover: Bool = false
    @State private var isHoveringCarousel: Bool = false
    @State private var isHoveringAddCollection: Bool = false
    @State private var isHoveringSourceFilter: Bool = false
    @State private var isHoveringQueueToggle: Bool = false
    @State private var clockTick: Date = Date()
    @State private var isTimelineVisible: Bool = false

    private var timelineAmbientColor: Color {
        guard let item = store.selectedClip else { return .accentColor }
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return item.type.accentColor
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)

            // Subtle dynamic ambient top glow mirroring the selected clip's accent color
            RadialGradient(
                colors: [
                    timelineAmbientColor.opacity(0.11),
                    timelineAmbientColor.opacity(0.02),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.0),
                startRadius: 24,
                endRadius: 520
            )
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.35), value: store.selectedClipID)

            VStack(spacing: 0) {
                topToolbar
                Divider().opacity(0.45)
                timelineCarousel
                bottomShortcutHintBar
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.12), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .onChange(of: store.activeFilter) { _, _ in
            store.ensureValidSelection()
        }
        .onChange(of: store.selectedSourceApp) { _, _ in
            store.ensureValidSelection()
        }
        .onChange(of: store.searchQuery) { _, _ in
            store.ensureValidSelection()
        }
        .onChange(of: store.searchFocusTrigger) { _, _ in
            isSearchFocused = true
        }
        .onChange(of: store.newSnippetTrigger) { _, _ in
            showNewSnippetPopover = true
        }
        .onChange(of: store.cheatSheetTrigger) { _, _ in
            showCheatSheetPopover.toggle()
        }
        .onAppear {
            isTimelineVisible = true
            clockTick = Date()
            store.ensureValidSelection()
        }
        .onDisappear {
            isTimelineVisible = false
        }
        .task(id: isTimelineVisible) {
            guard isTimelineVisible else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { break }
                clockTick = Date()
            }
        }
    }

    // MARK: - Top Toolbar (Search + Filters + Collections + Utilities)

    private var topToolbar: some View {
        HStack(spacing: 10) {
            // Search field
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSearchFocused ? Color.accentColor : .secondary)

                TextField(store.t(.searchPlaceholder), text: $store.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isSearchFocused)
                    .onSubmit {
                        store.recordSearchQuery(store.searchQuery)
                    }

                if store.searchQuery.isEmpty && !store.recentSearches.isEmpty {
                    Menu {
                        Section(store.t(.recentSearchesLabel)) {
                            ForEach(store.recentSearches, id: \.self) { recent in
                                Button(recent) {
                                    store.searchQuery = recent
                                }
                            }
                        }
                        Divider()
                        Button(store.t(.clearSearchHistory), role: .destructive) {
                            store.clearRecentSearches()
                        }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(store.t(.recentSearchesLabel))
                }

                // Quick Structured Search Syntax Helper Menu
                Menu {
                    Section(store.t(.searchSyntaxHintTooltip)) {
                        Button("type:code") { appendSearchToken("type:code") }
                        Button("type:image") { appendSearchToken("type:image") }
                        Button("type:link") { appendSearchToken("type:link") }
                        Button("type:color") { appendSearchToken("type:color") }
                        Button("type:file") { appendSearchToken("type:file") }
                        Divider()
                        Button("is:today") { appendSearchToken("is:today") }
                        Button("is:week") { appendSearchToken("is:week") }
                        Button("is:pinned") { appendSearchToken("is:pinned") }
                        Button("has:ocr") { appendSearchToken("has:ocr") }
                        Button("has:tag") { appendSearchToken("has:tag") }
                        Divider()
                        Button("app:...") { appendSearchToken("app:") }
                        Button("#tag") { appendSearchToken("#") }
                        Button("-exclude") { appendSearchToken("-") }
                        Button("\"exact phrase\"") { appendSearchToken("\"\"") }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(store.t(.searchSyntaxHintTooltip))
                .accessibilityLabel(store.t(.searchSyntaxHintTooltip))

                if !store.searchQuery.isEmpty {
                    Text("\(store.filteredClips.count)/\(store.clips.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.08), in: Capsule())

                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            store.searchQuery = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .frame(width: (isSearchFocused || !store.searchQuery.isEmpty) ? 256 : 234)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(isSearchFocused ? 0.095 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSearchFocused ? Color.accentColor.opacity(0.80) : Color.primary.opacity(0.09), lineWidth: isSearchFocused ? 1.2 : 1)
            )
            .shadow(color: isSearchFocused ? Color.accentColor.opacity(0.18) : .clear, radius: 6, y: 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: isSearchFocused)
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: store.searchQuery.isEmpty)

            // Filter pills + Collections
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterPill(
                        title: store.t(.all),
                        icon: "tray.full.fill",
                        tint: .accentColor,
                        count: store.count(for: .all),
                        filter: .all
                    )

                    filterPill(
                        title: store.t(.pinned),
                        icon: "pin.fill",
                        tint: .orange,
                        count: store.count(for: .pinned),
                        filter: .pinned
                    )

                    // Collections (Pinboards) — support Drag-to-Collection & Edit
                    if !store.collections.isEmpty {
                        pillDivider
                        ForEach(store.collections) { col in
                            let isDropTarget = dropTargetedCollectionID == col.id
                            filterPill(
                                title: col.name,
                                icon: col.icon,
                                tint: col.accentColor,
                                count: store.count(for: .collection(col.id)),
                                filter: .collection(col.id)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(col.accentColor, lineWidth: isDropTarget ? 2 : 0)
                            )
                            .scaleEffect(isDropTarget ? 1.07 : 1.0)
                            .animation(.spring(response: 0.2, dampingFraction: 0.78), value: isDropTarget)
                            .onDrop(
                                of: [.utf8PlainText, .fileURL, .image, .url, .data],
                                isTargeted: Binding(
                                    get: { dropTargetedCollectionID == col.id },
                                    set: { targeted in
                                        if targeted {
                                            dropTargetedCollectionID = col.id
                                        } else if dropTargetedCollectionID == col.id {
                                            dropTargetedCollectionID = nil
                                        }
                                    }
                                )
                            ) { _ in
                                guard let clipID = store.draggingClipID else { return false }
                                store.addClip(clipID, toCollection: col.id)
                                store.draggingClipID = nil
                                return true
                            }
                            .contextMenu {
                                Button(store.t(.editCollection)) {
                                    editingCollection = col
                                }
                                Button(store.t(.deleteCollection), role: .destructive) {
                                    store.deleteCollection(col)
                                }
                            }
                            .popover(
                                isPresented: Binding(
                                    get: { editingCollection?.id == col.id },
                                    set: { if !$0 { editingCollection = nil } }
                                )
                            ) {
                                NewCollectionSheet(editingCollection: col)
                                    .environmentObject(store)
                            }
                        }
                    }

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        showNewCollectionPopover = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isHoveringAddCollection ? .primary : .secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(isHoveringAddCollection ? 0.13 : 0.06), in: Circle())
                            .overlay(Circle().strokeBorder(Color.primary.opacity(isHoveringAddCollection ? 0.16 : 0), lineWidth: 0.7))
                            .scaleEffect(isHoveringAddCollection ? 1.08 : 1.0)
                            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: isHoveringAddCollection)
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringAddCollection = $0 }
                    .help(store.t(.newCollection))
                    .popover(isPresented: $showNewCollectionPopover) {
                        NewCollectionSheet()
                            .environmentObject(store)
                    }

                    pillDivider

                    // Smart Content Type filters
                    ForEach(ClipType.allCases) { type in
                        let c = store.count(for: .type(type))
                        if c > 0 || store.activeFilter == .type(type) {
                            filterPill(
                                title: type.localizedName(in: store.language),
                                icon: type.systemImage,
                                tint: type.accentColor,
                                count: c,
                                filter: .type(type)
                            )
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            // Right utility actions
            HStack(spacing: 5) {
                // Source App Filter Menu
                Menu {
                    Button {
                        store.selectedSourceApp = nil
                    } label: {
                        Label(store.t(.allApps), systemImage: store.selectedSourceApp == nil ? "checkmark" : "app.dashed")
                    }
                    if !store.availableSourceApps.isEmpty {
                        Divider()
                        ForEach(store.availableSourceApps, id: \.self) { appName in
                            Button {
                                store.selectedSourceApp = appName
                            } label: {
                                Label(appName, systemImage: store.selectedSourceApp == appName ? "checkmark" : "app")
                            }
                        }
                    }
                    Divider()
                    Button {
                        store.sortOrder = .recent
                    } label: {
                        Label(store.t(.sortRecent), systemImage: store.sortOrder == .recent ? "checkmark" : "clock")
                    }
                    Button {
                        store.sortOrder = .mostUsed
                    } label: {
                        Label(store.t(.sortMostUsed), systemImage: store.sortOrder == .mostUsed ? "checkmark" : "flame")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 12.5))
                        if let selectedApp = store.selectedSourceApp {
                            Text(selectedApp)
                                .font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(store.selectedSourceApp != nil || store.sortOrder == .mostUsed ? Color.accentColor : .primary)
                    .padding(.horizontal, store.selectedSourceApp != nil ? 8 : 0)
                    .frame(minWidth: 28, minHeight: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(store.selectedSourceApp != nil
                                  ? Color.accentColor.opacity(isHoveringSourceFilter ? 0.22 : 0.14)
                                  : Color.primary.opacity(isHoveringSourceFilter ? 0.13 : 0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                store.selectedSourceApp != nil
                                    ? Color.accentColor.opacity(0.32)
                                    : Color.primary.opacity(isHoveringSourceFilter ? 0.16 : 0),
                                lineWidth: 0.8
                            )
                    )
                    .scaleEffect(isHoveringSourceFilter ? 1.04 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.76), value: isHoveringSourceFilter)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .onHover { isHoveringSourceFilter = $0 }
                .help(store.t(.filterByApp))

                // Paste Queue Recording Mode Toggle
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.toggleQueueRecording()
                } label: {
                    HStack(spacing: 4) {
                        if store.isQueueRecording {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                        } else {
                            Image(systemName: "list.number")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        if store.isQueueRecording || !store.pasteQueueIDs.isEmpty {
                            Text(store.isQueueRecording
                                 ? (store.pasteQueueIDs.isEmpty ? store.t(.queueRecordingBadge) : "\(store.pasteQueueIDs.count)")
                                 : "\(store.pasteQueueIDs.count)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .contentTransition(.numericText())
                        }
                    }
                    .foregroundStyle(
                        store.isQueueRecording
                            ? .red
                            : (!store.pasteQueueIDs.isEmpty ? (Color(hex: "#10B981") ?? .green) : .primary)
                    )
                    .padding(.horizontal, (store.isQueueRecording || !store.pasteQueueIDs.isEmpty) ? 8 : 0)
                    .frame(minWidth: 28, minHeight: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(store.isQueueRecording
                                ? Color.red.opacity(isHoveringQueueToggle ? 0.22 : 0.14)
                                : (!store.pasteQueueIDs.isEmpty
                                    ? (Color(hex: "#10B981") ?? .green).opacity(isHoveringQueueToggle ? 0.24 : 0.16)
                                    : Color.primary.opacity(isHoveringQueueToggle ? 0.13 : 0.06)))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                store.isQueueRecording
                                    ? Color.red.opacity(0.35)
                                    : (!store.pasteQueueIDs.isEmpty
                                        ? (Color(hex: "#10B981") ?? .green).opacity(0.32)
                                        : Color.primary.opacity(isHoveringQueueToggle ? 0.16 : 0)),
                                lineWidth: 0.8
                            )
                    )
                    .scaleEffect(isHoveringQueueToggle ? 1.05 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.76), value: isHoveringQueueToggle)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringQueueToggle = $0 }
                .help(store.t(.queueRecordTooltip))

                // New Snippet Button (⌘N)
                Button {
                    showNewSnippetPopover = true
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 12.5))
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help("\(store.t(.newSnippet)) (⌘N)")
                .popover(isPresented: $showNewSnippetPopover) {
                    NewSnippetSheet()
                        .environmentObject(store)
                }

                // Screen Color Eyedropper (NSColorSampler)
                Button {
                    store.pickColorFromScreen()
                } label: {
                    Image(systemName: "eyedropper")
                        .font(.system(size: 12.5))
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help(store.t(.eyedropperTooltip))
                .accessibilityLabel(store.t(.eyedropperTooltip))

                // Interactive Screenshot Button
                Button {
                    store.captureInteractiveScreenshot()
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 12.5))
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help(store.t(.takeScreenshotTooltip))
                .accessibilityLabel(store.t(.takeScreenshotTooltip))

                // Quick Language Switcher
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
                        .font(.system(size: 12.5))
                        .modifier(TimelineIconHoverStyle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(store.t(.languageTooltip))

                Button {
                    onToggleNotch()
                } label: {
                    Image(systemName: "menubar.dock.rectangle.badge.record")
                        .font(.system(size: 13))
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help("\(store.t(.tabNotchShelf)) (\(store.settings.notchHotkey.compactKeys))")

                Button {
                    store.togglePause()
                } label: {
                    Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.isPaused ? .orange : .primary)
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help(store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip))

                Button {
                    onOpenSettings()
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 12.5))
                            .modifier(TimelineIconHoverStyle())
                        if updater.status.hasUpdateAvailable {
                            Circle()
                                .fill(Color(hex: "#10B981") ?? .green)
                                .frame(width: 6.5, height: 6.5)
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.8))
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help(store.t(.settings))
                .accessibilityLabel(store.t(.settings))

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(.plain)
                .help("\(store.t(.close)) (Esc)")
                .accessibilityLabel(store.t(.close))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func appendSearchToken(_ token: String) {
        let trimmed = store.searchQuery.trimmingCharacters(in: .whitespaces)
        let isPrefixPrompt = token.hasSuffix(":") || token == "#" || token == "-" || token == "\"\""
        if trimmed.isEmpty {
            store.searchQuery = token
        } else if !isPrefixPrompt,
                  trimmed.split(whereSeparator: \.isWhitespace).contains(where: { $0.lowercased() == token.lowercased() }) {
            isSearchFocused = true
            return
        } else {
            store.searchQuery = "\(trimmed) \(token)"
        }
        isSearchFocused = true
    }

    private var pillDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1, height: 16)
            .padding(.horizontal, 2)
    }

    private func filterPill(
        title: String,
        icon: String,
        tint: Color,
        count: Int,
        filter: TimelineFilter
    ) -> some View {
        TimelineFilterPillButton(
            title: title,
            icon: icon,
            tint: tint,
            count: count,
            isActive: store.activeFilter == filter,
            namespace: filterPillNamespace
        ) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                store.activeFilter = filter
            }
        }
    }

    // MARK: - Visual Card Carousel

    private var timelineCarousel: some View {
        let items = store.filteredClips

        return Group {
            if items.isEmpty {
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.10))
                            .frame(width: 58, height: 58)
                            .overlay(Circle().strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.9))
                        Image(systemName: store.searchQuery.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(Color.accentColor.opacity(0.82))
                    }
                    Text(store.searchQuery.isEmpty
                         ? store.t(.emptyTimelineTitle)
                         : store.tf(.emptySearchTitle, store.searchQuery))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                    Text(store.t(.emptyTimelineSubtitle))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary.opacity(0.82))
                        .multilineTextAlignment(.center)
                    if !store.searchQuery.isEmpty || store.activeFilter != .all || store.selectedSourceApp != nil {
                        Button(store.t(.resetFilters)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                store.resetAllFilters()
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                let selectedIndex = items.firstIndex(where: { $0.id == store.selectedClipID }) ?? 0
                let canStepLeft = items.count > 1 && selectedIndex > 0
                let canStepRight = items.count > 1 && selectedIndex < items.count - 1

                ZStack {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 14) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    let slot = index < 9 ? (index + 1) : nil
                                    ClipCardView(
                                        item: item,
                                        isSelected: store.selectedClipID == item.id,
                                        quickSlotNumber: slot,
                                        onSelect: {
                                            store.selectedClipID = item.id
                                        },
                                        onPaste: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.pasteClip(item)
                                        },
                                        onPreview: {
                                            store.selectedClipID = item.id
                                            store.previewClipID = item.id
                                        }
                                    )
                                    .id(item.id)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                        }
                        .onChange(of: store.selectedClipID) { _, newID in
                            if let newID {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                        .mask(
                            HStack(spacing: 0) {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 14)
                                Color.black
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 14)
                            }
                        )
                    }

                    if isHoveringCarousel {
                        HStack {
                            if canStepLeft {
                                timelineNavButton(systemName: "chevron.left") {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    store.moveSelection(by: -1)
                                }
                                .transition(.scale(scale: 0.85).combined(with: .opacity))
                            }
                            Spacer()
                            if canStepRight {
                                timelineNavButton(systemName: "chevron.right") {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    store.moveSelection(by: 1)
                                }
                                .transition(.scale(scale: 0.85).combined(with: .opacity))
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                }
                .overlay(alignment: .bottom) {
                    if items.count > 3 {
                        GeometryReader { geo in
                            let thumbFraction = max(0.10, min(0.36, 4.0 / CGFloat(items.count)))
                            let thumbW = max(28, geo.size.width * thumbFraction)
                            let progress = CGFloat(selectedIndex) / CGFloat(max(1, items.count - 1))
                            let offsetX = (geo.size.width - thumbW) * progress
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.07))
                                    .frame(height: 2)
                                Capsule()
                                    .fill(timelineAmbientColor.opacity(0.75))
                                    .frame(width: thumbW, height: 2)
                                    .offset(x: offsetX)
                                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: selectedIndex)
                            }
                        }
                        .frame(height: 2)
                        .padding(.horizontal, 140)
                        .padding(.bottom, 3)
                        .allowsHitTesting(false)
                    }
                }
                .animation(.easeOut(duration: 0.16), value: isHoveringCarousel)
                .onHover { isHoveringCarousel = $0 }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func timelineNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        TimelineCarouselNavButton(systemName: systemName, accent: timelineAmbientColor, action: action)
    }

    // MARK: - Bottom Keyboard Hint Bar

    private var bottomShortcutHintBar: some View {
        let _ = clockTick
        return HStack(spacing: 10) {
            if store.hasMultiSelection {
                // Multi-Select Batch Action Bar
                HStack(spacing: 7) {
                    Text(store.tf(.selectedCountFormat, store.multiSelectedClipIDs.count))
                        .font(.system(size: 10.5, weight: .bold))
                        .contentTransition(.numericText())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor, in: Capsule())

                    BatchActionCapsuleButton(
                        title: store.t(.mergeAndPaste),
                        systemImage: "doc.on.doc.fill",
                        tint: .accentColor
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.mergeAndPasteMultiSelected()
                    }

                    BatchActionCapsuleButton(
                        title: store.t(.addAllToQueue),
                        systemImage: "list.number",
                        tint: Color(hex: "#10B981") ?? .green
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.addMultiSelectedToQueue()
                    }

                    BatchActionCapsuleButton(
                        title: store.t(.pinAll),
                        systemImage: "pin.fill",
                        tint: .orange
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.pinAllMultiSelected()
                    }

                    if !store.collections.isEmpty {
                        Menu {
                            ForEach(store.collections) { col in
                                Button {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    store.addMultiSelected(toCollection: col.id)
                                } label: {
                                    Label(col.name, systemImage: col.icon)
                                }
                            }
                        } label: {
                            Label(store.t(.collections), systemImage: "folder.badge.plus")
                                .font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }

                    BatchActionCapsuleButton(
                        title: store.t(.deleteSelected),
                        systemImage: "trash",
                        tint: .red
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        store.deleteMultiSelected()
                    }

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.clearMultiSelection()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            } else if !store.pasteQueueIDs.isEmpty || store.isQueueRecording {
                HStack(spacing: 6) {
                    Button {
                        showPasteQueuePopover = true
                    } label: {
                        HStack(spacing: 5) {
                            if store.isQueueRecording {
                                Circle()
                                    .fill(Color.red)
                                    .frame(width: 6, height: 6)
                            } else {
                                Image(systemName: "list.number")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(Color(hex: "#10B981") ?? .green)
                            }
                            Text(store.tf(.pasteQueueLabel, store.pasteQueueIDs.count))
                                .font(.system(size: 10.5, weight: .semibold))
                            if store.isQueueRecording {
                                Text(store.t(.queueRecordingBadge))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showPasteQueuePopover) {
                        PasteQueuePopoverView()
                            .environmentObject(store)
                    }

                    if !store.pasteQueueIDs.isEmpty {
                        Button {
                            store.pasteNextFromQueue()
                        } label: {
                            Text("\(store.t(.pasteNextQueue)) ⌘V")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(hex: "#10B981") ?? .green, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        store.clearPasteQueue()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(store.t(.clearQueue))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((Color(hex: "#10B981") ?? .green).opacity(0.12), in: Capsule())

                Text(store.t(.queueOptionClickHint))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary.opacity(0.8))
            } else {
                keyHint("← → / ⇅", store.t(.hintNavigate))
                keyHint("↩", store.t(.hintPaste))
                keyHint("⇧↩", store.t(.hintPlainText))
                keyHint("Space", store.t(.hintPreview))
                keyHint("⌘P", store.t(.hintPin))
                keyHint("⌘⌫", store.t(.hintDelete))
            }

            if store.canUndoDelete {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.undoLastDelete()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("\(store.t(.undoDelete)) (⌘Z)")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.30), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.88).combined(with: .opacity))
            }

            Spacer()

            HStack(spacing: 8) {
                let items = store.filteredClips
                if !items.isEmpty, let selID = store.selectedClipID, let idx = items.firstIndex(where: { $0.id == selID }) {
                    Text("\(idx + 1)/\(items.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }

                Button {
                    showCheatSheetPopover.toggle()
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("\(store.t(.shortcutCheatSheet)) (⌘/)")
                .popover(isPresented: $showCheatSheetPopover) {
                    ShortcutCheatSheetPopover()
                        .environmentObject(store)
                }

                ZStack {
                    Circle()
                        .fill((store.isPaused ? Color.orange : Color.green).opacity(0.24))
                        .frame(width: 11, height: 11)
                    Circle()
                        .fill(store.isPaused ? Color.orange : Color.green)
                        .frame(width: 6.5, height: 6.5)
                }
                Text(store.isPaused
                     ? store.t(.paused)
                     : store.tf(.localFirstStatus, store.clips.count))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.035))
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: store.canUndoDelete)
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: store.hasMultiSelection)
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: store.pasteQueueIDs.isEmpty)
    }

    private func keyHint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.6)
                )
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }
}

private struct TimelineFilterPillButton: View {
    let title: String
    let icon: String
    let tint: Color
    let count: Int
    let isActive: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(isActive ? Color.white.opacity(0.24) : Color.primary.opacity(0.08))
                        )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background {
                if isActive {
                    Capsule()
                        .fill(tint)
                        .shadow(color: tint.opacity(0.28), radius: 5, y: 1.5)
                        .matchedGeometryEffect(id: "timelineActiveFilter", in: namespace)
                } else {
                    Capsule()
                        .fill(Color.primary.opacity(isHovering ? 0.11 : 0.06))
                }
            }
            .overlay(
                Capsule()
                    .strokeBorder(
                        isActive ? Color.white.opacity(0.22) : (isHovering ? tint.opacity(0.32) : Color.clear),
                        lineWidth: 0.75
                    )
            )
            .foregroundStyle(isActive ? .white : Color.primary.opacity(isHovering ? 0.96 : 0.84))
            .fixedSize(horizontal: true, vertical: false)
            .animation(.easeOut(duration: 0.13), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct TimelineCarouselNavButton: View {
    let systemName: String
    let accent: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(isHovering ? accent : .primary)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(isHovering ? accent.opacity(0.45) : Color.primary.opacity(0.14), lineWidth: isHovering ? 1.1 : 0.8)
                )
                .shadow(color: .black.opacity(isHovering ? 0.30 : 0.20), radius: isHovering ? 8 : 5, y: 2)
                .scaleEffect(isHovering ? 1.10 : 1.0)
                .animation(.spring(response: 0.2, dampingFraction: 0.72), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct BatchActionCapsuleButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .padding(.horizontal, 8.5)
                .padding(.vertical, 3)
                .background(tint.opacity(isHovering ? 0.24 : 0.15), in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(isHovering ? 0.45 : 0.22), lineWidth: 0.75))
                .foregroundStyle(tint)
                .scaleEffect(isHovering ? 1.03 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct TimelineIconHoverStyle: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.13 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isHovered ? 0.16 : 0.0), lineWidth: 0.8)
            )
            .scaleEffect(isHovered ? 1.06 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.74), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
