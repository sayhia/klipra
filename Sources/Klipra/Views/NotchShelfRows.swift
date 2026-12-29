import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Lightweight Local Image File Thumbnail Cache for Notch Shelf

/// File-clip thumbnails for notch tiles. `thumbnail(for:)` only reads the cache; a miss schedules generation on a
/// background queue and publishes when it lands, so tiles never decode image files inside `body`.
@MainActor
final class NotchFileThumbnailCache: ObservableObject {
    static let shared = NotchFileThumbnailCache()
    private static let supportedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "gif", "tiff", "tif", "bmp"
    ]

    /// `IfAbsent` reuses an embedded thumbnail when the file has one instead of decoding the full image.
    private nonisolated static let thumbnailOptions: CFDictionary = [
        kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 260
    ] as CFDictionary

    private static let generationQueue = DispatchQueue(
        label: "com.local.klipra.notch-file-thumbnails",
        qos: .userInitiated,
        attributes: .concurrent
    )

    /// Bumped whenever a thumbnail finishes, so tiles observing the cache re-render and pick it up.
    @Published private(set) var revision: Int = 0

    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 64
        c.totalCostLimit = 24 * 1024 * 1024
        return c
    }()
    private var missingPaths: Set<String> = []
    private var inFlightPaths: Set<String> = []

    private func recordMissing(_ path: String) {
        if missingPaths.count >= 256 {
            missingPaths.removeAll(keepingCapacity: true)
        }
        missingPaths.insert(path)
    }

    private static func fileExtension(for path: String) -> String? {
        let lastSlash = path.lastIndex(of: "/")
        let nameStart = lastSlash.map { path.index(after: $0) } ?? path.startIndex
        guard let dot = path[nameStart...].lastIndex(of: "."), dot > nameStart else {
            return nil
        }
        let extStart = path.index(after: dot)
        guard extStart < path.endIndex else { return nil }
        return path[extStart...].lowercased()
    }

    func thumbnail(for path: String) -> NSImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard !missingPaths.contains(path), !inFlightPaths.contains(path) else { return nil }
        guard let ext = Self.fileExtension(for: path), Self.supportedExtensions.contains(ext) else {
            return nil
        }
        inFlightPaths.insert(path)
        Self.generationQueue.async {
            let thumb = Self.makeThumbnail(path: path)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.finish(path: path, thumb: thumb)
                }
            }
        }
        return nil
    }

    private func finish(path: String, thumb: CGImage?) {
        inFlightPaths.remove(path)
        guard let thumb else {
            recordMissing(path)
            return
        }
        let image = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))
        cache.setObject(image, forKey: path as NSString, cost: max(1, thumb.bytesPerRow * thumb.height))
        revision &+= 1
    }

    /// Runs off the main thread: `access` can block on network volumes, and ImageIO may decode the full image.
    private nonisolated static func makeThumbnail(path: String) -> CGImage? {
        guard access(path, R_OK) == 0 else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions)
    }
}

// MARK: - Split Inspector Left-Column Row (Silent at Rest, Crisp 0.12s Hover Micro-Actions)

