import AppKit
import SwiftUI

struct ClipPreviewOverlay: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    let item: ClipItem
    let onClose: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    @State private var editedTitle: String = ""
    @State private var editedText: String = ""
    @State private var isEditingText: Bool = false
    @State private var showSVGSource: Bool = false
    @State private var showMarkdownRendered: Bool = false
    @State private var showQRCodePopover: Bool = false
    @State private var showDataURIPopover: Bool = false
    @State private var imageZoom: CGFloat = 1.0
    /// Full-size image decoded off the main thread, tagged with its filename so a stale result never shows for another clip.
    @State private var loadedFullImage: (filename: String, image: NSImage)?
    @State private var fullImageLoadFinishedFor: String?
    @State private var extractedPalette: [ParsedColor] = []
    @State private var newTagText: String = ""
    @State private var copiedCodeFeedback: Bool = false
    @State private var copiedHeroHexFeedback: Bool = false
    @State private var copiedCodeToken: Int = 0
    @State private var copiedHeroHexToken: Int = 0
    @State private var isHoveringTitle: Bool = false
    @State private var editorFocusToken: Int = 0
    @FocusState private var isTitleFocused: Bool
    @FocusState private var isTagFieldFocused: Bool
    @FocusState private var isTextEditorFocused: Bool

    private var parsedColor: ParsedColor? {
        guard item.type == .color, let raw = item.colorHex ?? item.textContent else { return nil }
        return ParsedColor.parse(raw)
    }

    private var qrSourceText: String? {
        guard [.link, .text, .color, .code].contains(item.type) else { return nil }
        let raw = (item.colorHex ?? item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw.count <= 1500 else { return nil }
        return raw
    }

    private var currentPositionInfo: (index: Int, total: Int)? {
        let list = store.filteredClips
        guard let idx = list.firstIndex(where: { $0.id == item.id }) else { return nil }
        return (idx + 1, list.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 9) {
                Image(systemName: item.type.systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))

                TextField(store.t(.addCustomTitlePlaceholder), text: $editedTitle)
                    .textFieldStyle(.plain)
                    .focused($isTitleFocused)
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isTitleFocused ? 0.08 : (isHoveringTitle ? 0.05 : 0.0)))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(isTitleFocused ? Color.accentColor.opacity(0.60) : Color.primary.opacity(isHoveringTitle ? 0.12 : 0.0), lineWidth: 0.8)
                    )
                    .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringTitle)
                    .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isTitleFocused)
                    .onHover { isHoveringTitle = $0 }
                    .onSubmit {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.updateClipTitle(editedTitle, for: item.id)
                        isTitleFocused = false
                    }

                Spacer()

                // Prev / Next Quick Look navigation
                if let pos = currentPositionInfo, pos.total > 1 {
                    HStack(spacing: 3) {
                        PreviewNavChevronButton(systemName: "chevron.left", isEnabled: pos.index > 1, tooltip: "\(store.t(.hintNavigate)) ←") {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            navigatePreview(by: -1)
                        }

                        Text("\(pos.index) / \(pos.total)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .contentTransition(.numericText())
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 40)

                        PreviewNavChevronButton(systemName: "chevron.right", isEnabled: pos.index < pos.total, tooltip: "\(store.t(.hintNavigate)) →") {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            navigatePreview(by: 1)
                        }
                    }
                }

                Text(item.localizedRelativeTimestamp(in: store.language))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.togglePin(item)
                    }
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .foregroundStyle(item.isPinned ? .orange : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("\(store.t(item.isPinned ? .unpin : .pinToTop)) (\(store.settings.shortcuts.pinClip.compactKeys))")
                .accessibilityLabel(store.t(item.isPinned ? .unpin : .pinToTop))
                .accessibilityAddTraits(item.isPinned ? .isSelected : [])

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(item)
                } label: {
                    Label(store.t(.paste), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(store.t(.close))
            }
            .padding(14)
            .background(Color.primary.opacity(0.025))

            Divider().opacity(0.55)

            // Main content preview (Zero-Jitter: fixed frame + instant swap, no crossfade blur during key repeat)
            previewContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.55)

            // Bottom collections & metadata bar
            HStack(spacing: 8) {
                Text(store.t(.collectionsLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(store.collections) { col in
                            let selected = item.collectionIDs.contains(col.id)
                            PreviewCollectionToggleChip(
                                name: col.name,
                                icon: col.icon,
                                accent: col.accentColor,
                                isSelected: selected
                            ) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                    store.toggleCollection(col.id, for: item.id)
                                }
                            }
                        }
                    }
                    .padding(.trailing, 12)
                }
                .klipraHorizontalEdgeFade(trailing: 14)

                Spacer()

                // Inline #tags editor
                HStack(spacing: 4) {
                    ForEach(item.tags, id: \.self) { tag in
                        HStack(spacing: 3) {
                            Text("#\(tag)")
                                .font(.system(size: 10, weight: .semibold))
                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                    store.removeTag(tag, from: item.id)
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 7.5, weight: .bold))
                                    .padding(2)
                                    .contentShape(Circle())
                                    .klipraHoverEffect(circleTint: Color.accentColor.opacity(0.20))
                            }
                            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.86))
                            .help(store.t(.delete))
                            .accessibilityLabel("\(store.t(.delete)) #\(tag)")
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 0.6))
                        .foregroundStyle(Color.accentColor)
                        .transition(KlipraMotion.scaleFade(scale: 0.84, reduceMotion: reduceMotion))
                    }

                    TextField(store.t(.addTagPlaceholder), text: $newTagText)
                        .textFieldStyle(.plain)
                        .focused($isTagFieldFocused)
                        .font(.system(size: 10.5))
                        .frame(width: isTagFieldFocused || !newTagText.isEmpty ? 88 : 66)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.primary.opacity(isTagFieldFocused ? 0.095 : 0.06), in: Capsule())
                        .overlay(
                            Capsule().strokeBorder(
                                isTagFieldFocused ? Color.accentColor.opacity(0.72) : Color.primary.opacity(0.08),
                                lineWidth: isTagFieldFocused ? 1.0 : 0.6
                            )
                        )
                        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: isTagFieldFocused)
                        .onSubmit {
                            let trimmed = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                store.addTag(trimmed, to: item.id)
                            }
                            newTagText = ""
                        }
                }
                .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: item.tags)

                if let app = item.sourceAppName {
                    Text(store.tf(.fromAppFormat, app))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                KlipraTheme.panelBackdropTint(isDark: isDark, reduceTransparency: reduceTransparency)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: KlipraTheme.Radius.preview, style: .continuous))
        .overlay(KlipraGlassRimOverlay(cornerRadius: KlipraTheme.Radius.preview, lineWidth: 0.9))
        .overlay(
            RoundedRectangle(cornerRadius: KlipraTheme.Radius.preview, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorSchemeContrast == .increased ? 0.30 : (isDark ? 0.11 : 0.08)),
                    lineWidth: colorSchemeContrast == .increased ? 1.1 : 0.75
                )
        )
        .onAppear {
            editedTitle = item.title ?? ""
            editedText = item.textContent ?? ""
            imageZoom = 1.0
            loadDominantPaletteIfNeeded()
        }
        .onChange(of: item.id) { _, _ in
            editorFocusToken += 1
            copiedCodeToken += 1
            copiedHeroHexToken += 1
            editedTitle = item.title ?? ""
            editedText = item.textContent ?? ""
            isEditingText = false
            showSVGSource = false
            showQRCodePopover = false
            showDataURIPopover = false
            showMarkdownRendered = false
            imageZoom = 1.0
            newTagText = ""
            copiedCodeFeedback = false
            copiedHeroHexFeedback = false
            loadDominantPaletteIfNeeded()
        }
        .onChange(of: store.previewZoomEvent?.id) { _, _ in
            guard let delta = store.previewZoomEvent?.delta else { return }
            if delta == 0 {
                imageZoom = 1.0
            } else {
                imageZoom = max(0.5, min(3.0, imageZoom + delta))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: QuickPreviewPanelController.cancelEditingNotification)) { _ in
            if isEditingText {
                editedText = item.textContent ?? ""
                isEditingText = false
            }
            editedTitle = item.title ?? ""
            newTagText = ""
        }
        .onDisappear {
            editorFocusToken += 1
            copiedCodeToken += 1
            copiedHeroHexToken += 1
            copiedCodeFeedback = false
            copiedHeroHexFeedback = false
            isHoveringTitle = false
            if editedTitle != (item.title ?? "") {
                store.updateClipTitle(editedTitle, for: item.id)
            }
            if isEditingText && editedText != (item.textContent ?? "") {
                store.updateClipText(editedText, for: item.id)
            }
        }
    }

    private func navigatePreview(by delta: Int) {
        if editedTitle != (item.title ?? "") {
            store.updateClipTitle(editedTitle, for: item.id)
        }
        if isEditingText && editedText != (item.textContent ?? "") {
            store.updateClipText(editedText, for: item.id)
            isEditingText = false
        }
        store.moveSelection(by: delta)
        store.previewClipID = store.selectedClipID
    }

    /// Full-size image for the preview if it is ready (decoded by the background task or already in memory).
    /// Never reads from disk, so rendering the body stays cheap.
    private func fullImageForPreview(_ item: ClipItem) -> NSImage? {
        guard let filename = item.imageFilename else { return nil }
        if let loaded = loadedFullImage, loaded.filename == filename {
            return loaded.image
        }
        return store.storage.cachedImage(filename: filename)
    }

    private func loadFullImageInBackground(filename: String?) async {
        guard let filename else { return }
        if loadedFullImage?.filename == filename { return }
        let image = await store.storage.loadImageAsync(filename: filename)
        guard !Task.isCancelled else { return }
        loadedFullImage = image.map { (filename, $0) }
        fullImageLoadFinishedFor = filename
    }

    private func loadDominantPaletteIfNeeded() {
        guard (item.type == .image || item.type == .screenshot),
              let filename = item.imageFilename else {
            if !extractedPalette.isEmpty { extractedPalette = [] }
            return
        }
        let url = store.storage.imageURL(for: filename)
        if let cached = MediaUtilities.cachedDominantColors(from: url, maxColors: 5) {
            extractedPalette = cached
            return
        }
        if !extractedPalette.isEmpty { extractedPalette = [] }
        let targetID = item.id
        DispatchQueue.global(qos: .utility).async {
            let colors = MediaUtilities.extractDominantColors(from: url, maxColors: 5)
            DispatchQueue.main.async {
                if self.item.id == targetID {
                    self.extractedPalette = colors
                }
            }
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        switch item.type {
        case .image, .screenshot:
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    let imageFileSize: String? = item.imageFilename.flatMap {
                        MediaUtilities.formattedFileSize(at: store.storage.imageURL(for: $0))
                    }
                    if item.resolutionText != nil || imageFileSize != nil {
                        let metaText = [item.resolutionText, imageFileSize].compactMap { $0 }.joined(separator: " · ")
                        Text(metaText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    // Zoom Controls
                    HStack(spacing: 3) {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                imageZoom = max(0.5, imageZoom - 0.25)
                            }
                        } label: {
                            Image(systemName: "minus.magnifyingglass")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(imageZoom <= 0.51)
                        .help("⌘-")
                        .accessibilityLabel("−25%")

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                imageZoom = 1.0
                            }
                        } label: {
                            Text(imageZoom == 1.0 ? store.t(.fitToWindow) : "\(Int(imageZoom * 100))%")
                                .contentTransition(.numericText())
                                .monospacedDigit()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("\(store.t(.fitToWindow)) (⌘0)")
                        .accessibilityLabel(store.t(.fitToWindow))

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                imageZoom = min(3.0, imageZoom + 0.25)
                            }
                        } label: {
                            Image(systemName: "plus.magnifyingglass")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("⌘+")
                        .accessibilityLabel("+25%")
                        .disabled(imageZoom >= 2.99)
                    }

                    Spacer()

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyImageScaled(item, scale: 0.5)
                    } label: {
                        Text("1×")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.t(.copyRetina1x))
                    .accessibilityLabel(store.t(.copyRetina1x))

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyImageAsJPEG(item)
                    } label: {
                        Text("JPG")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.t(.copyJPEG))
                    .accessibilityLabel(store.t(.copyJPEG))

                    Menu {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyImageRotated90(item)
                        } label: {
                            Label(store.t(.rotateImage90), systemImage: "rotate.right")
                        }

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyImageGrayscale(item)
                        } label: {
                            Label(store.t(.copyGrayscaleImage), systemImage: "circle.lefthalf.filled")
                        }

                        Divider()

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyImageFlipped(item, horizontal: true)
                        } label: {
                            Label(store.t(.flipImageHorizontal), systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        }

                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyImageFlipped(item, horizontal: false)
                        } label: {
                            Label(store.t(.flipImageVertical), systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11))
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)
                    .fixedSize()
                    .help(store.t(.imageMoreTools))
                    .accessibilityLabel(store.t(.imageMoreTools))

                    Button {
                        store.rerunOCR(for: item)
                    } label: {
                        Label(store.t(.rerunOCR), systemImage: "text.viewfinder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        showDataURIPopover = true
                    } label: {
                        Label(store.t(.dataURITitle), systemImage: "curlybraces")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .popover(isPresented: $showDataURIPopover) {
                        DataURIPopoverView(item: item)
                            .environmentObject(store)
                    }

                    if let filename = item.imageFilename {
                        Button {
                            let fileURL = store.storage.imageURL(for: filename).absoluteString
                            let md = "![\(item.displayTitle)](\(fileURL))"
                            store.copyRawValue(md, label: "Markdown")
                        } label: {
                            Image(systemName: "doc.richtext")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(store.t(.copyMarkdownImage))
                        .accessibilityLabel(store.t(.copyMarkdownImage))
                    }

                    Button {
                        store.saveImageToDisk(item)
                    } label: {
                        Label(store.t(.saveImageAs), systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                Divider().opacity(0.45)

                HStack(spacing: 0) {
                    ZStack {
                        CheckerboardBackground(squareSize: 12)
                        if let full = fullImageForPreview(item) {
                            if imageZoom <= 1.01 {
                                Image(nsImage: full)
                                    .resizable()
                                    .scaledToFit()
                                    .scaleEffect(imageZoom)
                                    .padding(14)
                            } else {
                                ScrollView([.horizontal, .vertical]) {
                                    Image(nsImage: full)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(
                                            width: max(420, full.size.width * 0.5) * imageZoom,
                                            height: max(280, full.size.height * 0.5) * imageZoom
                                        )
                                        .padding(16)
                                }
                            }
                        } else if let thumb = store.storage.cachedThumbnail(item: item) {
                            // Full image still decoding in the background: show the cached thumbnail without disk I/O.
                            Image(nsImage: thumb)
                                .resizable()
                                .scaledToFit()
                                .padding(14)
                        } else if item.imageFilename != nil && fullImageLoadFinishedFor != item.imageFilename {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "photo.badge.exclamationmark")
                                    .font(.system(size: 34, weight: .light))
                                    .foregroundStyle(.secondary)
                                Text(item.displayTitle)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(20)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .task(id: item.imageFilename) {
                        await loadFullImageInBackground(filename: item.imageFilename)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            imageZoom = imageZoom > 1.05 ? 1.0 : 2.0
                        }
                    }
                    .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: imageZoom)
                    .overlay(alignment: .bottomLeading) {
                        if !extractedPalette.isEmpty {
                            HStack(spacing: 5) {
                                Text(store.t(.dominantPaletteLabel))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                ForEach(Array(extractedPalette.enumerated()), id: \.offset) { _, swatch in
                                    HoverSwatchCircle(color: swatch.swiftUIColor, hex: swatch.hexString, size: 17, borderColor: .white.opacity(0.8)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(swatch.hexString, label: "HEX")
                                    }
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.68), in: Capsule())
                            .padding(10)
                        }
                    }

                    if let ocr = item.ocrText, !ocr.isEmpty {
                        Divider().opacity(0.5)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label(store.t(.recognizedTextOCR), systemImage: "text.viewfinder")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Spacer()
                                Button(store.t(.copy)) {
                                    store.copyRawValue(ocr, label: "OCR")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }

                            ScrollView {
                                Text(ocr)
                                    .font(.system(size: 12))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(12)
                        .frame(width: 245)
                        .background(Color.primary.opacity(0.025))
                    }
                }
            }

        case .color:
            let color = parsedColor ?? ParsedColor(red: 0.4, green: 0.4, blue: 0.9, alpha: 1)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ZStack {
                        color.swiftUIColor
                        VStack(spacing: 8) {
                            Button {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                store.copyRawValue(color.hexString, label: "HEX")
                                copiedHeroHexToken += 1
                                let expected = copiedHeroHexToken
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    copiedHeroHexFeedback = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                    guard copiedHeroHexToken == expected else { return }
                                    withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                        copiedHeroHexFeedback = false
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(copiedHeroHexFeedback ? store.t(.copied) : color.hexString)
                                        .font(.system(size: copiedHeroHexFeedback ? 22 : 30, weight: .bold, design: .monospaced))
                                        .monospacedDigit()
                                    if copiedHeroHexFeedback {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 20, weight: .bold))
                                    }
                                }
                                .foregroundStyle(color.isLight ? .black.opacity(0.85) : .white)
                                .contentTransition(.numericText())
                            }
                            .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.97))
                            .klipraHoverEffect(idleOpacity: 0.94, hoverOpacity: 1.0, brightness: 0.04)
                            .help(store.t(.copy))
                            .accessibilityLabel("\(store.t(.copy)) \(color.hexString)")

                            // WCAG Contrast pills
                            HStack(spacing: 6) {
                                contrastBadge(label: "W", ratio: color.contrastAgainstWhite, sampleText: .white, swatch: color.swiftUIColor)
                                contrastBadge(label: "B", ratio: color.contrastAgainstBlack, sampleText: .black, swatch: color.swiftUIColor)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)

                    // 5-step Tint & Shade Harmony Strip
                    VStack(alignment: .leading, spacing: 5) {
                        Text(store.t(.shadePalette))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 5) {
                            ForEach(Array(color.shadePalette.enumerated()), id: \.offset) { idx, shade in
                                HoverShadeTile(color: shade.swiftUIColor, hex: shade.hexString, isCenter: idx == 2) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                    store.copyRawValue(shade.hexString, label: "HEX")
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.04))
                }
                .frame(width: 286)

                Divider().opacity(0.5)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(store.t(.colorFormats))
                                .font(.headline)
                            Spacer()
                            if let qrText = qrSourceText {
                                Button {
                                    showQRCodePopover = true
                                } label: {
                                    Label(store.t(.showQRCode), systemImage: "qrcode")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .popover(isPresented: $showQRCodePopover) {
                                    QRCodePopoverView(item: item, content: qrText)
                                        .environmentObject(store)
                                }
                            }
                        }

                        colorFormatRow(label: "HEX", value: color.hexString)
                        colorFormatRow(label: "RGB", value: color.rgbString)
                        colorFormatRow(label: "HSL", value: color.hslString)
                        colorFormatRow(label: "OKLCH", value: color.oklchString)
                        colorFormatRow(label: "CMYK", value: color.cmykString)
                        colorFormatRow(label: "CSS", value: color.cssVariableString)
                        colorFormatRow(label: "SwiftUI", value: color.swiftUIString)
                        colorFormatRow(label: "NSColor", value: color.nsColorString)
                        colorFormatRow(label: "UIColor", value: color.uiColorString)

                        // Tailwind nearest token + Color Harmony
                        HStack(spacing: 8) {
                            Text("\(store.t(.tailwindApproxLabel)): \(color.nearestTailwindName)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.primary.opacity(0.06), in: Capsule())

                            Spacer()

                            HStack(spacing: 4) {
                                Text(store.t(.colorHarmonyLabel))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                ForEach(Array(color.harmonyPalette.enumerated()), id: \.offset) { _, harmony in
                                    HoverSwatchCircle(color: harmony.swiftUIColor, hex: harmony.hexString, size: 16, borderColor: Color.primary.opacity(0.22)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(harmony.hexString, label: "HEX")
                                    }
                                }
                            }
                        }

                        // WCAG Contrast summary + Live Text Readability Cards
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(store.t(.wcagContrast)) · \(store.t(.contrastPreviewLabel))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                wcagDetailPill(title: "White #FFF", ratio: color.contrastAgainstWhite)
                                wcagDetailPill(title: "Black #000", ratio: color.contrastAgainstBlack)
                            }
                            HStack(spacing: 8) {
                                HStack(spacing: 5) {
                                    Text("Aa")
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                    Text("#FFFFFF")
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(color.swiftUIColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.7))

                                HStack(spacing: 5) {
                                    Text("Aa")
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                    Text("#000000")
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(color.swiftUIColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.7))
                            }
                        }
                        .padding(.top, 2)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        case .svg:
            let svgDims = MediaUtilities.extractSVGDimensions(from: item.textContent ?? "")
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $showSVGSource) {
                        Text(store.t(.svgRendered)).tag(false)
                        Text(store.t(.svgSource)).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                    if let svgDims {
                        Text(svgDims)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .help(store.t(.svgDimensionsLabel))
                            .accessibilityLabel("\(store.t(.svgDimensionsLabel)): \(svgDims)")
                    }
                    Spacer()
                    if let svgText = item.textContent, !svgText.isEmpty {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyRawValue(svgText, label: "SVG")
                            copiedCodeToken += 1
                            let expected = copiedCodeToken
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                copiedCodeFeedback = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                guard copiedCodeToken == expected else { return }
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    copiedCodeFeedback = false
                                }
                            }
                        } label: {
                            Label(
                                copiedCodeFeedback ? store.t(.copied) : store.t(.copy),
                                systemImage: copiedCodeFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                            .foregroundStyle(copiedCodeFeedback ? .green : .primary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Button {
                        showDataURIPopover = true
                    } label: {
                        Label(store.t(.dataURITitle), systemImage: "curlybraces")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .popover(isPresented: $showDataURIPopover) {
                        DataURIPopoverView(item: item)
                            .environmentObject(store)
                    }

                    Button {
                        store.exportSingleClipToFile(item)
                    } label: {
                        Label(store.t(.exportClipFile), systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)

                if showSVGSource {
                    ScrollView {
                        Text(SyntaxHighlighter.highlight(item.textContent ?? "", maxLines: 200))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    }
                } else {
                    ZStack {
                        CheckerboardBackground(squareSize: 12)
                        if let svg = item.textContent {
                            SVGPreviewView(svgMarkup: svg)
                                .padding(20)
                        }
                    }
                    .padding(12)
                }
            }

        case .code:
            let code = item.textContent ?? ""
            let codeInsights = PreviewCodeInsights.cached(for: item)
            let lang = codeInsights.language
            let lineCount = codeInsights.lineCount
            let codeCurl = codeInsights.parsedCurl

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(lang)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Text(store.tf(.linesCountFormat, lineCount))
                        .font(.system(size: 11, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)

                    Spacer()

                    if !code.isEmpty {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyRawValue(code, label: lang)
                            copiedCodeToken += 1
                            let expected = copiedCodeToken
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                copiedCodeFeedback = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                guard copiedCodeToken == expected else { return }
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    copiedCodeFeedback = false
                                }
                            }
                        } label: {
                            Label(
                                copiedCodeFeedback ? store.t(.copied) : store.t(.copy),
                                systemImage: copiedCodeFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                            .foregroundStyle(copiedCodeFeedback ? .green : .primary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if lang == "JSON" {
                        Button {
                            if let formatted = TextTransformer.transform(code, kind: .prettyJSON) {
                                store.updateClipText(formatted, for: item.id)
                            }
                        } label: {
                            Label(store.t(.formatJSON), systemImage: "text.alignleft")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if !code.isEmpty {
                        Menu {
                            ForEach(TextTransformKind.allCases.filter { $0.group == .casing }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(code, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    }
                                }
                            }
                            Divider()
                            ForEach(TextTransformKind.allCases.filter { $0.group == .lines }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(code, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    }
                                }
                            }
                            Divider()
                            ForEach(TextTransformKind.allCases.filter { $0.group == .developer }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(code, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    } else {
                                        store.showToast(store.t(.toastTransformFailed))
                                    }
                                }
                            }
                        } label: {
                            Label(store.t(.transformAndPaste), systemImage: "wand.and.stars")
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)
                        .fixedSize()
                    }

                    if let qrText = qrSourceText {
                        Button {
                            showQRCodePopover = true
                        } label: {
                            Label(store.t(.showQRCode), systemImage: "qrcode")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .popover(isPresented: $showQRCodePopover) {
                            QRCodePopoverView(item: item, content: qrText)
                                .environmentObject(store)
                        }
                    }

                    Button {
                        store.exportSingleClipToFile(item)
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.t(.exportClipFile))
                    .accessibilityLabel(store.t(.exportClipFile))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                Divider().opacity(0.45)

                if let curl = codeCurl {
                    HStack(spacing: 8) {
                        Label(store.t(.curlRequestTitle), systemImage: "terminal")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(curl.method)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                        Text(curl.url)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if curl.headerCount > 0 {
                            Text(store.tf(.curlHeadersCountFormat, curl.headerCount))
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(store.t(.copy)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyRawValue(curl.url, label: "URL")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.primary.opacity(0.035))
                    Divider().opacity(0.35)
                }

                ScrollView([.vertical, .horizontal]) {
                    HStack(alignment: .top, spacing: 12) {
                        // Line numbers gutter
                        LazyVStack(alignment: .trailing, spacing: 0) {
                            ForEach(1...min(lineCount, 400), id: \.self) { lineNum in
                                Text("\(lineNum)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary.opacity(0.5))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.top, 14)
                        .padding(.leading, 12)
                        .frame(minWidth: lineCount >= 100 ? 34 : 24, alignment: .trailing)

                        Divider().opacity(0.35)

                        Text(codeInsights.highlightedCode)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                            .padding(.trailing, 16)
                    }
                }
            }

        case .file:
            List(item.filePaths ?? [], id: \.self) { path in
                let url = URL(fileURLWithPath: path)
                let sizeLabel = MediaUtilities.formattedFileSize(at: url)
                HStack(spacing: 10) {
                    Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                        .resizable()
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(url.lastPathComponent)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if let sizeLabel {
                                Text(sizeLabel)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                        }
                        Text(path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue(path, label: store.t(.copied))
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.t(.copy))
                    .accessibilityLabel(store.t(.copy))

                    Button(store.t(.reveal)) {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 3)
            }

        case .link, .text:
            let rawText = item.textContent ?? ""
            // All detectors run once per clip content, not on every render (title hover, typing in the editor).
            let insights = PreviewTextInsights.cached(for: item, language: store.language)
            let cleanedURL = insights.cleanedURL
            let queryParams = insights.queryParams
            let decodedTimestamp = insights.decodedTimestamp
            let decodedJWT = insights.decodedJWT
            let decodedBase64 = insights.decodedBase64
            let decodedCron = insights.decodedCron
            let detectedIP = insights.detectedIP
            let detectedUUID = insights.detectedUUID
            let mathResult = insights.mathResult
            let parsedCurl = insights.parsedCurl
            let hasTemplate = insights.hasTemplate
            let isMarkdown = insights.isMarkdown
            let byteSize = insights.byteSize
            let extractedURLs = insights.extractedURLs
            let extractedEmails = insights.extractedEmails
            let extractedColors = insights.extractedColors
            let hasExtractableEntities = !extractedURLs.isEmpty || !extractedEmails.isEmpty || !extractedColors.isEmpty

            VStack(spacing: 8) {
                HStack {
                    if isMarkdown && !isEditingText {
                        Picker("", selection: $showMarkdownRendered) {
                            Text(store.t(.markdownRaw)).tag(false)
                            Text(store.t(.markdownRendered)).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }

                    if item.type == .link,
                       let url = URL(string: rawText.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        let isHTTPS = url.scheme?.lowercased() == "https"
                        HStack(spacing: 4) {
                            Image(systemName: isHTTPS ? "lock.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .contentTransition(.symbolEffect(.replace))
                            Text(store.t(isHTTPS ? .secureHTTPSBadge : .insecureHTTPBadge))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(isHTTPS ? (Color(hex: "#10B981") ?? .green) : .orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            (isHTTPS ? (Color(hex: "#10B981") ?? .green) : Color.orange).opacity(0.14),
                            in: Capsule()
                        )

                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label(store.t(.openInBrowser), systemImage: "safari")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if let cleanedURL {
                        Button {
                            store.copyRawValue(cleanedURL, label: store.t(.copied))
                        } label: {
                            Label(store.t(.copyCleanURL), systemImage: "sparkles")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if hasExtractableEntities && !isEditingText {
                        Menu {
                            if !extractedURLs.isEmpty {
                                Button(store.tf(.extractURLsFormat, extractedURLs.count)) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                    store.copyRawValue(extractedURLs.joined(separator: "\n"), label: "URL")
                                }
                            }
                            if !extractedEmails.isEmpty {
                                Button(store.tf(.extractEmailsFormat, extractedEmails.count)) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                    store.copyRawValue(extractedEmails.joined(separator: "\n"), label: "Email")
                                }
                            }
                            if !extractedColors.isEmpty {
                                Button(store.tf(.extractColorsFormat, extractedColors.count)) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                    store.copyRawValue(extractedColors.joined(separator: "\n"), label: "HEX")
                                }
                            }
                        } label: {
                            Label(store.t(.extractEntitiesTitle), systemImage: "wand.and.rays")
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)
                        .fixedSize()
                    }

                    if !isEditingText && !rawText.isEmpty {
                        Menu {
                            ForEach(TextTransformKind.allCases.filter { $0.group == .casing }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(rawText, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    }
                                }
                            }
                            Divider()
                            ForEach(TextTransformKind.allCases.filter { $0.group == .lines }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(rawText, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    }
                                }
                            }
                            Divider()
                            ForEach(TextTransformKind.allCases.filter { $0.group == .developer }) { kind in
                                Button(store.t(kind.l10nKey)) {
                                    if let out = TextTransformer.transform(rawText, kind: kind) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(out, label: store.t(kind.l10nKey))
                                    } else {
                                        store.showToast(store.t(.toastTransformFailed))
                                    }
                                }
                            }
                        } label: {
                            Label(store.t(.transformAndPaste), systemImage: "wand.and.stars")
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)
                        .fixedSize()
                    }

                    if let qrText = qrSourceText {
                        Button {
                            showQRCodePopover = true
                        } label: {
                            Label(store.t(.showQRCode), systemImage: "qrcode")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .popover(isPresented: $showQRCodePopover) {
                            QRCodePopoverView(item: item, content: qrText)
                                .environmentObject(store)
                        }
                    }

                    Spacer()
                    if !isEditingText && !rawText.isEmpty {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.copyRawValue(rawText, label: store.t(.copied))
                            copiedCodeToken += 1
                            let expected = copiedCodeToken
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                copiedCodeFeedback = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                guard copiedCodeToken == expected else { return }
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    copiedCodeFeedback = false
                                }
                            }
                        } label: {
                            Label(
                                copiedCodeFeedback ? store.t(.copied) : store.t(.copy),
                                systemImage: copiedCodeFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                            .foregroundStyle(copiedCodeFeedback ? Color(nsColor: .systemGreen) : .primary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        store.exportSingleClipToFile(item)
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.t(.exportClipFile))
                    .accessibilityLabel(store.t(.exportClipFile))

                    if isEditingText {
                        Button(store.t(.cancel)) {
                            editedText = item.textContent ?? ""
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                isEditingText = false
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button(store.t(isEditingText ? .saveChanges : .editText)) {
                        if isEditingText {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            editorFocusToken += 1
                            store.updateClipText(editedText, for: item.id)
                            isEditingText = false
                        } else {
                            isEditingText = true
                            editorFocusToken += 1
                            let expected = editorFocusToken
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                guard editorFocusToken == expected && isEditingText else { return }
                                isTextEditorFocused = true
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)

                if isEditingText {
                    TextEditor(text: $editedText)
                        .focused($isTextEditorFocused)
                        .font(.system(size: 13))
                        .padding(10)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if showMarkdownRendered,
                               let renderedMD = insights.renderedMarkdown {
                                Text(renderedMD)
                                    .font(.system(size: 13.5))
                                    .lineSpacing(4)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(rawText)
                                    .font(.system(size: 13.5))
                                    .lineSpacing(3)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            if let ts = decodedTimestamp {
                                VStack(alignment: .leading, spacing: 8) {
                                    Label(store.t(.unixTimestampLabel), systemImage: "clock.badge.checkmark")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                    colorFormatRow(label: store.t(.localTimeLabel), value: ts.localFormatted)
                                    colorFormatRow(label: store.t(.utcTimeLabel), value: ts.iso8601UTC)
                                }
                                .padding(12)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let math = mathResult {
                                HStack(spacing: 8) {
                                    Label(store.t(.mathResultTitle), systemImage: "equal.circle")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text("= \(math.formatted)")
                                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Button(store.t(.copy)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(math.formatted, label: "=")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(11)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let curl = parsedCurl {
                                HStack(spacing: 8) {
                                    Label(store.t(.curlRequestTitle), systemImage: "terminal")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(curl.method)
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                    Text(curl.url)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    if curl.headerCount > 0 {
                                        Text(store.tf(.curlHeadersCountFormat, curl.headerCount))
                                            .font(.system(size: 10, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button(store.t(.copy)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(curl.url, label: "URL")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(11)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let cronDesc = decodedCron {
                                HStack(spacing: 8) {
                                    Label(store.t(.cronScheduleTitle), systemImage: "calendar.badge.clock")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(cronDesc)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Button(store.t(.copy)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(cronDesc, label: "Cron")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(11)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let ip = detectedIP {
                                HStack(spacing: 8) {
                                    Label(store.t(.ipAddressBadge), systemImage: "network")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(ip)
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    Spacer()
                                    Button(store.t(.copy)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(ip, label: "IP")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(10)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let uuid = detectedUUID {
                                HStack(spacing: 8) {
                                    Label(store.t(.uuidBadge), systemImage: "number.square")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(uuid.uppercased())
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    Spacer()
                                    Button(store.t(.copy)) {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                        store.copyRawValue(uuid.uppercased(), label: "UUID")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(10)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let jwt = decodedJWT {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Label(store.t(.jwtInspectorTitle), systemImage: "key.viewfinder")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                        if let alg = jwt.algorithm {
                                            Text(alg)
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.primary.opacity(0.08), in: Capsule())
                                        }
                                        if jwt.expiresAt != nil {
                                            Text(store.t(jwt.isExpired ? .jwtExpiredBadge : .jwtValidBadge))
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6.5)
                                                .padding(.vertical, 2)
                                                .background(jwt.isExpired ? Color.red : Color.green, in: Capsule())
                                        }
                                        Spacer()
                                        Button(store.t(.copy)) {
                                            store.copyRawValue(jwt.payloadJSON, label: "JWT Payload")
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    Text(store.t(.jwtHeaderLabel))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(SyntaxHighlighter.highlight(jwt.headerJSON, maxLines: 20))
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Text(store.t(.jwtPayloadLabel))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(SyntaxHighlighter.highlight(jwt.payloadJSON, maxLines: 40))
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .padding(12)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if let decoded = decodedBase64 {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Label(store.t(.base64DecodedTitle), systemImage: "curlybraces")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Button(store.t(.copy)) {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.copyRawValue(decoded, label: "Base64")
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    Text(decoded)
                                        .font(.system(size: 12, design: .monospaced))
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .padding(12)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if hasTemplate, let expanded = insights.templateExpansion {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Label(store.t(.templatePreviewTitle), systemImage: "curlybraces")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Button(store.t(.copy)) {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                            store.copyRawValue(expanded, label: store.t(.templateBadge))
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    Text(expanded)
                                        .font(.system(size: 12.5))
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .padding(12)
                                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.7))
                            }

                            if !queryParams.isEmpty {
                                VStack(alignment: .leading, spacing: 7) {
                                    Label(store.t(.queryParamsLabel), systemImage: "list.bullet.rectangle")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.secondary)

                                    ForEach(queryParams) { pair in
                                        HStack(spacing: 8) {
                                            Text(pair.name)
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .foregroundStyle(pair.isTrackingParam ? .orange : .primary)
                                            if pair.isTrackingParam {
                                                Text(store.t(.trackingParamTag))
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(.orange)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1.5)
                                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                            }
                                            Text(pair.value)
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer()
                                            Button(store.t(.copy)) {
                                                store.copyRawValue(pair.value, label: pair.name)
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(14)
                    }

                    // Compact Text Stats Bar (with CJK-aware Reading Time & Secret Category Pill)
                    let metrics = insights.metrics
                    let secretCat = insights.secretCategory
                    HStack(spacing: 8) {
                        Text(store.tf(.textStatsFormat, metrics.characterCount, metrics.wordCount, metrics.lineCount, byteSize))
                            .font(.system(size: 10, design: .monospaced))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.secondary)
                        if metrics.estimatedReadingMinutes > 0 {
                            Text("· \(store.tf(.readingTimeFormat, metrics.estimatedReadingMinutes))")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let secretCat {
                            HStack(spacing: 4) {
                                Image(systemName: "lock.shield.fill")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(secretCat)
                                    .font(.system(size: 9.5, weight: .bold))
                            }
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                }
            }
        }
    }

    private func contrastBadge(label: String, ratio: Double, sampleText: Color, swatch: Color) -> some View {
        let grade = ratio >= 7.0 ? "AAA" : (ratio >= 4.5 ? "AA" : "Low")
        return HStack(spacing: 4) {
            Text("Aa")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(sampleText)
            Text(String(format: "%.1f:1 %@", ratio, grade))
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(sampleText.opacity(0.9))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(swatch.opacity(0.25))
        .background(sampleText == .white ? Color.black.opacity(0.22) : Color.white.opacity(0.28), in: Capsule())
    }

    private func wcagDetailPill(title: String, ratio: Double) -> some View {
        let passesAA = ratio >= 4.5
        let passesAAA = ratio >= 7.0
        return HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
            Text(String(format: "%.2f:1", ratio))
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            Text(passesAAA ? "AAA" : (passesAA ? "AA" : "Fail"))
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(passesAA ? .white : .secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(passesAA ? Color.green : Color.primary.opacity(0.1), in: Capsule())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func colorFormatRow(label: String, value: String) -> some View {
        CopyableFormatRow(
            label: label,
            value: value,
            copyTitle: store.t(.copy),
            copiedTitle: store.t(.copied)
        ) {
            store.copyRawValue(value, label: label)
        }
    }
}

private struct CopyableFormatRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: String
    let value: String
    let copyTitle: String
    let copiedTitle: String
    let onCopy: () -> Void

    @State private var isHovering = false
    @State private var didCopy = false
    @State private var copyToken = 0

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(isHovering ? .primary : .secondary)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
            Spacer()
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                onCopy()
                copyToken += 1
                let expected = copyToken
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    didCopy = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    guard copyToken == expected else { return }
                    withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                        didCopy = false
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    if didCopy {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                    }
                    Text(didCopy ? copiedTitle : copyTitle)
                }
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(didCopy ? .green : .primary)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.085) : Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    didCopy ? Color.green.opacity(0.35) : (isHovering ? Color.primary.opacity(0.12) : Color.clear),
                    lineWidth: 0.8
                )
        )
        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
    }
}

private struct PreviewNavChevronButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let systemName: String
    let isEnabled: Bool
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.primary.opacity(isEnabled ? (isHovering ? 1.0 : 0.80) : 0.35))
                .frame(width: 22, height: 22)
                .background(
                    Color.primary.opacity(isEnabled && isHovering ? 0.12 : 0.06),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isEnabled && isHovering ? 0.16 : 0.0), lineWidth: 0.7)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

private struct HoverSwatchCircle: View {
    let color: Color
    let hex: String
    let size: CGFloat
    let borderColor: Color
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
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                didCopy = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(borderColor, lineWidth: isHovering || didCopy ? 1.5 : 0.9))
                if didCopy {
                    Circle()
                        .fill(Color.black.opacity(0.38))
                        .frame(width: size, height: size)
                    Image(systemName: "checkmark")
                        .font(.system(size: max(7, size * 0.48), weight: .bold))
                        .foregroundStyle(.white)
                        .transition(KlipraMotion.scaleFade(scale: 0.72, reduceMotion: reduceMotion))
                }
            }
            .scaleEffect((isHovering && !reduceMotion) ? 1.09 : 1.0)
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
        .help(hex)
        .accessibilityLabel(hex)
    }
}

private struct HoverShadeTile: View {
    let color: Color
    let hex: String
    let isCenter: Bool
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
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                didCopy = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(color)
                    .frame(height: 30)
                if didCopy {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.black.opacity(0.32))
                        .frame(height: 30)
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .transition(KlipraMotion.scaleFade(scale: 0.72, reduceMotion: reduceMotion))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        isCenter ? Color.primary : (isHovering || didCopy ? Color.primary.opacity(0.45) : Color.primary.opacity(0.14)),
                        lineWidth: isCenter ? 1.6 : (isHovering || didCopy ? 1.1 : 0.7)
                    )
            )
            .scaleEffect((isHovering && !reduceMotion) ? 1.03 : 1.0)
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
        .help(hex)
        .accessibilityLabel(hex)
        .accessibilityAddTraits(isCenter ? .isSelected : [])
    }
}

private struct PreviewCollectionToggleChip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    let icon: String
    let accent: Color
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: isSelected ? "checkmark" : icon)
                    .font(.system(size: 10, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(name)
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isSelected ? accent.opacity(isHovering ? 0.28 : 0.22) : Color.primary.opacity(isHovering ? 0.11 : 0.06))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? accent : Color.primary.opacity(isHovering ? 0.16 : 0.0), lineWidth: isSelected ? 1 : 0.7)
            )
            .foregroundStyle(isSelected ? accent : .primary)
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Everything the Quick Preview derives from a text or link clip, computed once per clip content.
/// Keyed by clip ID + content hash (updated on every edit) + language, so a body re-render is a cache lookup.
private final class PreviewTextInsights {
    let cleanedURL: String?
    let queryParams: [URLQueryPair]
    let decodedTimestamp: DecodedTimestamp?
    let decodedJWT: DecodedJWT?
    let decodedBase64: String?
    let decodedCron: String?
    let detectedIP: String?
    let detectedUUID: String?
    let mathResult: MathEvaluationResult?
    let parsedCurl: ParsedCurlRequest?
    let hasTemplate: Bool
    /// Expanded once, so `{{uuid}}` / time tokens don't change on every re-render, and Copy copies what is shown.
    let templateExpansion: String?
    let isMarkdown: Bool
    private let rawTextForMarkdown: String
    private var cachedMarkdown: AttributedString??
    var renderedMarkdown: AttributedString? {
        if let cached = cachedMarkdown { return cached }
        // Cap synchronous Markdown parsing so huge 500KB documents never hitch the main thread.
        let sample = rawTextForMarkdown.utf8.count > 65_536
            ? String(rawTextForMarkdown.prefix(65_536))
            : rawTextForMarkdown
        let parsed = try? AttributedString(markdown: sample, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        cachedMarkdown = .some(parsed)
        return parsed
    }
    let byteSize: String
    let extractedURLs: [String]
    let extractedEmails: [String]
    let extractedColors: [String]
    let metrics: TextMetrics
    let secretCategory: String?

    private init(item: ClipItem, language: AppLanguage) {
        let rawText = item.textContent ?? ""
        let isLink = item.type == .link
        let isText = item.type == .text
        cleanedURL = isLink ? SmartDataDetector.stripTrackingParameters(from: rawText) : nil
        queryParams = isLink ? SmartDataDetector.queryParameters(for: rawText) : []
        decodedTimestamp = isText ? SmartDataDetector.detectUnixTimestamp(rawText) : nil
        decodedJWT = isText ? SmartDataDetector.decodeJWT(rawText) : nil
        decodedBase64 = isText ? SmartDataDetector.decodeBase64Text(rawText) : nil
        decodedCron = isText ? SmartDataDetector.describeCronExpression(rawText, language: language) : nil
        detectedIP = isText ? SmartDataDetector.detectIPAddress(rawText) : nil
        detectedUUID = isText ? SmartDataDetector.detectUUID(rawText) : nil
        mathResult = isText ? SmartDataDetector.evaluateSimpleMath(rawText) : nil
        parsedCurl = isText ? SmartDataDetector.parseCurlCommand(rawText) : nil
        hasTemplate = isText && SnippetTemplateEngine.containsTemplate(rawText)
        templateExpansion = hasTemplate ? SnippetTemplateEngine.expand(rawText) : nil
        isMarkdown = isText && SmartDataDetector.looksLikeMarkdown(rawText)
        rawTextForMarkdown = isMarkdown ? rawText : ""
        byteSize = ByteCountFormatter.string(fromByteCount: Int64(rawText.utf8.count), countStyle: .file)
        extractedURLs = isText ? SmartDataDetector.extractURLs(from: rawText) : []
        extractedEmails = isText ? SmartDataDetector.extractEmails(from: rawText) : []
        extractedColors = isText ? SmartDataDetector.extractHexColors(from: rawText) : []
        metrics = TextMetrics.analyze(rawText)
        secretCategory = SensitiveContentDetector.secretCategory(rawText)
    }

    private static let cache: NSCache<NSString, PreviewTextInsights> = {
        let cache = NSCache<NSString, PreviewTextInsights>()
        cache.countLimit = 32
        return cache
    }()

    static func cached(for item: ClipItem, language: AppLanguage) -> PreviewTextInsights {
        let key = "\(item.id.uuidString)|\(item.contentHash)|\(item.type.rawValue)|\(language.rawValue)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        let computed = PreviewTextInsights(item: item, language: language)
        cache.setObject(computed, forKey: key)
        return computed
    }
}

/// Cached code preview metadata + syntax-highlighted AttributedString, keyed by clip ID + contentHash.
private final class PreviewCodeInsights {
    let language: String
    let lineCount: Int
    let parsedCurl: ParsedCurlRequest?
    let highlightedCode: AttributedString

    private init(item: ClipItem) {
        let code = item.textContent ?? ""
        language = SyntaxHighlighter.detectLanguage(code)
        lineCount = SmartDataDetector.lineCount(of: code)
        parsedCurl = SmartDataDetector.parseCurlCommand(code)
        highlightedCode = SyntaxHighlighter.highlight(code, maxLines: 400)
    }

    private static let cache: NSCache<NSString, PreviewCodeInsights> = {
        let cache = NSCache<NSString, PreviewCodeInsights>()
        cache.countLimit = 24
        return cache
    }()

    static func cached(for item: ClipItem) -> PreviewCodeInsights {
        let key = "\(item.id.uuidString)|\(item.contentHash)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        let computed = PreviewCodeInsights(item: item)
        cache.setObject(computed, forKey: key)
        return computed
    }
}
