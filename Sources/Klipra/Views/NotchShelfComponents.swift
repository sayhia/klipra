import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Single/Double Tap Disambiguation Modifier (Zero Delay When Double-Click Disabled)

struct NotchCollapsedTapModifier: ViewModifier {
    let doubleClickEnabled: Bool
    let onSingleTap: () -> Void
    let onDoubleTap: () -> Void

    func body(content: Content) -> some View {
        if doubleClickEnabled {
            content
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { onDoubleTap() }
                .onTapGesture { onSingleTap() }
        } else {
            content
                .contentShape(Rectangle())
                .onTapGesture { onSingleTap() }
        }
    }
}

// MARK: - Animated Drop Zone Tile (with Marching-Ants Dash)

struct NotchDropZoneTile: View {
    @EnvironmentObject private var store: ClipboardStore
    let width: CGFloat
    let height: CGFloat
    let isTargeted: Bool
    let dropSucceeded: Bool
    let onClickToPickFiles: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var dashPhase: CGFloat = 0

    private var greenAccent: Color { Color(nsColor: .systemGreen) }

    private var circleFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.22) }
        if isTargeted { return Color.white.opacity(0.22) }
        return Color.white.opacity(0.08)
    }

    private var iconForegroundColor: Color {
        if dropSucceeded { return greenAccent }
        if isTargeted { return .white }
        return .white.opacity(0.78)
    }

    private var cardFillColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.14) }
        if isTargeted { return Color.white.opacity(0.13) }
        return Color.white.opacity(isHovered ? 0.085 : 0.045)
    }

    private var borderStrokeColor: Color {
        if dropSucceeded { return greenAccent.opacity(0.75) }
        if isTargeted { return Color.white.opacity(0.60) }
        return Color.white.opacity(isHovered ? 0.30 : 0.18)
    }

    private var statusIconName: String {
        if dropSucceeded { return "checkmark.circle.fill" }
        if isTargeted { return "arrow.down.circle.fill" }
        return "tray.and.arrow.down"
    }

    private var statusTitleKey: L10nKey {
        if dropSucceeded { return .notchDroppedSaved }
        if isTargeted { return .notchReleaseToSave }
        return .notchDropAssets
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(circleFillColor)
                    .frame(width: 36, height: 36)

                Image(systemName: statusIconName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(iconForegroundColor)
            }

            VStack(spacing: 2) {
                Text(store.t(statusTitleKey))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(dropSucceeded ? greenAccent : .white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if !isTargeted && !dropSucceeded {
                    Text(store.t(.notchClickToStashHint))
                        .font(.system(size: 8.5))
                        .foregroundStyle(.white.opacity(isHovered ? 0.64 : 0.40))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cardFillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    style: StrokeStyle(
                        lineWidth: isTargeted || dropSucceeded ? 1.4 : 1.0,
                        dash: dropSucceeded ? [] : [4, 3.5],
                        dashPhase: isTargeted ? dashPhase : 0
                    )
                )
                .foregroundStyle(borderStrokeColor)
        )
        .animation(KlipraMotion.micro, value: isTargeted)
        .animation(KlipraMotion.micro, value: dropSucceeded)
        .animation(KlipraMotion.micro, value: isHovered)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onClickToPickFiles()
        }
        .accessibilityAddTraits(.isButton)
        .onAppear {
            syncMarchingAnts(targeted: isTargeted, reduced: reduceMotion)
        }
        .onDisappear {
            dashPhase = 0
            isHovered = false
        }
        .onChange(of: isTargeted) { _, targeted in
            syncMarchingAnts(targeted: targeted, reduced: reduceMotion)
        }
        .onChange(of: reduceMotion) { _, reduced in
            syncMarchingAnts(targeted: isTargeted, reduced: reduced)
        }
        .onHover { hovering in
            if isHovered != hovering {
                isHovered = hovering
            }
        }
    }

    private func syncMarchingAnts(targeted: Bool, reduced: Bool) {
        if targeted && !reduced {
            dashPhase = 0
            withAnimation(KlipraMotion.marchingAnts) {
                // Exact 2x cycle of dash pattern [4, 3.5] (7.5pt) for a seamless loop
                dashPhase = -15
            }
        } else {
            withAnimation(.none) {
                dashPhase = 0
            }
        }
    }
}