struct SplitInspectorListRow: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let isPasted: Bool
    let isPinSparkling: Bool
    let queuePos: Int?
    let searchQuery: String
    let accent: Color
    let onSelect: () -> Void
    let onPaste: (Bool) -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void
    let onPreview: () -> Void
    let dragProvider: () -> NSItemProvider

    @State private var isHovered: Bool = false

    private var isSecret: Bool {
        store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
    }

    private var supportsPlainText: Bool {
        item.type == .text || item.type == .code || item.type == .link
    }

    private var rowBackground: Color {
        if isSelected { return Color.white.opacity(0.12) }
        if isHovered { return Color.white.opacity(0.06) }
        return Color.clear
    }

    private var rowBorder: Color {
        if isPinSparkling { return Color(nsColor: .systemOrange).opacity(0.85) }
        if isSelected { return Color.white.opacity(0.16) }
        return Color.clear
    }

    var body: some View {
        HStack(spacing: 8) {
            leadingThumbnail

            VStack(alignment: .leading, spacing: 1.5) {
                titleText
                HStack(spacing: 4) {
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text(app)
                            .lineLimit(1)
                        Text("·")
                            .foregroundStyle(.white.opacity(0.28))
                    }
                    Text(item.localizedRelativeTimestamp(in: store.settings.language))
                        .monospacedDigit()
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.56 : 0.40))
            }

            Spacer(minLength: 4)

            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemGreen))
            } else if isHovered {
                // Calm 0.12s Monochrome Hover Micro-Actions
                HStack(spacing: 2) {
                    hoverMicroButton(icon: "arrow.down.doc", help: store.t(.paste)) {
                        onPaste(false)
                    }
                    if supportsPlainText {
                        hoverMicroButton(icon: "text.alignleft", help: store.t(.pastePlainText)) {
                            onPaste(true)
                        }
                    }
                    hoverMicroButton(
                        icon: item.isPinned ? "pin.fill" : "pin",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.80),
                        help: store.t(item.isPinned ? .unpin : .pinToTop)
                    ) {
                        onTogglePin()
                    }
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 4) {
                    if let qPos = queuePos {
                        Text("#\(qPos)")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background((store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)).opacity(0.85), in: Capsule())
                    } else if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Color(nsColor: .systemOrange))
                    }
                    if index < 9 {
                        Text("\(index + 1)")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(isSelected ? 0.62 : 0.30))
                            .frame(width: 15, height: 15)
                            .background(Color.white.opacity(isSelected ? 0.10 : 0.045), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5.5)
        .background(rowBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(rowBorder, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
        .animation(KlipraMotion.selectionSnap(reduceMotion: reduceMotion), value: isSelected)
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
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                onToggleQueue()
                return
            }
            if flags.contains(.command) {
                onCopy()
                return
            }
            onPaste(flags.contains(.shift))
        }
        .onDrag { dragProvider() }
        .contextMenu {
            Button(store.t(.paste)) { onPaste(false) }
            Button(store.t(.pastePlainText)) { onPaste(true) }
            Button(store.t(.copy)) { onCopy() }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePos != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch) { store.deleteClip(item) }
            }
        }
    }

    @ViewBuilder
    private var leadingThumbnail: some View {
        ZStack {
            if isSecret {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color(nsColor: .systemOrange).opacity(0.18))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .overlay(RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 0.6))
            } else if item.type == .image || item.type == .screenshot {
                ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 24, height: 24)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                } placeholder: {
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(Color.white.opacity(isSelected ? 0.12 : 0.07))
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.62))
                }
            } else {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.12 : 0.07))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.62))
            }
        }
        .frame(width: 24, height: 24)
    }

    @ViewBuilder
    private var titleText: some View {
        if isPasted {
            Text(store.t(.notchPastedBadge))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(1)
        } else if isSecret {
            Text("••••••••••")
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        } else if !searchQuery.isEmpty {
            Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: searchQuery))
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        } else {
            Text(item.displayTitle)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.82))
                .lineLimit(1)
        }
    }

    private func hoverMicroButton(icon: String, tint: Color = .white.opacity(0.84), help: String, action: @escaping () -> Void) -> some View {
        NotchMicroActionButton(icon: icon, size: 20, iconSize: 9.5, cornerRadius: 5, tint: tint, help: help, action: action)
    }
}

// MARK: - Wing Tabs Horizontal Live Data Chip

