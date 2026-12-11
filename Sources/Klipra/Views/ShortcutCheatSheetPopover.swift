import SwiftUI

struct ShortcutCheatSheetPopover: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(store.t(.cheatSheetTitle))
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                keycap("⌘ /")
            }

            Divider().opacity(0.55)

            HStack(alignment: .top, spacing: 18) {
                let s = store.settings.shortcuts
                VStack(alignment: .leading, spacing: 7) {
                    sectionHeader(store.t(.sectionGlobalHotkeys))
                    row(store.t(.shortcutToggleTimeline), s.toggleTimeline.compactKeys)
                    row(store.t(.shortcutToggleNotch), s.toggleNotch.compactKeys)
                    row(store.t(.shortcutTogglePasteQueue), s.togglePasteQueue.compactKeys)
                    row(store.t(.shortcutPasteQueue), "⌘V / \(s.pasteNextQueue.compactKeys)")
                    row(store.t(.shortcutQuickPasteSlots), s.quickPasteSlotsModifier.displayRange)

                    sectionHeader(store.t(.shortcutSelectAll))
                        .padding(.top, 6)
                    row(store.t(.mergeAndPaste), "⌘Click / ⇧Click")
                    row(store.t(.addToQueue), "\(s.enqueueClip.compactKeys) / ⌥Click")

                    sectionHeader(store.t(.tabNotchShelf))
                        .padding(.top, 6)
                    row(store.t(.notchModeSectionLabel), s.cycleNotchMode.compactKeys)
                    row(store.t(.notchKeepOpenActive), "L")
                    row(store.t(.pinToTop), "\(s.pinClip.compactKeys) / P")
                    row(store.t(.shortcutFocusSearch), "\(s.focusSearch.compactKeys) / /")
                    row(store.t(.shortcutQuickPasteSlots), "1…9 / ⌘1…9")
                }
                .frame(width: 245, alignment: .leading)

                Divider().opacity(0.5)

                VStack(alignment: .leading, spacing: 7) {
                    sectionHeader(store.t(.sectionInsideTimeline))
                    row(store.t(.shortcutNavigateCards), "← → / ⇅")
                    row(store.t(.shortcutJumpEdge), "⌘← / ⌘→")
                    row(store.t(.shortcutPageJump), "PgUp / PgDn")
                    row(store.t(.shortcutCycleTabs), "Tab / ⇧Tab")
                    row("\(store.t(.sortRecent)) / \(store.t(.sortMostUsed))", s.toggleSort.compactKeys)
                    row(store.t(.shortcutPasteSelected), "↩ / ⇧↩")
                    row(store.t(.shortcutQuickPreview), s.quickPreview.compactKeys)
                    row(store.t(.shortcutCopyOnly), "⌘C / \(s.copyPlainText.compactKeys)")
                    row(store.t(.shortcutResetFilters), s.resetFilters.compactKeys)
                    row(store.t(.shortcutPreviewSave), "⌘S")
                    row(store.t(.shortcutDuplicate), "⌘D")
                    row(store.t(.shortcutNewSnippet), s.newSnippet.compactKeys)
                    row(store.t(.shortcutFocusSearch), s.focusSearch.compactKeys)
                    row(store.t(.shortcutPinSelected), s.pinClip.compactKeys)
                    row(store.t(.shortcutDeleteSelected), s.deleteClip.compactKeys)
                    row(store.t(.shortcutUndoDelete), s.undoDelete.compactKeys)
                    row(store.t(.settings), "⌘,")
                    row(store.t(.close), "Esc / ⌘W")
                }
                .frame(width: 245, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 544)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(.secondary)
    }

    private func row(_ title: String, _ keys: String) -> some View {
        CheatSheetRowView(title: title, keys: keys)
    }

    private func keycap(_ keys: String) -> some View {
        CheatSheetKeycap(keys: keys)
    }
}

private struct CheatSheetRowView: View {
    let title: String
    let keys: String
    @State private var isHovering = false

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.primary.opacity(isHovering ? 1.0 : 0.88))
                .lineLimit(1)
            Spacer(minLength: 8)
            CheatSheetKeycap(keys: keys)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.055) : Color.clear)
        )
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .onHover { isHovering = $0 }
    }
}

private struct CheatSheetKeycap: View {
    let keys: String

    var body: some View {
        Text(keys)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.primary.opacity(0.14)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: .black.opacity(0.10), radius: 1, y: 1)
    }
}
