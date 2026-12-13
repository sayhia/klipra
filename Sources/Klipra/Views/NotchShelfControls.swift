import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Hover-Reactive Notch Micro Components

struct NotchCompactTabCyclerButton: View {
    let systemImage: String
    let title: String
    let count: Int
    let accent: Color
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: systemImage)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(isHovering ? 1.0 : 0.92))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(isHovering ? 0.72 : 0.54))
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 8.5)
            .frame(height: 22)
            .background(Color.white.opacity(isHovering ? 0.145 : 0.085), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(isHovering ? 0.22 : 0.11), lineWidth: 0.6))
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(count > 0 ? "\(title), \(count)" : title)
        .accessibilityHint(tooltip)
    }
}

struct NotchGlassSegmentButton: View {
    let systemName: String
    let tint: Color
    let isHighlighted: Bool
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isHighlighted ? tint : .white.opacity(isHovering ? 0.96 : 0.76))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 22)
                .background(
                    Capsule().fill(
                        isHighlighted
                            ? tint.opacity(isHovering ? 0.30 : 0.22)
                            : Color.white.opacity(isHovering ? 0.11 : 0.0)
                    )
                )
                .contentShape(Capsule())
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}

struct NotchWingStepButton: View {
    let systemName: String
    let isEnabled: Bool
    let accessibilityLabel: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.white.opacity(isEnabled ? (isHovering ? 1.0 : 0.86) : 0.28))
                .frame(width: 19, height: 19)
                .background(
                    Circle().fill(isEnabled && isHovering ? Color.white.opacity(0.14) : Color.clear)
                )
                .contentShape(Circle())
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.88))
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isHovering = false }
        }
        .onDisappear { isHovering = false }
        .accessibilityLabel(accessibilityLabel)
    }
}

struct NotchInspectorActionPill: View {
    let icon: String?
    let title: String
    let isPrimary: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: isPrimary ? 10.5 : 10, weight: isPrimary ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isPrimary ? Color.white : Color.white.opacity(isHovering ? 0.96 : 0.82))
            .padding(.horizontal, isPrimary ? 9 : 8)
            .padding(.vertical, 4)
            .background(
                (isPrimary
                    ? Color.accentColor.opacity(isHovering ? 0.96 : 0.82)
                    : Color.white.opacity(isHovering ? 0.15 : 0.08)),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
    }
}

struct NotchInspectorIconButton: View {
    let systemName: String
    var iconSize: CGFloat = 10
    let tint: Color
    let tooltip: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isHovering ? (tint == .white.opacity(0.68) || tint == .white.opacity(0.72) ? .white : tint) : tint)
                .frame(width: 24, height: 22)
                .background(
                    Color.white.opacity(isHovering ? 0.15 : 0.07),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

struct NotchInspectorCopyIconButton: View {
    let tooltip: String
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.micro) {
                    didCopy = false
                }
            }
        } label: {
            Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(didCopy ? Color(nsColor: .systemGreen) : .white.opacity(isHovering ? 0.96 : 0.72))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 22)
                .background(
                    (didCopy ? Color(nsColor: .systemGreen).opacity(0.18) : Color.white.opacity(isHovering ? 0.15 : 0.07)),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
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

struct NotchInspectorCopyChip: View {
    let label: String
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard copyToken == expected else { return }
                withAnimation(KlipraMotion.micro) {
                    didCopy = false
                }
            }
        } label: {
            HStack(spacing: 3.5) {
                if didCopy {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                        .transition(KlipraMotion.scaleFade(scale: 0.72, reduceMotion: reduceMotion))
                }
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(didCopy ? Color(nsColor: .systemGreen) : .white.opacity(isHovering ? 1.0 : 0.90))
                    .lineLimit(1)
            }
            .contentTransition(.symbolEffect(.replace))
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(
                (didCopy ? Color(nsColor: .systemGreen).opacity(0.18) : Color.white.opacity(isHovering ? 0.19 : 0.12)),
                in: Capsule()
            )
            .overlay(
                Capsule().strokeBorder(
                    didCopy ? Color(nsColor: .systemGreen).opacity(0.45) : Color.white.opacity(isHovering ? 0.28 : 0.16),
                    lineWidth: 0.6
                )
            )
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear {
            copyToken += 1
            didCopy = false
            isHovering = false
        }
    }
}

struct NotchMicroActionButton: View {
    let icon: String
    let size: CGFloat
    let iconSize: CGFloat
    let cornerRadius: CGFloat
    let tint: Color
    let help: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(
                    Color.white.opacity(isHovering ? 0.22 : 0.11),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.88))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(help)
        .accessibilityLabel(help)
    }
}

struct NotchQuickFilterChip: View {
    let title: String
    let icon: String?
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 8.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isSelected ? .white : .white.opacity(isHovering ? 0.86 : 0.60))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(isHovering ? 0.23 : 0.18) : Color.white.opacity(isHovering ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isSelected ? Color.white.opacity(0.32) : Color.white.opacity(isHovering ? 0.16 : 0.08), lineWidth: 0.7)
            )
            .fixedSize(horizontal: true, vertical: false)
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.96))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct NotchCarouselNavButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(isHovering ? 1.0 : 0.90))
                .frame(width: 24, height: 24)
                .background(.black.opacity(isHovering ? 0.88 : 0.76), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(isHovering ? 0.36 : 0.22), lineWidth: 0.8))
                .contentShape(Circle())
                .scaleEffect(isHovering && !reduceMotion ? 1.07 : 1.0)
                .shadow(color: .black.opacity(isHovering ? 0.56 : 0.45), radius: isHovering ? 6 : 5, y: 2)
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityLabel(accessibilityLabel)
    }
}

struct NotchCommandCircleButton: View {
    let systemName: String
    let activeTint: Color
    let isActive: Bool
    var idleOpacity: Double = 0.72
    let tooltip: String
    let action: () -> Void
    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isActive ? activeTint : .white.opacity(isHovering ? 1.0 : idleOpacity))
                .frame(width: 22, height: 22)
                .background(
                    (isActive ? activeTint.opacity(isHovering ? 0.24 : 0.14) : Color.white.opacity(isHovering ? 0.18 : 0.09)),
                    in: Circle()
                )
                .overlay(
                    Circle().strokeBorder(
                        isActive ? activeTint.opacity(isHovering ? 0.48 : 0.28) : Color.white.opacity(isHovering ? 0.22 : 0.0),
                        lineWidth: 0.7
                    )
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

struct NotchResetFiltersPillButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(isHovering ? 1.0 : 0.90))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Color.white.opacity(isHovering ? 0.22 : 0.14),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(isHovering ? 0.32 : 0.20), lineWidth: 0.7)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(NotchTactileButtonStyle())
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
    }
}
