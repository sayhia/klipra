import SwiftUI

struct NewCollectionSheet: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var editingCollection: ClipCollection? = nil

    @State private var name: String = ""
    @State private var selectedIcon: String = "folder.fill"
    @State private var selectedHex: String = "#52525B"
    @State private var invalidShakeTrigger: CGFloat = 0
    @State private var focusToken: Int = 0
    @FocusState private var isNameFocused: Bool

    private let icons = [
        "folder.fill", "star.fill", "bookmark.fill", "terminal.fill",
        "swatchpalette.fill", "photo.fill", "link", "bolt.fill",
        "tray.full.fill", "sparkles", "hammer.fill", "doc.text.fill"
    ]

    private let colors = [
        "#52525B", "#2563EB", "#059669", "#D97706",
        "#DC2626", "#0891B2", "#6D28D9", "#BE185D"
    ]

    private var previewColor: Color {
        Color(hex: selectedHex) ?? .accentColor
    }

    private var isLowLuminanceInDarkMode: Bool {
        guard colorScheme == .dark, let parsed = ParsedColor.parse(selectedHex) else { return false }
        return parsed.luminance < 0.16
    }

    private var previewForeground: Color {
        isLowLuminanceInDarkMode ? Color.white.opacity(0.92) : previewColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.t(editingCollection == nil ? .newCollection : .editCollection))
                    .font(.headline)
                Spacer()
                // Live badge preview
                let previewTitle = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? store.t(.collections) : name
                HStack(spacing: 5) {
                    Image(systemName: selectedIcon)
                        .font(.system(size: 10.5, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                    Text(previewTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(previewForeground)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(previewColor.opacity(isLowLuminanceInDarkMode ? 0.42 : 0.16), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        isLowLuminanceInDarkMode ? Color.white.opacity(0.32) : previewColor.opacity(0.45),
                        lineWidth: 0.8
                    )
                )
                .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: selectedHex)
                .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: selectedIcon)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(previewTitle)
            }

            TextField(store.t(.collectionNamePlaceholder), text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)
                .modifier(KlipraShakeEffect(animatableData: reduceMotion ? 0 : invalidShakeTrigger))
                .onSubmit {
                    submitCollection()
                }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.t(.iconLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(icons, id: \.self) { icon in
                        CollectionIconPickerCell(
                            icon: icon,
                            isSelected: selectedIcon == icon,
                            accent: previewColor,
                            selectedForeground: previewForeground,
                            isLowLuminanceInDarkMode: isLowLuminanceInDarkMode
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                selectedIcon = icon
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.t(.colorLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(colors, id: \.self) { hex in
                        CollectionColorSwatchButton(
                            hex: hex,
                            color: Color(hex: hex) ?? .accentColor,
                            isSelected: selectedHex == hex
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                selectedHex = hex
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button(store.t(.cancel)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(store.t(editingCollection == nil ? .create : .saveChanges)) {
                    submitCollection()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 324)
        .onAppear {
            if let existing = editingCollection {
                name = existing.name
                selectedIcon = existing.icon
                selectedHex = existing.accentHex
            }
            focusToken += 1
            let expected = focusToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                guard focusToken == expected else { return }
                isNameFocused = true
            }
        }
        .onDisappear {
            focusToken += 1
        }
    }

    private func submitCollection() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                invalidShakeTrigger += 1
            }
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        if let existing = editingCollection {
            store.updateCollection(id: existing.id, name: trimmed, icon: selectedIcon, accentHex: selectedHex)
        } else {
            store.createCollection(name: trimmed, icon: selectedIcon, accentHex: selectedHex)
        }
        dismiss()
    }
}

private struct CollectionIconPickerCell: View {
    let icon: String
    let isSelected: Bool
    let accent: Color
    let selectedForeground: Color
    let isLowLuminanceInDarkMode: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? selectedForeground : .primary.opacity(isHovering ? 1.0 : 0.84))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected ? accent.opacity(isLowLuminanceInDarkMode ? 0.42 : 0.22) : Color.primary.opacity(isHovering ? 0.11 : 0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? (isLowLuminanceInDarkMode ? Color.white.opacity(0.36) : accent)
                                : Color.primary.opacity(isHovering ? 0.16 : 0.0),
                            lineWidth: isSelected ? 1.4 : 0.8
                        )
                )
                .animation(KlipraMotion.hover(reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityLabel(icon)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CollectionColorSwatchButton: View {
    let hex: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(isSelected ? color.opacity(0.70) : (isHovering ? color.opacity(0.38) : .clear), lineWidth: 1.6)
                    .frame(width: 26, height: 26)
                Circle()
                    .fill(color)
                    .frame(width: 20, height: 20)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white, lineWidth: isSelected ? 1.8 : 0)
                            .padding(1.5)
                    )
            }
            .scaleEffect(isHovering && !reduceMotion ? 1.08 : 1.0)
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.90))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(hex)
        .accessibilityLabel(hex)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