struct WingTabDataChip: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let isPasted: Bool
    let isPinSparkling: Bool
    let queuePos: Int?
    let searchQuery: String
    let onSelect: () -> Void
    let onPaste: (Bool) -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onToggleQueue: () -> Void
    let onPreview: () -> Void
    let dragProvider: () -> NSItemProvider

    @State private var isHovered: Bool = false

    private var isSecret: Bool {
        store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")
    }

    private var supportsPlainText: Bool {
        item.type == .text || item.type == .code || item.type == .link
    }

    private var chipBackground: Color {
        if isPasted { return Color(nsColor: .systemGreen).opacity(0.20) }
        if isSelected { return Color.white.opacity(0.14) }
        if isHovered { return Color.white.opacity(0.09) }
        return Color.white.opacity(0.055)
    }

    private var chipBorder: Color {
        if isPasted { return Color(nsColor: .systemGreen).opacity(0.85) }
        if isPinSparkling { return Color(nsColor: .systemOrange).opacity(0.85) }
        if isSelected { return Color.white.opacity(0.42) }
        if isHovered { return Color.white.opacity(0.22) }
        return Color.white.opacity(0.09)
    }

    private var subtitleText: String {
        if let res = item.resolutionText { return res }
        if let app = item.sourceAppName, !app.isEmpty {
            return "\(app) · \(item.localizedRelativeTimestamp(in: store.settings.language))"
        }
        return item.localizedRelativeTimestamp(in: store.settings.language)
    }

    var body: some View {
        HStack(spacing: 7.5) {
            leadingVisual

            VStack(alignment: .leading, spacing: 1.5) {
                titleLine
                Text(subtitleText)
                    .font(.system(size: 8.8, weight: .medium))
                    .foregroundStyle(.white.opacity(isSelected ? 0.56 : 0.40))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemGreen))
            } else if isHovered {
                HStack(spacing: 2) {
                    if supportsPlainText {
                        miniButton(icon: "text.alignleft", help: store.t(.pastePlainText)) {
                            onPaste(true)
                        }
                    }
                    miniButton(
                        icon: item.isPinned ? "pin.fill" : "pin",
                        tint: item.isPinned ? Color(nsColor: .systemOrange) : .white.opacity(0.82),
                        help: store.t(item.isPinned ? .unpin : .pinToTop)
                    ) {
                        onTogglePin()
                    }
                }
                .transition(.opacity)
            } else {
                trailingBadge
            }
        }
        .padding(.horizontal, 8)
        .frame(width: 168, height: 42)
        .background(chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(chipBorder, lineWidth: isSelected ? 1.0 : 0.7)
        )
        .offset(y: (isHovered && !isPasted && !reduceMotion) ? -1.2 : 0)
        .scaleEffect((isPasted && !reduceMotion) ? 0.965 : 1.0)
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .animation(KlipraMotion.selectionSnap(reduceMotion: reduceMotion), value: isSelected)
        .animation(KlipraMotion.detent(reduceMotion: reduceMotion), value: isPasted)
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
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                onToggleQueue()
                return
            }
            if flags.contains(.command) {
                onCopy()
                return
            }
            onPaste(flags.contains(.shift))
        }
        .onDrag { dragProvider() }
        .contextMenu {
            Button(store.t(.paste)) { onPaste(false) }
            Button(store.t(.pastePlainText)) { onPaste(true) }
            Button(store.t(.copy)) { onCopy() }
            Button(store.t(.quickPreview)) { onPreview() }
            Divider()
            Button(store.t(item.isPinned ? .unpin : .pinToTop)) { onTogglePin() }
            Button(store.t(queuePos != nil ? .removeFromQueue : .addToQueue)) { onToggleQueue() }
            Divider()
            Button(store.t(.delete), role: .destructive) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch) {
                    store.deleteClip(item)
                }
            }
        }
    }

    @ViewBuilder
    private var leadingVisual: some View {
        ZStack {
            if isSecret {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .systemOrange).opacity(0.18))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(nsColor: .systemOrange))
            } else if item.type == .color,
                      let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "") {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(parsed.swiftUIColor)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.38), lineWidth: 0.6))
            } else if item.type == .image || item.type == .screenshot {
                ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 28, height: 28)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.6))
                } placeholder: {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(isSelected ? 0.13 : 0.08))
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.64))
                }
            } else if item.type == .file, let path = item.filePaths?.first {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.13 : 0.08))
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.92) : .white.opacity(0.64))
            }
        }
        .frame(width: 28, height: 28)
    }

    @ViewBuilder
    private var titleLine: some View {
        if isPasted {
            Text(store.t(.notchPastedBadge))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(1)
        } else if isSecret {
            Text("••••••••••")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)
        } else if !searchQuery.isEmpty {
            Text(SyntaxHighlighter.highlightSearchMatches(in: item.displayTitle, query: searchQuery))
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.84))
                .lineLimit(1)
        } else {
            Text(item.displayTitle)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.white.opacity(isSelected ? 0.96 : 0.84))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if let qPos = queuePos {
            Text("#\(qPos)")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.white)
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background((store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)).opacity(0.85), in: Capsule())
        } else if item.isPinned {
            Image(systemName: "pin.fill")
                .font(.system(size: 8.5))
                .foregroundStyle(Color(nsColor: .systemOrange))
        } else if index < 9 {
            Text("\(index + 1)")
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(isSelected ? 0.68 : 0.34))
                .frame(width: 15, height: 15)
                .background(Color.white.opacity(isSelected ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    private func miniButton(icon: String, tint: Color = .white.opacity(0.84), help: String, action: @escaping () -> Void) -> some View {
        NotchMicroActionButton(icon: icon, size: 19, iconSize: 9, cornerRadius: 4.5, tint: tint, help: help, action: action)
    }
}
