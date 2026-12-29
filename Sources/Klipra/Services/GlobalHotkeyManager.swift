import Carbon
import Foundation

enum GlobalHotkeyAction: UInt32 {
    case toggleQuickPaste = 1
    case toggleNotchShelf = 2
    case pasteNextFromQueue = 3
    case togglePasteQueue = 4
    case quickPasteSlot1 = 11
    case quickPasteSlot2 = 12
    case quickPasteSlot3 = 13
    case quickPasteSlot4 = 14
    case quickPasteSlot5 = 15
    case quickPasteSlot6 = 16
    case quickPasteSlot7 = 17
    case quickPasteSlot8 = 18
    case quickPasteSlot9 = 19

    var quickSlotIndex: Int? {
        if rawValue >= 11 && rawValue <= 19 {
            return Int(rawValue - 11)
        }
        return nil
    }
}

@MainActor
final class GlobalHotkeyManager {
    private static let signature: OSType = 0x4B4C5052 // "KLPR"
    private static let quickSlotDigitCodes: [(Int, GlobalHotkeyAction)] = [
        (kVK_ANSI_1, .quickPasteSlot1),
        (kVK_ANSI_2, .quickPasteSlot2),
        (kVK_ANSI_3, .quickPasteSlot3),
        (kVK_ANSI_4, .quickPasteSlot4),
        (kVK_ANSI_5, .quickPasteSlot5),
        (kVK_ANSI_6, .quickPasteSlot6),
        (kVK_ANSI_7, .quickPasteSlot7),
        (kVK_ANSI_8, .quickPasteSlot8),
        (kVK_ANSI_9, .quickPasteSlot9)
    ]
    nonisolated(unsafe) private var hotKeyRefs: [EventHotKeyRef] = []
    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    var onAction: ((GlobalHotkeyAction) -> Void)?
    private var lastRegisteredShortcuts: CustomShortcuts = CustomShortcuts()
    private var hasRegisteredShortcuts: Bool = false
    private var isSuspendedForRecording: Bool = false

    func register(shortcuts: CustomShortcuts) {
        if isSuspendedForRecording {
            lastRegisteredShortcuts = shortcuts
            return
        }
        if hasRegisteredShortcuts && shortcuts == lastRegisteredShortcuts {
            return
        }
        lastRegisteredShortcuts = shortcuts
        unregisterAll()
        installHandlerIfNeeded()
        hasRegisteredShortcuts = true

        register(keyCode: shortcuts.toggleTimeline.keyCode, modifiers: shortcuts.toggleTimeline.carbonModifiers, action: .toggleQuickPaste)
        register(keyCode: shortcuts.toggleNotch.keyCode, modifiers: shortcuts.toggleNotch.carbonModifiers, action: .toggleNotchShelf)
        register(keyCode: shortcuts.togglePasteQueue.keyCode, modifiers: shortcuts.togglePasteQueue.carbonModifiers, action: .togglePasteQueue)
        register(keyCode: shortcuts.pasteNextQueue.keyCode, modifiers: shortcuts.pasteNextQueue.carbonModifiers, action: .pasteNextFromQueue)

        if let slotMods = shortcuts.quickPasteSlotsModifier.carbonModifiers {
            for (code, action) in Self.quickSlotDigitCodes {
                register(keyCode: UInt32(code), modifiers: slotMods, action: action)
            }
        }
    }

    func setSuspendedForRecording(_ suspended: Bool) {
        guard isSuspendedForRecording != suspended else { return }
        isSuspendedForRecording = suspended
        if suspended {
            unregisterAll()
        } else {
            register(shortcuts: lastRegisteredShortcuts)
        }
    }

    func unregisterAll() {
        hasRegisteredShortcuts = false
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    deinit {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    private func register(keyCode: UInt32, modifiers: UInt32, action: GlobalHotkeyAction) {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status == noErr, let ref = hotKeyRef {
            hotKeyRefs.append(ref)
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr, hotKeyID.signature == GlobalHotkeyManager.signature,
                      let action = GlobalHotkeyAction(rawValue: hotKeyID.id) else {
                    return noErr
                }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { [weak manager] in
                    manager?.onAction?(action)
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }
}
