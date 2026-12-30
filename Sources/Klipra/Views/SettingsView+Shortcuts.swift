import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - Shortcuts (Full Free Recording for All Global & In-App Shortcuts)

    var shortcutsTab: some View {
        let defaults = CustomShortcuts()

        return Form {
            Section(store.t(.sectionGlobalHotkeys)) {
                shortcutRecorderRow(
                    id: "global.timeline",
                    title: store.t(.shortcutToggleTimeline),
                    combo: $store.settings.shortcuts.toggleTimeline,
                    defaultCombo: defaults.toggleTimeline,
                    isGlobal: true
                )

                shortcutRecorderRow(
                    id: "global.notch",
                    title: store.t(.shortcutToggleNotch),
                    combo: $store.settings.shortcuts.toggleNotch,
                    defaultCombo: defaults.toggleNotch,
                    isGlobal: true
                )

                shortcutRecorderRow(
                    id: "global.toggleQueue",
                    title: store.t(.shortcutTogglePasteQueue),
                    combo: $store.settings.shortcuts.togglePasteQueue,
                    defaultCombo: defaults.togglePasteQueue,
                    isGlobal: true
                )

                shortcutRecorderRow(
                    id: "global.pasteNextQueue",
                    title: store.t(.shortcutPasteQueue),
                    combo: $store.settings.shortcuts.pasteNextQueue,
                    defaultCombo: defaults.pasteNextQueue,
                    isGlobal: true
                )

                Picker(store.t(.shortcutQuickPasteSlots), selection: $store.settings.shortcuts.quickPasteSlotsModifier) {
                    ForEach(QuickPasteSlotsModifierPreset.allCases) { preset in
                        Text(preset == .disabled ? store.t(.shortcutDisabled) : preset.displayRange).tag(preset)
                    }
                }

                HStack {
                    Spacer()
                    Button(store.t(.resetDefaultShortcuts)) {
                        activeRecorderID = nil
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        store.settings.shortcuts = CustomShortcuts()
                        store.settings.timelineHotkey = .ctrlCmdV
                        store.settings.notchHotkey = .ctrlCmdN
                        store.settings.pasteQueueHotkey = .ctrlCmdE
                        store.showToast(store.t(.toastShortcutsReset))
                    }
                    .disabled(!store.settings.shortcuts.hasCustomizations)
                }
            }

            Section(store.t(.sectionInsideTimeline)) {
                shortcutRecorderRow(
                    id: "app.quickPreview",
                    title: store.t(.shortcutQuickPreview),
                    combo: $store.settings.shortcuts.quickPreview,
                    defaultCombo: defaults.quickPreview,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.focusSearch",
                    title: store.t(.shortcutFocusSearch),
                    combo: $store.settings.shortcuts.focusSearch,
                    defaultCombo: defaults.focusSearch,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.pinClip",
                    title: store.t(.shortcutPinSelected),
                    combo: $store.settings.shortcuts.pinClip,
                    defaultCombo: defaults.pinClip,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.enqueueClip",
                    title: store.t(.addToQueue),
                    combo: $store.settings.shortcuts.enqueueClip,
                    defaultCombo: defaults.enqueueClip,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.deleteClip",
                    title: store.t(.shortcutDeleteSelected),
                    combo: $store.settings.shortcuts.deleteClip,
                    defaultCombo: defaults.deleteClip,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.undoDelete",
                    title: store.t(.shortcutUndoDelete),
                    combo: $store.settings.shortcuts.undoDelete,
                    defaultCombo: defaults.undoDelete,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.newSnippet",
                    title: store.t(.shortcutNewSnippet),
                    combo: $store.settings.shortcuts.newSnippet,
                    defaultCombo: defaults.newSnippet,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.copyPlainText",
                    title: store.t(.shortcutCopyPlainOnly),
                    combo: $store.settings.shortcuts.copyPlainText,
                    defaultCombo: defaults.copyPlainText,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.toggleSort",
                    title: "\(store.t(.sortRecent)) / \(store.t(.sortMostUsed))",
                    combo: $store.settings.shortcuts.toggleSort,
                    defaultCombo: defaults.toggleSort,
                    isGlobal: false
                )
                shortcutRecorderRow(
                    id: "app.resetFilters",
                    title: store.t(.shortcutResetFilters),
                    combo: $store.settings.shortcuts.resetFilters,
                    defaultCombo: defaults.resetFilters,
                    isGlobal: false
                )
                shortcutRow(store.t(.shortcutNavigateCards), keys: "← / → / Scroll")
                shortcutRow(store.t(.shortcutJumpEdge), keys: "⌘ ← / ⌘ →")
                shortcutRow(store.t(.shortcutCycleTabs), keys: "Tab / ⇧ Tab")
                shortcutRow(store.t(.shortcutPasteSelected), keys: "Return")
                shortcutRow(store.t(.shortcutPastePlainOCR), keys: "⇧ Return")
                shortcutRow(store.t(.shortcutSelectAll), keys: "⌘ A / ⌘Click / ⇧Click")
                shortcutRow(store.t(.settings), keys: "⌘ ,")
                shortcutRow(store.t(.close), keys: "Esc / ⌘ W")
            }

            Section(store.t(.tabNotchShelf)) {
                shortcutRecorderRow(
                    id: "notch.cycleMode",
                    title: store.t(.notchModeSectionLabel),
                    combo: $store.settings.shortcuts.cycleNotchMode,
                    defaultCombo: defaults.cycleNotchMode,
                    isGlobal: false
                )
                shortcutRow(store.t(.notchKeepOpenActive), keys: "L")
                shortcutRow(store.t(.shortcutQuickPasteSlots), keys: "1 … 9 / ⌘ 1 … 9")
            }
        }
        .formStyle(.grouped)
        .onChange(of: activeRecorderID) { _, newID in
            store.onShortcutRecordingStateChanged?(newID != nil)
        }
        .onDisappear {
            activeRecorderID = nil
            store.onShortcutRecordingStateChanged?(false)
        }
    }

    private func shortcutRecorderRow(
        id: String,
        title: String,
        combo: Binding<KeyCombo>,
        defaultCombo: KeyCombo,
        isGlobal: Bool
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer()
            if combo.wrappedValue != defaultCombo {
                Button {
                    let others = isGlobal
                        ? otherGlobalCombos(excluding: id)
                        : otherAppCombos(excluding: id)
                    if others.contains(defaultCombo) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        store.showToast(store.t(.shortcutConflictToast))
                        if !reduceMotion {
                            withAnimation(.linear(duration: 0.30)) {
                                conflictShakeCounts[id, default: 0] += 1
                            }
                        }
                        return
                    }
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                        combo.wrappedValue = defaultCombo
                    }
                    if activeRecorderID == id {
                        activeRecorderID = nil
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                        .klipraHoverEffect(idleOpacity: 0.82, hoverOpacity: 1.0, circleTint: Color.primary.opacity(0.08))
                }
                .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
                .help(store.t(.shortcutResetSingleTooltip))
                .accessibilityLabel(store.t(.shortcutResetSingleTooltip))
            }

            ShortcutRecorderPill(
                combo: combo.wrappedValue,
                isRecording: activeRecorderID == id,
                allowUnmodifiedSpecialKey: !isGlobal,
                recordingPlaceholder: store.t(.shortcutPressKeys),
                conflictShakeTrigger: conflictShakeCounts[id, default: 0],
                onToggleRecording: {
                    activeRecorderID = (activeRecorderID == id) ? nil : id
                },
                onCancel: {
                    if activeRecorderID == id {
                        activeRecorderID = nil
                    }
                },
                onRecorded: { newCombo in
                    let others = isGlobal
                        ? otherGlobalCombos(excluding: id)
                        : otherAppCombos(excluding: id)
                    if others.contains(newCombo) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        store.showToast(store.t(.shortcutConflictToast))
                        if !reduceMotion {
                            withAnimation(.linear(duration: 0.30)) {
                                conflictShakeCounts[id, default: 0] += 1
                            }
                        }
                        return
                    }
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    combo.wrappedValue = newCombo
                    activeRecorderID = nil
                }
            )
        }
    }

    private func otherGlobalCombos(excluding id: String) -> [KeyCombo] {
        let s = store.settings.shortcuts
        var list: [KeyCombo] = []
        if id != "global.timeline" { list.append(s.toggleTimeline) }
        if id != "global.notch" { list.append(s.toggleNotch) }
        if id != "global.toggleQueue" { list.append(s.togglePasteQueue) }
        if id != "global.pasteNextQueue" { list.append(s.pasteNextQueue) }
        return list
    }

    private func otherAppCombos(excluding id: String) -> [KeyCombo] {
        let s = store.settings.shortcuts
        let pairs: [(String, KeyCombo)] = [
            ("app.quickPreview", s.quickPreview),
            ("app.focusSearch", s.focusSearch),
            ("app.pinClip", s.pinClip),
            ("app.enqueueClip", s.enqueueClip),
            ("app.deleteClip", s.deleteClip),
            ("app.undoDelete", s.undoDelete),
            ("app.newSnippet", s.newSnippet),
            ("app.copyPlainText", s.copyPlainText),
            ("app.toggleSort", s.toggleSort),
            ("app.resetFilters", s.resetFilters),
            ("notch.cycleMode", s.cycleNotchMode)
        ]
        return pairs.filter { $0.0 != id }.map(\.1)
    }

    private func shortcutRow(_ title: String, keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.24), Color.primary.opacity(0.14)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                )
                .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        }
    }

}

