import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Collapsed Notch Pill (Symmetrical Ears Around Real Hardware Notch Width)

    /// Formats clip counts compactly without locale thousands separators so Notch pills stay single-line.
    static func compactBadgeCount(_ count: Int) -> String {
        if count >= 1_000_000 {
            return "\(count / 1_000_000)M"
        }
        if count >= 10_000 {
            return "\(count / 1_000)k"
        }
        return "\(count)"
    }

    var collapsedPillContent: some View {
        let notchGap: CGFloat = notchModel.hasHardwareNotch
            ? max(128, notchModel.hardwareNotchWidth - 10)
            : 20

        return HStack(spacing: 6) {
            // Left ear
            HStack(spacing: 5.5) {
                statusPulseDot

                if notchModel.pillPastedFeedback {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text(store.t(.notchPastedBadge))
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(Color(hex: "#34D399") ?? .green)
                    .transition(KlipraMotion.scaleFade(scale: 0.86, reduceMotion: reduceMotion))
                } else if !store.pasteQueueIDs.isEmpty {
                    HStack(spacing: 2.5) {
                        Image(systemName: "list.number")
                            .font(.system(size: 8, weight: .bold))
                        Text(verbatim: Self.compactBadgeCount(store.pasteQueueIDs.count))
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(store.isQueuePaused ? (Color(hex: "#FBBF24") ?? .orange) : (Color(hex: "#34D399") ?? .green))
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background((store.isQueuePaused ? (Color(hex: "#F59E0B") ?? .orange) : (Color(hex: "#10B981") ?? .green)).opacity(0.20), in: Capsule())
                    .transition(KlipraMotion.scaleFade(scale: 0.86, reduceMotion: reduceMotion))
                } else if store.isPaused {
                    Text(store.t(.notchPausedIndicator))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                } else {
                    Text(store.t(.appName))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(notchModel.isHoveringPill ? 0.98 : 0.86))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            Spacer(minLength: notchGap)

            // Right ear: live thumbnail/color/secret-safe capture pulse & peek pill OR sleek count pill
            if let pulseClip = notchModel.capturePulseClip {
                let pulseIsSecret = store.settings.maskSensitiveTokens
                    && (pulseClip.type == .text || pulseClip.type == .code)
                    && SensitiveContentDetector.isLikelySecret(pulseClip.textContent ?? "")

                HStack(spacing: 5) {
                    if let peekLabel = notchModel.collapsedPeekLabel {
                        Text(peekLabel)
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.66))
                    }

                    if pulseIsSecret {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#FBBF24") ?? .orange)
                    } else {
                        if let appIcon = store.sourceAppIcon(for: pulseClip.sourceAppBundleID),
                           notchModel.collapsedPeekLabel == nil {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: 13, height: 13)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        miniPulseMediaBadge(for: pulseClip)
                    }

                    Text(pulseIsSecret ? "••••••••" : pulseClip.displayTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .frame(maxWidth: notchModel.collapsedPeekLabel != nil ? 96 : 114, alignment: .trailing)

                    if notchModel.collapsedPeekLabel != nil {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            store.pasteClip(pulseClip)
                            notchModel.triggerPillPastedFeedback()
                        } label: {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(ambientAccent.opacity(0.75), in: Circle())
                        }
                        .buttonStyle(NotchTactileButtonStyle())
                        .klipraHoverEffect(brightness: 0.10)
                        .help(store.t(.notchPeekHint))
                        .accessibilityLabel(store.t(.notchPeekHint))
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(ambientAccent.opacity(0.22), in: Capsule())
                .overlay(Capsule().strokeBorder(ambientAccent.opacity(0.48), lineWidth: 0.7))
                .transition(KlipraMotion.slideFade(edge: .trailing, reduceMotion: reduceMotion))
            } else {
                HStack(spacing: 4.5) {
                    if notchModel.isHoveringPill {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.84))
                            .offset(y: 0.7)
                            .transition(KlipraMotion.scaleFade(scale: 0.82, reduceMotion: reduceMotion))
                    } else if let latest = store.clips.first {
                        Image(systemName: latest.type.systemImage)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(accentColor(for: latest).opacity(0.85))
                            .transition(KlipraMotion.scaleFade(scale: 0.82, reduceMotion: reduceMotion))
                    }

                    Text(verbatim: Self.compactBadgeCount(store.clips.count))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .contentTransition(.numericText())
                        .foregroundStyle(.white.opacity(notchModel.isHoveringPill ? 0.96 : 0.84))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(notchModel.isHoveringPill ? 0.18 : 0.11))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.white.opacity(notchModel.isHoveringPill ? 0.22 : 0.08), lineWidth: 0.6)
                        )
                }
            }
        }
        .padding(.horizontal, notchModel.hasHardwareNotch ? 16 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .modifier(NotchCollapsedTapModifier(
            doubleClickEnabled: store.settings.notchDoubleClickPastesLatest,
            onSingleTap: onExpandRequest,
            onDoubleTap: performCollapsedDoubleClickPaste
        ))
        .contextMenu {
            collapsedContextMenuItems
        }
    }

    @ViewBuilder
    var collapsedContextMenuItems: some View {
        if let latest = store.clips.first {
            let isSecret = store.settings.maskSensitiveTokens
                && (latest.type == .text || latest.type == .code)
                && SensitiveContentDetector.isLikelySecret(latest.textContent ?? "")
            let previewTitle = isSecret ? "••••••••" : String(latest.displayTitle.prefix(24))
            Button("\(store.t(.notchPasteLatestAction)) · \(previewTitle)") {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest)
                notchModel.triggerPillPastedFeedback()
            }
            Button(store.t(.notchPasteLatestPlainAction)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.pasteClip(latest, asPlainText: true)
                notchModel.triggerPillPastedFeedback()
            }
            Divider()
        }

        Button(store.t(.notchTimelineButton)) { onOpenTimeline() }

        Menu(store.t(.notchSwitchModeMenu)) {
            ForEach(NotchShelfMode.allCases) { mode in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchShelfMode = mode
                } label: {
                    Label(
                        store.t(mode.l10nKey),
                        systemImage: store.settings.notchShelfMode == mode ? "checkmark" : mode.systemImage
                    )
                }
            }
        }

        Menu(store.t(.notchSwitchStyleMenu)) {
            ForEach(NotchVisualStyle.curatedPrimary) { style in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchVisualStyle = style
                } label: {
                    Label(
                        store.t(style.l10nKey),
                        systemImage: store.settings.notchVisualStyle == style ? "checkmark" : style.systemImage
                    )
                }
            }
        }

        Menu(store.t(.notchSwitchDisplayModeMenu)) {
            ForEach(NotchExternalDisplayMode.allCases) { mode in
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.settings.notchExternalDisplayMode = mode
                } label: {
                    Label(
                        store.t(mode.l10nKey),
                        systemImage: store.settings.notchExternalDisplayMode == mode ? "checkmark" : "display"
                    )
                }
            }
        }

        Divider()
        Button(store.t(store.isQueueRecording ? .queueStopRecording : .queueStartRecording)) {
            store.toggleQueueRecording()
        }
        Button(store.t(.eyedropperTooltip)) { store.pickColorFromScreen() }
        Button(store.t(.takeScreenshotTooltip)) { store.captureInteractiveScreenshot() }
        Divider()
        Button(store.t(store.isPaused ? .resumeCaptureTooltip : .pauseCaptureTooltip)) {
            store.togglePause()
        }
    }

    var statusPulseDot: some View {
        ZStack {
            if store.isQueueRecording {
                NotchQueueWaveformView(reduceMotion: reduceMotion)
            } else {
                if notchModel.isHoveringPill {
                    Circle()
                        .fill((store.isPaused ? Color(nsColor: .systemOrange) : ambientAccent).opacity(0.28))
                        .frame(width: 10, height: 10)
                }
                Circle()
                    .fill(
                        store.isPaused
                            ? Color(nsColor: .systemOrange)
                            : (notchModel.isHoveringPill ? Color.white : Color.white.opacity(0.86))
                    )
                    .frame(width: 5.5, height: 5.5)
            }
        }
        .frame(width: 11, height: 11)
    }

    @ViewBuilder
    func miniPulseMediaBadge(for clip: ClipItem) -> some View {
        if clip.type == .image || clip.type == .screenshot {
            ClipThumbnailImage(item: clip, storage: store.storage) { thumb in
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 17, height: 17)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(.white.opacity(0.42), lineWidth: 0.6)
                    )
            } placeholder: {
                Image(systemName: clip.type.systemImage)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(clip.type.accentColor)
            }
        } else if clip.type == .color,
                  let parsed = ParsedColor.parse(clip.colorHex ?? clip.textContent ?? "") {
            Circle()
                .fill(parsed.swiftUIColor)
                .frame(width: 11, height: 11)
                .overlay(Circle().strokeBorder(.white.opacity(0.70), lineWidth: 0.8))
        } else if clip.type == .file, let path = clip.filePaths?.first {
            Image(nsImage: MediaUtilities.cachedFileIcon(forPath: path))
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
        } else if clip.type == .code {
            let lang = String(SyntaxHighlighter.detectLanguage(clip.textContent ?? "").prefix(4)).uppercased()
            Text(lang)
                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(clip.type.accentColor.opacity(0.72), in: Capsule())
        } else {
            Image(systemName: clip.type.systemImage)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(clip.type.accentColor)
        }
    }
}