// MARK: - Interactive Toolbar Buttons

struct NotchToolbarIconButton: View {
    let systemName: String
    let isActive: Bool
    let activeTint: Color
    let tooltip: String
    var isCircular: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isActive ? activeTint : .white.opacity(isHovered ? 0.98 : 0.80))
                .frame(width: 24, height: 24)
                .background {
                    if isCircular {
                        Circle()
                            .fill(isActive ? activeTint.opacity(0.22) : Color.white.opacity(isHovered ? 0.22 : 0.11))
                    } else {
                        Capsule()
                            .fill(isActive ? activeTint.opacity(0.22) : Color.white.opacity(isHovered ? 0.22 : 0.11))
                    }
                }
                .overlay {
                    if isCircular {
                        Circle()
                            .strokeBorder(isActive ? activeTint.opacity(0.42) : Color.white.opacity(isHovered ? 0.20 : 0.08), lineWidth: 0.7)
                    } else {
                        Capsule()
                            .strokeBorder(isActive ? activeTint.opacity(0.42) : Color.white.opacity(isHovered ? 0.20 : 0.08), lineWidth: 0.7)
                    }
                }
                .animation(KlipraMotion.hover, value: isHovered)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.95))
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

struct NotchTimelineActionButton: View {
    let title: String
    let accent: Color
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 9.5, weight: .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white.opacity(isHovered ? 1.0 : 0.90))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule()
                    .fill(Color.white.opacity(isHovered ? 0.20 : 0.12))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.12), lineWidth: 0.75)
            )
            .fixedSize(horizontal: true, vertical: false)
            .animation(KlipraMotion.hover, value: isHovered)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

struct NotchTileMiniActionButton: View {
    let icon: String
    let tint: Color
    let tooltip: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint.opacity(isHovered ? 1.0 : 0.84))
                .frame(width: 19, height: 19)
                .background(
                    Circle()
                        .fill(isHovered ? Color.white.opacity(0.18) : Color.clear)
                )
                .animation(KlipraMotion.hover, value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.88))
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

// MARK: - Redesigned Interactive Notch Clip Tile

/// Isolated file-tile preview so only `.file` tiles re-render when `NotchFileThumbnailCache` finishes generating a thumbnail.
private struct NotchFileTilePreview: View {
    @ObservedObject private var fileThumbnails = NotchFileThumbnailCache.shared
    let path: String
    let totalCount: Int
    let tileWidth: CGFloat
    let previewHeight: CGFloat
    let tileAccent: Color

    var body: some View {
        let ext = URL(fileURLWithPath: path).pathExtension.uppercased()
        let extraCount = max(0, totalCount - 1)
        if let fileThumb = fileThumbnails.thumbnail(for: path) {
            ZStack(alignment: .bottomLeading) {
                Image(nsImage: fileThumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: tileWidth, height: previewHeight)
                    .clipped()
                LinearGradient(
                    colors: [.clear, .black.opacity(0.45)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                HStack(spacing: 4) {
                    if !ext.isEmpty {
                        Text(ext)
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.black.opacity(0.62), in: Capsule())
                    }
                    if extraCount > 0 {
                        Text("+\(extraCount)")
                            .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(tileAccent.opacity(0.85), in: Capsule())
                    }
                }
                .padding(5)
            }
        } else {
            VStack(spacing: 4) {
                ZStack {
                    if extraCount > 0 {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 30, height: 34)
                            .rotationEffect(.degrees(-8))
                            .offset(x: -5, y: 1)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.14))
                            .frame(width: 30, height: 34)
                            .rotationEffect(.degrees(7))
                            .offset(x: 5, y: 1)
                    }
                    Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 38, height: 38)
                }
                HStack(spacing: 4) {
                    if !ext.isEmpty {
                        Text(ext)
                            .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    if extraCount > 0 {
                        Text("×\(totalCount)")
                            .font(.system(size: 8.2, weight: .heavy, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(tileAccent.opacity(0.78), in: Capsule())
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.03))
        }
    }
}

/// Line counts for code tiles, computed once per clip content instead of on every tile render (code clips can
/// hold up to 500K characters). Keyed by clip ID + content hash, which changes on every edit.
@MainActor
enum NotchTileLineCountCache {
    private static var counts: [String: Int] = [:]
    private static let maxEntries = 256

