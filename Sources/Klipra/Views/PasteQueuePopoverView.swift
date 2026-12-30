import AppKit
import SwiftUI

struct PasteQueuePopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringPasteNext: Bool = false
    @State private var isHoveringClear: Bool = false
    @State private var isHoveringRec: Bool = false

    var body: some View {
        let items = store.queuedClips

        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    Image(systemName: "list.number")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.85))
                }
                .frame(width: 24, height: 24)

                Text(store.tf(.pasteQueueLabel, items.count))
                    .font(.system(size: 13.5, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Spacer()

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.toggleQueueRecording()
                } label: {
                    HStack(spacing: 4) {
                        KlipraStatusDot(
                            color: store.isQueueRecording ? .red : .secondary.opacity(0.6),
                            size: 6.5,
                            isPulsing: store.isQueueRecording
                        )
                        Text(store.t(store.isQueueRecording ? .queueRecordingBadge : .queueStartRecording))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(store.isQueueRecording
                                ? Color.red.opacity(isHoveringRec ? 0.21 : 0.14)
                                : Color.primary.opacity(isHoveringRec ? 0.11 : 0.06))
                    )
                    .foregroundStyle(store.isQueueRecording ? .red : (isHoveringRec ? .primary : .secondary))
                    .contentShape(Capsule())
                    .animation(KlipraMotion.hover, value: isHoveringRec)
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
                .onHover { isHoveringRec = $0 }
                .help(store.t(.queueRecordTooltip))
                .accessibilityLabel(store.t(.queueRecordTooltip))
                .accessibilityValue(store.t(store.isQueueRecording ? .queueRecordingBadge : .queueStartRecording))
                .accessibilityAddTraits(store.isQueueRecording ? .isSelected : [])
            }

            if items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary.opacity(0.65))
                    Text(store.t(.toastQueueEmpty))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(store.t(.queueRecordTooltip))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, clip in
                            let isSecret = store.settings.maskSensitiveTokens
                                && (clip.type == .text || clip.type == .code)
                                && SensitiveContentDetector.isLikelySecret(clip.textContent ?? "")
                            PasteQueuePopoverRow(
                                index: index,
                                totalCount: items.count,
                                clip: clip,
                                isSecret: isSecret,
                                isPaused: store.isQueuePaused,
                                navigateLabel: store.t(.hintNavigate),
                                removeLabel: store.t(.removeFromQueue),
                                onMoveUp: {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                        store.moveQueuedItem(at: index, by: -1)
                                    }
                                },
                                onMoveDown: {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                        store.moveQueuedItem(at: index, by: 1)
                                    }
                                },
                                onRemove: {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                        store.removeFromPasteQueue(clip.id)
                                    }
                                }
                            )
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            // Direct ⌘V Mode Hint / Live CGEventTap Status Banner
            if store.isQueueCommandVMonitorActive || items.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "command")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(store.t(.queueCommandVHint))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else if store.isQueuePaused {
                HStack(spacing: 6) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(nsColor: .systemOrange))
                    Text(store.t(.queuePausedBadge))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button(store.t(.queueResumeToggle)) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.toggleQueuePause()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color(nsColor: .systemOrange).opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                    Text(store.t(.queueNeedAccessibilityHint))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button(store.t(.grantAccess)) {
                        PasteService.requestAccessibilityPermissionPrompt()
                        PasteService.openAccessibilitySettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.retryQueueCommandVMonitor()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(store.t(.refresh))
                    .accessibilityLabel(store.t(.refresh))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 8) {
                let pasteKeyHint = (store.isQueueCommandVMonitorActive && !store.isQueuePaused)
                    ? "⌘V"
                    : store.settings.shortcuts.pasteNextQueue.compactKeys
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteNextFromQueue()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.clipboard.fill")
                            .font(.system(size: 11.5))
                        Text("\(store.t(.pasteNextQueue)) (\(pasteKeyHint))")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(items.isEmpty ? Color.secondary.opacity(0.35) : Color.accentColor)
                            .brightness(isHoveringPasteNext && !items.isEmpty ? 0.04 : 0)
                    )
                    .foregroundStyle(.white)
                    .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringPasteNext)
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
                .onHover { isHoveringPasteNext = $0 }
                .onChange(of: items.isEmpty) { _, empty in
                    if empty { isHoveringPasteNext = false }
                }
                .help("\(store.t(.pasteNextQueue)) (⌘V / \(store.settings.shortcuts.pasteNextQueue.compactKeys))")
                .accessibilityLabel(store.t(.pasteNextQueue))
                .disabled(items.isEmpty)

                let clearDisabled = items.isEmpty && !store.isQueueRecording
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                        store.clearPasteQueue()
                    }
                } label: {
                    Text(store.t(.clearQueue))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(!clearDisabled && isHoveringClear ? Color.red : .primary.opacity(clearDisabled ? 0.42 : 0.86))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            (!clearDisabled && isHoveringClear ? Color.red.opacity(0.12) : Color.primary.opacity(0.08)),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHoveringClear)
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
                .onHover { isHoveringClear = $0 }
                .onChange(of: clearDisabled) { _, disabled in
                    if disabled { isHoveringClear = false }
                }
                .disabled(clearDisabled)
            }
        }
        .padding(14)
        .frame(width: 326)
        .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: store.pasteQueueIDs)
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: store.isQueuePaused)
        .onDisappear {
            isHoveringPasteNext = false
            isHoveringClear = false
            isHoveringRec = false
        }
    }
}

