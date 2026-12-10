import SwiftUI

struct ShortcutCheatSheetPopover: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.16))
                        .frame(width: 24, height: 24)
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
                Text(store.t(.cheatSheetTitle))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Spacer()
                keycap("⌘ /")
            }

            Divider().opacity(0.55)

            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    sectionHeader(store.t(.sectionGlobalHotkeys))
                    row(store.t(.shortcutToggleTimeline), store.settings.timelineHotkey.compactKeys)
                    row(store.t(.shortcutToggleNotch), store.settings.notchHotkey.compactKeys)
                    row(store.t(.shortcutPasteQueue), "⌘V / ⌃⌘P")
                    row(store.t(.shortcutQuickPasteSlots), "⌃⌘1…9")

                    sectionHeader(store.t(.shortcutSelectAll))
                        .padding(.top, 6)
                    row(store.t(.mergeAndPaste), "⌘Click / ⇧Click")
                    row(store.t(.addToQueue), "⌘E / ⌥Click")

                    sectionHeader(store.t(.tabNotchShelf))
                        .padding(.top, 6)
                    row(store.t(.notchModeSectionLabel), "⌘M")
                    row(store.t(.notchKeepOpenActive), "L")
                    row(store.t(.pinToTop), "P")
                    row(store.t(.shortcutFocusSearch), "⌘F")
                    row(store.t(.shortcutQuickPasteSlots), "⌘1…9")
                }
                .frame(width: 245, alignment: .leading)

                Divider().opacity(0.5)

                VStack(alignment: .leading, spacing: 7) {
                    sectionHeader(store.t(.sectionInsideTimeline))
                    row(store.t(.shortcutNavigateCards), "← → / ⇅")
                    row(store.t(.shortcutJumpEdge), "⌘← / ⌘→")
                    row(store.t(.shortcutPageJump), "PgUp / PgDn")
                    row(store.t(.shortcutCycleTabs), "Tab / ⇧Tab")
                    row("\(store.t(.sortRecent)) / \(store.t(.sortMostUsed))", "⌘⇧S")
                    row(store.t(.shortcutPasteSelected), "↩ / ⇧↩")
                    row(store.t(.shortcutQuickPreview), "Space")
                    row(store.t(.shortcutCopyOnly), "⌘C / ⌘⇧C")
                    row(store.t(.shortcutResetFilters), "⌘⇧R")
                    row(store.t(.shortcutPreviewSave), "⌘S")
                    row(store.t(.shortcutDuplicate), "⌘D")
                    row(store.t(.shortcutNewSnippet), "⌘N")
                    row(store.t(.shortcutFocusSearch), "⌘F")
                    row(store.t(.shortcutPinSelected), "⌘P")
                    row(store.t(.shortcutDeleteSelected), "⌘⌫")
                    row(store.t(.shortcutUndoDelete), "⌘Z")
                    row(store.t(.settings), "⌘,")
                }
                .frame(width: 245, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 544)
    }

    private func sectionHeader(_ text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Color.accentColor.opacity(0.75))
                .frame(width: 4.5, height: 4.5)
            Text(text.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(0.45)
                .foregroundStyle(.secondary)
        }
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