    static func lineCount(for item: ClipItem) -> Int {
        let key = "\(item.id.uuidString)|\(item.contentHash)"
        if let cached = counts[key] { return cached }
        // Count newlines without allocating every line as a substring.
        let count = (item.textContent ?? "").utf8.reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
        if counts.count >= maxEntries { counts.removeAll(keepingCapacity: true) }
        counts[key] = count
        return count
    }
}

struct NotchClipTile: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: ClipItem
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let cardStyle: NotchCardStyle
    let cardBaseFill: Color
    let accentOverride: Color?
    let searchHighlightQuery: String
    let isSelected: Bool
    let isRecentlyPasted: Bool
    let isPinSparkling: Bool
    let queuePosition: Int?
    let quickSlotNumber: Int?
    let onSelect: () -> Void
    let onTap: () -> Void
    let onPastePlain: () -> Void
    let onPreview: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void

    @State private var isHovered = false

    private var previewHeight: CGFloat {
        max(66, tileHeight - (cardStyle == .compactList ? 28 : 32))
    }

    private var footerHeight: CGFloat {
        cardStyle == .compactList ? 28 : 32
    }

    private var supportsPlainTextPaste: Bool {
        if item.type == .text || item.type == .code || item.type == .link { return true }
        if (item.type == .image || item.type == .screenshot), let ocr = item.ocrText, !ocr.isEmpty { return true }
        return false
    }

