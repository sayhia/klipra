import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - Notch Shelf

    var notchTab: some View {
        let mode = store.settings.notchShelfMode
        let style = store.settings.notchVisualStyle
        let displayMode = store.settings.notchExternalDisplayMode
        let enabled = store.settings.notchShelfEnabled
        let modeColumns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        return Form {
            // 1. Live Mode + External Display Preview Studio
            Section {
                VStack(spacing: 8) {
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: notchStudioBackdropColors(for: style, enabled: enabled),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(height: 112)

                        // Simulated macOS menu bar
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "apple.logo").font(.system(size: 9))
                                Text("Finder").font(.system(size: 8.5, weight: .semibold))
                                Text("File").font(.system(size: 8.5))
                                Text("Edit").font(.system(size: 8.5))
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                Image(systemName: "wifi")
                                Image(systemName: "battery.100")
                                Text("12:55").font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            }
                            .font(.system(size: 8.5))
                        }
                        .foregroundStyle(.white.opacity(0.74))
                        .padding(.horizontal, 12)
                        .frame(height: 22)
                        .background(Color.black.opacity(0.24))
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 12, style: .continuous))

                        // Live miniature wireframe of the selected Notch Form Mode
                        notchLiveModePreview(mode: mode, style: style, enabled: enabled)
                            .padding(.top, displayMode == .belowMenuBar ? 26 : 0)
                            .shadow(color: .black.opacity(enabled ? 0.36 : 0.12), radius: 8, y: 4)
                    }
                    .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: mode)
                    .animation(KlipraMotion.styleSwitch(reduceMotion: reduceMotion), value: style)
                    .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: displayMode)
                    .animation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion), value: enabled)
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        guard enabled else { return }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                            store.settings.notchShelfMode = store.settings.notchShelfMode.next
                        }
                    }
                    .accessibilityAddTraits(enabled ? .isButton : [])

                    HStack {
                        Text(store.t(displayMode.descriptionL10nKey))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Button {
                            NotificationCenter.default.post(name: .klipraTestExpandNotch, object: nil)
                        } label: {
                            Label(store.t(.notchTestExpandButton), systemImage: "arrow.up.and.down.and.sparkles")
                                .font(.caption.weight(.semibold))
                        }
                        .controlSize(.small)
                        .disabled(!enabled)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }

            // 2. Clean 3-Choice Core Setup (Mode · Material · External Display)
            Section(store.t(.sectionMacBookNotch)) {
                Toggle(store.t(.enableNotchToggle), isOn: $store.settings.notchShelfEnabled)

                // Choice 1: 3 Differentiated Form & Interaction Modes (crisp 3-column cards)
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t(.notchModeSectionLabel))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: modeColumns, spacing: 8) {
                        ForEach(NotchShelfMode.allCases) { item in
                            let selected = store.settings.notchShelfMode == item
                            NotchModeOptionCard(
                                title: store.t(item.l10nKey),
                                subtitle: store.t(item.subtitleL10nKey),
                                selected: selected,
                                wireframe: notchModeMiniWireframe(for: item, selected: selected)
                            ) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                store.settings.notchShelfMode = item
                            }
                        }
                    }
                }
                .disabled(!enabled)
                .padding(.vertical, 2)

                // Choice 2: 4 Curated Visual Materials
                VStack(alignment: .leading, spacing: 7) {
                    Text(store.t(.notchVisualStyleLabel))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(NotchVisualStyle.curatedPrimary) { item in
                            let selected = store.settings.notchVisualStyle == item
                            NotchMaterialOptionCard(
                                title: store.t(item.l10nKey),
                                selected: selected,
                                fill: notchPreviewBackground(for: item, enabled: true),
                                border: notchPreviewBorder(for: item, enabled: true),
                                borderWidth: item == .aurora ? 1.4 : 0.9
                            ) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                store.settings.notchVisualStyle = item
                            }
                        }
                    }
                }
                .disabled(!enabled)
                .padding(.vertical, 2)

                // Choice 3: External Display Strategy
                Picker(store.t(.notchExternalDisplayLabel), selection: $store.settings.notchExternalDisplayMode) {
                    ForEach(NotchExternalDisplayMode.allCases) { mode in
                        Text(store.t(mode.l10nKey)).tag(mode)
                    }
                }
                .disabled(!enabled)
            }

            // 3. Collapsed Advanced Options (zero clutter by default)
            Section {
                DisclosureGroup(store.t(.notchAdvancedOptionsLabel)) {
                    Picker(store.t(.notchTriggerModeLabel), selection: Binding(
                        get: { store.settings.notchTriggerMode },
                        set: { newMode in
                            store.settings.notchTriggerMode = newMode
                            store.settings.notchHoverToOpen = (newMode != .clickOnly)
                        }
                    )) {
                        ForEach(NotchTriggerMode.allCases) { mode in
                            Text(store.t(mode.l10nKey)).tag(mode)
                        }
                    }

                    Picker(store.t(.notchAnimationStyleLabel), selection: Binding(
                        get: { store.settings.notchAnimationStyle.normalizedPrimary },
                        set: { store.settings.notchAnimationStyle = $0 }
                    )) {
                        ForEach(NotchAnimationStyle.curatedPrimary) { anim in
                            Text(store.t(anim.l10nKey)).tag(anim)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle(store.t(.notchDoubleClickPasteToggle), isOn: $store.settings.notchDoubleClickPastesLatest)
                    Toggle(store.t(.notchShowCapturePulseToggle), isOn: $store.settings.notchShowCapturePulse)
                    Toggle(store.t(.notchHideInFullScreenToggle), isOn: $store.settings.notchHideInFullScreen)
                }
                .disabled(!enabled)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func notchLiveModePreview(mode: NotchShelfMode, style: NotchVisualStyle, enabled: Bool) -> some View {
        let shape = NotchShape(topEarRadius: 8, bottomCornerRadius: 12)
        let outline = NotchOutlineShape(topEarRadius: 8, bottomCornerRadius: 12)

        Group {
            switch mode {
            case .carousel:
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 0.8, dash: [3, 2]))
                        .frame(width: 28, height: 34)
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(i == 0 ? 0.22 : 0.10))
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(i == 0 ? Color.white.opacity(0.65) : Color.clear, lineWidth: 1))
                            .frame(width: 42, height: 34)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(width: 248, height: 64)

            case .commandList:
                // Miniature Split Inspector (Left List + Divider + Right Live Preview)
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.11))
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 0.6))
                        .frame(height: 11)
                    HStack(spacing: 6) {
                        VStack(spacing: 3.5) {
                            ForEach(0..<4, id: \.self) { i in
                                HStack(spacing: 3) {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(Color.white.opacity(i == 0 ? 0.68 : 0.24))
                                        .frame(width: 8, height: 8)
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(Color.white.opacity(i == 0 ? 0.85 : 0.30))
                                        .frame(maxWidth: .infinity, maxHeight: 3.5)
                                }
                                .padding(.horizontal, 3)
                                .padding(.vertical, 2)
                                .background(i == 0 ? Color.white.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                            }
                        }
                        .frame(width: 74)

                        Rectangle().fill(Color.white.opacity(0.14)).frame(width: 0.6)

                        VStack(alignment: .leading, spacing: 3.5) {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                                .frame(height: 28)
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(Color.white.opacity(0.45))
                                .frame(width: 72, height: 3)
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 52, height: 2.5)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(width: 222, height: 84)

            case .wingTabs:
                // Miniature Split-Wing Top Bar + Slim Horizontal Quick-Chips Strip
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Capsule().fill(Color.white.opacity(0.28)).frame(width: 34, height: 6)
                        Spacer(minLength: 32)
                        HStack(spacing: 3) {
                            Circle().fill(Color.white.opacity(0.28)).frame(width: 6, height: 6)
                            Circle().fill(Color.white.opacity(0.28)).frame(width: 6, height: 6)
                        }
                    }
                    HStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(i == 0 ? 0.22 : 0.09))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(i == 0 ? Color.white.opacity(0.55) : Color.clear, lineWidth: 0.8))
                                .frame(width: i == 0 ? 58 : 44, height: 17)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(width: 236, height: 42)
            }
        }
        .background(shape.fill(notchPreviewBackground(for: style, enabled: enabled)))
        .overlay(outline.stroke(notchPreviewBorder(for: style, enabled: enabled), lineWidth: style == .aurora ? 1.4 : 0.9))
    }

    @ViewBuilder
    private func notchModeMiniWireframe(for mode: NotchShelfMode, selected: Bool) -> some View {
        let tint: Color = selected ? Color.accentColor : Color.primary.opacity(0.45)
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(tint.opacity(selected ? 0.55 : 0.20), lineWidth: 0.8)
                )

            switch mode {
            case .carousel:
                HStack(spacing: 2.5) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(tint.opacity(0.55), style: StrokeStyle(lineWidth: 0.7, dash: [2, 1.5])).frame(width: 7, height: 14)
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint).frame(width: 10, height: 14)
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint.opacity(0.45)).frame(width: 10, height: 14)
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint.opacity(0.28)).frame(width: 6, height: 14)
                }

            case .commandList:
                HStack(spacing: 3) {
                    VStack(spacing: 2.5) {
                        Capsule().fill(tint).frame(width: 12, height: 3)
                        Capsule().fill(tint.opacity(0.45)).frame(width: 12, height: 2.5)
                        Capsule().fill(tint.opacity(0.30)).frame(width: 12, height: 2.5)
                    }
                    Rectangle().fill(tint.opacity(0.28)).frame(width: 0.7, height: 14)
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint.opacity(0.42)).frame(width: 16, height: 14)
                }

            case .wingTabs:
                HStack(spacing: 4) {
                    Capsule().fill(tint).frame(width: 14, height: 5)
                    Capsule().fill(tint.opacity(0.25)).frame(width: 6, height: 5)
                    Capsule().fill(tint.opacity(0.55)).frame(width: 12, height: 5)
                }
            }
        }
    }

    private func notchStudioBackdropColors(for style: NotchVisualStyle, enabled: Bool) -> [Color] {
        guard enabled else {
            return [Color(white: 0.14).opacity(0.65), Color(white: 0.10).opacity(0.65)]
        }
        switch style {
        case .cyberNeon:
            return [Color(red: 0.08, green: 0.14, blue: 0.22), Color(red: 0.05, green: 0.08, blue: 0.14)]
        case .aurora:
            return [Color(red: 0.11, green: 0.12, blue: 0.22), Color(red: 0.07, green: 0.08, blue: 0.15)]
        case .sunsetGlow:
            return [Color(red: 0.20, green: 0.11, blue: 0.13), Color(red: 0.10, green: 0.07, blue: 0.10)]
        case .emeraldGlass:
            return [Color(red: 0.07, green: 0.17, blue: 0.15), Color(red: 0.05, green: 0.10, blue: 0.10)]
        default:
            return [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.08, green: 0.09, blue: 0.11)]
        }
    }

    private func notchPreviewBackground(for style: NotchVisualStyle, enabled: Bool) -> AnyShapeStyle {
        let alpha: Double = enabled ? 1.0 : 0.50
        switch style {
        case .obsidian:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.black.opacity(alpha), Color(red: 0.052, green: 0.055, blue: 0.066).opacity(alpha)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        case .frostedGlass:
            return AnyShapeStyle(Color(red: 0.14, green: 0.15, blue: 0.18).opacity(0.72 * alpha))
        case .aurora:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.022, green: 0.024, blue: 0.045).opacity(0.98 * alpha),
                        Color(red: 0.058, green: 0.058, blue: 0.105).opacity(0.98 * alpha)
                    ],
                    startPoint: .top,
                    endPoint: .bottomTrailing
                )
            )
        case .minimal:
            return AnyShapeStyle(Color(red: 0.045, green: 0.047, blue: 0.055).opacity(0.98 * alpha))
        case .titanium:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.075, green: 0.080, blue: 0.092).opacity(0.98 * alpha),
                        Color(red: 0.125, green: 0.132, blue: 0.150).opacity(0.98 * alpha)
                    ],
                    startPoint: .top,
                    endPoint: .bottomTrailing
                )
            )
        case .cyberNeon:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.02, green: 0.028, blue: 0.052).opacity(0.98 * alpha),
                        Color(red: 0.042, green: 0.062, blue: 0.105).opacity(0.98 * alpha)
                    ],
                    startPoint: .top,
                    endPoint: .bottomTrailing
                )
            )
        case .sunsetGlow:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.025, blue: 0.035).opacity(0.98 * alpha),
                        Color(red: 0.10, green: 0.048, blue: 0.062).opacity(0.98 * alpha)
                    ],
                    startPoint: .top,
                    endPoint: .bottomTrailing
                )
            )
        case .emeraldGlass:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0.015, green: 0.06, blue: 0.05).opacity(0.92 * alpha),
                        Color(red: 0.03, green: 0.11, blue: 0.095).opacity(0.88 * alpha)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private func notchPreviewBorder(for style: NotchVisualStyle, enabled: Bool) -> AnyShapeStyle {
        guard enabled else { return AnyShapeStyle(Color.white.opacity(0.08)) }
        switch style {
        case .aurora:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#818CF8") ?? .indigo, Color(hex: "#EC4899") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .cyberNeon:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#22D3EE") ?? .cyan, Color(hex: "#E879F9") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .sunsetGlow:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#FBBF24") ?? .yellow, Color(hex: "#F97316") ?? .orange, Color(hex: "#EC4899") ?? .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .emeraldGlass:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(hex: "#34D399") ?? .green, Color(hex: "#14B8A6") ?? .teal],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        case .titanium:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.white.opacity(0.55), Color(white: 0.65).opacity(0.35)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .frostedGlass:
            return AnyShapeStyle(Color.white.opacity(0.38))
        case .minimal:
            return AnyShapeStyle(Color.white.opacity(0.16))
        case .obsidian:
            return AnyShapeStyle(Color.white.opacity(0.22))
        }
    }

}

