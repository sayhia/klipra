import SwiftUI

struct ShortcutCheatSheetPopover: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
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

                    sectionHeader(store.t(.menuSelectAll))
                        .padding(.top, 6)
                    row(store.t(.shortcutSelectAll), "⌘A")
                    row(store.t(.shortcutMultiSelect), "⌘Click / ⇧Click")
                    row(store.t(.addToQueue), "\(s.enqueueClip.compactKeys) / ⌥Click")

                    sectionHeader(store.t(.tabNotchShelf))
                        .padding(.top, 6)
                    let notchCycleHint = s.cycleNotchMode.shiftedCompactKeys.map { "\(s.cycleNotchMode.compactKeys) / \($0)" } ?? s.cycleNotchMode.compactKeys
                    row(store.t(.notchModeSectionLabel), notchCycleHint)
                    row(store.t(.notchStyleDrawerTooltip), "⌘S / ⇧⌘S")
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
            .accessibilityAddTraits(.isHeader)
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
            CheatSheetKeycap(keys: keys, isHighlighted: isHovering)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .animation(KlipraMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(keys)")
    }
}

private struct CheatSheetKeycap: View {
    let keys: String
    var isHighlighted: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let fillOpacity: Double = isHighlighted
            ? (isDark ? 0.16 : 0.12)
            : (isDark ? 0.09 : 0.065)
        Text(keys)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.primary.opacity(fillOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(
                        isHighlighted
                            ? LinearGradient(colors: [Color.accentColor.opacity(0.55), Color.accentColor.opacity(0.32)], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(
                                colors: [
                                    isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.10),
                                    isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.20)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                        lineWidth: isHighlighted ? 0.9 : 0.75
                    )
            )
            .shadow(color: .black.opacity(isDark ? 0.22 : 0.08), radius: 0.8, y: 0.8)
    }
}
