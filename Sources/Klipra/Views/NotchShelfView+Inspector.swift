import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - In-Notch Quick Inspector Strip (Space Toggles Right Inside Notch!)

    func inlineQuickInspectorDrawer(for item: ClipItem) -> some View {
        let isSecret = store.settings.maskSensitiveTokens
            && (item.type == .text || item.type == .code)
            && SensitiveContentDetector.isLikelySecret(item.textContent ?? "")

        return HStack(spacing: 12) {
            // Left: Rich Live Content Preview
            Group {
                switch item.type {
                case .image, .screenshot:
                    // Drawn at most 180×98 pt: use cached full image or async-decoded thumbnail (zero main-thread disk I/O).
                    HStack(spacing: 10) {
                        if let cachedFull = store.storage.cachedImage(filename: item.imageFilename) {
                            Image(nsImage: cachedFull)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 180, maxHeight: 98)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                                )
                        } else {
                            ClipThumbnailImage(item: item, storage: store.storage) { thumb in
                                Image(nsImage: thumb)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 180, maxHeight: 98)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                                    )
                            } placeholder: {
                                Image(systemName: item.type.systemImage)
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundStyle(.white.opacity(0.45))
                                    .frame(width: 96, height: 64)
                            }
                        }
                        if let ocr = item.ocrText, !ocr.isEmpty {
                            ScrollView {
                                Text(ocr)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.displayTitle)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                if let res = item.resolutionText {
                                    Text(res)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.60))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                case .color:
                    let parsed = ParsedColor.parse(item.colorHex ?? item.textContent ?? "#6366F1")
                        ?? ParsedColor(red: 0.39, green: 0.40, blue: 0.95, alpha: 1)
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(parsed.swiftUIColor)
                            .frame(width: 72, height: 72)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(.white.opacity(0.28), lineWidth: 1)
                            )
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                inspectorCopyChip(label: parsed.hexString) {
                                    copyInspectorText(parsed.hexString)
                                }
                                inspectorCopyChip(label: parsed.rgbString) {
                                    copyInspectorText(parsed.rgbString)
                                }
                                inspectorCopyChip(label: parsed.hslString) {
                                    copyInspectorText(parsed.hslString)
                                }
                            }
                            HStack(spacing: 6) {
                                inspectorCopyChip(label: parsed.swiftUIString) {
                                    copyInspectorText(parsed.swiftUIString)
                                }
                                inspectorCopyChip(label: parsed.oklchString) {
                                    copyInspectorText(parsed.oklchString)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }

                case .file:
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array((item.filePaths ?? []).prefix(4)), id: \.self) { path in
                            HStack(spacing: 6) {
                                Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16, height: 16)
                                Text((path as NSString).lastPathComponent)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.46))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                default:
                    ScrollView {
                        if isSecret {
                            HStack(spacing: 8) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                                Text("••••••••••••")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 12)
                        } else if item.type == .code {
                            Text(SyntaxHighlighter.highlight(item.textContent ?? "", maxLines: 14))
                                .font(.system(size: 10.5, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        } else {
                            // Capped like the Command Pod pane: laying out 500K characters would freeze the shelf.
                            Text(item.textContent.map { String($0.prefix(2400)) } ?? item.displayTitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.90))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 96)

            // Right: Compact Inspector Action Column
            VStack(spacing: 5) {
                Button {
                    notchModel.triggerPastedFeedback(for: item.id)
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteClip(item)
                } label: {
                    Label(store.t(.paste), systemImage: "doc.on.clipboard")
                        .font(.system(size: 9.5, weight: .semibold))
                        .frame(width: 84, height: 24)
                        .foregroundStyle(.white)
                        .background(ambientAccent.opacity(0.45), in: Capsule())
                        .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.78), lineWidth: 0.7))
                }
                .buttonStyle(NotchTactileButtonStyle())
                .klipraHoverEffect(brightness: 0.08)

                Button {
                    store.selectClipIfNeeded(item.id)
                    store.previewClipID = item.id
                    onOpenTimeline()
                } label: {
                    Label(store.t(.notchOpenInTimelineAction), systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 9.5, weight: .medium))
                        .frame(width: 84, height: 24)
                        .foregroundStyle(.white.opacity(0.88))
                        .background(Color.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(NotchTactileButtonStyle())
                .klipraHoverEffect(brightness: 0.08)

                Button {
                    withAnimation(motionAnim) {
                        notchModel.showInlineInspector = false
                    }
                } label: {
                    Text(store.t(.close))
                        .font(.system(size: 9.5, weight: .medium))
                        .frame(width: 84, height: 22)
                        .foregroundStyle(.white.opacity(0.62))
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
                .buttonStyle(NotchTactileButtonStyle())
                .klipraHoverEffect(idleOpacity: 0.84, hoverOpacity: 1.0, brightness: 0.08)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(height: 114)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(ambientAccent.opacity(0.32), lineWidth: 0.8)
        )
    }

    func inspectorCopyChip(label: String, action: @escaping () -> Void) -> some View {
        NotchInspectorCopyChip(label: label, action: action)
    }

    func copyInspectorText(_ text: String) {
        PasteService.copyRawString(text)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        let singleLine = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let preview = singleLine.count > 40 ? "\(singleLine.prefix(40))…" : singleLine
        notchModel.triggerStyleSwitchBanner("\(store.t(.copied)): \(preview)")
    }

    var inlineQueueStrip: some View {
        let upNext = store.pasteQueueIDs.first.flatMap { store.clip(withID: $0) }
        let queueFg = store.isQueuePaused ? (Color(hex: "#FBBF24") ?? .orange) : (Color(hex: "#34D399") ?? .green)
        let queueBg = store.isQueuePaused ? (Color(hex: "#F59E0B") ?? .orange) : (Color(hex: "#10B981") ?? .green)
        return HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle()
                    .fill(store.isQueueRecording ? Color.red : queueFg)
                    .frame(width: 6, height: 6)
                Text(store.t(.notchQueueBarTitle))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                Text("\(store.pasteQueueIDs.count)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(queueFg)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1)
                    .background(queueBg.opacity(0.22), in: Capsule())
                    .contentTransition(.numericText())
            }

            if let upNext {
                let isSecret = store.settings.maskSensitiveTokens
                    && (upNext.type == .text || upNext.type == .code)
                    && SensitiveContentDetector.isLikelySecret(upNext.textContent ?? "")
                Text("·")
                    .foregroundStyle(.white.opacity(0.30))
                Text("#1 \(isSecret ? "••••••••" : upNext.displayTitle)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteNextFromQueue()
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8, weight: .bold))
                    Text(store.t(.notchQueuePasteNext))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((Color(hex: "#10B981") ?? .green).opacity(0.36), in: Capsule())
                .overlay(Capsule().strokeBorder((Color(hex: "#34D399") ?? .green).opacity(0.55), lineWidth: 0.7))
            }
            .buttonStyle(NotchTactileButtonStyle())
            .klipraHoverEffect(brightness: 0.08)

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                    store.clearPasteQueue()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 19, height: 19)
                    .background(Color.white.opacity(0.10), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(NotchTactileButtonStyle())
            .klipraHoverEffect(idleOpacity: 0.85, hoverOpacity: 1.0, brightness: 0.14)
            .help(store.t(.clearQueue))
            .accessibilityLabel(store.t(.clearQueue))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background((Color(hex: "#10B981") ?? .green).opacity(0.10), in: Capsule())
        .overlay(Capsule().strokeBorder((Color(hex: "#34D399") ?? .green).opacity(0.28), lineWidth: 0.7))
    }

    func openStashFilePicker() {
        if notchModel.isStashPickerPresented {
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let wasPinned = notchModel.isPinnedOpen
        notchModel.isStashPickerPresented = true
        notchModel.isPinnedOpen = true
        NSApp.activate(ignoringOtherApps: true)
        let openPanel = NSOpenPanel()
        openPanel.allowsMultipleSelection = true
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        openPanel.prompt = store.t(.notchDropPanelPrompt)
        openPanel.begin { response in
            Task { @MainActor in
                if response == .OK, !openPanel.urls.isEmpty {
                    store.addFilesClip(openPanel.urls, sourceAppName: "Notch Stash")
                    notchModel.triggerDropSuccess()
                }
                notchModel.isStashPickerPresented = false
                notchModel.isPinnedOpen = wasPinned
            }
        }
    }
}
