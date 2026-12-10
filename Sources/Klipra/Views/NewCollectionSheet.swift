import SwiftUI

struct NewCollectionSheet: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.dismiss) private var dismiss

    var editingCollection: ClipCollection? = nil

    @State private var name: String = ""
    @State private var selectedIcon: String = "folder.fill"
    @State private var selectedHex: String = "#6366F1"
    @FocusState private var isNameFocused: Bool

    private let icons = [
        "folder.fill", "star.fill", "bookmark.fill", "terminal.fill",
        "swatchpalette.fill", "photo.fill", "link", "bolt.fill",
        "tray.full.fill", "sparkles", "hammer.fill", "doc.text.fill"
    ]

    private let colors = [
        "#6366F1", "#EC4899", "#F59E0B", "#10B981",
        "#3B82F6", "#8B5CF6", "#EF4444", "#06B6D4"
    ]

    private var previewColor: Color {
        Color(hex: selectedHex) ?? .accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.t(editingCollection == nil ? .newCollection : .editCollection))
                    .font(.headline)
                Spacer()
                // Live badge preview
                HStack(spacing: 5) {
                    Image(systemName: selectedIcon)
                        .font(.system(size: 10.5, weight: .bold))
                    Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? store.t(.collections) : name)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(previewColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(previewColor.opacity(0.16), in: Capsule())
                .overlay(Capsule().strokeBorder(previewColor.opacity(0.45), lineWidth: 0.8))
                .animation(.spring(response: 0.24, dampingFraction: 0.78), value: selectedHex)
                .animation(.spring(response: 0.24, dampingFraction: 0.78), value: selectedIcon)
            }

            TextField(store.t(.collectionNamePlaceholder), text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)
                .onSubmit {
                    submitCollection()
                }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.t(.iconLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(icons, id: \.self) { icon in
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.75)) {
                                selectedIcon = icon
                            }
                        } label: {
                            Image(systemName: icon)
                                .font(.system(size: 14))
                                .foregroundStyle(selectedIcon == icon ? previewColor : .primary)
                                .frame(width: 32, height: 32)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selectedIcon == icon ? previewColor.opacity(0.22) : Color.primary.opacity(0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(selectedIcon == icon ? previewColor : .clear, lineWidth: 1.5)
                                )
                                .scaleEffect(selectedIcon == icon ? 1.06 : 1.0)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.t(.colorLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(colors, id: \.self) { hex in
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.75)) {
                                selectedHex = hex
                            }
                        } label: {
                            Circle()
                                .fill(Color(hex: hex) ?? .accentColor)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: selectedHex == hex ? 2.5 : 0)
                                        .padding(2)
                                )
                                .scaleEffect(selectedHex == hex ? 1.12 : 1.0)
                        }
                        .buttonStyle(.plain)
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isNameFocused = true
            }
        }
    }

    private func submitCollection() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        if let existing = editingCollection {
            store.updateCollection(id: existing.id, name: trimmed, icon: selectedIcon, accentHex: selectedHex)
        } else {
            store.createCollection(name: trimmed, icon: selectedIcon, accentHex: selectedHex)
        }
        dismiss()
    }
}