    private var tileAccent: Color {
        if item.type == .color,
           let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
            return parsed.swiftUIColor
        }
        return accentOverride ?? item.type.accentColor
    }

    private var isSensitiveSecret: Bool {
        guard store.settings.maskSensitiveTokens,
              item.type == .text || item.type == .code,
              let raw = item.textContent else {
            return false
        }
        return SensitiveContentDetector.isLikelySecret(raw)
    }

    private var safeDisplayTitle: String {
        isSensitiveSecret ? store.t(.secretBadge) : item.displayTitle
    }

    private var borderStrokeColor: Color {
        if isRecentlyPasted { return Color(nsColor: .systemGreen) }
        if isPinSparkling { return Color(nsColor: .systemOrange) }
        if isSelected { return Color.white.opacity(0.55) }
        if cardStyle == .glassMinimal {
            return Color.white.opacity(isHovered ? 0.24 : 0.08)
        }
        return Color.white.opacity(isHovered ? 0.28 : 0.11)
    }

    private var tileShadowColor: Color {
        if isSelected { return Color.black.opacity(0.32) }
        if isHovered { return Color.black.opacity(0.22) }
        return .clear
    }

    private var tileScale: CGFloat {
        if isRecentlyPasted { return 0.97 }
        return 1.0
    }

    private var tileBackgroundFill: Color {
        if cardStyle == .glassMinimal {
            return Color.white.opacity(isSelected ? 0.10 : (isHovered ? 0.08 : 0.04))
        }
        return cardBaseFill
    }

    private var footerGradient: LinearGradient {
        if isSelected {
            return LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.12)], startPoint: .leading, endPoint: .trailing)
        }
        if cardStyle == .glassMinimal {
            return LinearGradient(colors: [Color.white.opacity(0.04), Color.white.opacity(0.02)], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                tileCardBody
                if isRecentlyPasted {
                    pastedOverlay
                }
            }
            .frame(width: tileWidth, height: tileHeight)
            .background(tileBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.tile, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KlipraTheme.Radius.tile, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(isSelected || isHovered ? 0.24 : 0.09), Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: KlipraTheme.Radius.tile, style: .continuous)
                    .strokeBorder(borderStrokeColor, lineWidth: (isSelected || isRecentlyPasted || isPinSparkling) ? 1.35 : 0.75)
            )
            .shadow(
                color: tileShadowColor,
                radius: isSelected ? 6 : (isHovered ? 4 : 0),
                y: isSelected ? 2 : 1.5
            )
        }
        .offset(y: (isHovered && !isRecentlyPasted && !reduceMotion) ? -2 : 0)
        .scaleEffect(reduceMotion ? 1.0 : tileScale)
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
        .animation(KlipraMotion.selectionSnap(reduceMotion: reduceMotion), value: isSelected)
        .animation(KlipraMotion.detent(reduceMotion: reduceMotion), value: isRecentlyPasted)
        .animation(KlipraMotion.structural(reduceMotion: reduceMotion), value: isPinSparkling)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.type.localizedName(in: store.settings.language)): \(safeDisplayTitle)")
        .accessibilityHint(store.t(.notchModifierClickHint))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .contentShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.tile, style: .continuous))
        .help("\(safeDisplayTitle)\n\(store.t(.notchModifierClickHint))")
        .onHover { hovering in
            if hovering {
                guard KlipraInputArbitrator.shared.shouldAcceptPointerHover() else { return }
                if !isHovered { isHovered = true }
                onSelect()
            } else if isHovered {
                isHovered = false
            }
        }
        .onDisappear { isHovered = false }
        .onTapGesture { onTap() }
        .onDrag {
            store.draggingClipID = item.id
            return dragProvider()
        }
        .contextMenu {
            Button(store.t(.paste)) { onTap() }
            Button(store.t(.pastePlainText)) { store.pasteClip(item, asPlainText: true) }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePosition != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                    store.deleteClip(item)
                }
            }
        }
    }

    /// Leading slice of the clip text, enough for everything a tile shows. Clips can hold up to 500K characters,
    /// and tiles re-render on every selection or store change, so full-text passes here add up quickly.
    private var tilePreviewText: String {
        String((item.textContent ?? "").prefix(2_048))
    }

    private var tileCardBody: some View {
        let rawText = tilePreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isShortSingleLineText = item.type == .text && !isSensitiveSecret
            && (item.title == nil || item.title?.isEmpty == true)
            && !rawText.contains("\n") && rawText.count <= 22
        let footerText: String = {
            if isSensitiveSecret { return "••••••••" }
            if isShortSingleLineText {
                if let app = item.sourceAppName, !app.isEmpty {
                    return app
                }
                return item.localizedRelativeTimestamp(in: store.settings.language)
            }
            return item.displayTitle
        }()

        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                tilePreview
                statusBadgesOverlay
                if isHovered && !isRecentlyPasted {
                    hoverQuickActionsOverlay
                }
            }
            .frame(width: tileWidth, height: previewHeight)
            .clipped()

            HStack(spacing: 4.5) {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(tileAccent)
                Text(footerText)
                    .font(.system(size: 10, weight: isShortSingleLineText ? .medium : .semibold))
                    .foregroundStyle(.white.opacity(isShortSingleLineText ? 0.74 : 0.92))
                    .lineLimit(1)
                Spacer(minLength: 2)
                if let slot = quickSlotNumber {
                    Text("⌘\(slot)")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(isSelected ? 0.86 : 0.42))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Color.white.opacity(isSelected ? 0.14 : 0.06),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                }
            }
            .padding(.horizontal, cardStyle == .compactList ? 6.5 : 8)
            .frame(width: tileWidth, height: footerHeight, alignment: .leading)
            .background(footerGradient)
        }
    }

    private var statusBadgesOverlay: some View {
        VStack {
            HStack(spacing: 4) {
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .yellow)
                        .padding(4)
                        .background(.black.opacity(0.60), in: Circle())
                }
                if let pos = queuePosition {
                    Text("#\(pos)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background((store.isQueuePaused ? (Color(hex: "#F59E0B") ?? .orange) : (Color(hex: "#10B981") ?? .green)).opacity(0.92), in: Capsule())
                } else if let ocr = item.ocrText, !ocr.isEmpty, (item.type == .image || item.type == .screenshot) {
                    Text("OCR")
                        .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(.black.opacity(0.60), in: Capsule())
                }
                Spacer()
            }
            Spacer()
        }
        .padding(5)
    }

    private var hoverQuickActionsOverlay: some View {
        VStack {
            HStack {
                Spacer()
                HStack(spacing: 1) {
                    NotchTileMiniActionButton(
                        icon: "eye.fill",
                        tint: .white,
                        tooltip: "\(store.t(.quickPreview)) (Space)",
                        action: onPreview
                    )
                    if supportsPlainTextPaste {
                        NotchTileMiniActionButton(
                            icon: "doc.plaintext",
                            tint: .white,
                            tooltip: "\(store.t(.pastePlainText)) (⇧⏎)",
                            action: onPastePlain
                        )
                    }
                    NotchTileMiniActionButton(
                        icon: item.isPinned ? "pin.slash.fill" : "pin.fill",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white,
                        tooltip: "\(store.t(item.isPinned ? .unpin : .pinToTop)) (P)",
                        action: onTogglePin
                    )
                    NotchTileMiniActionButton(
                        icon: queuePosition != nil ? "checkmark.circle.fill" : "list.number",
                        tint: queuePosition != nil ? (store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)) : .white,
                        tooltip: "\(store.t(queuePosition != nil ? .removeFromQueue : .addToQueue)) (Q)",
                        action: onToggleQueue
                    )
                }
                .padding(.horizontal, 3.5)
                .padding(.vertical, 2.5)
                .background(.black.opacity(0.80), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                .shadow(color: .black.opacity(0.40), radius: 4, y: 1.5)
            }
            Spacer()
        }
        .padding(5)
        .transition(.opacity)
    }

    private var pastedOverlay: some View {
        ZStack {
            Color.black.opacity(0.58)
            VStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text(store.t(.notchPastedBadge))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private var tilePreview: some View {
        switch item.type {
        case .color:
            let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "#6366F1")
                ?? ParsedColor(red: 0.39, green: 0.4, blue: 0.95, alpha: 1)
            let lighterTone = Color(
                red: min(1, parsed.red + 0.18),
                green: min(1, parsed.green + 0.18),
                blue: min(1, parsed.blue + 0.18)
            )
            let darkerTone = Color(
                red: max(0, parsed.red - 0.18),
                green: max(0, parsed.green - 0.18),
                blue: max(0, parsed.blue - 0.18)
            )
            ZStack {
                parsed.swiftUIColor
                LinearGradient(
                    colors: [.white.opacity(0.22), .clear, .black.opacity(0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(parsed.hexString)
                    .font(.system(size: cardStyle == .compactList ? 10 : 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(parsed.isLight ? .black.opacity(0.84) : .white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        (parsed.isLight ? Color.white.opacity(0.48) : Color.black.opacity(0.30)),
                        in: Capsule()
                    )

                // 3-dot tonal harmony strip in bottom-right corner
                VStack {
                    Spacer()
                    HStack(spacing: 3) {
                        Spacer()
                        Circle().fill(lighterTone).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        Circle().fill(parsed.swiftUIColor).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 0.5))
                        Circle().fill(darkerTone).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                    }
                    .padding(5)
                }
            }

        case .image, .screenshot:
            ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                ZStack(alignment: .bottomLeading) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: tileWidth, height: previewHeight)
                        .clipped()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.38)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    if isHovered, let res = item.resolutionText {
                        Text(res)
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(5)
                            .transition(.opacity)
                    }
                }
            } placeholder: {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 20))
                    .foregroundStyle(.white.opacity(0.55))
            }

        case .svg:
            if let svg = item.textContent {
                ZStack {
                    Color.white.opacity(0.08)
                    CheckerboardBackground(squareSize: 8)
                    SVGPreviewView(svgMarkup: svg)
                        .padding(8)
                }
            }

        case .file:
            if let paths = item.filePaths, let path = paths.first {
                NotchFileTilePreview(
                    path: path,
                    totalCount: paths.count,
                    tileWidth: tileWidth,
                    previewHeight: previewHeight,
                    tileAccent: tileAccent
                )
            }

        case .link:
            let host = linkHost(from: item.textContent)
            let pathSummary = linkPathSummary(from: item.textContent)
            let badgeColor = deterministicDomainColor(for: host)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(String(host.prefix(1)).uppercased())
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(
                            LinearGradient(
                                colors: [badgeColor, badgeColor.opacity(0.68)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                    Text(host)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(pathSummary)
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(badgeColor.opacity(0.10))

        case .code:
            let codeRaw = tilePreviewText
            let langTag = SyntaxHighlighter.detectLanguage(codeRaw).uppercased()
            let lineCount = NotchTileLineCountCache.lineCount(for: item)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(langTag)
                        .font(.system(size: 7.4, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.68))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                    Spacer()
                    Text("\(lineCount)L")
                        .font(.system(size: 7.2, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.42))
                }
                if isSensitiveSecret {
                    secretPlaceholder
                } else if !searchHighlightQuery.contains(where: { !$0.isWhitespace && !$0.isNewline }) {
                    Text(SyntaxHighlighter.highlight(codeRaw, maxLines: 5))
                        .font(.system(size: 8.4, design: .monospaced))
                        .lineLimit(4)
                } else {
                    Text(highlightedPreviewText(codeRaw))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .lineLimit(4)
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.035))

        case .text:
            if isSensitiveSecret {
                secretPlaceholder
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.03))
            } else {
                let raw = tilePreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
                let isShortSingleLine = !raw.contains("\n") && raw.count <= 24
                let isSingleUnbrokenToken = !raw.contains(where: \.isWhitespace)
                Group {
                    if isShortSingleLine {
                        Text(highlightedPreviewText(raw))
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center)
                            .lineLimit(isSingleUnbrokenToken ? 1 : 2)
                            .minimumScaleFactor(isSingleUnbrokenToken ? 0.68 : 0.82)
                            .truncationMode(.middle)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        Text(highlightedPreviewText(raw))
                            .font(.system(size: 10.5, weight: .regular))
                            .lineSpacing(2.4)
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(4)
                            .padding(9)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .background(
                    LinearGradient(
                        colors: [
                            tileAccent.opacity(isSelected ? 0.14 : 0.06),
                            Color.white.opacity(0.03),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
        }
    }

    private func highlightedPreviewText(_ raw: String) -> AttributedString {
        let trimmedSnippet = String(raw.prefix(240))
        var attributed = AttributedString(trimmedSnippet)
        let q = searchHighlightQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return attributed }
        let terms = q.split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty && !$0.hasPrefix("-") && !$0.contains(":") }
        for term in terms {
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: term, options: .caseInsensitive) {
                attributed[range].backgroundColor = (Color(hex: "#FBBF24") ?? .yellow).opacity(0.32)
                attributed[range].foregroundColor = .white
                searchStart = range.upperBound
            }
        }
        return attributed
    }

    private func linkPathSummary(from raw: String?) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed) {
            let path = url.path
            if !path.isEmpty && path != "/" {
                let query = url.query.map { "?\($0)" } ?? ""
                return path + query
            }
        }
        return trimmed
    }

    private var secretPlaceholder: some View {
        VStack(spacing: 4) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
            Text("••••••••")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static let domainColorPalette: [String] = [
        "#3B82F6", "#8B5CF6", "#EC4899", "#10B981", "#F59E0B", "#06B6D4", "#6366F1", "#EF4444"
    ]

    private func linkHost(from raw: String?) -> String {
        guard let raw,
              let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host else {
            return "link"
        }
        return ClipItem.strippingWWWPrefix(from: host)
    }

    private func deterministicDomainColor(for host: String) -> Color {
        let palette = Self.domainColorPalette
        let hash = host.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let hex = palette[abs(hash) % palette.count]
        return Color(hex: hex) ?? .blue
    }

    private func dragProvider() -> NSItemProvider {
        let provider: NSItemProvider
        switch item.type {
        case .image, .screenshot:
            if let filename = item.imageFilename,
               let p = NSItemProvider(contentsOf: store.storage.imageURL(for: filename)) {
                provider = p
            } else {
                provider = NSItemProvider(object: item.displayTitle as NSString)
            }
        case .file:
            if let path = item.filePaths?.first,
               let p = NSItemProvider(contentsOf: URL(fileURLWithPath: path)) {
                provider = p
            } else {
                provider = NSItemProvider(object: item.displayTitle as NSString)
            }
        case .link:
            if let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw) {
                provider = NSItemProvider(object: url as NSURL)
            } else {
                provider = NSItemProvider(object: (item.textContent ?? "") as NSString)
            }
        case .svg:
            let markup = item.textContent ?? ""
            let p = NSItemProvider(object: markup as NSString)
            if let data = markup.data(using: .utf8) {
                p.registerDataRepresentation(forTypeIdentifier: UTType.svg.identifier, visibility: .all) { completion in
                    completion(data, nil)
                    return nil
                }
            }
            provider = p
        case .color:
            provider = NSItemProvider(object: (item.colorHex ?? item.textContent ?? "") as NSString)
        default:
            provider = NSItemProvider(object: (item.textContent ?? "") as NSString)
        }
        let clipIDData = Data(item.id.uuidString.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: ClipCardView.internalClipDragTypeID, visibility: .ownProcess) { completion in
            completion(clipIDData, nil)
            return nil
        }
        return provider
    }
}
