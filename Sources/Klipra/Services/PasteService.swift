import AppKit
import ApplicationServices
import Carbon
import Foundation

enum PasteOutcome: Equatable {
    case pastedDirectly
    case copiedOnly
    case failed
}

enum PasteService {
    /// Private pasteboard marker stamped on Klipra's own writes so `ClipboardMonitor` ignores
    /// internal pastes without ever dropping screenshots taken while Klipra is frontmost.
    static let internalMarkerType = NSPasteboard.PasteboardType("com.klipra.internal-write")

    static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermissionPrompt() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @discardableResult
    static func copyToPasteboard(
        item: ClipItem,
        storage: StorageManager,
        asPlainText: Bool = false
    ) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()

        let wrote: Bool
        switch item.type {
        case .image, .screenshot:
            if asPlainText, let ocr = item.ocrText, !ocr.isEmpty {
                wrote = pb.setString(ocr, forType: .string)
            } else if let filename = item.imageFilename {
                let pngURL = storage.imageURL(for: filename)
                if let pngData = try? Data(contentsOf: pngURL),
                   let img = storage.loadImage(filename: filename) {
                    let wroteImage = pb.writeObjects([img])
                    pb.setData(pngData, forType: .png)
                    wrote = wroteImage || pb.data(forType: .png) != nil
                } else if let img = storage.loadImage(filename: filename) {
                    wrote = pb.writeObjects([img])
                } else {
                    wrote = false
                }
            } else if let img = storage.loadImage(filename: item.imageFilename) {
                wrote = pb.writeObjects([img])
            } else {
                wrote = false
            }

        case .file:
            if asPlainText, let paths = item.filePaths {
                wrote = pb.setString(paths.joined(separator: "\n"), forType: .string)
            } else if let paths = item.filePaths, !paths.isEmpty {
                let existing = paths.filter { FileManager.default.fileExists(atPath: $0) }
                if !existing.isEmpty {
                    let urls = existing.map { NSURL(fileURLWithPath: $0) }
                    wrote = pb.writeObjects(urls)
                } else {
                    // Fallback to copying raw file paths if original files were moved/deleted
                    wrote = pb.setString(paths.joined(separator: "\n"), forType: .string)
                }
            } else {
                wrote = false
            }

        case .color:
            let text = item.colorHex ?? item.textContent ?? ""
            wrote = pb.setString(text, forType: .string)

        case .text, .link, .code, .svg:
            let raw = item.textContent ?? ""
            let output = (item.type == .text || item.type == .code)
                ? SnippetTemplateEngine.expand(raw)
                : raw
            wrote = pb.setString(output, forType: .string)
        }
        if wrote {
            pb.setData(Data(), forType: Self.internalMarkerType)
        }
        return wrote
    }

    static func copyRawString(_ string: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
        pb.setData(Data(), forType: Self.internalMarkerType)
    }

    static func copyRawImage(_ image: NSImage, pngData: Data? = nil, jpegData: Data? = nil) {
        let pb = NSPasteboard.general
        pb.clearContents()
        _ = pb.writeObjects([image])
        if let pngData {
            pb.setData(pngData, forType: .png)
        }
        if let jpegData {
            pb.setData(jpegData, forType: NSPasteboard.PasteboardType("public.jpeg"))
        }
        pb.setData(Data(), forType: Self.internalMarkerType)
    }

    /// Waits briefly until interfering hotkey modifiers (Control/Option/Shift) are released
    /// so triggering from global shortcuts like ⌃⌘P doesn't turn ⌘V into ⌃⌘V, then synthesizes ⌘V.
    static func simulateCommandVAfterModifierRelease(
        initialDelay: TimeInterval = 0.08,
        maxWait: TimeInterval = 0.45
    ) {
        guard hasAccessibilityPermission else { return }
        let deadline = Date().addingTimeInterval(maxWait)

        func attempt() {
            let flags = CGEventSource.flagsState(.hidSystemState)
            let interfering: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
            if !flags.intersection(interfering).isEmpty && Date() < deadline {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
                    attempt()
                }
                return
            }
            simulateCommandV()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + initialDelay) {
            attempt()
        }
    }

    /// Synthesizes a clean Command+V using `.privateState` so physically held modifiers don't bleed in.
    @discardableResult
    static func simulateCommandV() -> Bool {
        guard hasAccessibilityPermission else { return false }
        guard let source = CGEventSource(stateID: .privateState) else { return false }

        let keyV = CGKeyCode(kVK_ANSI_V)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false) else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)
        keyUp.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    /// Synthesizes a single clean navigation key (e.g. Tab or Return) using `.privateState`.
    static func simulateKey(keyCode: CGKeyCode) {
        guard hasAccessibilityPermission,
              let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)
        up.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
