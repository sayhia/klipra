import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct QuickPasteTimelineView: View {
    @EnvironmentObject private var store: ClipboardStore
    @ObservedObject var visibilityState: QuickPasteVisibilityState
    @ObservedObject private var updater = UpdateService.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    let onToggleNotch: () -> Void
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    private var isDark: Bool { colorScheme == .dark }
    private var increasedContrast: Bool { colorSchemeContrast == .increased }

    @Namespace private var filterPillNamespace
    @FocusState private var isSearchFocused: Bool
    @State private var showNewCollectionPopover: Bool = false
    @State private var editingCollection: ClipCollection? = nil
    /// Collection awaiting delete confirmation. Deleting strips membership from every clip, and membership is what
    /// protects clips from the history limit and "Clear unpinned", so a misclick must not be a single step.
    @State private var collectionPendingDeletion: ClipCollection? = nil
    @State private var dropTargetedCollectionID: UUID? = nil
    @State private var showNewSnippetPopover: Bool = false
    @State private var showPasteQueuePopover: Bool = false
    @State private var showCheatSheetPopover: Bool = false
    @State private var isHoveringCarousel: Bool = false
    @State private var isHoveringAddCollection: Bool = false
    @State private var isHoveringSourceFilter: Bool = false
    @State private var isHoveringQueueToggle: Bool = false
    @State private var isHoveringCheatSheet: Bool = false
    @State private var clockTick: Date = Date()

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            KlipraTheme.panelBackdropTint(isDark: isDark, reduceTransparency: reduceTransparency)

            VStack(spacing: 0) {
                topToolbar
                Rectangle()
                    .fill(KlipraTheme.hairline(isDark: isDark, increasedContrast: increasedContrast))
                    .frame(height: increasedContrast ? 1.0 : 0.6)
                timelineCarousel
                Rectangle()
                    .fill(KlipraTheme.hairline(isDark: isDark, increasedContrast: increasedContrast))
                    .frame(height: increasedContrast ? 1.0 : 0.6)
                bottomShortcutHintBar
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.panel, style: .continuous))
        .overlay(KlipraGlassRimOverlay(cornerRadius: KlipraTheme.Radius.panel, lineWidth: 0.9))
        .overlay(
            RoundedRectangle(cornerRadius: KlipraTheme.Radius.panel, style: .continuous)
                .strokeBorder(Color.primary.opacity(increasedContrast ? 0.30 : (isDark ? 0.10 : 0.08)), lineWidth: increasedContrast ? 1.1 : 0.75)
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
        .onChange(of: store.sortOrder) { _, _ in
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
            clockTick = Date()
            store.ensureValidSelection()
        }
        .onChange(of: visibilityState.isVisible) { _, visible in
            if visible {
                clockTick = Date()
                store.ensureValidSelection()
            } else {
                isHoveringCarousel = false
                isHoveringAddCollection = false
                isHoveringSourceFilter = false
                isHoveringQueueToggle = false
                isHoveringCheatSheet = false
                dropTargetedCollectionID = nil
            }
        }
        .onDisappear {
            isHoveringCarousel = false
            isHoveringAddCollection = false
            isHoveringSourceFilter = false
            isHoveringQueueToggle = false
            isHoveringCheatSheet = false
            dropTargetedCollectionID = nil
        }
        .task(id: visibilityState.isVisible) {
            guard visibilityState.isVisible else { return }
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
                            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                store.clearRecentSearches()
                            }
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
                    .accessibilityLabel(store.t(.recentSearchesLabel))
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
                    Text(verbatim: "\(store.filteredClips.count)/\(store.clips.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.08), in: Capsule())

                    Button {
                        // Zero-Animation Filtering: clearing search re-renders the list instantaneously.
                        store.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                    .klipraHoverEffect(idleOpacity: 0.78, hoverOpacity: 1.0)
                    .help(store.t(.resetFilters))
                    .accessibilityLabel(store.t(.resetFilters))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6.5)
            .frame(width: 236)
            .background(
                Capsule(style: .continuous)
                    .fill(isSearchFocused ? KlipraTheme.hoverFill(isDark: isDark) : KlipraTheme.subtleFill(isDark: isDark))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSearchFocused ? Color.accentColor.opacity(0.65) : KlipraTheme.hairline(isDark: isDark),
                        lineWidth: isSearchFocused ? 1.0 : 0.75
                    )
            )
            .animation(KlipraMotion.micro(reduceMotion: reduceMotion), value: isSearchFocused)

            pillDivider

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
                            .scaleEffect(isDropTarget && !reduceMotion ? 1.07 : 1.0)
                            .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: isDropTarget)
                            .onDrop(
                                of: [ClipCardView.internalClipDragUTType],
                                isTargeted: Binding(
                                    get: { dropTargetedCollectionID == col.id },
                                    set: { targeted in
                                        if targeted && store.draggingClipID != nil {
                                            dropTargetedCollectionID = col.id
                                        } else if dropTargetedCollectionID == col.id {
                                            dropTargetedCollectionID = nil
                                        }
                                    }
                                )
                            ) { providers in
                                guard let provider = providers.first(where: {
                                    $0.hasItemConformingToTypeIdentifier(ClipCardView.internalClipDragTypeID)
                                }) else {
                                    return false
                                }
                                let fallbackID = store.draggingClipID
                                store.draggingClipID = nil
                                provider.loadDataRepresentation(forTypeIdentifier: ClipCardView.internalClipDragTypeID) { data, _ in
                                    let resolvedID = data
                                        .flatMap { String(data: $0, encoding: .utf8) }
                                        .flatMap(UUID.init(uuidString:)) ?? fallbackID
                                    guard let clipID = resolvedID else { return }
                                    Task { @MainActor in
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.addClip(clipID, toCollection: col.id)
                                    }
                                }
                                return true
                            }
                            .contextMenu {
                                Button(store.t(.editCollection)) {
                                    editingCollection = col
                                }
                                Button(store.t(.deleteCollection), role: .destructive) {
                                    collectionPendingDeletion = col
                                }
                            }
                            .confirmationDialog(
                                "\(store.t(.deleteCollection)) “\(col.name)”?",
                                isPresented: Binding(
                                    get: { collectionPendingDeletion?.id == col.id },
                                    set: { if !$0 { collectionPendingDeletion = nil } }
                                )
                            ) {
                                Button(store.t(.deleteCollection), role: .destructive) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                    withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                        store.deleteCollection(col)
                                    }
                                    collectionPendingDeletion = nil
                                }
                                Button(store.t(.cancel), role: .cancel) {
                                    collectionPendingDeletion = nil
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
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isHoveringAddCollection ? .primary : .secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(isHoveringAddCollection ? 0.10 : 0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringAddCollection)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.92))
                    .onHover { isHoveringAddCollection = $0 }
                    .help(store.t(.newCollection))
                    .accessibilityLabel(store.t(.newCollection))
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
                .padding(.trailing, 10)
            }
            .klipraHorizontalEdgeFade(trailing: 14)

            // Right utility actions
            HStack(spacing: 5) {
                // Source App Filter Menu
                Menu {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.selectedSourceApp = nil
                        }
                    } label: {
                        Label(store.t(.allApps), systemImage: store.selectedSourceApp == nil ? "checkmark" : "app.dashed")
                    }
                    if !store.availableSourceApps.isEmpty {
                        Divider()
                        ForEach(store.availableSourceApps, id: \.self) { appName in
                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                    store.selectedSourceApp = appName
                                }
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
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(store.selectedSourceApp != nil
                                  ? Color.accentColor.opacity(isHoveringSourceFilter ? 0.18 : 0.12)
                                  : Color.primary.opacity(isHoveringSourceFilter ? 0.10 : 0.05))
                    )
                    .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringSourceFilter)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .onHover { isHoveringSourceFilter = $0 }
                .help(store.t(.filterByApp))
                .accessibilityLabel(store.t(.filterByApp))

                // Paste Queue Recording Mode Toggle
                queueRecordingToolbarButton

                // Consolidated Tools Menu (New Snippet, Eyedropper, Screenshot, Language, Pause)
                Menu {
                    Button {
                        showNewSnippetPopover = true
                    } label: {
                        Label("\(store.t(.newSnippet)) (\(store.settings.shortcuts.newSnippet.compactKeys))", systemImage: "square.and.pencil")
                    }
                    Button {
                        store.pickColorFromScreen()
                    } label: {
                        Label(store.t(.eyedropperTooltip), systemImage: "eyedropper")
                    }
                    Button {
                        store.captureInteractiveScreenshot()
                    } label: {
                        Label(store.t(.takeScreenshotTooltip), systemImage: "camera.viewfinder")
                    }
                    Divider()
                    Button {
                        store.togglePause()
                    } label: {
                        Label(
                            store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip),
                            systemImage: store.isPaused ? "play.fill" : "pause.fill"
                        )
                    }
                    Menu {
                        ForEach(AppLanguage.allCases) { lang in
                            Button {
                                store.settings.language = lang
                            } label: {
                                Label(lang.nativeDisplayName, systemImage: store.settings.language == lang ? "checkmark" : "globe")
                            }
                        }
                    } label: {
                        Label(store.t(.languageTooltip), systemImage: "globe")
                    }
                } label: {
                    Image(systemName: store.isPaused ? "pause.circle.fill" : "plus.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(store.isPaused ? Color(nsColor: .systemOrange) : .primary)
                        .modifier(TimelineIconHoverStyle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("\(store.t(.newSnippet)) / \(store.t(.eyedropperTooltip)) / \(store.t(.takeScreenshotTooltip))")
                .accessibilityLabel(store.t(.newSnippet))
                .popover(isPresented: $showNewSnippetPopover) {
                    NewSnippetSheet()
                        .environmentObject(store)
                }

                Button {
                    onToggleNotch()
                } label: {
                    Image(systemName: "menubar.dock.rectangle")
                        .font(.system(size: 12.5))
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.92))
                .help("\(store.t(.tabNotchShelf)) (\(store.settings.shortcuts.toggleNotch.compactKeys))")
                .accessibilityLabel(store.t(.tabNotchShelf))

                Button {
                    onOpenSettings()
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12.5))
                            .modifier(TimelineIconHoverStyle())
                        if updater.status.hasUpdateAvailable {
                            Circle()
                                .fill(Color(nsColor: .systemGreen))
                                .frame(width: 6.5, height: 6.5)
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.8))
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.92))
                .help(store.t(.settings))
                .accessibilityLabel(store.t(.settings))

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .modifier(TimelineIconHoverStyle())
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.92))
                .help("\(store.t(.close)) (Esc)")
                .accessibilityLabel(store.t(.close))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var queueRecordingToolbarButton: some View {
        let isRecording = store.isQueueRecording
        let hasItems = !store.pasteQueueIDs.isEmpty
        let queueAccent = store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)
        let fgColor: Color = isRecording ? .red : (hasItems ? queueAccent : .primary)
        let fillColor: Color = {
            if isRecording {
                return Color.red.opacity(isHoveringQueueToggle ? 0.18 : 0.12)
            } else if hasItems {
                return queueAccent.opacity(isHoveringQueueToggle ? 0.20 : 0.13)
            } else {
                return Color.primary.opacity(isHoveringQueueToggle ? 0.10 : 0.05)
            }
        }()
        let badgeLabel: String? = {
            if isRecording {
                return hasItems ? "\(store.pasteQueueIDs.count)" : store.t(.queueRecordingBadge)
            } else if hasItems {
                return "\(store.pasteQueueIDs.count)"
            }
            return nil
        }()

        return Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            store.toggleQueueRecording()
        } label: {
            HStack(spacing: 4) {
                if isRecording {
                    KlipraStatusDot(color: .red, size: 6, isPulsing: true)
                } else {
                    Image(systemName: hasItems && store.isQueuePaused ? "pause.circle.fill" : "list.number")
                        .font(.system(size: 11.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                }
                if let badgeLabel {
                    Text(badgeLabel)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(fgColor)
            .padding(.horizontal, badgeLabel != nil ? 8 : 0)
            .frame(minWidth: 28, minHeight: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(fillColor)
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringQueueToggle)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.93))
        .onHover { isHoveringQueueToggle = $0 }
        .help("\(store.t(.queueRecordTooltip)) (\(store.settings.shortcuts.togglePasteQueue.compactKeys))")
        .accessibilityLabel(store.t(.queueRecordTooltip))
        .accessibilityValue(store.t(store.isQueueRecording ? .queueRecordingBadge : .queueStartRecording))
        .accessibilityAddTraits(store.isQueueRecording ? .isSelected : [])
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
            withAnimation(KlipraMotion.tabSlider(reduceMotion: reduceMotion)) {
                store.activeFilter = filter
            }
        }
    }

    // MARK: - Visual Card Carousel

    private var timelineCarousel: some View {
        let items = store.filteredClips

        return Group {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: store.searchQuery.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.secondary.opacity(0.65))
                        .contentTransition(.symbolEffect(.replace))
                    Text(store.searchQuery.isEmpty
                         ? store.t(.emptyTimelineTitle)
                         : store.tf(.emptySearchTitle, store.searchQuery))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.82))
                    Text(store.t(.emptyTimelineSubtitle))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if !store.searchQuery.isEmpty || store.activeFilter != .all || store.selectedSourceApp != nil {
                        Button(store.t(.resetFilters)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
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
                .transition(.opacity)
            } else {
                let selectedIndex = items.firstIndex(where: { $0.id == store.selectedClipID }) ?? 0
                let canStepLeft = items.count > 1 && selectedIndex > 0
                let canStepRight = items.count > 1 && selectedIndex < items.count - 1

                ZStack {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    let slot = index < 9 ? (index + 1) : nil
                                    ClipCardView(
                                        item: item,
                                        isSelected: store.selectedClipID == item.id,
                                        quickSlotNumber: slot,
                                        onSelect: {
                                            store.selectClipIfNeeded(item.id)
                                        },
                                        onPaste: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.pasteClip(item)
                                        },
                                        onPreview: {
                                            store.selectClipIfNeeded(item.id)
                                            store.previewClipID = item.id
                                        }
                                    )
                                    .id(item.id)
                                }
                            }
                            .padding(.horizontal, 32)
                            .padding(.vertical, 14)
                        }
                        .onAppear {
                            scrollToSelected(with: proxy, in: items, animated: false)
                        }
                        .onChange(of: visibilityState.isVisible) { _, visible in
                            guard visible else { return }
                            let expectedID = store.selectedClipID
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                            DispatchQueue.main.async {
                                guard visibilityState.isVisible, store.selectedClipID == expectedID else { return }
                                scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                            }
                        }
                        .onChange(of: store.selectedClipID) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: true)
                        }
                        .onChange(of: store.latestCaptureEvent) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: true)
                        }
                        .onChange(of: store.activeFilter) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                        }
                        .onChange(of: store.selectedSourceApp) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                        }
                        .onChange(of: store.searchQuery) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                        }
                        .onChange(of: store.sortOrder) { _, _ in
                            guard visibilityState.isVisible else { return }
                            scrollToSelected(with: proxy, in: store.filteredClips, animated: false)
                        }
                        .klipraHorizontalEdgeFade(leading: 10, trailing: 10)
                    }

                    if isHoveringCarousel {
                        HStack {
                            if canStepLeft {
                                timelineNavButton(systemName: "chevron.left") {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    store.moveSelection(by: -1)
                                }
                                .transition(KlipraMotion.scaleFade(scale: 0.85, reduceMotion: reduceMotion))
                            }
                            Spacer()
                            if canStepRight {
                                timelineNavButton(systemName: "chevron.right") {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    store.moveSelection(by: 1)
                                }
                                .transition(KlipraMotion.scaleFade(scale: 0.85, reduceMotion: reduceMotion))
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
                                    .fill(Color.primary.opacity(0.28))
                                    .frame(width: thumbW, height: 2)
                                    .offset(x: offsetX)
                                    .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: selectedIndex)
                            }
                        }
                        .frame(height: 2)
                        .padding(.horizontal, 140)
                        .padding(.bottom, 3)
                        .allowsHitTesting(false)
                    }
                }
                .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: isHoveringCarousel)
                .onHover { isHoveringCarousel = $0 }
                .onDisappear { isHoveringCarousel = false }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scrollToSelected(with proxy: ScrollViewProxy, in items: [ClipItem], animated: Bool) {
        let targetID = store.selectedClipID.flatMap { id in
            items.contains(where: { $0.id == id }) ? id : nil
        } ?? items.first?.id
        guard let targetID else { return }
        // Centering the first card clamps cleanly to scroll offset 0 (preserving leading padding),
        // while non-leading cards use minimal scroll so adjacent cards aren't yanked to center.
        let anchor: UnitPoint? = (items.first?.id == targetID) ? .center : nil
        if animated && !reduceMotion {
            withAnimation(KlipraMotion.selectionSnap) {
                proxy.scrollTo(targetID, anchor: anchor)
            }
        } else {
            proxy.scrollTo(targetID, anchor: anchor)
        }
    }

    private func timelineNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        let arrow = systemName == "chevron.left" ? "←" : "→"
        return TimelineCarouselNavButton(
            systemName: systemName,
            accessibilityLabel: "\(store.t(.hintNavigate)) \(arrow)",
            action: action
        )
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
                        .monospacedDigit()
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
                        tint: Color(nsColor: .systemGreen)
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.addMultiSelectedToQueue()
                        }
                    }

                    BatchActionCapsuleButton(
                        title: store.t(.pinAll),
                        systemImage: "pin.fill",
                        tint: .orange
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.pinAllMultiSelected()
                        }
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
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.deleteMultiSelected()
                        }
                    }

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                            store.clearMultiSelection()
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                    .klipraHoverEffect(idleOpacity: 0.78, hoverOpacity: 1.0)
                    .help(store.t(.close))
                    .accessibilityLabel(store.t(.close))
                }
            } else if !store.pasteQueueIDs.isEmpty || store.isQueueRecording {
                HStack(spacing: 6) {
                    Button {
                        showPasteQueuePopover = true
                    } label: {
                        HStack(spacing: 5) {
                            if store.isQueueRecording {
                                KlipraStatusDot(color: .red, size: 6, isPulsing: true)
                            } else {
                                Image(systemName: store.isQueuePaused ? "pause.circle.fill" : "list.number")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen))
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            Text(store.tf(.pasteQueueLabel, store.pasteQueueIDs.count))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            if store.isQueueRecording {
                                Text(store.t(.queueRecordingBadge))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(Color(nsColor: .systemRed))
                            } else if store.isQueuePaused {
                                Text(store.t(.queuePausedBadge))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(Color(nsColor: .systemOrange))
                            }
                        }
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
                    .klipraHoverEffect(idleOpacity: 0.88, hoverOpacity: 1.0)
                    .popover(isPresented: $showPasteQueuePopover) {
                        PasteQueuePopoverView()
                            .environmentObject(store)
                    }

                    if !store.pasteQueueIDs.isEmpty {
                        TimelineQueuePasteNextButton(
                            title: "\(store.t(.pasteNextQueue)) ⌘V",
                            tooltip: "\(store.t(.pasteNextQueue)) (⌘V / \(store.settings.shortcuts.pasteNextQueue.compactKeys))",
                            accessibilityLabel: store.t(.pasteNextQueue)
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.pasteNextFromQueue()
                        }
                    }

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.clearPasteQueue()
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                    .klipraHoverEffect(idleOpacity: 0.78, hoverOpacity: 1.0)
                    .help(store.t(.clearQueue))
                    .accessibilityLabel(store.t(.clearQueue))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                Text(store.t(.queueOptionClickHint))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary.opacity(0.8))
            } else {
                keyHint("← → / ⇅", store.t(.hintNavigate))
                keyHint("↩", store.t(.hintPaste))
                keyHint("⇧↩", store.t(.hintPlainText))
                let shortcuts = store.settings.shortcuts
                keyHint(shortcuts.quickPreview.compactKeys, store.t(.hintPreview))
                keyHint(shortcuts.pinClip.compactKeys, store.t(.hintPin))
                keyHint(shortcuts.deleteClip.compactKeys, store.t(.hintDelete))
            }

            if store.canUndoDelete {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                        _ = store.undoLastDelete()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("\(store.t(.undoDelete)) (\(store.settings.shortcuts.undoDelete.compactKeys))")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.primary.opacity(0.88))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.7))
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
                .klipraHoverEffect(brightness: 0.06)
                .transition(.opacity)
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
                        .foregroundStyle(isHoveringCheatSheet ? .primary : .secondary)
                        .frame(width: 20, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isHoveringCheatSheet ? Color.primary.opacity(0.09) : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringCheatSheet)
                .onHover { isHoveringCheatSheet = $0 }
                .help("\(store.t(.shortcutCheatSheet)) (⌘/)")
                .accessibilityLabel(store.t(.shortcutCheatSheet))
                .popover(isPresented: $showCheatSheetPopover) {
                    ShortcutCheatSheetPopover()
                        .environmentObject(store)
                }

                KlipraStatusDot(color: store.isPaused ? .orange : .green, size: 6)
                Text(store.isPaused
                     ? store.t(.paused)
                     : store.tf(.localFirstStatus, store.clips.count))
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.035))
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.canUndoDelete)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.hasMultiSelection)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.pasteQueueIDs.isEmpty)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                            Capsule().fill(isActive ? Color.primary.opacity(0.11) : Color.primary.opacity(0.07))
                        )
                }
            }
            .padding(.horizontal, 10.5)
            .padding(.vertical, 5.5)
            .background {
                if isActive {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.115))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 0.65)
                        )
                        .matchedGeometryEffect(id: "timelineActiveFilter", in: namespace)
                } else {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(isHovering ? 0.065 : 0.0))
                }
            }
            .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(isHovering ? 0.90 : 0.68))
            .fixedSize(horizontal: true, vertical: false)
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

private struct TimelineCarouselNavButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.primary.opacity(isHovering ? 1.0 : 0.78))
                .frame(width: 28, height: 28)
                .background(.regularMaterial, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary.opacity(isHovering ? 0.22 : 0.12), lineWidth: 0.8)
                )
                .contentShape(Circle())
                .scaleEffect(isHovering && !reduceMotion ? 1.06 : 1.0)
                .shadow(color: .black.opacity(isHovering ? 0.22 : 0.16), radius: isHovering ? 6 : 5, y: 2)
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.92))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct BatchActionCapsuleButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint.opacity(isHovering ? 0.18 : 0.11))
                )
                .foregroundStyle(tint)
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
    }
}

private struct TimelineIconHoverStyle: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .frame(width: 28, height: 28)
            .background(
                Circle()
                    .fill(Color.primary.opacity(isHovered ? 0.10 : 0.04))
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
            .onHover { isHovered = $0 }
            .onDisappear { isHovered = false }
    }
}

private struct TimelineQueuePasteNextButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let tooltip: String
    let accessibilityLabel: String
    let action: () -> Void
    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .brightness(isHovering ? 0.05 : 0)
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(accessibilityLabel)
    }
}
