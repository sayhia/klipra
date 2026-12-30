import SwiftUI

struct NewSnippetSheet: View {
    @EnvironmentObject private var store: ClipboardStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var title: String = ""
    @State private var content: String = ""
    @State private var pinImmediately: Bool = true
    @State private var selectedCollectionIDs: Set<UUID> = []
    @State private var expandedTemplatePreview: String = ""
    @State private var focusToken: Int = 0
    @FocusState private var isTitleFocused: Bool
    @FocusState private var isContentFocused: Bool

    var body: some View {
        let hasContent = content.contains { !$0.isWhitespace && !$0.isNewline }
        let detectedType: ClipType = hasContent ? ContentClassifier.classifyText(content).type : .text
        let hasTemplate = hasContent && SnippetTemplateEngine.containsTemplate(content)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.t(.newSnippet), systemImage: "square.and.pencil")
                    .font(.headline)
                Spacer()
                if hasContent {
                    HStack(spacing: 4) {
                        Image(systemName: detectedType.systemImage)
                            .font(.system(size: 10))
                            .contentTransition(.symbolEffect(.replace))
                        Text(detectedType.localizedName(in: store.language))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(detectedType.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(detectedType.accentColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(detectedType.accentColor.opacity(0.32), lineWidth: 0.7))
                    .transition(KlipraMotion.scaleFade(scale: 0.88, reduceMotion: reduceMotion))
                }
            }
            .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: hasContent)
            .animation(KlipraMotion.snappy(reduceMotion: reduceMotion), value: detectedType)

            TextField(store.t(.newSnippetTitlePlaceholder), text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($isTitleFocused)
                .onSubmit {
                    isContentFocused = true
                }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $content)
                    .focused($isContentFocused)
                    .font(.system(size: 12.5, design: detectedType == .code ? .monospaced : .default))
                    .frame(height: 128)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isContentFocused ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.14), lineWidth: isContentFocused ? 1.4 : 1.0)
                    )
                    .animation(reduceMotion ? nil : KlipraMotion.hover, value: isContentFocused)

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
                            SnippetVariableTokenPill(token: token) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                content += token
                            }
                        }
                    }
                    .padding(.trailing, 10)
                }
                .klipraHorizontalEdgeFade(trailing: 14)
            }

            // Live dynamic template preview when content contains {{...}} tokens
            if hasTemplate {
                HStack(spacing: 6) {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(expandedTemplatePreview.isEmpty ? SnippetTemplateEngine.expand(content) : expandedTemplatePreview)
                        .font(.system(size: 11, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                )
                .transition(.opacity)
                .onAppear {
                    expandedTemplatePreview = SnippetTemplateEngine.expand(content)
                }
                .onChange(of: content) { _, newContent in
                    expandedTemplatePreview = SnippetTemplateEngine.containsTemplate(newContent)
                        ? SnippetTemplateEngine.expand(newContent)
                        : ""
                }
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
                                SnippetCollectionToggleChip(
                                    name: col.name,
                                    icon: col.icon,
                                    accent: col.accentColor,
                                    isSelected: isOn
                                ) {
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                    withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                                        if isOn {
                                            selectedCollectionIDs.remove(col.id)
                                        } else {
                                            selectedCollectionIDs.insert(col.id)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.trailing, 10)
                    }
                    .klipraHorizontalEdgeFade(trailing: 14)
                }
            }

            Toggle(store.t(.pinImmediately), isOn: $pinImmediately)
                .font(.system(size: 12))

            HStack {
                if !content.isEmpty {
                    let lineCount = SmartDataDetector.lineCount(of: content)
                    Text("\(store.tf(.charsCountFormat, content.count)) · \(store.tf(.linesCountFormat, lineCount))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .transition(.opacity)
                }
                Spacer()
                Button(store.t(.cancel)) {
                    store.snippetDraft = ("", "")
                    dismiss()
                }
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
                    store.selectClipIfNeeded(created.id)
                    store.showToast(store.t(.toastSnippetCreated))
                    store.snippetDraft = ("", "")
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!hasContent)
            }
            .animation(reduceMotion ? nil : KlipraMotion.micro, value: content.isEmpty)
        }
        .padding(16)
        .frame(width: 390)
        .animation(reduceMotion ? nil : KlipraMotion.contentSwitch, value: hasTemplate)
        .onAppear {
            if title.isEmpty && content.isEmpty {
                title = store.snippetDraft.title
                content = store.snippetDraft.content
            }
            focusToken += 1
            let expected = focusToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                guard focusToken == expected else { return }
                isTitleFocused = true
            }
        }
        .onChange(of: title) { _, newValue in
            store.snippetDraft.title = newValue
        }
        .onChange(of: content) { _, newValue in
            store.snippetDraft.content = newValue
        }
        .onDisappear {
            focusToken += 1
        }
    }
}

private struct SnippetVariableTokenPill: View {
    let token: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(token)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(
                    Color.primary.opacity(isHovering ? 0.12 : 0.065),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isHovering ? 0.22 : 0.10), lineWidth: 0.6)
                )
                .foregroundStyle(.primary.opacity(isHovering ? 1.0 : 0.85))
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.94))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(token)
        .accessibilityLabel(token)
    }
}

private struct SnippetCollectionToggleChip: View {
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
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
