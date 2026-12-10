import SwiftUI

struct NewSnippetSheet: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var content: String = ""
    @State private var pinImmediately: Bool = true
    @State private var selectedCollectionIDs: Set<UUID> = []
    @FocusState private var isTitleFocused: Bool

    private var detectedType: ClipType {
        ContentClassifier.classifyText(content).type
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.t(.newSnippet), systemImage: "square.and.pencil")
                    .font(.headline)
                Spacer()
                if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: detectedType.systemImage)
                            .font(.system(size: 10))
                        Text(detectedType.localizedName(in: store.language))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(detectedType.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(detectedType.accentColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(detectedType.accentColor.opacity(0.32), lineWidth: 0.7))
                    .transition(.scale(scale: 0.88).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.8), value: detectedType)

            TextField(store.t(.newSnippetTitlePlaceholder), text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($isTitleFocused)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $content)
                    .font(.system(size: 12.5, design: detectedType == .code ? .monospaced : .default))
                    .frame(height: 128)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                    )

                if content.isEmpty {
                    Text(store.t(.newSnippetContentPlaceholder))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }

            // Dynamic template variable quick-insert bar
            HStack(spacing: 5) {
                Text(store.t(.insertVariableLabel))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(SnippetTemplateEngine.supportedTokens, id: \.self) { token in
                            Button(token) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                content += token
                            }
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background((Color(hex: "#8B5CF6") ?? .purple).opacity(0.12), in: Capsule())
                            .overlay(Capsule().strokeBorder((Color(hex: "#8B5CF6") ?? .purple).opacity(0.24), lineWidth: 0.6))
                            .foregroundStyle(Color(hex: "#8B5CF6") ?? .purple)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Live dynamic template preview when content contains {{...}} tokens
            if SnippetTemplateEngine.containsTemplate(content) {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: "#8B5CF6") ?? .purple)
                    Text(SnippetTemplateEngine.expand(content))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background((Color(hex: "#8B5CF6") ?? .purple).opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder((Color(hex: "#8B5CF6") ?? .purple).opacity(0.24), lineWidth: 0.8)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if !store.collections.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.t(.collectionsLabel))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.collections) { col in
                                let isOn = selectedCollectionIDs.contains(col.id)
                                Button {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                                        if isOn {
                                            selectedCollectionIDs.remove(col.id)
                                        } else {
                                            selectedCollectionIDs.insert(col.id)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: isOn ? "checkmark" : col.icon)
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(col.name)
                                            .font(.system(size: 11, weight: .medium))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(isOn ? col.accentColor.opacity(0.22) : Color.primary.opacity(0.06))
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isOn ? col.accentColor : Color.clear, lineWidth: 1)
                                    )
                                    .foregroundStyle(isOn ? col.accentColor : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            Toggle(store.t(.pinImmediately), isOn: $pinImmediately)
                .font(.system(size: 12))

            HStack {
                if !content.isEmpty {
                    let lineCount = max(1, content.components(separatedBy: .newlines).count)
                    Text("\(store.tf(.charsCountFormat, content.count)) · \(store.tf(.linesCountFormat, lineCount))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                Spacer()
                Button(store.t(.cancel)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(store.t(.saveSnippet)) {
                    let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedContent.isEmpty else { return }
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let created = store.addTextClip(
                        trimmedContent,
                        sourceAppName: store.t(.appName),
                        sourceAppBundleID: Bundle.main.bundleIdentifier,
                        title: cleanedTitle.isEmpty ? nil : cleanedTitle,
                        isPinned: pinImmediately,
                        collectionIDs: Array(selectedCollectionIDs)
                    )
                    store.selectedClipID = created.id
                    store.showToast(store.t(.toastSnippetCreated))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 390)
        .animation(.easeOut(duration: 0.16), value: SnippetTemplateEngine.containsTemplate(content))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isTitleFocused = true
            }
        }
    }
}