// MARK: - Native macOS Keyboard Shortcut Recorder Pill

private final class ShortcutMonitorBox: ObservableObject {
    var keyMonitor: Any?
    var flagsMonitor: Any?

    func stop() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
    }

    deinit {
        stop()
    }
}

private struct ShortcutRecorderPill: View {
    let combo: KeyCombo
    let isRecording: Bool
    let allowUnmodifiedSpecialKey: Bool
    let recordingPlaceholder: String
    var conflictShakeTrigger: CGFloat = 0
    let onToggleRecording: () -> Void
    let onCancel: () -> Void
    let onRecorded: (KeyCombo) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var monitorBox = ShortcutMonitorBox()
    @State private var isHovering: Bool = false
    @State private var liveModifierGlyphs: String = ""

    private var pillFill: Color {
        if isRecording { return Color.accentColor.opacity(0.14) }
        return Color.primary.opacity(isHovering ? 0.10 : 0.065)
    }

    private var pillBorder: Color {
        if isRecording { return Color.accentColor }
        return Color.primary.opacity(isHovering ? 0.24 : 0.14)
    }

    private var displayLabel: String {
        if isRecording {
            return liveModifierGlyphs.isEmpty ? recordingPlaceholder : "\(liveModifierGlyphs) …"
        }
        return combo.displayKeys
    }

