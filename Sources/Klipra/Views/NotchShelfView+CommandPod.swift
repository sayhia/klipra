import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Mode 2: Command Pod (Spotlight × Raycast Elevated Glass Command Palette)

    var commandPodExpandedLayout: some View {
        let items = shelfItems
        let selectedIndex = items.firstIndex(where: { $0.id == notchModel.selectedItemID }) ?? 0

        return VStack(spacing: 0) {
            // Top Split-Wing Header (flanks physical camera notch cleanly on notched MacBooks)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    notchCompactBrandOrb
                    if notchModel.hasHardwareNotch {
                        notchCompactTabCyclerPill
                    } else {
                        // Non-notched displays have full top width -> show liquid segmented tabs
                        HStack(spacing: 2) {
                            ForEach(NotchTab.allCases) { tab in
                                let active = notchModel.activeTab == tab
                                Button {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    notchModel.tabTransitionDirection = tab.orderIndex >= notchModel.activeTab.orderIndex ? 1 : -1
                                    withAnimation(motionAnim) {
                                        notchModel.activeTab = tab
                                    }
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: tab.systemImage)
                                            .font(.system(size: 8, weight: .semibold))
                                        Text(store.t(tab.l10nKey))
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(active ? .white : .white.opacity(0.52))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 3.5)
                                    .background {
                                        if active {
                                            Capsule()
                                                .fill(palette.activeTabFill)
                                                .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
                                                .matchedGeometryEffect(id: "cmdPodTab", in: tabNamespace)
                                        }
                                    }
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(NotchTactileButtonStyle())
                                .klipraHoverEffect(idleOpacity: active ? 1.0 : 0.86, hoverOpacity: 1.0, brightness: active ? 0.04 : 0.06)
                                .accessibilityAddTraits(active ? .isSelected : [])
                            }
                        }
                        .padding(2)
                        .background(palette.tabContainerFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                    }
                }

                Spacer(minLength: notchModel.hasHardwareNotch ? notchModel.hardwareNotchWidth + 18 : 10)

                // Unified frosted glass control pill (zero detached button clutter)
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
                        systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                        tint: Color(hex: "#FBBF24") ?? .orange,
                        isHighlighted: notchModel.isPinnedOpen,
                        tooltip: "\(store.t(.notchKeepOpenTooltip)) (L)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            notchModel.isPinnedOpen.toggle()
                        }
                    }
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                    notchUnifiedGlassSegmentButton(
                        systemName: "chevron.up",
                        tooltip: "Esc"
                    ) {
                        onCollapseRequest()
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.075), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
            }
            .padding(.horizontal, 18)
            .frame(height: notchModel.hasHardwareNotch ? notchModel.notchBaseHeight : 34)

            // Recessed Spotlight / Raycast Glass Search Capsule (100% below physical notch!)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSearchFocused ? ambientAccent : .white.opacity(0.55))

                TextField(store.t(.notchCommandSearchPlaceholder), text: $notchModel.searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)

                if !items.isEmpty {
                    Text("\(selectedIndex + 1)/\(items.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.48))
                        .contentTransition(.numericText())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.07), in: Capsule())
                }

                if !notchModel.searchQuery.isEmpty {
                    Button {
                        withAnimation(KlipraMotion.micro) {
                            notchModel.searchQuery = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
                    .klipraHoverEffect(idleOpacity: 0.82, hoverOpacity: 1.0)
                    .help(store.t(.notchResetFilters))
                    .accessibilityLabel(store.t(.notchResetFilters))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(isSearchFocused ? 0.105 : 0.075))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSearchFocused
                            ? LinearGradient(
                                colors: [ambientAccent.opacity(0.75), ambientAccent.opacity(0.30)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.15), Color.white.opacity(0.06)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                        lineWidth: isSearchFocused ? 1.0 : 0.75
                    )
            )
            .shadow(color: isSearchFocused ? ambientAccent.opacity(0.16) : .clear, radius: 8, y: 2)
            .padding(.horizontal, 16)
            .padding(.top, 4)

            // Whisper Quick-Type Filter Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4.5) {
                    quickFilterChip(title: store.t(.notchSearchAllTypes), icon: nil, type: nil)
                    quickFilterChip(title: store.t(.typeImage), icon: "photo.fill", type: .image)
                    quickFilterChip(title: store.t(.typeLink), icon: "link", type: .link)
                    quickFilterChip(title: store.t(.typeCode), icon: "chevron.left.forwardslash.chevron.right", type: .code)
                    quickFilterChip(title: store.t(.typeColor), icon: "paintpalette.fill", type: .color)
                    quickFilterChip(title: store.t(.typeFile), icon: "doc.fill", type: .file)
                }
                .padding(.horizontal, 16)
            }
            .klipraHorizontalEdgeFade(leading: 12, trailing: 14)
            .padding(.top, 7)
            .padding(.bottom, 5)

            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 16)
                    .padding(.bottom, 5)
            }

            // Two-Column Raycast-Style Split Inspector (Left 38% List | 1px Hairline | Right 62% Live Preview)
            if items.isEmpty {
                if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.white.opacity(0.40))
                        Text(store.t(.noRecentClips))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) {
                                notchModel.searchQuery = ""
                                notchModel.quickTypeFilter = nil
                            }
                        } label: {
                            Text(store.t(.resetFilters))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 4.5)
                                .background(Color.accentColor.opacity(0.32), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.60), lineWidth: 0.7))
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .klipraHoverEffect(brightness: 0.08)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(16)
                } else {
                    emptyShelfPlaceholder
                        .frame(maxHeight: .infinity)
                        .padding(16)
                }
            } else {
                HStack(spacing: 0) {
                    // Left Column (38%): High-Density Minimal List with Hover Micro-Actions
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: 2.5) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    SplitInspectorListRow(
                                        item: item,
                                        index: index,
                                        isSelected: notchModel.selectedItemID == item.id,
                                        isPasted: notchModel.recentlyPastedID == item.id,
                                        isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                        queuePos: store.queuePosition(for: item.id),
                                        searchQuery: notchModel.searchQuery,
                                        accent: accentColor(for: item),
                                        onSelect: { notchModel.selectItemIfNeeded(item.id) },
                                        onPaste: { plain in
                                            notchModel.selectItemIfNeeded(item.id)
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.pasteClip(item, asPlainText: plain)
                                        },
                                        onCopy: {
                                            notchModel.triggerPastedFeedback(for: item.id)
                                            store.copyClipWithoutClosing(item)
                                        },
                                        onTogglePin: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) { store.togglePin(item) }
                                            notchModel.triggerPinSparkle(for: item.id)
                                        },
                                        onToggleQueue: {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                                        },
                                        onPreview: {
                                            store.selectClipIfNeeded(item.id)
                                            store.previewClipID = item.id
                                        },
                                        dragProvider: { notchItemDragProvider(for: item) }
                                    )
                                    .id(item.id)
                                }
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 8)
                            .padding(.vertical, 6)
                        }
                        .mask(
                            VStack(spacing: 0) {
                                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 6)
                                Color.black
                                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 8)
                            }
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
                    .frame(width: 254)

                    // 1px Native Hairline Divider
                    Rectangle()
                        .fill(Color.white.opacity(0.09))
                        .frame(width: 0.75)
                        .padding(.vertical, 8)

                    // Right Column (62%): Live High-Fidelity Preview Inspector
                    if let active = selectedItem {
                        splitInspectorDetailPane(for: active)
                            .id(active.id)
                            .transition(.opacity)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .animation(KlipraMotion.contentSwitch, value: active.id)
                    } else {
                        Spacer()
                    }
                }
            }

            Rectangle()
                .fill(palette.dividerTint)
                .frame(height: 0.6)
                .padding(.horizontal, 16)

            // Refined Command Pod Footer
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    shortcutHintBadge(key: "↑↓", label: store.t(.notchFooterSwitch)) {
                        stepSelection(by: 1)
                    }
                    shortcutHintBadge(key: "⏎", label: store.t(.notchFooterPaste)) {
                        if let item = selectedItem {
                            notchModel.triggerPastedFeedback(for: item.id)
                            store.pasteClip(item)
                        }
                    }
                    shortcutHintBadge(key: "Space", label: store.t(.quickPreview)) {
                        if let item = selectedItem {
                            store.selectClipIfNeeded(item.id)
                            store.previewClipID = item.id
                        }
                    }
                    shortcutHintBadge(key: "⌘M", label: store.t(shelfMode.next.l10nKey)) {
                        cycleShelfModeLive()
                    }
                }
                Spacer(minLength: 6)
                NotchTimelineActionButton(title: store.t(.notchTimelineButton), accent: ambientAccent) {
                    onOpenTimeline()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    func commandPodRow(item: ClipItem, index: Int) -> some View {
        let isSelected = notchModel.selectedItemID == item.id
        let isPasted = notchModel.recentlyPastedID == item.id
        let isPinSparkling = notchModel.pinnedSparkleID == item.id
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
        let rowAccent = accentColor(for: item)
        let queuePos = store.queuePosition(for: item.id)
        let hasOCR = (item.type == .image || item.type == .screenshot) && !(item.ocrText ?? "").isEmpty

        return HStack(spacing: 10) {
            // Crisp monochrome active indicator bar
            ZStack {
                if isSelected {
                    Capsule()
                        .fill(Color.white.opacity(0.78))
                        .frame(width: 2.5, height: 20)
                        .matchedGeometryEffect(id: "commandActiveBar", in: tabNamespace)
                }
            }
            .frame(width: 2.5, height: 20)

            // Leading 32×32 Crisp Squircle Preview Tile
            notchSquircleIconTile(item: item, size: 32, cornerRadius: 8, isSecret: isSecret, isPasted: isPasted, accent: rowAccent)

            // Title (with live Spotlight search-match highlighting) + refined metadata hierarchy
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    if isPasted {
                        Text(store.t(.notchPastedBadge))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#34D399") ?? .green)
                            .lineLimit(1)
                    } else if isSecret {
                        Text("••••••••••••")
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    } else if !notchModel.searchQuery.isEmpty {
                        Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: notchModel.searchQuery))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    } else {
                        Text(item.displayTitle)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 0.98 : 0.86))
                            .lineLimit(1)
                    }

                    if hasOCR {
                        Text("OCR")
                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else if item.type == .color,
                              let hex = item.colorHex ?? ParsedColor.parse(item.textContent ?? "")?.hexString {
                        Text(hex.uppercased())
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.76))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                }

                HStack(spacing: 4.5) {
                    Circle()
                        .fill(rowAccent.opacity(0.92))
                        .frame(width: 4.5, height: 4.5)
                    Text(item.type.localizedName(in: store.settings.language))
                        .foregroundStyle(.white.opacity(isSelected ? 0.72 : 0.50))
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(app)
                            .lineLimit(1)
                    }
                    Text("·")
                        .foregroundStyle(.white.opacity(0.28))
                    Text(item.localizedRelativeTimestamp(in: store.settings.language))
                        .monospacedDigit()
                    if let res = item.resolutionText {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(res)
                            .monospacedDigit()
                    } else if let chars = item.characterCount, chars > 0 {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                        Text(store.tf(.charsCountFormat, chars))
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
            }

            Spacer(minLength: 6)

            // Trailing badges & selected quick actions
            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
            } else {
                HStack(spacing: 4) {
                    if let qPos = queuePos {
                        Text("#\(qPos)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background((store.isQueuePaused ? (Color(hex: "#F59E0B") ?? .orange) : (Color(hex: "#10B981") ?? .green)).opacity(0.85), in: Capsule())
                    }

                    if isSelected {
                        NotchCommandCircleButton(
                            systemName: queuePos != nil ? "checkmark.circle.fill" : "text.badge.plus",
                            activeTint: store.isQueuePaused ? (Color(hex: "#FBBF24") ?? .orange) : (Color(hex: "#34D399") ?? .green),
                            isActive: queuePos != nil,
                            idleOpacity: 0.70,
                            tooltip: store.t(queuePos != nil ? .removeFromQueue : .addToQueue)
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                        }

                        NotchCommandCircleButton(
                            systemName: item.isPinned ? "pin.fill" : "pin",
                            activeTint: Color(hex: "#FBBF24") ?? .orange,
                            isActive: item.isPinned,
                            idleOpacity: 0.68,
                            tooltip: store.t(item.isPinned ? .unpin : .pinToTop)
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(motionAnim) { store.togglePin(item) }
                            notchModel.triggerPinSparkle(for: item.id)
                        }

                        NotchCommandCircleButton(
                            systemName: "eye",
                            activeTint: .white,
                            isActive: false,
                            idleOpacity: 0.75,
                            tooltip: store.t(.quickPreview)
                        ) {
                            store.selectClipIfNeeded(item.id)
                            store.previewClipID = item.id
                        }

                        Text("⏎")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.95))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(rowAccent.opacity(0.42), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.6)
                            )
                    } else {
                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        }
                        if index < 9 {
                            Text("⌘\(index + 1)")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.36))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2.5)
                                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isSelected
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [rowAccent.opacity(0.24), rowAccent.opacity(0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isPinSparkling
                        ? LinearGradient(colors: [Color(hex: "#FBBF24") ?? .orange, Color(hex: "#F59E0B") ?? .orange], startPoint: .top, endPoint: .bottom)
                        : (isSelected
                            ? LinearGradient(
                                colors: [.white.opacity(0.22), rowAccent.opacity(0.48)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(colors: [.clear], startPoint: .top, endPoint: .bottom)),
                    lineWidth: isPinSparkling ? 1.2 : 0.85
                )
        )
        .shadow(color: isSelected ? rowAccent.opacity(0.14) : .clear, radius: 8, y: 2)
        .contentShape(Rectangle())
        .animation(KlipraMotion.micro, value: isSelected)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: isPinSparkling)
        .onHover { hovering in
            if hovering {
                notchModel.selectItemIfNeeded(item.id)
            }
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                return
            }
            if flags.contains(.command) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                notchModel.triggerPastedFeedback(for: item.id)
                store.copyClipWithoutClosing(item)
                return
            }
            notchModel.selectItemIfNeeded(item.id)
            notchModel.triggerPastedFeedback(for: item.id)
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            store.pasteClip(item, asPlainText: flags.contains(.shift))
        }
        .onDrag {
            notchItemDragProvider(for: item)
        }
        .contextMenu {
            notchItemContextMenu(for: item)
        }
    }

    @ViewBuilder
    func notchItemContextMenu(for item: ClipItem) -> some View {
        let inQueue = store.queuePosition(for: item.id) != nil
        Button(store.t(.paste)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.pasteClip(item)
        }
        Button(store.t(.pastePlainText)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.pasteClip(item, asPlainText: true)
        }
        Button(store.t(.copy)) {
            notchModel.triggerPastedFeedback(for: item.id)
            store.copyClipWithoutClosing(item)
        }
        Button(store.t(.quickPreview)) {
            store.selectClipIfNeeded(item.id)
            store.previewClipID = item.id
        }
        Divider()
        Button(store.t(item.isPinned ? .unpin : .pinToTop)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(motionAnim) { store.togglePin(item) }
            notchModel.triggerPinSparkle(for: item.id)
        }
        Button(store.t(inQueue ? .removeFromQueue : .addToQueue)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
        }
        Divider()
        Button(store.t(.delete), role: .destructive) {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(motionAnim) { store.deleteClip(item) }
        }
    }

    func notchItemDragProvider(for item: ClipItem) -> NSItemProvider {
        if (item.type == .image || item.type == .screenshot),
           let filename = item.imageFilename {
            let url = store.storage.imageURL(for: filename)
            if FileManager.default.fileExists(atPath: url.path) {
                return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: item.displayTitle as NSString)
            }
        }
        if item.type == .file, let path = item.filePaths?.first {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: path as NSString)
            }
        }
        if item.type == .link,
           let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: raw) {
            return NSItemProvider(object: url as NSURL)
        }
        return NSItemProvider(object: (item.textContent ?? item.displayTitle) as NSString)
    }

    @ViewBuilder
    func notchSquircleIconTile(
        item: ClipItem,
        size: CGFloat,
        cornerRadius: CGFloat,
        isSecret: Bool,
        isPasted: Bool,
        accent: Color
    ) -> some View {
        ZStack {
            if isPasted {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((Color(hex: "#10B981") ?? .green).opacity(0.24))
                    .frame(width: size, height: size)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
            } else if isSecret {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((Color(hex: "#F59E0B") ?? .orange).opacity(0.20))
                    .frame(width: size, height: size)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
            } else if (item.type == .image || item.type == .screenshot),
                      let thumb = store.storage.loadThumbnail(item: item, allowFullImageFallback: false) {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.28), lineWidth: 0.65)
                    )
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.45), lineWidth: 0.8)
                    )
                    .shadow(color: parsed.swiftUIColor.opacity(0.45), radius: 4, y: 1)
            } else if item.type == .file, let path = item.filePaths?.first {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .frame(width: size, height: size)
                Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.78, height: size * 0.78)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.28), accent.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(accent.opacity(0.32), lineWidth: 0.65)
                    )
                if item.type == .code {
                    let lang = String(SyntaxHighlighter.detectLanguage(item.textContent ?? "").prefix(4)).uppercased()
                    Text(lang)
                        .font(.system(size: max(7, size * 0.24), weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                } else {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
        }
    }

    // MARK: - Split Inspector Right-Column Live Preview Pane

    func splitInspectorDetailPane(for item: ClipItem) -> some View {
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
        let inQueue = store.queuePosition(for: item.id) != nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let appIcon = store.sourceAppIcon(for: item.sourceAppBundleID) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 14, height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                } else {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                }

                Text(item.type.localizedName(in: store.settings.language))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))

                if let app = item.sourceAppName, !app.isEmpty {
                    Text("· \(app)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(item.localizedRelativeTimestamp(in: store.settings.language))
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.44))
            }

            splitInspectorContentCanvas(for: item, isSecret: isSecret)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 6) {
                NotchInspectorActionPill(
                    icon: "arrow.down.doc",
                    title: store.t(.paste),
                    isPrimary: true
                ) {
                    notchModel.triggerPastedFeedback(for: item.id)
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(item)
                }

                if item.type == .text || item.type == .code || item.type == .link {
                    NotchInspectorActionPill(
                        icon: nil,
                        title: store.t(.pastePlainText),
                        isPrimary: false
                    ) {
                        notchModel.triggerPastedFeedback(for: item.id)
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.pasteClip(item, asPlainText: true)
                    }
                }

                Spacer(minLength: 4)

                NotchInspectorCopyIconButton(tooltip: "\(store.t(.copy)) (⌘C)") {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.copyClipWithoutClosing(item)
                    notchModel.triggerPastedFeedback(for: item.id)
                }

                NotchInspectorIconButton(
                    systemName: item.isPinned ? "pin.fill" : "pin",
                    tint: item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.68),
                    tooltip: "\(store.t(item.isPinned ? .unpin : .pinToTop)) (\(store.settings.shortcuts.pinClip.compactKeys))"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) { store.togglePin(item) }
                    notchModel.triggerPinSparkle(for: item.id)
                }

                NotchInspectorIconButton(
                    systemName: inQueue ? "checkmark.circle.fill" : "list.number",
                    tint: inQueue ? (store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)) : .white.opacity(0.68),
                    tooltip: "\(store.t(inQueue ? .removeFromQueue : .addToQueue)) (\(store.settings.shortcuts.enqueueClip.compactKeys))"
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(motionAnim) { store.toggleInPasteQueue(item) }
                }

                NotchInspectorIconButton(
                    systemName: "arrow.up.left.and.arrow.down.right",
                    iconSize: 9.5,
                    tint: .white.opacity(0.72),
                    tooltip: "\(store.t(.quickPreview)) (\(store.settings.shortcuts.quickPreview.compactKeys))"
                ) {
                    store.selectClipIfNeeded(item.id)
                    store.previewClipID = item.id
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    func splitInspectorContentCanvas(for item: ClipItem, isSecret: Bool) -> some View {
        if isSecret {
            VStack(spacing: 6) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Color(nsColor: .systemOrange))
                Text("••••••••••••••••")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        } else if item.type == .color, let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            VStack(spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(parsed.swiftUIColor)
                        .frame(height: 68)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                    let isLight = (0.299 * parsed.red + 0.587 * parsed.green + 0.114 * parsed.blue) > 0.58
                    Text(parsed.hexString)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(isLight ? Color.black.opacity(0.84) : Color.white.opacity(0.95))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 7)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 5) {
                    inspectorCopyChip(label: parsed.hexString) { copyInspectorText(parsed.hexString) }
                    inspectorCopyChip(label: parsed.rgbString) { copyInspectorText(parsed.rgbString) }
                    inspectorCopyChip(label: parsed.hslString) { copyInspectorText(parsed.hslString) }
                    inspectorCopyChip(label: parsed.oklchString) { copyInspectorText(parsed.oklchString) }
                }
                Spacer(minLength: 0)
            }
        } else if (item.type == .image || item.type == .screenshot),
                  let thumb = store.storage.loadThumbnail(item: item, allowFullImageFallback: false) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: (item.ocrText?.isEmpty == false) ? 104 : 154)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .frame(maxWidth: .infinity)
                        .padding(6)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))

                    if let res = item.resolutionText {
                        Text(res)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .padding(6)
                    }
                }

                if let ocr = item.ocrText, !ocr.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(ocr)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.78))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        Button {
                            copyInspectorText(ocr)
                        } label: {
                            Text(store.t(.notchCopyOCR))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .klipraHoverEffect(brightness: 0.08)
                    }
                    .padding(7)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                }
            }
        } else if item.type == .code {
            let code = item.textContent ?? item.displayTitle
            let lang = SyntaxHighlighter.detectLanguage(code)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(lang)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.62))
                    Spacer()
                    if let chars = item.characterCount, chars > 0 {
                        Text(store.tf(.charsCountFormat, chars))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.42))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05))

                ScrollView(.vertical, showsIndicators: false) {
                    Text(SyntaxHighlighter.highlight(String(code.prefix(1600))))
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .textSelection(.enabled)
                }
            }
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6))
        } else if item.type == .file, let path = item.filePaths?.first {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text((path as NSString).lastPathComponent)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.94))
                            .lineLimit(2)
                        if let count = item.filePaths?.count, count > 1 {
                            Text(store.tf(.moreFilesFormat, count - 1))
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                Text(path)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(3)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        } else {
            let fullText = item.textContent ?? item.displayTitle
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    if item.type == .link,
                       let url = URL(string: fullText.trimmingCharacters(in: .whitespacesAndNewlines)),
                       let host = url.host {
                        HStack(spacing: 5) {
                            Image(systemName: "globe")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.accentColor)
                            Text(host)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.86))
                            Spacer()
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.72))
                                    .frame(width: 20, height: 20)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.90))
                            .klipraHoverEffect(idleOpacity: 0.84, hoverOpacity: 1.0, circleTint: Color.white.opacity(0.12))
                            .help(store.t(.openInBrowser))
                            .accessibilityLabel(store.t(.openInBrowser))
                        }
                        .padding(.bottom, 2)
                    }
                    Text(String(fullText.prefix(2400)))
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .padding(10)
            }
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        }
    }
}
