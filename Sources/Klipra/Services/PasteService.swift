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

        // Load anything that can fail before clearing, so a missing image file never wipes the user's clipboard.
        let usesOCRText = asPlainText && !(item.ocrText ?? "").isEmpty
        var preloadedImage: (image: NSImage?, data: Data?) = (nil, nil)
        switch item.type {
        case .image, .screenshot:
            guard !usesOCRText else { break }
            guard let filename = item.imageFilename else { return false }
            preloadedImage = storage.loadImageWithRawData(filename: filename)
            guard preloadedImage.image != nil || preloadedImage.data != nil else { return false }
        case .file:
            guard let paths = item.filePaths, !paths.isEmpty else { return false }
        default:
            break
        }

        pb.clearContents()

        let wrote: Bool
        switch item.type {
        case .image, .screenshot:
            if usesOCRText, let ocr = item.ocrText {
                wrote = pb.setString(ocr, forType: .string)
            } else if item.imageFilename != nil {
                let (img, pngData) = preloadedImage
                if let img, let pngData {
                    let wroteImage = pb.writeObjects([img])
                    let wrotePNG = pb.setData(pngData, forType: .png)
                    wrote = wroteImage || wrotePNG
                } else if let img {
                    wrote = pb.writeObjects([img])
                } else if let pngData {
                    wrote = pb.setData(pngData, forType: .png)
                } else {
                    wrote = false
                }
            } else {
                wrote = false
            }

        case .file:
            if asPlainText, let paths = item.filePaths {
                wrote = pb.setString(paths.joined(separator: "\n"), forType: .string)
            } else if let paths = item.filePaths, !paths.isEmpty {
                let fm = FileManager.default
                let urls = paths.compactMap { fm.fileExists(atPath: $0) ? NSURL(fileURLWithPath: $0) : nil }
                if !urls.isEmpty {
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
            // Expand {{date}}/{{uuid}}/… only in snippets the user wrote in Klipra (NewSnippetSheet saves them with
            // Klipra's bundle ID). Captured text such as Jinja/Handlebars templates must be pasted verbatim.
            let isUserSnippet = item.sourceAppBundleID != nil && item.sourceAppBundleID == Bundle.main.bundleIdentifier
            let output = (item.type == .text || item.type == .code) && isUserSnippet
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
        var wrote = pb.writeObjects([image])
        if let pngData {
            wrote = pb.setData(pngData, forType: .png) || wrote
        }
        if let jpegData {
            wrote = pb.setData(jpegData, forType: NSPasteboard.PasteboardType("public.jpeg")) || wrote
        }
        if wrote {
            pb.setData(Data(), forType: Self.internalMarkerType)
        }
    }

    /// Waits briefly until interfering hotkey modifiers (Control/Option/Shift) are released
    /// so triggering from global shortcuts like ⌃⌘P doesn't turn ⌘V into ⌃⌘V, then synthesizes ⌘V.
    /// Posts ⌘V once the user's modifiers are released and, when `target` is given, once that app is frontmost.
    /// `activate()` is asynchronous and slow apps (Electron, another Space) can take longer than the initial delay;
    /// posting early would deliver ⌘V to Klipra itself (e.g. into the timeline's search field).
    /// If the deadline passes while Klipra is still frontmost, nothing is posted: the clip stays on the clipboard.
    static func simulateCommandVAfterModifierRelease(
        initialDelay: TimeInterval = 0.08,
        maxWait: TimeInterval = 0.45,
        target: NSRunningApplication? = nil,
        onDidPost: (() -> Void)? = nil
    ) {
        guard hasAccessibilityPermission else { return }
        // Waiting for activation gets a longer budget than waiting for modifier release alone.
        let deadline = DispatchTime.now() + (target == nil ? maxWait : max(maxWait, 0.8))
        let targetPID = target?.processIdentifier

        func attempt() {
            let flags = CGEventSource.flagsState(.hidSystemState)
            let interfering: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
            let modifiersHeld = !flags.intersection(interfering).isEmpty
            let targetFrontmost = targetPID.map { NSWorkspace.shared.frontmostApplication?.processIdentifier == $0 } ?? true
            if (modifiersHeld || !targetFrontmost) && DispatchTime.now() < deadline {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
                    attempt()
                }
                return
            }
            if targetPID != nil && !targetFrontmost {
                return
            }
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier {
                return
            }
            if simulateCommandV() {
                onDidPost?()
            }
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
        down.flags = []
        up.flags = []
        down.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)
        up.setIntegerValueField(.eventSourceUserData, value: GlobalPasteKeyMonitor.syntheticEventMagic)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Waits briefly for Command/Option/Control to release before posting Tab/Return so rapid ⌘V
    /// bursts cannot accidentally trigger macOS ⌘+Tab App Switcher.
    static func simulateKeyAfterModifierRelease(
        keyCode: CGKeyCode,
        initialDelay: TimeInterval = 0.04,
        maxWait: TimeInterval = 0.35
    ) {
        guard hasAccessibilityPermission else { return }
        let deadline = DispatchTime.now() + maxWait
        func attempt() {
            let flags = CGEventSource.flagsState(.hidSystemState)
            let interfering: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate]
            if !flags.intersection(interfering).isEmpty {
                if DispatchTime.now() < deadline {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
                        attempt()
                    }
                }
                return
            }
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier {
                return
            }
            simulateKey(keyCode: keyCode)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + initialDelay) {
            attempt()
        }
    }
}