    var body: some View {
        Button {
            onToggleRecording()
        } label: {
            HStack(spacing: 5.5) {
                if isRecording {
                    KlipraStatusDot(color: Color.accentColor, size: 5.5, isPulsing: true)
                }
                Text(displayLabel)
                    .font(.system(size: 11.5, weight: .semibold, design: (isRecording && liveModifierGlyphs.isEmpty) ? .default : .monospaced))
                    .foregroundStyle(isRecording ? Color.accentColor : Color.primary)
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 100, minHeight: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(pillFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(pillBorder, lineWidth: isRecording ? 1.2 : 0.75)
            )
            .shadow(color: Color.accentColor.opacity(isRecording ? 0.18 : 0), radius: 5, y: 0)
            .animation(KlipraMotion.hover, value: isRecording)
            .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.96))
        .accessibilityValue(isRecording ? recordingPlaceholder : combo.displayKeys)
        .accessibilityAddTraits(isRecording ? .isSelected : [])
        .modifier(KlipraShakeEffect(animatableData: reduceMotion ? 0 : conflictShakeTrigger))
        .onHover { isHovering = $0 }
        .onChange(of: isRecording) { _, active in
            if active {
                liveModifierGlyphs = formatModifiers(NSEvent.modifierFlags)
                startMonitoring()
            } else {
                liveModifierGlyphs = ""
                monitorBox.stop()
            }
        }
        .onDisappear {
            isHovering = false
            liveModifierGlyphs = ""
            monitorBox.stop()
            if isRecording {
                onCancel()
            }
        }
    }

    private func formatModifiers(_ flags: NSEvent.ModifierFlags) -> String {
        let m = flags.intersection(.deviceIndependentFlagsMask)
        var parts: [String] = []
        if m.contains(.control) { parts.append("⌃") }
        if m.contains(.option) { parts.append("⌥") }
        if m.contains(.shift) { parts.append("⇧") }
        if m.contains(.command) { parts.append("⌘") }
        return parts.joined(separator: " ")
    }

    private func startMonitoring() {
        monitorBox.stop()
        monitorBox.flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            liveModifierGlyphs = formatModifiers(event.modifierFlags)
            return event
        }
        monitorBox.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Never swallow keystrokes destined for another Klipra panel (e.g. Timeline, Notch, MenuBar popover).
            guard event.window?.isKeyWindow == true,
                  !(event.window is QuickPastePanel),
                  !(event.window is QuickPreviewPanel),
                  !(event.window is NotchPanel) else {
                onCancel()
                return event
            }
            // Escape cancels recording cleanly
            if event.keyCode == 53 {
                onCancel()
                return nil
            }
            if let captured = KeyCombo.from(event: event, allowUnmodifiedSpecialKey: allowUnmodifiedSpecialKey) {
                onRecorded(captured)
                return nil
            }
            // Swallow invalid bare keys while recording so they don't beep or scroll settings
            return nil
        }
    }
}

