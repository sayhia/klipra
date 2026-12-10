import Carbon
import Foundation

enum GlobalHotkeyAction: UInt32 {
    case toggleQuickPaste = 1
    case toggleNotchShelf = 2
    case pasteNextFromQueue = 3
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

final class GlobalHotkeyManager {
    private static let signature: OSType = 0x4B4C5052 // "KLPR"
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?

    var onAction: ((GlobalHotkeyAction) -> Void)?

    func register(
        timelinePreset: TimelineHotkeyPreset = .ctrlCmdV,
        notchPreset: NotchHotkeyPreset = .ctrlCmdN
    ) {
        unregisterAll()
        installHandlerIfNeeded()

        let ctrlCmd: UInt32 = UInt32(cmdKey | controlKey)
        let shiftCmd: UInt32 = UInt32(cmdKey | shiftKey)
        let optCmd: UInt32 = UInt32(cmdKey | optionKey)

        // Toggle Quick Paste Timeline
        switch timelinePreset {
        case .ctrlCmdV:
            register(keyCode: UInt32(kVK_ANSI_V), modifiers: ctrlCmd, action: .toggleQuickPaste)
        case .shiftCmdV:
            register(keyCode: UInt32(kVK_ANSI_V), modifiers: shiftCmd, action: .toggleQuickPaste)
        case .optCmdV:
            register(keyCode: UInt32(kVK_ANSI_V), modifiers: optCmd, action: .toggleQuickPaste)
        case .optSpace:
            register(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), action: .toggleQuickPaste)
        }

        // Toggle Notch Shelf
        switch notchPreset {
        case .ctrlCmdN:
            register(keyCode: UInt32(kVK_ANSI_N), modifiers: ctrlCmd, action: .toggleNotchShelf)
        case .shiftCmdN:
            register(keyCode: UInt32(kVK_ANSI_N), modifiers: shiftCmd, action: .toggleNotchShelf)
        case .optCmdN:
            register(keyCode: UInt32(kVK_ANSI_N), modifiers: optCmd, action: .toggleNotchShelf)
        }

        // Control + Command + P -> Paste Next item from Paste Queue
        register(keyCode: UInt32(kVK_ANSI_P), modifiers: ctrlCmd, action: .pasteNextFromQueue)

        // Control + Command + 1..9 -> Instant Quick Paste of recent clips
        let digitCodes: [(Int, GlobalHotkeyAction)] = [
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
        for (code, action) in digitCodes {
            register(keyCode: UInt32(code), modifiers: ctrlCmd, action: action)
        }
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    deinit {
        unregisterAll()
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
                DispatchQueue.main.async {
                    manager.onAction?(action)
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
