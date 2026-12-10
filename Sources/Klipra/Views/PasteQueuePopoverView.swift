import AppKit
import SwiftUI

struct PasteQueuePopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    @State private var recPulse: Bool = false
    @State private var isHoveringPasteNext: Bool = false

    var body: some View {
        let items = store.queuedClips

        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(hex: "#10B981") ?? .green)
                    Image(systemName: "list.number")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)

                Text(store.tf(.pasteQueueLabel, items.count))
                    .font(.system(size: 13.5, weight: .semibold))
                    .contentTransition(.numericText())

                Spacer()

                Button {
                    store.toggleQueueRecording()
                } label: {
                    HStack(spacing: 4) {
                        ZStack {
                            if store.isQueueRecording {
                                Circle()
                                    .fill(Color.red.opacity(recPulse ? 0.05 : 0.45))
                                    .frame(width: recPulse ? 11 : 6.5, height: recPulse ? 11 : 6.5)
                            }
                            Circle()
                                .fill(store.isQueueRecording ? Color.red : Color.secondary.opacity(0.6))
                                .frame(width: 6.5, height: 6.5)
                        }
                        .frame(width: 10, height: 10)
                        Text(store.t(.queueRecordingBadge))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(store.isQueueRecording ? Color.red.opacity(0.14) : Color.primary.opacity(0.06))
                    )
                    .foregroundStyle(store.isQueueRecording ? .red : .secondary)
                }
                .buttonStyle(.plain)
                .help(store.t(.queueRecordTooltip))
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
                    VStack(spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, clip in
                            HStack(spacing: 8) {
                                Text("#\(index + 1)")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .frame(width: 26, height: 20)
                                    .background(
                                        (index == 0 ? (Color(hex: "#10B981") ?? .green) : Color.secondary.opacity(0.65)),
                                        in: Capsule()
                                    )

                                Image(systemName: clip.type.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(clip.type.accentColor)

                                Text(clip.displayTitle)
                                    .font(.system(size: 12, weight: index == 0 ? .semibold : .regular))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 2) {
                                    Button {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        store.moveQueuedItem(at: index, by: -1)
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(index == 0)
                                    .opacity(index == 0 ? 0.3 : 1.0)

                                    Button {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        store.moveQueuedItem(at: index, by: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(index == items.count - 1)
                                    .opacity(index == items.count - 1 ? 0.3 : 1.0)

                                    Button {
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                        store.removeFromPasteQueue(clip.id)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6.5)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(index == 0 ? (Color(hex: "#10B981") ?? .green).opacity(0.12) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        index == 0 ? (Color(hex: "#10B981") ?? .green).opacity(0.32) : Color.primary.opacity(0.06),
                                        lineWidth: 0.75
                                    )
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
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: "#10B981") ?? .green)
                    Text(store.t(.queueCommandVHint))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((Color(hex: "#10B981") ?? .green).opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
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
                        store.retryQueueCommandVMonitor()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 8) {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    store.pasteNextFromQueue()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.clipboard.fill")
                            .font(.system(size: 11.5))
                        Text("\(store.t(.pasteNextQueue)) (⌘V)")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(items.isEmpty ? Color.secondary.opacity(0.35) : (Color(hex: "#10B981") ?? .green))
                            .brightness(isHoveringPasteNext && !items.isEmpty ? 0.06 : 0)
                    )
                    .foregroundStyle(.white)
                    .scaleEffect(isHoveringPasteNext && !items.isEmpty ? 1.015 : 1.0)
                    .animation(.easeOut(duration: 0.13), value: isHoveringPasteNext)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringPasteNext = $0 }
                .disabled(items.isEmpty)

                Button {
                    store.clearPasteQueue()
                } label: {
                    Text(store.t(.clearQueue))
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty && !store.isQueueRecording)
            }
        }
        .padding(14)
        .frame(width: 326)
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: store.pasteQueueIDs)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                recPulse = true
            }
        }
    }
}
