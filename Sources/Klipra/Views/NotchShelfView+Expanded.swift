import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Expanded Notch Shelf Content (4 Radically Differentiated Modes)

    var expandedShelfContent: some View {
        let modeTransition: AnyTransition = reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.985, anchor: .top)),
                removal: .opacity
            )
        let showDropOverlay = notchModel.isDropTargeted || notchModel.dropSucceeded || notchModel.isDragWakeActive

        return Group {
            switch shelfMode {
            case .commandList:
                commandPodExpandedLayout
                    .transition(modeTransition)
            case .carousel:
                carouselExpandedLayout
                    .transition(modeTransition)
            case .wingTabs:
                wingTabsExpandedLayout
                    .transition(modeTransition)
            }
        }
        .overlay {
            if showDropOverlay {
                notchUniversalDropOverlay
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let banner = notchModel.styleSwitchBanner {
                HStack(spacing: 6) {
                    Image(systemName: shelfMode.systemImage)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(ambientAccent)
                    Text(banner)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.black.opacity(0.86), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.28), ambientAccent.opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                )
                .shadow(color: .black.opacity(0.50), radius: 10, y: 4)
                .shadow(color: ambientAccent.opacity(0.26), radius: 8, y: 2)
                .padding(
                    .top,
                    notchModel.hasHardwareNotch
                        ? notchModel.notchBaseHeight + 8
                        : 42
                )
                .transition(KlipraMotion.scaleFade(scale: 0.88, reduceMotion: reduceMotion))
            }
        }
        .animation(motionAnim, value: notchModel.isDropTargeted)
        .animation(motionAnim, value: notchModel.dropSucceeded)
    }

    var notchUniversalDropOverlay: some View {
        let isDone = notchModel.dropSucceeded
        let topPad: CGFloat = notchModel.hasHardwareNotch ? notchModel.notchBaseHeight + 4 : 10

        return ZStack {
            Color.black.opacity(0.84)

            if isDone {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                    Text(store.t(.notchDroppedSaved))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(nsColor: .systemGreen).opacity(0.55), lineWidth: 0.8))
                .padding(.top, notchModel.hasHardwareNotch ? notchModel.notchBaseHeight * 0.45 : 0)
            } else {
                HStack(spacing: 10) {
                    ForEach(NotchDropAction.allCases) { slot in
                        notchDropSlotCard(for: slot)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, topPad)
                .padding(.bottom, 12)
            }
        }
    }

    func notchDropSlotCard(for action: NotchDropAction) -> some View {
        let isActive = notchModel.activeDropSlot == action
        let strokeColor: Color = isActive ? Color.accentColor : Color.white.opacity(0.22)
        let bgColor: Color = isActive ? Color.accentColor.opacity(0.18) : Color.white.opacity(0.06)

        return VStack(spacing: 5) {
            Image(systemName: action.systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.82))
                .offset(y: isActive && !reduceMotion ? -2 : 0)
            Text(store.t(action.l10nKey))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.84))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: 54)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    strokeColor,
                    style: StrokeStyle(lineWidth: isActive ? 1.4 : 0.9, dash: isActive ? [] : [5, 3])
                )
        )
        .scaleEffect(isActive && !reduceMotion ? 1.025 : 1.0)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: isActive)
        .onDrop(
            of: [.fileURL, .image, .utf8PlainText, .url],
            isTargeted: Binding(
                get: { notchModel.activeDropSlot == action },
                set: { targeted in
                    if targeted {
                        notchModel.activeDropSlot = action
                    } else if notchModel.activeDropSlot == action {
                        notchModel.activeDropSlot = nil
                    }
                }
            )
        ) { providers in
            notchModel.activeDropSlot = nil
            notchModel.isDragWakeActive = false
            return handleDrop(providers: providers, action: action)
        }
    }

    func cycleShelfModeLive() {
        let next = store.settings.notchShelfMode.next
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(motionAnim) {
            store.settings.notchShelfMode = next
            notchModel.showInlineInspector = false
            notchModel.showStyleDrawer = false
        }
        notchModel.triggerStyleSwitchBanner(
            store.tf(.notchModeSwitchedFormat, store.t(next.l10nKey))
        )
    }

    // MARK: - Mode 1: Visual Deck (Horizontal Carousel)

    var carouselExpandedLayout: some View {
        let stripHeight = shelfSize.tileHeight + 16
        return VStack(spacing: 0) {
            // On notched MacBooks, put a whisper-clean Split-Wing status bar flanking the physical notch
            // so there is ZERO empty black forehead while the full rich toolbar sits cleanly below!
            if notchModel.hasHardwareNotch {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        notchCompactBrandOrb
                        Text(store.t(.appName))
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.90))
                        Text(verbatim: Self.compactBadgeCount(store.clips.count))
                            .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.white.opacity(0.50))
                            .contentTransition(.numericText())
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }

                    Spacer(minLength: notchModel.hardwareNotchWidth + 24)

                    HStack(spacing: 6) {
                        if !shelfItems.isEmpty,
                           let selID = notchModel.selectedItemID,
                           let idx = shelfItems.firstIndex(where: { $0.id == selID }) {
                            Text("\(idx + 1)/\(shelfItems.count)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.56))
                                .contentTransition(.numericText())
                                .padding(.horizontal, 6.5)
                                .frame(height: 21)
                                .background(Color.white.opacity(0.075), in: Capsule())
                        }
                        notchUnifiedGlassSegmentButton(
                            systemName: "chevron.up",
                            tooltip: "Esc"
                        ) {
                            onCollapseRequest()
                        }
                        .background(Color.white.opacity(0.075), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: notchModel.notchBaseHeight)
            }

            expandedHeaderBar
                .padding(.horizontal, 14)
                .padding(.top, notchModel.hasHardwareNotch ? 4 : 11)
                .padding(.bottom, 6)

            // Smooth slide-down search & quick-type filter bar (never crowds header!)
            if notchModel.showSearchField {
                slideDownSearchDrawer
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(KlipraMotion.drawerTransition(reduceMotion: reduceMotion, scaleOnRemove: true))
            }

            // Live In-Notch Quick Style, Accent & Card Style Ribbon Drawer
            if notchModel.showStyleDrawer {
                inlineStyleRibbonDrawer
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(KlipraMotion.drawerTransition(reduceMotion: reduceMotion, scaleOnRemove: true))
            }

            // Sleek inline FIFO Paste Queue control bar when queue has items
            if hasInlineQueueBar {
                inlineQueueStrip
                    .padding(.horizontal, 14)
                    .padding(.bottom, 5)
                    .transition(KlipraMotion.drawerTransition(reduceMotion: reduceMotion, scaleOnRemove: false))
            }

            // Main Shelf Strip: Drop/Click-to-Stash Zone + Visual Tiles Carousel
            HStack(alignment: .center, spacing: 10) {
                NotchDropZoneTile(
                    width: shelfSize.dropZoneWidth,
                    height: shelfSize.tileHeight,
                    isTargeted: notchModel.isDropTargeted,
                    dropSucceeded: notchModel.dropSucceeded,
                    onClickToPickFiles: openStashFilePicker
                )

                if shelfItems.isEmpty {
                    emptyShelfPlaceholder
                        .frame(height: shelfSize.tileHeight)
                } else {
                    shelfCarousel
                }
            }
            .frame(height: stripHeight)
            .padding(.horizontal, 14)

            // In-Notch Quick Inspect Strip (Space toggles right inside Notch without leaving!)
            if notchModel.showInlineInspector, let inspectClip = selectedItem {
                inlineQuickInspectorDrawer(for: inspectClip)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .transition(KlipraMotion.drawerTransition(reduceMotion: reduceMotion, scaleOnRemove: false))
            }

            Spacer(minLength: 2)

            // Subtle micro-footer with live metadata, context smart action & interactive shortcut pills
            expandedFooterBar
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
        }
    }

    // MARK: - Shared Refined Wing & Control Primitives (Command Pod & Mini Strip)

    var notchCompactBrandOrb: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.11))
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.6))
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
        }
    }

    var notchCompactTabCyclerPill: some View {
        NotchCompactTabCyclerButton(
            systemImage: notchModel.activeTab.systemImage,
            title: store.t(notchModel.activeTab.l10nKey),
            count: notchModel.count(for: notchModel.activeTab, in: store),
            accent: ambientAccent,
            tooltip: "\(store.t(.shortcutCycleTabs)) (Tab)"
        ) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            notchModel.tabTransitionDirection = 1
            withAnimation(motionAnim) {
                notchModel.activeTab = notchModel.activeTab.next
            }
        }
    }

    func notchUnifiedGlassSegmentButton(
        systemName: String,
        tint: Color = .white.opacity(0.80),
        isHighlighted: Bool = false,
        tooltip: String,
        action: @escaping () -> Void
    ) -> some View {
        NotchGlassSegmentButton(
            systemName: systemName,
            tint: tint,
            isHighlighted: isHighlighted,
            tooltip: tooltip,
            action: action
        )
    }
}
