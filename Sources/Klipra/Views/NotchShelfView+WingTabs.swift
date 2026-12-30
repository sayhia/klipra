import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Mode 3: Wing Tabs (Split-Wing Top Bar + Slim Horizontal Live Data Chips Strip)

    var wingTabsExpandedLayout: some View {
        let items = shelfItems
        let active = selectedItem
        let activeIndex = active.flatMap { sel in items.firstIndex(where: { $0.id == sel.id }) } ?? 0

        return VStack(spacing: 0) {
            // Tier 1: True Split-Wing Control Header (flanks physical camera notch cleanly on MacBooks)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    notchCompactBrandOrb
                    notchCompactTabCyclerPill
                    if !items.isEmpty {
                        Text("\(activeIndex + 1)/\(items.count)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.56))
                            .contentTransition(.numericText())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.07), in: Capsule())
                    }
                }

                Spacer(minLength: notchModel.hasHardwareNotch ? notchModel.hardwareNotchWidth + 24 : 12)

                wingTrailingControls(item: active, activeIndex: activeIndex, totalCount: items.count)
            }
            .padding(.horizontal, 18)
            .frame(height: notchModel.hasHardwareNotch ? notchModel.notchBaseHeight : 32)

            if notchModel.showSearchField {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isSearchFocused ? Color.accentColor : .white.opacity(0.55))
                    TextField(store.t(.notchSearchPlaceholder), text: $notchModel.searchQuery)
                        .textFieldStyle(.plain)
                        .focused($isSearchFocused)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                    if !notchModel.searchQuery.isEmpty {
                        Button {
                            withAnimation(KlipraMotion.micro) {
                                notchModel.searchQuery = ""
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.58))
                                .contentShape(Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.88))
                        .klipraHoverEffect(idleOpacity: 0.82, hoverOpacity: 1.0)
                        .accessibilityLabel(store.t(.resetFilters))
                        .transition(KlipraMotion.scaleFade(scale: 0.85, reduceMotion: reduceMotion))
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color.white.opacity(isSearchFocused ? 0.11 : 0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSearchFocused ? Color.accentColor.opacity(0.70) : Color.white.opacity(0.12), lineWidth: isSearchFocused ? 1.0 : 0.6)
                )
                .animation(KlipraMotion.hover, value: isSearchFocused)
                .animation(KlipraMotion.micro, value: notchModel.searchQuery.isEmpty)
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 6)
                .transition(.opacity)
            }

            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
            }

            // Tier 2: Ultra-Slim Horizontal Live Data Chips Strip (4–5 real clips visible at once, 100% below camera notch!)
            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: (!notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil) ? "magnifyingglass" : "clipboard")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.42))
                        .contentTransition(.symbolEffect(.replace))
                    Text(store.t(.noRecentClips))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                    if !notchModel.searchQuery.isEmpty || notchModel.quickTypeFilter != nil {
                        NotchInspectorActionPill(
                            icon: "arrow.counterclockwise",
                            title: store.t(.resetFilters),
                            isPrimary: false
                        ) {
                            withAnimation(motionAnim) {
                                notchModel.searchQuery = ""
                                notchModel.quickTypeFilter = nil
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 7) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                WingTabDataChip(
                                    item: item,
                                    index: index,
                                    isSelected: notchModel.selectedItemID == item.id,
                                    isPasted: notchModel.recentlyPastedID == item.id,
                                    isPinSparkling: notchModel.pinnedSparkleID == item.id,
                                    queuePos: store.queuePosition(for: item.id),
                                    searchQuery: notchModel.searchQuery,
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
                                        onPreviewRequest(item)
                                    },
                                    dragProvider: { notchItemDragProvider(for: item) }
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 3)
                    }
                    .frame(height: 50)
                    .klipraHorizontalEdgeFade(leading: 12, trailing: 16)
                    .onAppear {
                        if let currentID = notchModel.selectedItemID {
                            proxy.scrollTo(currentID, anchor: .center)
                        }
                    }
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
            }
        }
        .padding(.bottom, 5)
    }

    func wingTrailingControls(item: ClipItem?, activeIndex: Int, totalCount: Int) -> some View {
        HStack(spacing: 5) {
            if totalCount > 1 {
                HStack(spacing: 1) {
                    NotchWingStepButton(systemName: "chevron.left", isEnabled: activeIndex > 0, accessibilityLabel: "\(store.t(.hintNavigate)) ←") {
                        stepSelection(by: -1)
                    }

                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 10)

                    NotchWingStepButton(systemName: "chevron.right", isEnabled: activeIndex < totalCount - 1, accessibilityLabel: "\(store.t(.hintNavigate)) →") {
                        stepSelection(by: 1)
                    }
                }
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                .help(store.t(.notchWingScrollHint))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(store.t(.notchWingScrollHint))
            }

            HStack(spacing: 0) {
                notchUnifiedGlassSegmentButton(
                    systemName: "magnifyingglass",
                    tint: Color.accentColor,
                    isHighlighted: notchModel.showSearchField,
                    tooltip: "\(store.t(.notchSearchPlaceholder)) (/)"
                ) {
                    withAnimation(motionAnim) {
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
                    systemName: shelfMode.systemImage,
                    tint: Color.accentColor,
                    isHighlighted: true,
                    tooltip: "\(store.t(.notchCycleModeTooltip)) (\(store.settings.shortcuts.cycleNotchMode.compactKeys))"
                ) {
                    cycleShelfModeLive()
                }
                Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.6, height: 11)
                notchUnifiedGlassSegmentButton(
                    systemName: notchModel.isPinnedOpen ? "pin.fill" : "pin",
                    tint: Color(nsColor: .systemOrange),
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
    }

    // MARK: - Live In-Notch Quick Style & Card Ribbon Drawer

    var inlineStyleRibbonDrawer: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(NotchVisualStyle.allCases) { styleItem in
                        let active = store.settings.notchVisualStyle == styleItem
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.styleSwitch(reduceMotion: reduceMotion)) {
                                store.settings.notchVisualStyle = styleItem
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: styleItem.systemImage)
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(store.t(styleItem.l10nKey))
                                    .font(.system(size: 9.5, weight: active ? .bold : .medium))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(active ? .white : .white.opacity(0.68))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill(active ? ambientAccent.opacity(0.36) : Color.white.opacity(0.08))
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    active ? ambientAccent.opacity(0.85) : Color.white.opacity(0.10),
                                    lineWidth: active ? 1.0 : 0.6
                                )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
                        .klipraHoverEffect(brightness: 0.08)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .padding(.trailing, 10)
            }
            .klipraHorizontalEdgeFade(trailing: 14)

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 18)

            // Quick Card Style switcher
            HStack(spacing: 3) {
                ForEach(NotchCardStyle.allCases) { cardStyle in
                    let active = store.settings.notchCardStyle == cardStyle
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(motionAnim) {
                            store.settings.notchCardStyle = cardStyle
                        }
                    } label: {
                        Image(systemName: cardStyle.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(active ? .white : .white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(
                                Circle().fill(active ? ambientAccent.opacity(0.36) : Color.white.opacity(0.07))
                            )
                            .overlay(
                                Circle().strokeBorder(active ? ambientAccent.opacity(0.75) : Color.clear, lineWidth: 0.8)
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.92))
                    .klipraHoverEffect(brightness: 0.08)
                    .help(store.t(cardStyle.l10nKey))
                    .accessibilityLabel(store.t(cardStyle.l10nKey))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
    }
}
