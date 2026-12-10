import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ClipCardView: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let isSelected: Bool
    let quickSlotNumber: Int?
    let onSelect: () -> Void
    let onPaste: () -> Void
    let onPreview: () -> Void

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
                        Color.black.opacity(0.45)
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(Color(nsColor: .systemGreen))
                    }
                    .transition(.opacity)
                }
            }
            .frame(
                width: store.settings.cardDensity.cardWidth,
                height: store.settings.cardDensity.cardHeight
            )
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.94))
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isMultiSelected ? Color.accentColor.opacity(0.05) : Color.clear)
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        (isSelected || isMultiSelected)
                            ? Color.accentColor
                            : (store.queuePosition(for: item.id) != nil
                                ? Color(nsColor: .systemGreen).opacity(0.75)
                                : (isHovered ? Color.primary.opacity(0.22) : Color.primary.opacity(0.10))),
                        lineWidth: (isSelected || isMultiSelected) ? 2.0 : (store.queuePosition(for: item.id) != nil ? 1.5 : 0.8)
                    )
            )
            .shadow(
                color: Color.black.opacity(isSelected ? 0.18 : (isHovered ? 0.14 : 0.08)),
                radius: isSelected ? 8 : (isHovered ? 6 : 3),
                y: isSelected ? 3 : 1.5
            )
        }
        .scaleEffect(showPasteFlash ? 0.98 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.easeOut(duration: 0.14), value: isMultiSelected)
        .animation(.easeOut(duration: 0.14), value: showPasteFlash)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2) {
            pasteFlashToken += 1
            let expected = pasteFlashToken
            withAnimation(.easeOut(duration: 0.14)) {
                showPasteFlash = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                guard pasteFlashToken == expected else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    showPasteFlash = false
                }
            }
            onPaste()
        }
        .onTapGesture(count: 1) {
            let flags = NSEvent.modifierFlags
            if flags.contains(.option) {
                store.toggleInPasteQueue(item)
            } else if flags.contains(.command) {
                store.toggleMultiSelect(item)
            } else if flags.contains(.shift) {
                store.rangeMultiSelect(to: item)
            } else {
                if !store.multiSelectedClipIDs.isEmpty {
                    store.clearMultiSelection()
                }
                onSelect()
            }
        }
        .onDrag {
            store.draggingClipID = item.id
            return dragItemProvider()
        }
        .contextMenu {
            contextMenuItems
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.type.localizedName(in: store.language)): \(item.displayTitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                    .background(Color(nsColor: .systemGreen), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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

            if let thumb = store.storage.loadThumbnail(item: item) {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: store.settings.cardDensity.cardWidth,
                        height: store.settings.cardDensity.cardHeight - 70
                    )
                    .clipped()
            } else {
                VStack(spacing: 6) {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text(store.t(.imageUnavailable))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                if let ocr = item.ocrText,
                   !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   ocr.localizedCaseInsensitiveContains(store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)) {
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
                let lang = SyntaxHighlighter.detectLanguage(raw)
                let lineCount = max(1, raw.components(separatedBy: .newlines).count)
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
                        Text(lang.uppercased())
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("\(lineCount)L")
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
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
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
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
        let host = parsed?.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? rawURL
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
        let icon = NSWorkspace.shared.icon(forFile: firstPath)
        let ext = firstURL.pathExtension.uppercased()
        let fileExists = !firstPath.isEmpty && FileManager.default.fileExists(atPath: firstPath)
        let fileSizeText: String? = {
            guard fileExists,
                  let attrs = try? FileManager.default.attributesOfItem(atPath: firstPath),
                  let size = attrs[.size] as? Int64, size > 0 else { return nil }
            return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        }()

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
                        .foregroundStyle(.secondary)
                }
            }

            Text(paths.count > 1 ? store.tf(.moreFilesFormat, paths.count - 1) : firstURL.deletingLastPathComponent().path)
                .font(.system(size: 10))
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
                let rawText = item.textContent ?? ""
                let trimmedText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                let detectedTimestamp = SmartDataDetector.detectUnixTimestamp(rawText)
                let hasTemplate = detectedTimestamp == nil && SnippetTemplateEngine.containsTemplate(rawText)
                let hasBase64 = detectedTimestamp == nil && !hasTemplate && SmartDataDetector.decodeBase64Text(rawText) != nil
                let detectedCron = (detectedTimestamp == nil && !hasTemplate && !hasBase64)
                    ? SmartDataDetector.describeCronExpression(rawText, language: store.language)
                    : nil
                let hasJWT = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil)
                    && SmartDataDetector.decodeJWT(rawText) != nil
                let detectedMath = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil && !hasJWT)
                    ? SmartDataDetector.evaluateSimpleMath(rawText)
                    : nil
                let detectedCurl = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil && !hasJWT && detectedMath == nil)
                    ? SmartDataDetector.parseCurlCommand(rawText)
                    : nil
                let hasSmartBadge = detectedTimestamp != nil || hasTemplate || hasBase64 || detectedCron != nil || hasJWT || detectedMath != nil || detectedCurl != nil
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
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue(ts.localFormatted, label: store.t(.localTimeLabel))
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(ts.localFormatted)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.85))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("\(store.t(.copy)) \(ts.localFormatted)")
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
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue(math.formatted, label: "=")
                    } label: {
                        HStack(spacing: 4) {
                            Text("= \(math.formatted)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.88))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("\(store.t(.copy)) \(math.formatted)")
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
                     ? SyntaxHighlighter.detectLanguage(item.textContent ?? "")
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

                    let inQueue = store.queuePosition(for: item.id) != nil
                    CardFooterIconButton(
                        systemName: inQueue ? "list.number" : "text.badge.plus",
                        tint: inQueue ? Color(nsColor: .systemGreen) : .secondary,
                        tooltip: "\(store.t(inQueue ? .removeFromQueue : .addToQueue)) (⌘E / ⌥Click)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.toggleInPasteQueue(item)
                    }

                    CardFooterIconButton(
                        systemName: "eye",
                        tint: .secondary,
                        tooltip: "\(store.t(.quickPreview)) (Space)"
                    ) {
                        onPreview()
                    }
                    .accessibilityLabel(store.t(.quickPreview))

                    CardFooterIconButton(
                        systemName: item.isPinned ? "pin.slash.fill" : "pin",
                        tint: item.isPinned ? Color.orange : .secondary,
                        tooltip: "\(store.t(item.isPinned ? .unpin : .pin)) (⌘P)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.togglePin(item)
                    }
                    .accessibilityLabel(store.t(item.isPinned ? .unpin : .pin))

                    CardFooterIconButton(
                        systemName: "trash",
                        tint: .secondary,
                        hoverTint: .red,
                        tooltip: "\(store.t(.delete)) (⌘⌫)"
                    ) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        store.deleteClip(item)
                    }
                    .accessibilityLabel(store.t(.delete))
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .trailing)))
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

    private func dragItemProvider() -> NSItemProvider {
        switch item.type {
        case .image, .screenshot:
            if let filename = item.imageFilename {
                let url = store.storage.imageURL(for: filename)
                if let provider = NSItemProvider(contentsOf: url) {
                    return provider
                }
            }
            return NSItemProvider(object: (item.ocrText ?? item.displayTitle) as NSString)

        case .file:
            if let path = item.filePaths?.first {
                let url = URL(fileURLWithPath: path)
                if let provider = NSItemProvider(contentsOf: url) {
                    return provider
                }
            }
            return NSItemProvider(object: item.displayTitle as NSString)

        case .color:
            return NSItemProvider(object: (item.colorHex ?? item.textContent ?? "") as NSString)

        case .text, .link, .code, .svg:
            return NSItemProvider(object: (item.textContent ?? "") as NSString)
        }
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
            store.togglePin(item)
        }

        Button(store.t(.duplicateClip)) {
            store.duplicateClip(item)
        }

        let inQueue = store.queuePosition(for: item.id) != nil
        Button(store.t(inQueue ? .removeFromQueue : .addToQueue)) {
            store.toggleInPasteQueue(item)
        }

        if let appName = item.sourceAppName, !appName.isEmpty {
            Button(store.tf(.filterByThisAppFormat, appName)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(.easeOut(duration: 0.16)) {
                    store.selectedSourceApp = appName
                }
            }
        }

        if isSensitiveSecret {
            Button(store.t(revealSecretInline ? .hideSecret : .revealSecret)) {
                revealSecretInline.toggle()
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
            store.deleteClip(item)
        }
    }
}

private struct CardFooterIconButton: View {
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
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovering ? Color.primary.opacity(0.09) : Color.clear)
                )
                .animation(.easeOut(duration: 0.10), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help(tooltip)
    }
}

private struct ColorCardCopyChip: View {
    let label: String
    let value: String
    let fg: Color
    let copyHelpPrefix: String
    let action: () -> Void

    @State private var isHovering = false
    @State private var didCopy = false
    @State private var copyToken = 0

    var body: some View {
        Button {
            action()
            copyToken += 1
            let expected = copyToken
            withAnimation(.easeOut(duration: 0.14)) {
                didCopy = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
                guard copyToken == expected else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    didCopy = false
                }
            }
        } label: {
            HStack(spacing: 2.5) {
                if didCopy {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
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
            .animation(.easeOut(duration: 0.10), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("\(copyHelpPrefix) \(value)")
    }
}