private struct PasteQueuePopoverRow: View {
    let index: Int
    let totalCount: Int
    let clip: ClipItem
    let isSecret: Bool
    let isPaused: Bool
    let navigateLabel: String
    let removeLabel: String
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void

    @State private var isHoveringRow = false

    var body: some View {
        HStack(spacing: 8) {
            Text("#\(index + 1)")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(index == 0 ? .white : .secondary)
                .frame(width: 26, height: 20)
                .background(
                    (index == 0 ? (isPaused ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen)) : Color.primary.opacity(0.08)),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )

            Image(systemName: isSecret ? "lock.shield.fill" : clip.type.systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isSecret ? Color.orange : clip.type.accentColor)
                .contentTransition(.symbolEffect(.replace))

            Text(isSecret ? "••••••••••••" : clip.displayTitle)
                .font(.system(size: 12, weight: index == 0 ? .semibold : .regular))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                QueueRowCircleButton(systemName: "chevron.up", isEnabled: index > 0, label: "\(navigateLabel) ↑", action: onMoveUp)
                QueueRowCircleButton(systemName: "chevron.down", isEnabled: index < totalCount - 1, label: "\(navigateLabel) ↓", action: onMoveDown)
                QueueRowCircleButton(systemName: "xmark", isEnabled: true, hoverTint: .red, label: removeLabel, action: onRemove)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(index == 0
                    ? Color.primary.opacity(isHoveringRow ? 0.105 : 0.08)
                    : Color.primary.opacity(isHoveringRow ? 0.068 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    index == 0
                        ? Color.primary.opacity(isHoveringRow ? 0.20 : 0.14)
                        : Color.primary.opacity(isHoveringRow ? 0.12 : 0.06),
                    lineWidth: 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(KlipraMotion.hover, value: isHoveringRow)
        .onHover { isHoveringRow = $0 }
        .onDisappear { isHoveringRow = false }
        .accessibilityAddTraits(index == 0 ? .isSelected : [])
    }
}

private struct QueueRowCircleButton: View {
    let systemName: String
    let isEnabled: Bool
    var hoverTint: Color? = nil
    let label: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(isEnabled ? (isHovering ? (hoverTint ?? .primary) : .secondary) : .secondary.opacity(0.32))
                .frame(width: 19, height: 19)
                .background(
                    Circle().fill(isEnabled && isHovering ? (hoverTint ?? Color.primary).opacity(0.12) : Color.clear)
                )
                .contentShape(Circle())
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .accessibilityLabel(label)
    }
}
