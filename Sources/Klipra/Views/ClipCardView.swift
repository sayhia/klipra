import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ClipCardView: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    let item: ClipItem
    let isSelected: Bool
    let quickSlotNumber: Int?
    let onSelect: () -> Void
    let onPaste: () -> Void
    let onPreview: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    @State private var isHovered: Bool = false
    @State private var showQRPopover: Bool = false
    @State private var showDataURIPopover: Bool = false
    @State private var revealSecretInline: Bool = false
    @State private var showPasteFlash: Bool = false
    @State private var pasteFlashToken: Int = 0

    private var isSensitiveSecret: Bool {
        guard store.settings.maskSensitiveTokens,
              item.type == .text || item.type == .code,
              let raw = item.textContent else {
            return false
        }
        return SensitiveContentDetector.isLikelySecret(raw)
    }

    private var qrSourceText: String? {
        guard [.link, .text, .color, .code].contains(item.type) else { return nil }
        let raw = (item.colorHex ?? item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw.count <= 1500 else { return nil }
        return raw
    }

    private var supportsDataURI: Bool {
        [.image, .screenshot, .svg].contains(item.type)
    }

    private var parsedColor: ParsedColor? {
        guard item.type == .color, let raw = item.colorHex ?? item.textContent else { return nil }
        return ParsedColor.parse(raw)
    }

    private var headerAccent: Color {
        if let parsedColor {
            return parsedColor.swiftUIColor
        }
        return item.type.accentColor
    }

    private var isMultiSelected: Bool {
        store.isMultiSelected(item.id)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                VStack(spacing: 0) {
                    cardHeader
                    cardBody
                    cardFooter
                }

                if showPasteFlash {
                    ZStack {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                            .opacity(0.72)
                        Color.black.opacity(0.28)
                        Circle()
                            .fill(Color(nsColor: .systemGreen).opacity(0.20))
                            .frame(width: 52, height: 52)
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(Color(nsColor: .systemGreen))
                            .scaleEffect(reduceMotion ? 1.0 : 1.04)
                    }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .frame(
                width: store.settings.cardDensity.cardWidth,
                height: store.settings.cardDensity.cardHeight
            )
            .background(
                RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous)
                    .fill(KlipraTheme.cardSurface(isDark: isDark, isSelected: isSelected, isHovered: isHovered, reduceTransparency: reduceTransparency))
            )
            .clipShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous)
                    .fill(isMultiSelected ? Color.accentColor.opacity(0.06) : Color.clear)
                    .allowsHitTesting(false)
            )
            .overlay(
                KlipraGlassRimOverlay(cornerRadius: KlipraTheme.Radius.card, lineWidth: 0.75)
                    .opacity(isSelected || isHovered || colorSchemeContrast == .increased ? 0.90 : 0.45)
            )
            .overlay {
                let isQueued = store.queuePosition(for: item.id) != nil
                let highContrast = colorSchemeContrast == .increased
                RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous)
                    .strokeBorder(
                        (isSelected || isMultiSelected)
                            ? Color.accentColor.opacity(highContrast ? 1.0 : 0.88)
                            : (isQueued
                                ? (store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)).opacity(0.75)
                                : (isHovered ? Color.primary.opacity(highContrast ? 0.34 : (isDark ? 0.18 : 0.14)) : Color.primary.opacity(highContrast ? 0.24 : (isDark ? 0.08 : 0.07)))),
                        lineWidth: (isSelected || isMultiSelected) ? 1.65 : (isQueued ? 1.35 : (highContrast ? 1.0 : 0.75))
                    )
            }
            .shadow(
                color: Color.black.opacity(isDark ? (isSelected ? 0.32 : (isHovered ? 0.22 : 0.14)) : (isSelected ? 0.12 : (isHovered ? 0.08 : 0.045))),
                radius: isSelected ? 10 : (isHovered ? 6 : 3),
                y: isSelected ? 4 : (isHovered ? 2.5 : 1.5)
            )
        }
        .offset(y: (!reduceMotion && !showPasteFlash && (isHovered || isSelected)) ? (isSelected ? -2.5 : -1.5) : 0)
        .scaleEffect((showPasteFlash && !reduceMotion) ? 0.985 : 1.0)
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovered)
        .animation(KlipraMotion.selectionSnap(reduceMotion: reduceMotion), value: isSelected)
        .animation(reduceMotion ? nil : KlipraMotion.selectionSnap, value: isMultiSelected)
        .animation(KlipraMotion.detent(reduceMotion: reduceMotion), value: showPasteFlash)
        .contentShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.card, style: .continuous))
        .onAppear { MouseDownModifierRecorder.installIfNeeded() }
        .onHover { hovering in
            if hovering {
                guard KlipraInputArbitrator.shared.shouldAcceptPointerHover() else { return }
                if !isHovered { isHovered = true }
            } else if isHovered {
                isHovered = false
            }
        }
        .onTapGesture(count: 2) {
            let flags = MouseDownModifierRecorder.modifiersAtLastMouseDown
            if handleModifierTap(flags: flags) {
                return
            }
            pasteFlashToken += 1
            let expected = pasteFlashToken
            withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                showPasteFlash = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                guard pasteFlashToken == expected else { return }
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    showPasteFlash = false
                }
            }
            onPaste()
        }
        .onTapGesture(count: 1) {
            // Not the live `NSEvent.modifierFlags`: this fires only after the double-click interval, by which
            // time the user may have released ⌘/⇧/⌥ (turning a ⌘-click into a plain click that clears the selection).
            let flags = MouseDownModifierRecorder.modifiersAtLastMouseDown
            if handleModifierTap(flags: flags) {
                return
            }
            if !store.multiSelectedClipIDs.isEmpty {
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    store.clearMultiSelection()
                }
            }
            onSelect()
        }
        .onDrag {
            store.draggingClipID = item.id
            return dragItemProvider()
        }
        .contextMenu {
            contextMenuItems
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.type.localizedName(in: store.language)): \((isSensitiveSecret && !revealSecretInline) ? store.t(.secretBadge) : item.displayTitle)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .onDisappear {
            pasteFlashToken += 1
            showPasteFlash = false
            isHovered = false
        }
    }

    private func handleModifierTap(flags: NSEvent.ModifierFlags) -> Bool {
        if flags.contains(.option) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                store.toggleInPasteQueue(item)
            }
            return true
        }
        if flags.contains(.command) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            store.toggleMultiSelect(item)
            return true
        }
        if flags.contains(.shift) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            store.rangeMultiSelect(to: item)
            return true
        }
        return false
    }

    // MARK: - Header

    private var cardHeader: some View {
        HStack(spacing: 7) {
            if let icon = store.sourceAppIcon(for: item.sourceAppBundleID) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 20, height: 20)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(item.sourceAppName ?? item.type.localizedName(in: store.language))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(headerTextColor)
                    .lineLimit(1)

                Text(item.localizedRelativeTimestamp(in: store.language))
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(headerTextColor.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isMultiSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                    .background(Color.white, in: Circle())
            }

            if let queuePos = store.queuePosition(for: item.id) {
                Text("#\(queuePos)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(headerTextColor.opacity(0.82))
                    .rotationEffect(.degrees(30))
            }

            if let slot = quickSlotNumber {
                Text("⌘\(slot)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(headerTextColor.opacity(0.75))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(headerTextColor.opacity(0.10))
                    )
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(headerBackground)
        .overlay(alignment: .bottom) {
            if item.type != .color {
                Divider().opacity(0.45)
            }
        }
    }

    @ViewBuilder
    private var headerBackground: some View {
        if item.type == .color {
            headerAccent.opacity(0.92)
        } else {
            Color.primary.opacity(0.03)
        }
    }

    private var headerTextColor: Color {
        if let parsedColor {
            return parsedColor.isLight ? Color.black.opacity(0.85) : Color.white
        }
        return Color.primary
    }

    // MARK: - Body

    @ViewBuilder
    private var cardBody: some View {
        switch item.type {
        case .color:
            colorCardBody
        case .image, .screenshot:
            imageCardBody
        case .svg:
            svgCardBody
        case .code:
            codeCardBody
        case .link:
            linkCardBody
        case .file:
            fileCardBody
        case .text:
            textCardBody
        }
    }

    private var colorCardBody: some View {
        let color = parsedColor ?? ParsedColor(red: 0.4, green: 0.4, blue: 0.9, alpha: 1)
        let fg: Color = color.isLight ? .black.opacity(0.85) : .white

        return ZStack(alignment: .bottomLeading) {
            color.swiftUIColor

            VStack(alignment: .leading, spacing: 6) {
                Text(color.hexString)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(fg)

                HStack(spacing: 4.5) {
                    colorCopyChip(label: "HEX", value: color.hexString, fg: fg)
                    colorCopyChip(label: "RGB", value: color.rgbString, fg: fg)
                    colorCopyChip(label: "HSL", value: color.hslString, fg: fg)
                    colorCopyChip(label: "OKLCH", value: color.oklchString, fg: fg)
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func colorCopyChip(label: String, value: String, fg: Color) -> some View {
        ColorCardCopyChip(label: label, value: value, fg: fg, copyHelpPrefix: store.t(.copy)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            store.copyRawValue(value, label: label)
        }
    }

    private var imageCardBody: some View {
        ZStack(alignment: .bottomLeading) {
            CheckerboardBackground(squareSize: 9)

            ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: store.settings.cardDensity.cardWidth,
                        height: store.settings.cardDensity.cardHeight - 70
                    )
                    .clipped()
            } placeholder: {
                VStack(spacing: 6) {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    if item.thumbnailFilename == nil {
                        Text(store.t(.imageUnavailable))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Subtle bottom scrim so resolution & OCR pills remain high-contrast over light screenshots
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.42)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 44)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 5) {
                let trimmedQuery = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                if let ocr = item.ocrText,
                   !trimmedQuery.isEmpty,
                   ocr.localizedCaseInsensitiveContains(trimmedQuery) {
                    HStack(spacing: 4) {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.yellow)
                        Text(ocr.replacingOccurrences(of: "\n", with: " "))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                HStack(spacing: 6) {
                    if let res = item.resolutionText {
                        Text(res)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(.black.opacity(0.62), in: Capsule())
                    }

                    if let ocr = item.ocrText, !ocr.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text("OCR")
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        }
                        .foregroundStyle(.white.opacity(0.94))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .help(ocr)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("OCR: \(ocr)")
                    }
                    Spacer()
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var svgCardBody: some View {
        let dims = MediaUtilities.extractSVGDimensions(from: item.textContent ?? "")
        return ZStack(alignment: .bottomLeading) {
            CheckerboardBackground(squareSize: 10)
            if let svg = item.textContent {
                SVGPreviewView(svgMarkup: svg)
                    .padding(10)
            }
            if let dims {
                Text(dims)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.62), in: Capsule())
                    .padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var codeCardBody: some View {
        Group {
            if isSensitiveSecret && !revealSecretInline {
                maskedSecretBody
            } else {
                let raw = item.textContent ?? ""
                let meta = ClipCodeCardCache.metadata(for: item)
                ZStack(alignment: .topTrailing) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(SyntaxHighlighter.highlight(raw, maxLines: 8))
                            .lineLimit(8)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(10)
                    }
                    .background(Color.primary.opacity(0.04))

                    HStack(spacing: 4) {
                        Text(meta.language.uppercased())
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("\(meta.lineCount)L")
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6))
                    .padding(7)
                }
            }
        }
    }

    private var maskedSecretBody: some View {
        let raw = item.textContent ?? ""
        let category = SensitiveContentDetector.secretCategory(raw)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.orange)
                Text(category ?? store.t(.secretBadge))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                Spacer()
                Button(store.t(.revealSecret)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        revealSecretInline = true
                    }
                }
                .font(.system(size: 10, weight: .semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Text(SensitiveContentDetector.maskedPreview(for: raw))
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var linkCardBody: some View {
        let rawURL = (item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = URL(string: rawURL)
        let host = parsed?.host.map(ClipItem.strippingWWWPrefix(from:)) ?? rawURL
        let query = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let monogram = String(host.prefix(1)).uppercased()
        let pathText = parsed?.path ?? ""

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                    if monogram.isEmpty {
                        Image(systemName: "globe")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(monogram)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.82))
                    }
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(query.isEmpty ? AttributedString(host) : SyntaxHighlighter.highlightSearchMatches(in: host, query: query))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 4) {
                        if parsed?.scheme?.lowercased() == "https" {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 7.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(parsed?.scheme?.uppercased() ?? "URL")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if !pathText.isEmpty && pathText != "/" {
                            Text(pathText)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                Spacer()
            }

            Text(query.isEmpty ? AttributedString(rawURL) : SyntaxHighlighter.highlightSearchMatches(in: rawURL, query: query))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var fileCardBody: some View {
        let paths = item.filePaths ?? []
        let firstPath = paths.first ?? ""
        let firstURL = URL(fileURLWithPath: firstPath)
        let icon = MediaUtilities.cachedFileIcon(forPath: firstPath)
        let ext = firstURL.pathExtension.uppercased()
        let metadata = MediaUtilities.cachedFileMetadata(forPath: firstPath)
        let fileExists = metadata.exists
        let fileSizeText = metadata.formattedSize

        return VStack(spacing: 6) {
            Spacer(minLength: 0)
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 48, height: 48)
                .opacity(fileExists ? 1.0 : 0.55)
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)

            Text(firstURL.lastPathComponent)
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 5) {
                if !ext.isEmpty {
                    Text(ext)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                }
                if let fileSizeText {
                    Text(fileSizeText)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Text(paths.count > 1 ? store.tf(.moreFilesFormat, paths.count - 1) : firstURL.deletingLastPathComponent().path)
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(.secondary.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.head)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var textCardBody: some View {
        if isSensitiveSecret && !revealSecretInline {
            maskedSecretBody
        } else {
            let query = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            VStack(alignment: .leading, spacing: 4) {
                if let customTitle = item.title, !customTitle.isEmpty {
                    Text(query.isEmpty ? AttributedString(customTitle) : SyntaxHighlighter.highlightSearchMatches(in: customTitle, query: query))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                // The card shows at most 7 lines, but clips can hold 500K characters and cards re-render on every
                // store change (typing in search, arrow keys). Work on bounded prefixes:
                // - display: enough characters for 7 lines;
                // - detectors: past 16 KB every size-capped detector (timestamp, Base64, cron, JWT, math; all ≤ 8 KB)
                //   already returns nothing, so only the template and cURL badges look at just the first 16K.
                let fullText = item.textContent ?? ""
                let rawText = String(fullText.prefix(2_000))
                let summaryText = fullText.utf8.count > 16_384 ? String(fullText.prefix(16_384)) : fullText
                let trimmedText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                let smartSummary = SmartDataDetector.cardSmartSummary(for: summaryText, language: store.language)
                let detectedTimestamp = smartSummary.detectedTimestamp
                let hasTemplate = smartSummary.hasTemplate
                let hasBase64 = smartSummary.hasBase64
                let detectedCron = smartSummary.detectedCron
                let hasJWT = smartSummary.hasJWT
                let detectedMath = smartSummary.detectedMath
                let detectedCurl = smartSummary.detectedCurl
                let hasSmartBadge = smartSummary.hasAnyBadge
                let isShortSingleLine = (item.title == nil || item.title?.isEmpty == true)
                    && !hasSmartBadge
                    && !trimmedText.contains("\n")
                    && trimmedText.count <= 26
                let isUnbrokenToken = !trimmedText.contains(where: \.isWhitespace)

                if isShortSingleLine {
                    Text(query.isEmpty ? AttributedString(trimmedText) : SyntaxHighlighter.highlightSearchMatches(in: trimmedText, query: query))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .lineLimit(isUnbrokenToken ? 1 : 2)
                        .minimumScaleFactor(isUnbrokenToken ? 0.72 : 0.85)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    Text(query.isEmpty ? AttributedString(rawText) : SyntaxHighlighter.highlightSearchMatches(in: rawText, query: query))
                        .font(.system(size: 12))
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineSpacing(2.5)
                        .lineLimit(item.title == nil ? 7 : 6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                if let ts = detectedTimestamp {
                    SmartCopyChipButton(
                        icon: "clock",
                        text: ts.localFormatted,
                        tooltip: "\(store.t(.copy)) \(ts.localFormatted)",
                        baseOpacity: 0.065,
                        verticalPadding: 3,
                        weight: .medium
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue(ts.localFormatted, label: store.t(.localTimeLabel))
                    }
                } else if hasTemplate {
                    HStack(spacing: 4) {
                        Image(systemName: "curlybraces")
                            .font(.system(size: 9, weight: .medium))
                        Text(store.t(.templateBadge))
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if hasBase64 {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 9, weight: .medium))
                        Text("Base64")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if let cronDesc = detectedCron {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 9.5, weight: .medium))
                        Text(cronDesc)
                            .font(.system(size: 9.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if hasJWT {
                    HStack(spacing: 4) {
                        Image(systemName: "key")
                            .font(.system(size: 9.5, weight: .medium))
                        Text("JWT")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if let math = detectedMath {
                    SmartCopyChipButton(
                        icon: nil,
                        text: "= \(math.formatted)",
                        tooltip: "\(store.t(.copy)) \(math.formatted)",
                        baseOpacity: 0.075,
                        verticalPadding: 2.5,
                        weight: .semibold
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue(math.formatted, label: "=")
                    }
                } else if let curl = detectedCurl {
                    HStack(spacing: 4) {
                        Image(systemName: "terminal")
                            .font(.system(size: 9, weight: .medium))
                        Text("cURL · \(curl.method)")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Footer

    private var cardFooter: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 9))
                Text(item.type == .code
                     ? ClipCodeCardCache.metadata(for: item).language
                     : item.type.localizedName(in: store.language))
                    .font(.system(size: 9.5, weight: .medium))
            }
            .foregroundStyle(.secondary)

            if let firstTag = item.tags.first {
                Text("#\(firstTag)")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .lineLimit(1)
            } else if let count = item.characterCount, item.type == .text || item.type == .code {
                Text(store.tf(.charsCountFormat, count))
                    .font(.system(size: 9.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else if item.copyCount > 1 {
                Text("×\(item.copyCount)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if isHovered || isSelected || showQRPopover || showDataURIPopover {
                HStack(spacing: 2.5) {
                    if let qrText = qrSourceText, item.type == .link || showQRPopover {
                        CardFooterIconButton(
                            systemName: "qrcode",
                            tint: showQRPopover ? Color.accentColor : .secondary,
                            tooltip: store.t(.showQRCode)
                        ) {
                            onSelect()
                            showQRPopover = true
                        }
                        .popover(isPresented: $showQRPopover) {
                            QRCodePopoverView(item: item, content: qrText)
                                .environmentObject(store)
                        }
                    }

                    if supportsDataURI {
                        CardFooterIconButton(
                            systemName: "curlybraces",
                            tint: showDataURIPopover ? Color.accentColor : .secondary,
                            tooltip: store.t(.dataURITitle)
                        ) {
                            onSelect()
                            showDataURIPopover = true
                        }
                        .popover(isPresented: $showDataURIPopover) {
                            DataURIPopoverView(item: item)
                                .environmentObject(store)
                        }
                    }

                    let shortcuts = store.settings.shortcuts
                    let inQueue = store.queuePosition(for: item.id) != nil
                    CardFooterIconButton(
                        systemName: inQueue ? "list.number" : "text.badge.plus",
                        tint: inQueue ? (store.isQueuePaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)) : .secondary,
                        tooltip: "\(store.t(inQueue ? .removeFromQueue : .addToQueue)) (\(shortcuts.enqueueClip.compactKeys) / ⌥Click)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.toggleInPasteQueue(item)
                        }
                    }
                    .accessibilityLabel(store.t(inQueue ? .removeFromQueue : .addToQueue))

                    CardFooterIconButton(
                        systemName: "eye",
                        tint: .secondary,
                        tooltip: "\(store.t(.quickPreview)) (\(shortcuts.quickPreview.compactKeys))"
                    ) {
                        onPreview()
                    }
                    .accessibilityLabel(store.t(.quickPreview))

                    CardFooterIconButton(
                        systemName: item.isPinned ? "pin.slash.fill" : "pin",
                        tint: item.isPinned ? Color.orange : .secondary,
                        tooltip: "\(store.t(item.isPinned ? .unpin : .pin)) (\(shortcuts.pinClip.compactKeys))"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                            store.togglePin(item)
                        }
                    }
                    .accessibilityLabel(store.t(item.isPinned ? .unpin : .pin))

                    CardFooterIconButton(
                        systemName: "trash",
                        tint: .secondary,
                        hoverTint: .red,
                        tooltip: "\(store.t(.delete)) (\(shortcuts.deleteClip.compactKeys))"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        withAnimation(KlipraMotion.structural(reduceMotion: reduceMotion)) {
                            store.deleteClip(item)
                        }
                    }
                    .accessibilityLabel(store.t(.delete))
                }
                .transition(KlipraMotion.scaleFade(scale: 0.92, anchor: .trailing, reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.025))
        .overlay(alignment: .top) {
            if item.type != .color {
                Divider().opacity(0.38)
            }
        }
    }

    // MARK: - Drag & Context Menu

    static let internalClipDragTypeID = "com.local.klipra.clip-id"
    static let internalClipDragUTType = UTType(exportedAs: internalClipDragTypeID, conformingTo: .data)

    private func dragItemProvider() -> NSItemProvider {
        let provider: NSItemProvider
        switch item.type {
        case .image, .screenshot:
            if let filename = item.imageFilename {
                let url = store.storage.imageURL(for: filename)
                provider = NSItemProvider(contentsOf: url) ?? NSItemProvider(object: (item.ocrText ?? item.displayTitle) as NSString)
            } else {
                provider = NSItemProvider(object: (item.ocrText ?? item.displayTitle) as NSString)
            }

        case .file:
            if let path = item.filePaths?.first {
                let url = URL(fileURLWithPath: path)
                provider = NSItemProvider(contentsOf: url) ?? NSItemProvider(object: item.displayTitle as NSString)
            } else {
                provider = NSItemProvider(object: item.displayTitle as NSString)
            }

        case .color:
            provider = NSItemProvider(object: (item.colorHex ?? item.textContent ?? "") as NSString)

        case .text, .link, .code, .svg:
            provider = NSItemProvider(object: (item.textContent ?? "") as NSString)
        }
        let clipIDData = Data(item.id.uuidString.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: Self.internalClipDragTypeID, visibility: .ownProcess) { completion in
            completion(clipIDData, nil)
            return nil
        }
        return provider
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button(store.t(.paste)) {
            onPaste()
        }
        Button(store.t(.pastePlainText)) {
            store.pasteClip(item, asPlainText: true)
        }
        Button(store.t(.quickPreview)) {
            onPreview()
        }

        if [.text, .code, .link].contains(item.type) {
            Menu(store.t(.transformAndPaste)) {
                ForEach(TextTransformKind.allCases.filter { $0.group == .casing }) { kind in
                    Button(store.t(kind.l10nKey)) {
                        store.pasteTransformed(item, kind: kind)
                    }
                }
                Divider()
                ForEach(TextTransformKind.allCases.filter { $0.group == .lines }) { kind in
                    Button(store.t(kind.l10nKey)) {
                        store.pasteTransformed(item, kind: kind)
                    }
                }
                Divider()
                ForEach(TextTransformKind.allCases.filter { $0.group == .developer }) { kind in
                    Button(store.t(kind.l10nKey)) {
                        store.pasteTransformed(item, kind: kind)
                    }
                }
            }
        }

        Divider()

        Button(store.t(item.isPinned ? .unpin : .pinToTop)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                store.togglePin(item)
            }
        }

        Button(store.t(.duplicateClip)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                store.duplicateClip(item)
            }
        }

        let inQueue = store.queuePosition(for: item.id) != nil
        Button(store.t(inQueue ? .removeFromQueue : .addToQueue)) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                store.toggleInPasteQueue(item)
            }
        }

        if let appName = item.sourceAppName, !appName.isEmpty {
            Button(store.tf(.filterByThisAppFormat, appName)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                    store.selectedSourceApp = appName
                }
            }
        }

        if isSensitiveSecret {
            Button(store.t(revealSecretInline ? .hideSecret : .revealSecret)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                    revealSecretInline.toggle()
                }
            }
        }

        Menu(store.t(.collections)) {
            ForEach(store.collections) { col in
                let isMember = item.collectionIDs.contains(col.id)
                Button {
                    store.toggleCollection(col.id, for: item.id)
                } label: {
                    Label(col.name, systemImage: isMember ? "checkmark.circle.fill" : col.icon)
                }
            }
        }

        if qrSourceText != nil {
            Button(store.t(.showQRCode)) {
                onSelect()
                showQRPopover = true
            }
        }

        if item.type == .image || item.type == .screenshot {
            if let ocr = item.ocrText, !ocr.isEmpty {
                Button(store.t(.copyOCRText)) {
                    store.copyRawValue(ocr, label: "OCR")
                }
            }
            Button(store.t(.rerunOCR)) {
                store.rerunOCR(for: item)
            }
            Menu(store.t(.dataURITitle)) {
                ForEach(DataURIFormat.allCases) { format in
                    Button(store.t(format.l10nKey)) {
                        store.copyAsDataURI(item, format: format)
                    }
                }
            }
            Button(store.t(.saveImageAs)) {
                store.saveImageToDisk(item)
            }
        }

        if item.type == .svg {
            Menu(store.t(.dataURITitle)) {
                ForEach(DataURIFormat.allCases) { format in
                    Button(store.t(format.l10nKey)) {
                        store.copyAsDataURI(item, format: format)
                    }
                }
            }
        }

        if item.type == .link,
           let raw = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: raw) {
            Button(store.t(.openInBrowser)) {
                NSWorkspace.shared.open(url)
            }
            if let cleaned = SmartDataDetector.stripTrackingParameters(from: raw) {
                Button(store.t(.copyCleanURL)) {
                    store.copyRawValue(cleaned, label: store.t(.copied))
                }
            }
            if let host = url.host {
                Button(store.t(.copyDomain)) {
                    store.copyRawValue(host, label: store.t(.copied))
                }
            }
        }

        if item.type == .file, let path = item.filePaths?.first {
            Button(store.t(.revealInFinder)) {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
        }

        Divider()

        Button(store.t(.delete), role: .destructive) {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                store.deleteClip(item)
            }
        }
    }
}

private struct CardFooterIconButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let systemName: String
    let tint: Color
    var hoverTint: Color? = nil
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    private var activeColor: Color {
        if isHovering, let hoverTint {
            return hoverTint
        }
        return tint
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(activeColor)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovering ? Color.primary.opacity(0.09) : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { hovering in
            if isHovering != hovering {
                isHovering = hovering
            }
        }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

private struct ColorCardCopyChip: View {
    let label: String
    let value: String
    let fg: Color
    let copyHelpPrefix: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    @State private var didCopy = false
    @State private var copyToken = 0

    var body: some View {
        Button {
            action()
            copyToken += 1
            let expected = copyToken
            withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
                didCopy = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        } label: {
            HStack(spacing: 2.5) {
                if didCopy {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .transition(KlipraMotion.scaleFade(scale: 0.85, reduceMotion: reduceMotion))
                }
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(fg.opacity(didCopy ? 0.30 : (isHovering ? 0.25 : 0.16)))
            )
            .overlay(
                Capsule()
                    .strokeBorder(fg.opacity(isHovering || didCopy ? 0.36 : 0.20), lineWidth: 0.6)
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
        .help("\(copyHelpPrefix) \(value)")
        .accessibilityLabel("\(copyHelpPrefix) \(value)")
    }
}

private struct SmartCopyChipButton: View {
    let icon: String?
    let text: String
    let tooltip: String
    var baseOpacity: Double = 0.065
    var verticalPadding: CGFloat = 3
    var weight: Font.Weight = .medium
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    @State private var didCopy = false
    @State private var copyToken = 0

    var body: some View {
        Button {
            action()
            copyToken += 1
            let expected = copyToken
            withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
                didCopy = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.iconMorph(reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                if didCopy {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                        .transition(KlipraMotion.scaleFade(scale: 0.85, reduceMotion: reduceMotion))
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(isHovering ? 0.78 : 0.55))
                        .transition(.opacity)
                }
                Text(text)
                    .font(.system(size: 10, weight: weight, design: .monospaced))
                    .foregroundStyle(didCopy ? Color(nsColor: .systemGreen) : .primary.opacity(isHovering ? 0.96 : 0.85))
                    .lineLimit(1)
            }
            .contentTransition(.symbolEffect(.replace))
            .padding(.horizontal, 7)
            .padding(.vertical, verticalPadding)
            .background(
                (didCopy ? Color(nsColor: .systemGreen).opacity(0.14) : Color.primary.opacity(isHovering ? baseOpacity + 0.055 : baseOpacity)),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        didCopy ? Color(nsColor: .systemGreen).opacity(0.35) : Color.primary.opacity(isHovering ? 0.14 : 0.0),
                        lineWidth: 0.6
                    )
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

/// Cached language + line count for `.code` cards, keyed by clip ID + contentHash so long 500 KB
/// code clips are never re-scanned or re-hashed twice per SwiftUI render.
@MainActor
private enum ClipCodeCardCache {
    struct Metadata {
        let language: String
        let lineCount: Int
    }

    private static var entries: [String: Metadata] = [:]
    private static let maxEntries = 256

    static func metadata(for item: ClipItem) -> Metadata {
        let key = "\(item.id.uuidString)|\(item.contentHash)"
        if let hit = entries[key] { return hit }
        let raw = item.textContent ?? ""
        let meta = Metadata(
            language: SyntaxHighlighter.detectLanguage(raw),
            lineCount: SmartDataDetector.lineCount(of: raw)
        )
        if entries.count >= maxEntries { entries.removeAll(keepingCapacity: true) }
        entries[key] = meta
        return meta
    }
}

/// Remembers the modifier keys held at the most recent left mouse-down inside Klipra, for tap handlers that run
/// after SwiftUI's double-click wait. One app-wide local monitor, installed on first use and never removed.
@MainActor
enum MouseDownModifierRecorder {
    private static var monitor: Any?
    private static var lastFlags: NSEvent.ModifierFlags = []

    static var modifiersAtLastMouseDown: NSEvent.ModifierFlags {
        installIfNeeded()
        return lastFlags
    }

    static func installIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            lastFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            return event
        }
    }
}