private struct NotchModeOptionCard<Wireframe: View>: View {
    let title: String
    let subtitle: String
    let selected: Bool
    let wireframe: Wireframe
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    private var activeHover: Bool { isEnabled && isHovering }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                wireframe
                    .frame(width: 52, height: 32)
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Color.accentColor : .primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 9.2))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(activeHover ? 0.075 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(activeHover ? 0.18 : 0.08),
                        lineWidth: selected ? 1.4 : 0.8
                    )
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: activeHover)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
        .onHover { hovering in
            let next = isEnabled && hovering
            if isHovering != next {
                isHovering = next
            }
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct NotchMaterialOptionCard: View {
    let title: String
    let selected: Bool
    let fill: AnyShapeStyle
    let border: AnyShapeStyle
    let borderWidth: CGFloat
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    private var activeHover: Bool { isEnabled && isHovering }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(fill)
                        .frame(height: 20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(border, lineWidth: borderWidth)
                        )
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(2.5)
                            .transition(KlipraMotion.scaleFade(scale: 0.72, reduceMotion: reduceMotion))
                    }
                }
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.accentColor : .primary)
                    .lineLimit(1)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(activeHover ? 0.07 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(activeHover ? 0.18 : 0.08),
                        lineWidth: selected ? 1.4 : 0.8
                    )
            )
            .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: activeHover)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = isEnabled && $0 }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

