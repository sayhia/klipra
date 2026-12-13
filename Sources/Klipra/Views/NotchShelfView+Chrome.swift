import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Split-Wing Hardware-Notch-Safe Header Bar

    var expandedHeaderBar: some View {
        HStack(spacing: 8) {
            // Left Wing: Brand emblem + Liquid Segmented Tabs
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.11))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }

                if !notchModel.hasHardwareNotch && shellWidth >= 740 {
                    Text(store.t(.notchShelfTitle))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                // Liquid sliding segmented tabs (matchedGeometryEffect + directional slide)
                HStack(spacing: 2) {
                    ForEach(NotchTab.allCases) { tab in
                        let active = notchModel.activeTab == tab
                        let count = notchModel.count(for: tab, in: store)
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            notchModel.tabTransitionDirection = tab.orderIndex >= notchModel.activeTab.orderIndex ? 1 : -1
                            withAnimation(motionAnim) {
                                notchModel.activeTab = tab
                            }
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: tab.systemImage)
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(store.t(tab.l10nKey))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .foregroundStyle(active ? .white.opacity(0.84) : .white.opacity(0.38))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 4)
                            .foregroundStyle(active ? .white : .white.opacity(0.56))
                            .background {
                                if active {
                                    Capsule()
                                        .fill(palette.activeTabFill)
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                                        )
                                        .matchedGeometryEffect(id: "activeNotchTab", in: tabNamespace)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
                        .klipraHoverEffect(idleOpacity: active ? 1.0 : 0.84, hoverOpacity: 1.0, brightness: active ? 0.04 : 0.0)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .padding(2.5)
                .background(palette.tabContainerFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6))

                if store.isPaused {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            store.togglePause()
                        }
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 7.5, weight: .bold))
                            Text(store.t(.notchPausedIndicator))
                                .font(.system(size: 9.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background((Color(hex: "#F59E0B") ?? .orange).opacity(0.18), in: Capsule())
                        .overlay(Capsule().strokeBorder((Color(hex: "#FBBF24") ?? .orange).opacity(0.45), lineWidth: 0.7))
                    }
                    .buttonStyle(NotchTactileButtonStyle())
                    .klipraHoverEffect(brightness: 0.08)
                    .help(store.t(.resumeCaptureTooltip))
                    .accessibilityLabel(store.t(.resumeCaptureTooltip))
                }
            }

            // Center Safe Zone (leaves clear space around MacBook camera notch without crowding right wing)
            Spacer(minLength: 10)

            // Right Wing: Grouped frosted glass utility capsule + mode/style capsule + Timeline
            HStack(spacing: 6) {
                if !notchModel.hasHardwareNotch,
                   !shelfItems.isEmpty,
                   shellWidth >= 720,
                   let selID = notchModel.selectedItemID,
                   let idx = shelfItems.firstIndex(where: { $0.id == selID }) {
                    Text("\(idx + 1)/\(shelfItems.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white.opacity(0.58))
                        .padding(.horizontal, 6.5)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.075), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                }

                // Group 1: Quick Capture & Search Tools
                HStack(spacing: 0) {
                    notchUnifiedGlassSegmentButton(
                        systemName: "magnifyingglass",
                        tint: ambientAccent,
                        isHighlighted: notchModel.showSearchField,
                        tooltip: "\(store.t(.notchSearchPlaceholder)) (\(store.settings.shortcuts.focusSearch.compactKeys) /)"
                    ) {
                        withAnimation(KlipraMotion.gentle(reduceMotion: reduceMotion)) {
                            notchModel.showSearchField.toggle()
                            if notchModel.showSearchField {
                                notchModel.searchFocusTick += 1
                            } else {
                                notchModel.searchQuery = ""
                                notchModel.quickTypeFilter = nil
                                isSearchFocused = false
                            }
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: store.isQueueRecording ? "record.circle.fill" : (!store.pasteQueueIDs.isEmpty && store.isQueuePaused ? "pause.circle.fill" : "list.number"),
                        tint: store.isQueueRecording ? .red : (store.isQueuePaused ? (Color(hex: "#FBBF24") ?? .orange) : (Color(hex: "#34D399") ?? .green)),
                        isHighlighted: store.isQueueRecording || !store.pasteQueueIDs.isEmpty,
                        tooltip: store.t(.queueRecordTooltip)
                    ) {
                        store.toggleQueueRecording()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "eyedropper",
                        tint: ambientAccent,
                        tooltip: store.t(.eyedropperTooltip)
                    ) {
                        store.pickColorFromScreen()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "camera.viewfinder",
                        tint: ambientAccent,
                        tooltip: store.t(.takeScreenshotTooltip)
                    ) {
                        store.captureInteractiveScreenshot()
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))

                // Group 2: Layout Mode, Material Style & Pin Lock
                HStack(spacing: 0) {
                    notchUnifiedGlassSegmentButton(
                        systemName: shelfMode.systemImage,
                        tint: ambientAccent,
                        isHighlighted: true,
                        tooltip: store.t(.notchCycleModeTooltip)
                    ) {
                        cycleShelfModeLive()
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: notchModel.showStyleDrawer ? "paintpalette.fill" : visualStyle.systemImage,
                        tint: ambientAccent,
                        isHighlighted: notchModel.showStyleDrawer || visualStyle != .obsidian,
                        tooltip: store.t(.notchStyleDrawerTooltip)
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            notchModel.showStyleDrawer.toggle()
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                        tint: Color(hex: "#FBBF24") ?? .orange,
                        isHighlighted: notchModel.isPinnedOpen,
                        tooltip: "\(store.t(.notchKeepOpenTooltip)) (L)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            notchModel.isPinnedOpen.toggle()
                        }
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))

                NotchTimelineActionButton(title: store.t(.notchTimelineButton), accent: ambientAccent) {
                    onOpenTimeline()
                }

                if !notchModel.hasHardwareNotch {
                    NotchToolbarIconButton(
                        systemName: "chevron.up",
                        isActive: false,
                        activeTint: .white,
                        tooltip: "Esc",
                        isCircular: true
                    ) {
                        onCollapseRequest()
                    }
                }
            }
        }
        .frame(minHeight: 28)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(motionAnim) {
                notchModel.isPinnedOpen.toggle()
            }
        }
    }

    // MARK: - Slide-Down Search & Quick Filter Drawer

    var slideDownSearchDrawer: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(ambientAccent)

                TextField(store.t(.notchSearchPlaceholder), text: $notchModel.searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)

                if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                    Text("\(shelfItems.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(ambientAccent)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(ambientAccent.opacity(0.18), in: Capsule())
                        .contentTransition(.numericText())
                }

                if !notchModel.searchQuery.isEmpty {
                    Button {
                        withAnimation(KlipraMotion.micro) {
                            notchModel.searchQuery = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.60))
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                    .klipraHoverEffect(idleOpacity: 0.82, hoverOpacity: 1.0)
                    .help(store.t(.notchResetFilters))
                    .accessibilityLabel(store.t(.notchResetFilters))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minWidth: 148, maxWidth: .infinity)
            .background(Color.white.opacity(0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.35), lineWidth: 0.8))

            // Quick type filter pills (always crisp single-line capsules, never wrap vertically!)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    quickFilterChip(title: store.t(.notchSearchAllTypes), icon: nil, type: nil)
                    quickFilterChip(title: store.t(.typeImage), icon: "photo.fill", type: .image)
                    quickFilterChip(title: store.t(.typeLink), icon: "link", type: .link)
                    quickFilterChip(title: store.t(.typeCode), icon: "chevron.left.forwardslash.chevron.right", type: .code)
                    quickFilterChip(title: store.t(.typeColor), icon: "paintpalette.fill", type: .color)
                    quickFilterChip(title: store.t(.typeFile), icon: "doc.fill", type: .file)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
    }

    func quickFilterChip(title: String, icon: String?, type: ClipType?) -> some View {
        let selected = notchModel.quickTypeFilter == type
        return NotchQuickFilterChip(title: title, icon: icon, isSelected: selected) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                notchModel.quickTypeFilter = selected ? nil : type
            }
        }
    }

    // MARK: - Shelf Carousel & Empty State

    var emptyShelfPlaceholder: some View {
        let isFiltered = !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil
        return VStack(spacing: 6) {
            Image(systemName: isFiltered ? "magnifyingglass" : notchModel.activeTab.systemImage)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.white.opacity(0.45))
                .contentTransition(.symbolEffect(.replace))
            Text(store.tf(.notchEmptyTitle, store.t(notchModel.activeTab.l10nKey)))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.76))
            Text(store.t(.notchEmptySubtitle))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.42))
            if isFiltered {
                NotchResetFiltersPillButton(title: store.t(.notchResetFilters)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) {
                        notchModel.searchQuery = ""
                        notchModel.quickTypeFilter = nil
                    }
                }
                .padding(.top, 2)
            } else if notchModel.activeTab == .visuals {
                HStack(spacing: 6) {
                    emptyQuickActionPill(icon: "camera.viewfinder", title: store.t(.notchEmptyTakeScreenshot)) {
                        store.captureInteractiveScreenshot()
                    }
                    emptyQuickActionPill(icon: "eyedropper", title: store.t(.notchEmptyPickColor)) {
                        store.pickColorFromScreen()
                    }
                }
                .padding(.top, 2)
            } else if notchModel.activeTab == .pinned, let latest = store.clips.first {
                emptyQuickActionPill(icon: "pin.fill", title: store.t(.notchEmptyPinLatest)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) {
                        store.togglePin(latest)
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8)
        )
    }

    func emptyQuickActionPill(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(ambientAccent.opacity(0.28), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.55), lineWidth: 0.7))
        }
        .buttonStyle(NotchTactileButtonStyle())
        .klipraHoverEffect(brightness: 0.08)
    }

    var shelfCarousel: some View {
        let items = shelfItems
        let selectedIndex = items.firstIndex(where: { $0.id == notchModel.selectedItemID }) ?? 0
        let canStepLeft = items.count > 4 && selectedIndex > 0
        let canStepRight = items.count > 4 && selectedIndex < items.count - 1
        let fadeLeft: CGFloat = selectedIndex > 0 ? 16 : 0
        let fadeRight: CGFloat = (items.count > 4 && selectedIndex < items.count - 1) ? 26 : 0
        let scrollProgress: CGFloat = items.count > 1 ? CGFloat(selectedIndex) / CGFloat(items.count - 1) : 0

        return VStack(spacing: 2) {
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let shouldStagger = !reduceMotion && store.settings.notchAnimationStyle != .minimal && index < 7
                                NotchClipTile(
                                    item: item,
                                    tileWidth: effectiveTileWidth,
                                    tileHeight: shelfSize.tileHeight,
                                    cardStyle: store.settings.notchCardStyle,
                                    cardBaseFill: palette.cardFill,
                                    accentOverride: store.settings.notchAccentTint.fixedColor,
                                    searchHighlightQuery: notchModel.searchQuery,
                                    isSelected: notchModel.selectedItemID == item.id,
                                    isRecentlyPasted: notchModel.recentlyPastedID == item.id,
                                    isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                    queuePosition: store.queuePosition(for: item.id),
                                    quickSlotNumber: index < 9 ? (index + 1) : nil,
                                    onSelect: {
                                        guard notchModel.selectedItemID != item.id else { return }
                                        withAnimation(motionAnim) {
                                            notchModel.selectedItemID = item.id
                                        }
                                    },
                                    onTap: {
                                        let flags = NSEvent.modifierFlags
                                        if flags.contains(.option) {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) {
                                                store.toggleInPasteQueue(item)
                                            }
                                            return
                                        }
                                        if flags.contains(.command) {
                                            notchModel.selectItemIfNeeded(item.id)
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.copyClipWithoutClosing(item)
                                            return
                                        }
                                        let asPlain = flags.contains(.shift)
                                        notchModel.selectItemIfNeeded(item.id)
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.pasteClip(item, asPlainText: asPlain)
                                    },
                                    onPastePlain: {
                                        notchModel.selectItemIfNeeded(item.id)
                                        notchModel.triggerPastedFeedback(for: item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.pasteClip(item, asPlainText: true)
                                    },
                                    onPreview: {
                                        notchModel.selectItemIfNeeded(item.id)
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            notchModel.showInlineInspector.toggle()
                                        }
                                    },
                                    onTogglePin: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            store.togglePin(item)
                                        }
                                        notchModel.triggerPinSparkle(for: item.id)
                                    },
                                    onToggleQueue: {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        withAnimation(motionAnim) {
                                            store.toggleInPasteQueue(item)
                                        }
                                    }
                                )
                                .opacity(shouldStagger ? (cardsRevealed ? 1.0 : 0.0) : 1.0)
                                .offset(y: shouldStagger ? (cardsRevealed ? 0 : 8) : 0)
                                .scaleEffect(shouldStagger ? (cardsRevealed ? 1.0 : 0.94) : 1.0)
                                .animation(
                                    shouldStagger
                                        ? motionAnim.delay(Double(index) * 0.018)
                                        : .none,
                                    value: cardsRevealed
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .offset(x: notchModel.carouselEdgeBounceX)
                    }
                    .mask(
                        HStack(spacing: 0) {
                            if fadeLeft > 0 {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: fadeLeft)
                            }
                            Color.black
                            if fadeRight > 0 {
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: fadeRight)
                            }
                        }
                    )
                    .id(notchModel.activeTab)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity.combined(with: .offset(x: CGFloat(notchModel.tabTransitionDirection) * 18)),
                                removal: .opacity.combined(with: .offset(x: CGFloat(-notchModel.tabTransitionDirection) * 14))
                            )
                    )
                    .onChange(of: notchModel.selectionScrollTick) { _, _ in
                        if let newID = notchModel.selectedItemID {
                            if reduceMotion {
                                proxy.scrollTo(newID, anchor: .center)
                            } else {
                                withAnimation(motionAnim) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }
                }

                // Floating left/right navigation chevrons on carousel hover
                if isHoveringCarousel {
                    HStack {
                        if canStepLeft {
                            carouselNavButton(systemName: "chevron.left") {
                                stepSelection(by: -1)
                            }
                            .transition(KlipraMotion.scaleFade(scale: 0.8, reduceMotion: reduceMotion))
                        }
                        Spacer()
                        if canStepRight {
                            carouselNavButton(systemName: "chevron.right") {
                                stepSelection(by: 1)
                            }
                            .transition(KlipraMotion.scaleFade(scale: 0.8, reduceMotion: reduceMotion))
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }

            // Sleek 2pt scroll-position micro-indicator rail when there are more cards than fit
            if items.count > 4 {
                GeometryReader { geo in
                    let trackW = max(60, min(140, geo.size.width * 0.26))
                    let thumbW = max(18, trackW / CGFloat(max(2, items.count - 2)))
                    let travel = max(0, trackW - thumbW)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: trackW, height: 2)
                        Capsule()
                            .fill(ambientAccent.opacity(0.80))
                            .frame(width: thumbW, height: 2)
                            .offset(x: travel * scrollProgress)
                            .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: scrollProgress)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(height: 3)
            }
        }
        .animation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion), value: isHoveringCarousel)
        .onHover { isHoveringCarousel = $0 }
        .onDisappear { isHoveringCarousel = false }
    }

    func syncPulseBreath(recording: Bool, reduced: Bool) {
        if recording && !reduced {
            withAnimation(KlipraMotion.recordingBreath) {
                pulseBreath = true
            }
        } else {
            withAnimation(KlipraMotion.micro(reduceMotion: reduced)) {
                pulseBreath = false
            }
        }
    }

    func stepSelection(by delta: Int) {
        let prev = notchModel.selectedItemID
        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
            notchModel.moveSelection(by: delta, in: store)
        }
        if notchModel.selectedItemID != prev {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    func carouselNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        let arrow = systemName == "chevron.left" ? "←" : "→"
        return NotchCarouselNavButton(systemName: systemName, accessibilityLabel: "\(store.t(.hintNavigate)) \(arrow)", action: action)
    }

    // MARK: - Subtle Footer Bar

    var expandedFooterBar: some View {
        VStack(spacing: 6) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.clear, palette.dividerTint, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 0.7)

            HStack(spacing: 8) {
                if let item = selectedItem {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(accentColor(for: item))
                            .frame(width: 6, height: 6)

                        Text(item.type.localizedName(in: store.settings.language))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.86))

                        if let appName = item.sourceAppName, !appName.isEmpty {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(appName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }

                        Text("·")
                            .foregroundStyle(.white.opacity(0.30))

                        Text(item.localizedRelativeTimestamp(in: store.settings.language))
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.50))

                        if let res = item.resolutionText {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(res)
                                .font(.system(size: 9.5, design: .monospaced))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.white.opacity(0.50))
                        } else if let chars = item.characterCount, chars > 0 {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(store.tf(.charsCountFormat, chars))
                                .font(.system(size: 9.5, design: .monospaced))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.white.opacity(0.50))
                        }
                    }
                    .id(item.id)
                    .transition(.opacity)
                } else {
                    Text(store.t(.notchDropHint))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }

                Spacer(minLength: 8)

                if notchModel.isPinnedOpen {
                    HStack(spacing: 3.5) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text(store.t(.notchKeepOpenActive))
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background((Color(hex: "#F59E0B") ?? .orange).opacity(0.18), in: Capsule())
                    .transition(KlipraMotion.scaleFade(scale: 0.86, reduceMotion: reduceMotion))
                } else if let item = selectedItem, shellWidth >= 740 {
                    contextSmartActionPill(for: item)
                        .transition(.opacity)
                }

                HStack(spacing: 7) {
                    shortcutHintBadge(key: "←→", label: store.t(.notchFooterSwitch)) {
                        stepSelection(by: 1)
                    }
                    shortcutHintBadge(key: "⏎", label: store.t(.notchFooterPaste)) {
                        if let item = selectedItem {
                            notchModel.triggerPastedFeedback(for: item.id)
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.pasteClip(item)
                        }
                    }
                    if shellWidth >= 700 {
                        shortcutHintBadge(key: store.settings.shortcuts.quickPreview.compactKeys, label: store.t(.quickPreview)) {
                            if let item = selectedItem {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                onCollapseRequest()
                                store.selectClipIfNeeded(item.id)
                                store.previewClipID = item.id
                            }
                        }
                    }
                    shortcutHintBadge(key: "Tab", label: store.t(.notchFooterTab)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        notchModel.tabTransitionDirection = 1
                        withAnimation(motionAnim) {
                            notchModel.activeTab = notchModel.activeTab.next
                        }
                    }
                }
            }
            .animation(KlipraMotion.contentSwitch, value: selectedItem?.id)
            .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: notchModel.isPinnedOpen)
        }
    }

    @ViewBuilder
    func contextSmartActionPill(for item: ClipItem) -> some View {
        switch item.type {
        case .link:
            if let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw) {
                footerSmartButton(icon: "safari.fill", title: store.t(.notchSmartOpenURL)) {
                    NSWorkspace.shared.open(url)
                }
            }
        case .image, .screenshot:
            if let ocr = item.ocrText, !ocr.isEmpty {
                footerSmartButton(icon: "doc.text.viewfinder", title: store.t(.notchSmartCopyOCR)) {
                    copyInspectorText(ocr)
                }
            }
        case .color:
            if let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                footerSmartButton(icon: "eyedropper", title: store.t(.notchSmartCopyRGB)) {
                    copyInspectorText(parsed.rgbString)
                }
            }
        case .file:
            if let path = item.filePaths?.first {
                footerSmartButton(icon: "folder.fill", title: store.t(.notchSmartRevealFinder)) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        case .code:
            // Cheap shape check here; the full parse + re-encode runs only when tapped. `body` re-renders on every
            // selection change, so pretty-printing a large JSON clip here would stall the shelf.
            if let raw = item.textContent, Self.looksLikeJSONContainer(raw) {
                footerSmartButton(icon: "curlybraces", title: store.t(.notchSmartPrettyJSON)) {
                    if let pretty = TextTransformer.transform(raw, kind: .prettyJSON) {
                        copyInspectorText(pretty)
                    } else {
                        store.showToast(store.t(.toastInvalidJSON))
                    }
                }
            }
        case .text:
            footerSmartButton(icon: "doc.plaintext", title: store.t(.notchSmartPlainPaste)) {
                notchModel.triggerPastedFeedback(for: item.id)
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(item, asPlainText: true)
            }
        case .svg:
            EmptyView()
        }
    }

    /// First and last non-whitespace characters are a matching `{…}` or `[…]` pair. Looks only at the ends.
    static func looksLikeJSONContainer(_ text: String) -> Bool {
        guard let first = text.first(where: { !$0.isWhitespace }),
              let last = text.last(where: { !$0.isWhitespace }) else { return false }
        return (first == "{" && last == "}") || (first == "[" && last == "]")
    }

    func footerSmartButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 8.2, weight: .bold))
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white.opacity(0.90))
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(ambientAccent.opacity(0.24), in: Capsule())
            .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.50), lineWidth: 0.7))
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.94))
        .klipraHoverEffect(brightness: 0.08)
    }

    func shortcutHintBadge(key: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(key)
                    .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.76))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.46))
                    .lineLimit(1)
            }
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
        .klipraHoverEffect(idleOpacity: 0.84, hoverOpacity: 1.0)
    }
}
