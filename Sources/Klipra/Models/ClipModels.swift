import AppKit
import Carbon
import Foundation
import SwiftUI

enum ClipType: String, Codable, CaseIterable, Identifiable {
    case text
    case link
    case code
    case color
    case image
    case screenshot
    case svg
    case file

    var id: String { rawValue }

    var displayName: String {
        localizedName(in: .en)
    }

    func localizedName(in language: AppLanguage) -> String {
        switch self {
        case .text: return L10n.string(.typeText, language: language)
        case .link: return L10n.string(.typeLink, language: language)
        case .code: return L10n.string(.typeCode, language: language)
        case .color: return L10n.string(.typeColor, language: language)
        case .image: return L10n.string(.typeImage, language: language)
        case .screenshot: return L10n.string(.typeScreenshot, language: language)
        case .svg: return L10n.string(.typeSVG, language: language)
        case .file: return L10n.string(.typeFile, language: language)
        }
    }

    var shortLabel: String {
        switch self {
        case .text: return "TEXT"
        case .link: return "LINK"
        case .code: return "CODE"
        case .color: return "COLOR"
        case .image: return "IMAGE"
        case .screenshot: return "SHOT"
        case .svg: return "SVG"
        case .file: return "FILE"
        }
    }

    var systemImage: String {
        switch self {
        case .text: return "doc.text"
        case .link: return "link"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .color: return "paintpalette.fill"
        case .image: return "photo.fill"
        case .screenshot: return "camera.viewfinder"
        case .svg: return "scribble.variable"
        case .file: return "doc.fill"
        }
    }

    private static let codeAccentColor = Color(red: 110.0 / 255.0, green: 118.0 / 255.0, blue: 129.0 / 255.0)

    var accentColor: Color {
        switch self {
        case .text: return Color(nsColor: .secondaryLabelColor)
        case .link: return Color(nsColor: .systemBlue)
        case .code: return Self.codeAccentColor
        case .color: return Color(nsColor: .systemPink)
        case .image: return Color(nsColor: .systemGreen)
        case .screenshot: return Color(nsColor: .systemOrange)
        case .svg: return Color(nsColor: .systemTeal)
        case .file: return Color(nsColor: .secondaryLabelColor)
        }
    }
}

struct ClipCollection: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var icon: String
    var accentHex: String
    var createdAt: Date = Date()

    var accentColor: Color {
        Color(hex: accentHex) ?? .accentColor
    }

    static let defaults: [ClipCollection] = [
        ClipCollection(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID(),
            name: "Snippets",
            icon: "terminal.fill",
            accentHex: "#52525B"
        ),
        ClipCollection(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID(),
            name: "Design",
            icon: "swatchpalette.fill",
            accentHex: "#B45309"
        ),
        ClipCollection(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID(),
            name: "Links",
            icon: "bookmark.fill",
            accentHex: "#2563EB"
        )
    ]
}

struct ClipItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var type: ClipType
    var title: String?
    var textContent: String?
    var ocrText: String?
    var imageFilename: String?
    var thumbnailFilename: String?
    var filePaths: [String]?
    var colorHex: String?
    var sourceAppName: String?
    var sourceAppBundleID: String?
    var createdAt: Date = Date()
    var lastUsedAt: Date = Date()
    var copyCount: Int = 1
    var isPinned: Bool = false
    var collectionIDs: [UUID] = []
    var tags: [String] = []
    var characterCount: Int?
    var imageWidth: Int?
    var imageHeight: Int?
    var contentHash: String

    init(
        id: UUID = UUID(),
        type: ClipType,
        title: String? = nil,
        textContent: String? = nil,
        ocrText: String? = nil,
        imageFilename: String? = nil,
        thumbnailFilename: String? = nil,
        filePaths: [String]? = nil,
        colorHex: String? = nil,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        createdAt: Date = Date(),
        lastUsedAt: Date = Date(),
        copyCount: Int = 1,
        isPinned: Bool = false,
        collectionIDs: [UUID] = [],
        tags: [String] = [],
        characterCount: Int? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        contentHash: String
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.textContent = textContent
        self.ocrText = ocrText
        self.imageFilename = imageFilename
        self.thumbnailFilename = thumbnailFilename
        self.filePaths = filePaths
        self.colorHex = colorHex
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.copyCount = copyCount
        self.isPinned = isPinned
        self.collectionIDs = collectionIDs
        self.tags = tags
        self.characterCount = characterCount
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.contentHash = contentHash
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        type = try c.decode(ClipType.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        textContent = try c.decodeIfPresent(String.self, forKey: .textContent)
        ocrText = try c.decodeIfPresent(String.self, forKey: .ocrText)
        imageFilename = try c.decodeIfPresent(String.self, forKey: .imageFilename)
        thumbnailFilename = try c.decodeIfPresent(String.self, forKey: .thumbnailFilename)
        filePaths = try c.decodeIfPresent([String].self, forKey: .filePaths)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
        sourceAppName = try c.decodeIfPresent(String.self, forKey: .sourceAppName)
        sourceAppBundleID = try c.decodeIfPresent(String.self, forKey: .sourceAppBundleID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastUsedAt = try c.decodeIfPresent(Date.self, forKey: .lastUsedAt) ?? createdAt
        copyCount = try c.decodeIfPresent(Int.self, forKey: .copyCount) ?? 1
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        collectionIDs = try c.decodeIfPresent([UUID].self, forKey: .collectionIDs) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        characterCount = try c.decodeIfPresent(Int.self, forKey: .characterCount)
        imageWidth = try c.decodeIfPresent(Int.self, forKey: .imageWidth)
        imageHeight = try c.decodeIfPresent(Int.self, forKey: .imageHeight)
        contentHash = try c.decodeIfPresent(String.self, forKey: .contentHash) ?? id.uuidString
    }

    /// Strips a leading ASCII `www.` prefix case-insensitively without compiling a regular expression.
    static func strippingWWWPrefix(from host: String) -> String {
        let utf8 = host.utf8
        guard utf8.count > 4 else { return host }
        let i0 = utf8.startIndex
        let i1 = utf8.index(after: i0)
        let i2 = utf8.index(after: i1)
        let i3 = utf8.index(after: i2)
        let isW: (UInt8) -> Bool = { $0 == 0x77 || $0 == 0x57 }
        if isW(utf8[i0]), isW(utf8[i1]), isW(utf8[i2]), utf8[i3] == 0x2E {
            return String(host.dropFirst(4))
        }
        return host
    }

    /// Scans forward without splitting the whole buffer and returns up to `maxLength` characters
    /// from the first line containing non-whitespace characters.
    private static func firstTrimmedLinePrefix(in text: String, maxLength: Int) -> String? {
        guard maxLength > 0, !text.isEmpty else { return nil }
        var idx = text.startIndex
        let end = text.endIndex
        while idx < end {
            while idx < end {
                let ch = text[idx]
                if ch.isNewline || !ch.isWhitespace {
                    break
                }
                idx = text.index(after: idx)
            }
            if idx >= end { return nil }
            let ch = text[idx]
            if ch.isNewline {
                idx = text.index(after: idx)
                continue
            }
            let contentStart = idx
            var count = 0
            var lastNonWhitespaceEnd = idx
            while idx < end && count < maxLength {
                let c = text[idx]
                if c.isNewline {
                    break
                }
                let next = text.index(after: idx)
                if !c.isWhitespace {
                    lastNonWhitespaceEnd = next
                }
                idx = next
                count += 1
            }
            return String(text[contentStart..<lastNonWhitespaceEnd])
        }
        return nil
    }

    /// Returns up to `maxLength` characters starting at the first non-whitespace/newline character,
    /// avoiding a full-string trimmed copy on long OCR captures.
    private static func trimmedPrefix(in text: String, maxLength: Int) -> String? {
        guard maxLength > 0, !text.isEmpty else { return nil }
        let end = text.endIndex
        var start = text.startIndex
        while start < end {
            let c = text[start]
            if !c.isWhitespace && !c.isNewline {
                break
            }
            start = text.index(after: start)
        }
        guard start < end else { return nil }
        var cursor = start
        var count = 0
        var lastVisibleEnd = start
        while cursor < end && count < maxLength {
            let c = text[cursor]
            let next = text.index(after: cursor)
            if !c.isWhitespace && !c.isNewline {
                lastVisibleEnd = next
            }
            cursor = next
            count += 1
        }
        return String(text[start..<lastVisibleEnd])
    }

    var displayTitle: String {
        if let title, title.contains(where: { !$0.isWhitespace && !$0.isNewline }) {
            return title
        }
        switch type {
        case .color:
            return colorHex ?? textContent ?? "Color"
        case .link:
            if let raw = textContent, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
               let host = url.host {
                return Self.strippingWWWPrefix(from: host)
            }
            return textContent ?? "Link"
        case .file:
            if let paths = filePaths, !paths.isEmpty {
                let first = (paths[0] as NSString).lastPathComponent
                return paths.count > 1 ? "\(first) +\(paths.count - 1)" : first
            }
            return "File"
        case .screenshot:
            if let ocrText, let prefix = Self.trimmedPrefix(in: ocrText, maxLength: 48) {
                return prefix
            }
            return "Screenshot"
        case .image:
            if let w = imageWidth, let h = imageHeight {
                return "Image \(w)×\(h)"
            }
            return "Image"
        case .svg:
            return "SVG Vector"
        case .code:
            return (textContent.flatMap { Self.firstTrimmedLinePrefix(in: $0, maxLength: 48) }) ?? "Code Snippet"
        case .text:
            return (textContent.flatMap { Self.firstTrimmedLinePrefix(in: $0, maxLength: 48) }) ?? "Text Clip"
        }
    }

    var searchableText: String {
        [
            title,
            textContent,
            ocrText,
            colorHex,
            sourceAppName,
            type.displayName,
            tags.map { "#\($0)" }.joined(separator: " "),
            filePaths?.map { ($0 as NSString).lastPathComponent }.joined(separator: " ")
        ]
        .compactMap { $0 }
        .joined(separator: "\n")
        .lowercased()
    }

    /// Checks whether a pre-lowercased search token matches any searchable field without
    /// concatenating and lowercasing the entire payload on every clip.
    func containsSearchToken(_ lowercasedToken: String) -> Bool {
        guard !lowercasedToken.isEmpty else { return true }
        if lowercasedToken.contains("\n") {
            return searchableText.contains(lowercasedToken)
        }
        if let title, title.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        if let colorHex, colorHex.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        if let sourceAppName, sourceAppName.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        if type.displayName.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        if !tags.isEmpty {
            if lowercasedToken == "#" {
                return true
            }
            if lowercasedToken.contains(" ") {
                let joined = tags.map { "#\($0)" }.joined(separator: " ")
                if joined.range(of: lowercasedToken, options: .caseInsensitive) != nil {
                    return true
                }
            } else if lowercasedToken.hasPrefix("#") {
                let suffix = lowercasedToken.dropFirst()
                if tags.contains(where: { $0.range(of: suffix, options: [.caseInsensitive, .anchored]) != nil }) {
                    return true
                }
            } else if tags.contains(where: { $0.range(of: lowercasedToken, options: .caseInsensitive) != nil }) {
                return true
            }
        }
        if let filePaths, !filePaths.isEmpty {
            if lowercasedToken.contains(" ") && filePaths.count > 1 {
                let joined = filePaths.map { ($0 as NSString).lastPathComponent }.joined(separator: " ")
                if joined.range(of: lowercasedToken, options: .caseInsensitive) != nil {
                    return true
                }
            } else if filePaths.contains(where: {
                ($0 as NSString).lastPathComponent.range(of: lowercasedToken, options: .caseInsensitive) != nil
            }) {
                return true
            }
        }
        if let textContent, textContent.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        if let ocrText, ocrText.range(of: lowercasedToken, options: .caseInsensitive) != nil {
            return true
        }
        return false
    }

    var relativeTimestamp: String {
        localizedRelativeTimestamp(in: .en)
    }

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.timeZone = .autoupdatingCurrent
        f.dateStyle = .short
        return f
    }()

    func localizedRelativeTimestamp(in language: AppLanguage) -> String {
        let interval = Date().timeIntervalSince(lastUsedAt)
        if interval < 5 { return L10n.string(.justNow, language: language) }
        if interval < 60 { return L10n.format(.secondsAgo, language: language, Int(interval)) }
        if interval < 3600 { return L10n.format(.minutesAgo, language: language, Int(interval / 60)) }
        if interval < 86400 { return L10n.format(.hoursAgo, language: language, Int(interval / 3600)) }
        let days = Int(interval / 86400)
        if days == 1 { return L10n.string(.yesterday, language: language) }
        if days < 7 { return L10n.format(.daysAgo, language: language, days) }
        return Self.shortDateFormatter.string(from: lastUsedAt)
    }

    var resolutionText: String? {
        guard let w = imageWidth, let h = imageHeight, w > 0, h > 0 else { return nil }
        return "\(w) × \(h)"
    }
}

enum TimelineFilter: Hashable, Identifiable {
    case all
    case pinned
    case type(ClipType)
    case collection(UUID)

    var id: String {
        switch self {
        case .all: return "all"
        case .pinned: return "pinned"
        case .type(let t): return "type_\(t.rawValue)"
        case .collection(let id): return "col_\(id.uuidString)"
        }
    }
}

enum ClipSortOrder: String, Codable, CaseIterable, Identifiable {
    case recent
    case mostUsed

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .recent: return .sortRecent
        case .mostUsed: return .sortMostUsed
        }
    }
}

struct KlipraBackupPayload: Codable {
    var version: Int = 1
    var exportedAt: Date = Date()
    var collections: [ClipCollection]
    var clips: [ClipItem]

    enum CodingKeys: String, CodingKey {
        case version, exportedAt, collections, clips
    }

    init(version: Int = 1, exportedAt: Date = Date(), collections: [ClipCollection], clips: [ClipItem]) {
        self.version = version
        self.exportedAt = exportedAt
        self.collections = collections
        self.clips = clips
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.exportedAt = try container.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        self.collections = try container.decodeIfPresent([ClipCollection].self, forKey: .collections) ?? []
        self.clips = try container.decodeIfPresent([ClipItem].self, forKey: .clips) ?? []
    }
}

// MARK: - Freely Recordable Keyboard Shortcut Model

/// Represents any macOS keyboard shortcut using ANSI virtual key code + Carbon modifier bitmask.
struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let cmdMask: UInt32 = UInt32(cmdKey)
    static let shiftMask: UInt32 = UInt32(shiftKey)
    static let optionMask: UInt32 = UInt32(optionKey)
    static let controlMask: UInt32 = UInt32(controlKey)
    static let allCarbonModifiersMask: UInt32 = cmdMask | shiftMask | optionMask | controlMask

    init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers & Self.allCarbonModifiersMask
    }

    init(keyCode: Int, carbonModifiers: UInt32) {
        self.init(keyCode: UInt32(keyCode), carbonModifiers: carbonModifiers)
    }

    var eventModifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & Self.controlMask != 0 { flags.insert(.control) }
        if carbonModifiers & Self.optionMask != 0 { flags.insert(.option) }
        if carbonModifiers & Self.shiftMask != 0 { flags.insert(.shift) }
        if carbonModifiers & Self.cmdMask != 0 { flags.insert(.command) }
        return flags
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let clean = flags.intersection([.control, .option, .shift, .command])
        var mask: UInt32 = 0
        if clean.contains(.control) { mask |= controlMask }
        if clean.contains(.option) { mask |= optionMask }
        if clean.contains(.shift) { mask |= shiftMask }
        if clean.contains(.command) { mask |= cmdMask }
        return mask
    }

    static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        let fKeys: Set<UInt32> = [
            UInt32(kVK_F1), UInt32(kVK_F2), UInt32(kVK_F3), UInt32(kVK_F4),
            UInt32(kVK_F5), UInt32(kVK_F6), UInt32(kVK_F7), UInt32(kVK_F8),
            UInt32(kVK_F9), UInt32(kVK_F10), UInt32(kVK_F11), UInt32(kVK_F12)
        ]
        return fKeys.contains(keyCode)
    }

    /// Creates a validated shortcut from a live macOS key-down `NSEvent`.
    /// Rejects bare `Esc` (reserved for cancelling recording) and bare typing keys when modifiers are required.
    static func from(event: NSEvent, allowUnmodifiedSpecialKey: Bool = false) -> KeyCombo? {
        let code = UInt32(event.keyCode)
        // Escape (53) is reserved for cancelling recording
        if code == UInt32(kVK_Escape) { return nil }
        // Ignore pure modifier keys
        let modifierOnlyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
        if modifierOnlyCodes.contains(code) { return nil }

        let mods = carbonModifiers(from: event.modifierFlags)
        let isSpecialUnmodified = isFunctionKey(code)
            || code == UInt32(kVK_Space)
            || code == UInt32(kVK_Delete)
            || code == UInt32(kVK_ForwardDelete)

        if mods == 0 {
            if allowUnmodifiedSpecialKey && isSpecialUnmodified {
                return KeyCombo(keyCode: code, carbonModifiers: 0)
            }
            if isFunctionKey(code) {
                return KeyCombo(keyCode: code, carbonModifiers: 0)
            }
            return nil
        }

        // Reject bare Shift+letter for global hotkeys (would break normal capital letter typing)
        if !allowUnmodifiedSpecialKey && mods == shiftMask && !isFunctionKey(code) {
            return nil
        }

        return KeyCombo(keyCode: code, carbonModifiers: mods)
    }

    func matches(_ event: NSEvent) -> Bool {
        guard UInt32(event.keyCode) == keyCode else { return false }
        let mods = Self.carbonModifiers(from: event.modifierFlags)
        return mods == carbonModifiers
    }

    func matchesWithAddedShift(keyCode eventKeyCode: UInt32, carbonModifiers eventModifiers: UInt32) -> Bool {
        guard carbonModifiers != 0, carbonModifiers & Self.shiftMask == 0 else { return false }
        let normalized = eventModifiers & Self.allCarbonModifiersMask
        return eventKeyCode == keyCode && normalized == (carbonModifiers | Self.shiftMask)
    }

    func matchesWithAddedShift(_ event: NSEvent) -> Bool {
        matchesWithAddedShift(
            keyCode: UInt32(event.keyCode),
            carbonModifiers: Self.carbonModifiers(from: event.modifierFlags)
        )
    }

    var shiftedCompactKeys: String? {
        guard carbonModifiers != 0, carbonModifiers & Self.shiftMask == 0 else { return nil }
        return KeyCombo(keyCode: keyCode, carbonModifiers: carbonModifiers | Self.shiftMask).compactKeys
    }

    var modifierSymbols: [String] {
        var parts: [String] = []
        if carbonModifiers & Self.controlMask != 0 { parts.append("⌃") }
        if carbonModifiers & Self.optionMask != 0 { parts.append("⌥") }
        if carbonModifiers & Self.shiftMask != 0 { parts.append("⇧") }
        if carbonModifiers & Self.cmdMask != 0 { parts.append("⌘") }
        return parts
    }

    var keySymbol: String {
        Self.keyDisplayName(for: keyCode)
    }

    var displayKeys: String {
        let parts = modifierSymbols + [keySymbol]
        return parts.joined(separator: " ")
    }

    var compactKeys: String {
        let mods = modifierSymbols.joined()
        return mods + keySymbol
    }

    static func keyDisplayName(for code: UInt32) -> String {
        switch Int(code) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return, kVK_ANSI_KeypadEnter: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Escape: return "Esc"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_Home: return "Home"
        case kVK_End: return "End"
        case kVK_PageUp: return "PgUp"
        case kVK_PageDown: return "PgDn"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Grave: return "`"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key\(code)"
        }
    }
}

enum QuickPasteSlotsModifierPreset: String, Codable, CaseIterable, Identifiable {
    case ctrlCmd
    case optCmd
    case ctrlOpt
    case ctrlShift
    case disabled

    var id: String { rawValue }

    var carbonModifiers: UInt32? {
        switch self {
        case .ctrlCmd: return KeyCombo.controlMask | KeyCombo.cmdMask
        case .optCmd: return KeyCombo.optionMask | KeyCombo.cmdMask
        case .ctrlOpt: return KeyCombo.controlMask | KeyCombo.optionMask
        case .ctrlShift: return KeyCombo.controlMask | KeyCombo.shiftMask
        case .disabled: return nil
        }
    }

    var displayRange: String {
        switch self {
        case .ctrlCmd: return "⌃ ⌘ 1 … 9"
        case .optCmd: return "⌥ ⌘ 1 … 9"
        case .ctrlOpt: return "⌃ ⌥ 1 … 9"
        case .ctrlShift: return "⌃ ⇧ 1 … 9"
        case .disabled: return "—"
        }
    }

    var compactPrefix: String? {
        switch self {
        case .ctrlCmd: return "⌃⌘"
        case .optCmd: return "⌥⌘"
        case .ctrlOpt: return "⌃⌥"
        case .ctrlShift: return "⌃⇧"
        case .disabled: return nil
        }
    }
}

/// Complete customizable keyboard shortcuts across Global Hotkeys and In-App actions.
struct CustomShortcuts: Codable, Equatable {
    // Global Hotkeys (work from any app via Carbon)
    var toggleTimeline: KeyCombo = KeyCombo(keyCode: kVK_ANSI_V, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
    var toggleNotch: KeyCombo = KeyCombo(keyCode: kVK_ANSI_N, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
    var togglePasteQueue: KeyCombo = KeyCombo(keyCode: kVK_ANSI_E, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
    var pasteNextQueue: KeyCombo = KeyCombo(keyCode: kVK_ANSI_P, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
    var quickPasteSlotsModifier: QuickPasteSlotsModifierPreset = .ctrlCmd

    // In-App Panel Shortcuts (Timeline & Notch Shelf)
    var quickPreview: KeyCombo = KeyCombo(keyCode: kVK_Space, carbonModifiers: 0)
    var focusSearch: KeyCombo = KeyCombo(keyCode: kVK_ANSI_F, carbonModifiers: KeyCombo.cmdMask)
    var pinClip: KeyCombo = KeyCombo(keyCode: kVK_ANSI_P, carbonModifiers: KeyCombo.cmdMask)
    var enqueueClip: KeyCombo = KeyCombo(keyCode: kVK_ANSI_E, carbonModifiers: KeyCombo.cmdMask)
    var deleteClip: KeyCombo = KeyCombo(keyCode: kVK_Delete, carbonModifiers: KeyCombo.cmdMask)
    var undoDelete: KeyCombo = KeyCombo(keyCode: kVK_ANSI_Z, carbonModifiers: KeyCombo.cmdMask)
    var newSnippet: KeyCombo = KeyCombo(keyCode: kVK_ANSI_N, carbonModifiers: KeyCombo.cmdMask)
    var copyPlainText: KeyCombo = KeyCombo(keyCode: kVK_ANSI_C, carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask)
    var cycleNotchMode: KeyCombo = KeyCombo(keyCode: kVK_ANSI_M, carbonModifiers: KeyCombo.cmdMask)
    var toggleSort: KeyCombo = KeyCombo(keyCode: kVK_ANSI_S, carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask)
    var resetFilters: KeyCombo = KeyCombo(keyCode: kVK_ANSI_R, carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CustomShortcuts()
        toggleTimeline = try c.decodeIfPresent(KeyCombo.self, forKey: .toggleTimeline) ?? d.toggleTimeline
        toggleNotch = try c.decodeIfPresent(KeyCombo.self, forKey: .toggleNotch) ?? d.toggleNotch
        togglePasteQueue = try c.decodeIfPresent(KeyCombo.self, forKey: .togglePasteQueue) ?? d.togglePasteQueue
        pasteNextQueue = try c.decodeIfPresent(KeyCombo.self, forKey: .pasteNextQueue) ?? d.pasteNextQueue
        quickPasteSlotsModifier = try c.decodeIfPresent(QuickPasteSlotsModifierPreset.self, forKey: .quickPasteSlotsModifier) ?? d.quickPasteSlotsModifier
        quickPreview = try c.decodeIfPresent(KeyCombo.self, forKey: .quickPreview) ?? d.quickPreview
        focusSearch = try c.decodeIfPresent(KeyCombo.self, forKey: .focusSearch) ?? d.focusSearch
        pinClip = try c.decodeIfPresent(KeyCombo.self, forKey: .pinClip) ?? d.pinClip
        enqueueClip = try c.decodeIfPresent(KeyCombo.self, forKey: .enqueueClip) ?? d.enqueueClip
        deleteClip = try c.decodeIfPresent(KeyCombo.self, forKey: .deleteClip) ?? d.deleteClip
        undoDelete = try c.decodeIfPresent(KeyCombo.self, forKey: .undoDelete) ?? d.undoDelete
        newSnippet = try c.decodeIfPresent(KeyCombo.self, forKey: .newSnippet) ?? d.newSnippet
        copyPlainText = try c.decodeIfPresent(KeyCombo.self, forKey: .copyPlainText) ?? d.copyPlainText
        cycleNotchMode = try c.decodeIfPresent(KeyCombo.self, forKey: .cycleNotchMode) ?? d.cycleNotchMode
        toggleSort = try c.decodeIfPresent(KeyCombo.self, forKey: .toggleSort) ?? d.toggleSort
        resetFilters = try c.decodeIfPresent(KeyCombo.self, forKey: .resetFilters) ?? d.resetFilters
    }

    var hasCustomizations: Bool {
        self != CustomShortcuts()
    }

    var allGlobalCombos: [KeyCombo] {
        [toggleTimeline, toggleNotch, togglePasteQueue, pasteNextQueue]
    }
}

enum TimelineHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case ctrlCmdV
    case shiftCmdV
    case optCmdV
    case optSpace

    var id: String { rawValue }

    var keyCombo: KeyCombo {
        switch self {
        case .ctrlCmdV: return KeyCombo(keyCode: kVK_ANSI_V, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
        case .shiftCmdV: return KeyCombo(keyCode: kVK_ANSI_V, carbonModifiers: KeyCombo.shiftMask | KeyCombo.cmdMask)
        case .optCmdV: return KeyCombo(keyCode: kVK_ANSI_V, carbonModifiers: KeyCombo.optionMask | KeyCombo.cmdMask)
        case .optSpace: return KeyCombo(keyCode: kVK_Space, carbonModifiers: KeyCombo.optionMask)
        }
    }

    var displayKeys: String {
        switch self {
        case .ctrlCmdV: return "⌃ ⌘ V"
        case .shiftCmdV: return "⇧ ⌘ V"
        case .optCmdV: return "⌥ ⌘ V"
        case .optSpace: return "⌥ Space"
        }
    }

    var compactKeys: String {
        switch self {
        case .ctrlCmdV: return "⌃⌘V"
        case .shiftCmdV: return "⇧⌘V"
        case .optCmdV: return "⌥⌘V"
        case .optSpace: return "⌥Space"
        }
    }
}

enum NotchHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case ctrlCmdN
    case shiftCmdN
    case optCmdN

    var id: String { rawValue }

    var keyCombo: KeyCombo {
        switch self {
        case .ctrlCmdN: return KeyCombo(keyCode: kVK_ANSI_N, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
        case .shiftCmdN: return KeyCombo(keyCode: kVK_ANSI_N, carbonModifiers: KeyCombo.shiftMask | KeyCombo.cmdMask)
        case .optCmdN: return KeyCombo(keyCode: kVK_ANSI_N, carbonModifiers: KeyCombo.optionMask | KeyCombo.cmdMask)
        }
    }

    var displayKeys: String {
        switch self {
        case .ctrlCmdN: return "⌃ ⌘ N"
        case .shiftCmdN: return "⇧ ⌘ N"
        case .optCmdN: return "⌥ ⌘ N"
        }
    }

    var compactKeys: String {
        switch self {
        case .ctrlCmdN: return "⌃⌘N"
        case .shiftCmdN: return "⇧⌘N"
        case .optCmdN: return "⌥⌘N"
        }
    }
}

enum PasteQueueHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case ctrlCmdE
    case shiftCmdE
    case optCmdQ
    case optCmdE

    var id: String { rawValue }

    var keyCombo: KeyCombo {
        switch self {
        case .ctrlCmdE: return KeyCombo(keyCode: kVK_ANSI_E, carbonModifiers: KeyCombo.controlMask | KeyCombo.cmdMask)
        case .shiftCmdE: return KeyCombo(keyCode: kVK_ANSI_E, carbonModifiers: KeyCombo.shiftMask | KeyCombo.cmdMask)
        case .optCmdQ: return KeyCombo(keyCode: kVK_ANSI_Q, carbonModifiers: KeyCombo.optionMask | KeyCombo.cmdMask)
        case .optCmdE: return KeyCombo(keyCode: kVK_ANSI_E, carbonModifiers: KeyCombo.optionMask | KeyCombo.cmdMask)
        }
    }

    var displayKeys: String {
        switch self {
        case .ctrlCmdE: return "⌃ ⌘ E"
        case .shiftCmdE: return "⇧ ⌘ E"
        case .optCmdQ: return "⌥ ⌘ Q"
        case .optCmdE: return "⌥ ⌘ E"
        }
    }

    var compactKeys: String {
        switch self {
        case .ctrlCmdE: return "⌃⌘E"
        case .shiftCmdE: return "⇧⌘E"
        case .optCmdQ: return "⌥⌘Q"
        case .optCmdE: return "⌥⌘E"
        }
    }
}

enum QueueAfterPasteKey: String, Codable, CaseIterable, Identifiable {
    case none
    case tab
    case enter

    var id: String { rawValue }

    var badge: String {
        switch self {
        case .none: return "—"
        case .tab: return "⇥ Tab"
        case .enter: return "↩ Enter"
        }
    }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .system: return .appearanceSystem
        case .light: return .appearanceLight
        case .dark: return .appearanceDark
        }
    }
}

enum CardDensity: String, Codable, CaseIterable, Identifiable {
    case compact
    case comfortable
    case spacious

    var id: String { rawValue }

    var cardWidth: CGFloat {
        switch self {
        case .compact: return 224
        case .comfortable: return 256
        case .spacious: return 286
        }
    }

    var cardHeight: CGFloat {
        switch self {
        case .compact: return 208
        case .comfortable: return 226
        case .spacious: return 244
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .compact: return .densityCompact
        case .comfortable: return .densityComfortable
        case .spacious: return .densitySpacious
        }
    }
}

enum NotchShelfMode: String, Codable, CaseIterable, Identifiable {
    case commandList
    case carousel
    case wingTabs

    var id: String { rawValue }

    var preferredWidth: CGFloat {
        switch self {
        case .commandList: return 708
        case .carousel: return 788
        case .wingTabs: return 724
        }
    }

    var baseExpandedHeight: CGFloat {
        switch self {
        case .commandList: return 344
        case .carousel: return 220
        case .wingTabs: return 88
        }
    }

    var systemImage: String {
        switch self {
        case .commandList: return "sidebar.left"
        case .carousel: return "film.stack"
        case .wingTabs: return "rectangle.split.2x1.fill"
        }
    }

    var next: NotchShelfMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .commandList }
        return all[(idx + 1) % all.count]
    }

    var previous: NotchShelfMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .commandList }
        return all[(idx - 1 + all.count) % all.count]
    }

    var l10nKey: L10nKey {
        switch self {
        case .commandList: return .notchModeCommandList
        case .carousel: return .notchModeCarousel
        case .wingTabs: return .notchModeWingTabs
        }
    }

    var subtitleL10nKey: L10nKey {
        switch self {
        case .commandList: return .notchModeCommandListDesc
        case .carousel: return .notchModeCarouselDesc
        case .wingTabs: return .notchModeWingTabsDesc
        }
    }
}

enum NotchVisualStyle: String, Codable, CaseIterable, Identifiable {
    case obsidian
    case frostedGlass
    case aurora
    case minimal
    case titanium
    case cyberNeon
    case sunsetGlow
    case emeraldGlass

    /// Curated primary styles shown in the streamlined Settings UI (keeps full 8-case decoding compatibility).
    static let curatedPrimary: [NotchVisualStyle] = [.obsidian, .frostedGlass, .aurora, .minimal]

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .obsidian: return .notchStyleObsidian
        case .frostedGlass: return .notchStyleFrosted
        case .aurora: return .notchStyleAurora
        case .minimal: return .notchStyleMinimal
        case .titanium: return .notchStyleTitanium
        case .cyberNeon: return .notchStyleCyberNeon
        case .sunsetGlow: return .notchStyleSunsetGlow
        case .emeraldGlass: return .notchStyleEmeraldGlass
        }
    }

    var systemImage: String {
        switch self {
        case .obsidian: return "moon.fill"
        case .frostedGlass: return "sparkles.rectangle.stack"
        case .aurora: return "wand.and.stars"
        case .minimal: return "circle.lefthalf.filled"
        case .titanium: return "shield.lefthalf.filled"
        case .cyberNeon: return "bolt.horizontal.fill"
        case .sunsetGlow: return "sun.horizon.fill"
        case .emeraldGlass: return "leaf.fill"
        }
    }

    var next: NotchVisualStyle {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .obsidian }
        return all[(idx + 1) % all.count]
    }

    var previous: NotchVisualStyle {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .obsidian }
        return all[(idx - 1 + all.count) % all.count]
    }
}

enum NotchAccentTint: String, Codable, CaseIterable, Identifiable {
    case dynamic
    case indigo
    case rose
    case emerald
    case amber
    case cyan
    case monochrome

    var id: String { rawValue }

    var fixedColor: Color? {
        switch self {
        case .dynamic: return nil
        case .indigo: return Color(hex: "#818CF8") ?? .indigo
        case .rose: return Color(hex: "#F472B6") ?? .pink
        case .emerald: return Color(hex: "#34D399") ?? .green
        case .amber: return Color(hex: "#FBBF24") ?? .orange
        case .cyan: return Color(hex: "#22D3EE") ?? .cyan
        case .monochrome: return Color.white.opacity(0.86)
        }
    }

    var swatchColor: Color {
        fixedColor ?? (Color(hex: "#818CF8") ?? .indigo)
    }

    var l10nKey: L10nKey {
        switch self {
        case .dynamic: return .notchAccentDynamic
        case .indigo: return .notchAccentIndigo
        case .rose: return .notchAccentRose
        case .emerald: return .notchAccentEmerald
        case .amber: return .notchAccentAmber
        case .cyan: return .notchAccentCyan
        case .monochrome: return .notchAccentMonochrome
        }
    }
}

enum NotchCardStyle: String, Codable, CaseIterable, Identifiable {
    case richVisual
    case glassMinimal
    case compactList

    var id: String { rawValue }

    var widthMultiplier: CGFloat {
        switch self {
        case .richVisual: return 1.0
        case .glassMinimal: return 1.0
        case .compactList: return 0.82
        }
    }

    var systemImage: String {
        switch self {
        case .richVisual: return "rectangle.grid.2x2.fill"
        case .glassMinimal: return "sparkles.square.filled.on.square"
        case .compactList: return "rectangle.split.3x1.fill"
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .richVisual: return .notchCardRichVisual
        case .glassMinimal: return .notchCardGlassMinimal
        case .compactList: return .notchCardCompactList
        }
    }
}

enum NotchAnimationStyle: String, Codable, CaseIterable, Identifiable {
    case silky
    case snappy
    case bouncy
    case minimal

    /// Streamlined 2-preset motion system in Settings: Apple Liquid Native & Crisp Linear.
    static let curatedPrimary: [NotchAnimationStyle] = [.silky, .minimal]

    var id: String { rawValue }

    var normalizedPrimary: NotchAnimationStyle {
        self == .minimal ? .minimal : .silky
    }

    var isCrispLinear: Bool {
        self == .minimal
    }

    func expandAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeOut(duration: 0.14)
        }
        switch self {
        case .silky: return .spring(response: 0.26, dampingFraction: 0.88)
        case .snappy: return .spring(response: 0.20, dampingFraction: 0.90)
        case .bouncy: return .interpolatingSpring(mass: 0.80, stiffness: 290, damping: 18)
        case .minimal: return .easeOut(duration: 0.14)
        }
    }

    func collapseAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeInOut(duration: 0.12)
        }
        switch self {
        case .silky: return .spring(response: 0.24, dampingFraction: 0.90)
        case .snappy: return .spring(response: 0.18, dampingFraction: 0.94)
        case .bouncy: return .spring(response: 0.28, dampingFraction: 0.80)
        case .minimal: return .easeInOut(duration: 0.12)
        }
    }

    func selectionAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeOut(duration: 0.12)
        }
        switch self {
        case .silky: return .spring(response: 0.20, dampingFraction: 0.88)
        case .snappy: return .spring(response: 0.16, dampingFraction: 0.90)
        case .bouncy: return .spring(response: 0.24, dampingFraction: 0.74)
        case .minimal: return .easeOut(duration: 0.12)
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .silky: return .notchAnimSilky
        case .snappy: return .notchAnimSnappy
        case .bouncy: return .notchAnimBouncy
        case .minimal: return .notchAnimMinimal
        }
    }
}

enum NotchWhisperStyle: String, Codable, CaseIterable, Identifiable {
    case subtleGlow
    case minimalLine
    case pillDot

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .subtleGlow: return .notchWhisperSubtleGlow
        case .minimalLine: return .notchWhisperMinimalLine
        case .pillDot: return .notchWhisperPillDot
        }
    }
}

enum NotchShelfSize: String, Codable, CaseIterable, Identifiable {
    case compact
    case standard
    case spacious

    var id: String { rawValue }

    var preferredShellWidth: CGFloat {
        switch self {
        case .compact: return 688
        case .standard: return 788
        case .spacious: return 884
        }
    }

    var tileWidth: CGFloat {
        switch self {
        case .compact: return 114
        case .standard: return 126
        case .spacious: return 140
        }
    }

    var tileHeight: CGFloat {
        switch self {
        case .compact: return 108
        case .standard: return 118
        case .spacious: return 128
        }
    }

    var dropZoneWidth: CGFloat {
        switch self {
        case .compact: return 88
        case .standard: return 98
        case .spacious: return 108
        }
    }

    var expandedBaseHeight: CGFloat {
        switch self {
        case .compact: return 208
        case .standard: return 220
        case .spacious: return 234
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .compact: return .notchSizeCompact
        case .standard: return .notchSizeStandard
        case .spacious: return .notchSizeSpacious
        }
    }
}

enum NotchCollapseDelay: String, Codable, CaseIterable, Identifiable {
    case fast
    case balanced
    case relaxed

    var id: String { rawValue }

    var seconds: TimeInterval {
        switch self {
        case .fast: return 0.28
        case .balanced: return 0.45
        case .relaxed: return 0.85
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .fast: return .notchDelayFast
        case .balanced: return .notchDelayBalanced
        case .relaxed: return .notchDelayRelaxed
        }
    }
}

enum NotchExternalDisplayMode: String, Codable, CaseIterable, Identifiable {
    case autoHideEdge
    case belowMenuBar
    case builtInOnly
    case topEdgePill

    var id: String { rawValue }

    var l10nKey: L10nKey {
        switch self {
        case .autoHideEdge: return .notchExternalAutoHide
        case .belowMenuBar: return .notchExternalBelowMenuBar
        case .builtInOnly: return .notchExternalBuiltInOnly
        case .topEdgePill: return .notchExternalTopEdge
        }
    }

    var descriptionL10nKey: L10nKey {
        switch self {
        case .autoHideEdge: return .notchExternalAutoHideDesc
        case .belowMenuBar: return .notchExternalBelowMenuBarDesc
        case .builtInOnly: return .notchExternalBuiltInOnlyDesc
        case .topEdgePill: return .notchExternalTopEdgeDesc
        }
    }
}

enum NotchTriggerMode: String, Codable, CaseIterable, Identifiable {
    case hoverAndClick
    case hoverInstant
    case clickOnly

    var id: String { rawValue }

    var hoverDelaySeconds: TimeInterval? {
        switch self {
        case .hoverAndClick: return 0.12
        case .hoverInstant: return 0.045
        case .clickOnly: return nil
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .hoverAndClick: return .notchTriggerHoverClick
        case .hoverInstant: return .notchTriggerHoverFast
        case .clickOnly: return .notchTriggerClickOnly
        }
    }
}

struct AppSettings: Codable, Equatable {
    var language: AppLanguage = .system
    var appearance: AppAppearance = .system
    var cardDensity: CardDensity = .comfortable
    var timelineHotkey: TimelineHotkeyPreset = .ctrlCmdV
    var notchHotkey: NotchHotkeyPreset = .ctrlCmdN
    var pasteQueueHotkey: PasteQueueHotkeyPreset = .ctrlCmdE
    var shortcuts: CustomShortcuts = CustomShortcuts()
    var historyLimit: Int = 500
    var directPasteEnabled: Bool = true
    var pasteAsPlainTextByDefault: Bool = false
    var notchShelfEnabled: Bool = true
    var notchHoverToOpen: Bool = true
    var notchShelfMode: NotchShelfMode = .commandList
    var notchVisualStyle: NotchVisualStyle = .obsidian
    var notchAccentTint: NotchAccentTint = .dynamic
    var notchCardStyle: NotchCardStyle = .richVisual
    var notchAnimationStyle: NotchAnimationStyle = .silky
    var notchWhisperStyle: NotchWhisperStyle = .subtleGlow
    var notchExternalDisplayMode: NotchExternalDisplayMode = .autoHideEdge
    var notchTriggerMode: NotchTriggerMode = .hoverAndClick
    var notchShelfSize: NotchShelfSize = .standard
    var notchCollapseDelay: NotchCollapseDelay = .balanced
    var notchDoubleClickPastesLatest: Bool = true
    var notchShowCapturePulse: Bool = true
    var notchHideInFullScreen: Bool = true
    var autoOCREnabled: Bool = true
    var watchScreenshotsFolder: Bool = true
    var ignoreConcealedContent: Bool = true
    var maskSensitiveTokens: Bool = true
    var secretAutoExpireMinutes: Int = 0
    var pinToTopFirst: Bool = false
    var ignoredBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.apple.keychainaccess",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
        "com.lastpass.LastPass",
        "com.dashlane.Dashlane"
    ]
    var playSoundOnCopy: Bool = false
    var showInDock: Bool = true
    var autoCheckUpdates: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? defaults.language
        appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? defaults.appearance
        cardDensity = try container.decodeIfPresent(CardDensity.self, forKey: .cardDensity) ?? defaults.cardDensity
        timelineHotkey = try container.decodeIfPresent(TimelineHotkeyPreset.self, forKey: .timelineHotkey) ?? defaults.timelineHotkey
        notchHotkey = try container.decodeIfPresent(NotchHotkeyPreset.self, forKey: .notchHotkey) ?? defaults.notchHotkey
        pasteQueueHotkey = try container.decodeIfPresent(PasteQueueHotkeyPreset.self, forKey: .pasteQueueHotkey) ?? defaults.pasteQueueHotkey
        if let decodedShortcuts = try container.decodeIfPresent(CustomShortcuts.self, forKey: .shortcuts) {
            shortcuts = decodedShortcuts
        } else {
            var migrated = CustomShortcuts()
            migrated.toggleTimeline = timelineHotkey.keyCombo
            migrated.toggleNotch = notchHotkey.keyCombo
            migrated.togglePasteQueue = pasteQueueHotkey.keyCombo
            shortcuts = migrated
        }
        historyLimit = try container.decodeIfPresent(Int.self, forKey: .historyLimit) ?? defaults.historyLimit
        directPasteEnabled = try container.decodeIfPresent(Bool.self, forKey: .directPasteEnabled) ?? defaults.directPasteEnabled
        pasteAsPlainTextByDefault = try container.decodeIfPresent(Bool.self, forKey: .pasteAsPlainTextByDefault) ?? defaults.pasteAsPlainTextByDefault
        notchShelfEnabled = try container.decodeIfPresent(Bool.self, forKey: .notchShelfEnabled) ?? defaults.notchShelfEnabled
        notchHoverToOpen = try container.decodeIfPresent(Bool.self, forKey: .notchHoverToOpen) ?? defaults.notchHoverToOpen
        if let rawMode = try? container.decodeIfPresent(String.self, forKey: .notchShelfMode) {
            if let parsed = NotchShelfMode(rawValue: rawMode) {
                notchShelfMode = parsed
            } else if rawMode == "bentoGrid" || rawMode == "miniStrip" {
                notchShelfMode = .wingTabs
            } else {
                notchShelfMode = defaults.notchShelfMode
            }
        } else {
            notchShelfMode = defaults.notchShelfMode
        }
        notchVisualStyle = try container.decodeIfPresent(NotchVisualStyle.self, forKey: .notchVisualStyle) ?? defaults.notchVisualStyle
        notchAccentTint = try container.decodeIfPresent(NotchAccentTint.self, forKey: .notchAccentTint) ?? defaults.notchAccentTint
        notchCardStyle = try container.decodeIfPresent(NotchCardStyle.self, forKey: .notchCardStyle) ?? defaults.notchCardStyle
        notchAnimationStyle = try container.decodeIfPresent(NotchAnimationStyle.self, forKey: .notchAnimationStyle) ?? defaults.notchAnimationStyle
        notchWhisperStyle = try container.decodeIfPresent(NotchWhisperStyle.self, forKey: .notchWhisperStyle) ?? defaults.notchWhisperStyle
        notchExternalDisplayMode = try container.decodeIfPresent(NotchExternalDisplayMode.self, forKey: .notchExternalDisplayMode) ?? defaults.notchExternalDisplayMode
        if let decodedTrigger = try container.decodeIfPresent(NotchTriggerMode.self, forKey: .notchTriggerMode) {
            notchTriggerMode = decodedTrigger
        } else {
            notchTriggerMode = notchHoverToOpen ? .hoverAndClick : .clickOnly
        }
        notchShelfSize = try container.decodeIfPresent(NotchShelfSize.self, forKey: .notchShelfSize) ?? defaults.notchShelfSize
        notchCollapseDelay = try container.decodeIfPresent(NotchCollapseDelay.self, forKey: .notchCollapseDelay) ?? defaults.notchCollapseDelay
        notchDoubleClickPastesLatest = try container.decodeIfPresent(Bool.self, forKey: .notchDoubleClickPastesLatest) ?? defaults.notchDoubleClickPastesLatest
        notchShowCapturePulse = try container.decodeIfPresent(Bool.self, forKey: .notchShowCapturePulse) ?? defaults.notchShowCapturePulse
        notchHideInFullScreen = try container.decodeIfPresent(Bool.self, forKey: .notchHideInFullScreen) ?? defaults.notchHideInFullScreen
        autoOCREnabled = try container.decodeIfPresent(Bool.self, forKey: .autoOCREnabled) ?? defaults.autoOCREnabled
        watchScreenshotsFolder = try container.decodeIfPresent(Bool.self, forKey: .watchScreenshotsFolder) ?? defaults.watchScreenshotsFolder
        ignoreConcealedContent = try container.decodeIfPresent(Bool.self, forKey: .ignoreConcealedContent) ?? defaults.ignoreConcealedContent
        maskSensitiveTokens = try container.decodeIfPresent(Bool.self, forKey: .maskSensitiveTokens) ?? defaults.maskSensitiveTokens
        secretAutoExpireMinutes = try container.decodeIfPresent(Int.self, forKey: .secretAutoExpireMinutes) ?? defaults.secretAutoExpireMinutes
        pinToTopFirst = try container.decodeIfPresent(Bool.self, forKey: .pinToTopFirst) ?? defaults.pinToTopFirst
        ignoredBundleIDs = try container.decodeIfPresent([String].self, forKey: .ignoredBundleIDs) ?? defaults.ignoredBundleIDs
        playSoundOnCopy = try container.decodeIfPresent(Bool.self, forKey: .playSoundOnCopy) ?? defaults.playSoundOnCopy
        showInDock = try container.decodeIfPresent(Bool.self, forKey: .showInDock) ?? defaults.showInDock
        autoCheckUpdates = try container.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? defaults.autoCheckUpdates
    }
}

extension ClipItem {
    private static let tagTrimCharacters = CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "_"))

    /// Normalizes a raw user-entered tag for space-delimited `#tag` search queries.
    static func normalizeTag(_ rawTag: String) -> String {
        let stripped = rawTag
            .replacingOccurrences(of: "#", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let parts = stripped
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        return parts
            .joined(separator: "-")
            .trimmingCharacters(in: tagTrimCharacters)
    }
}
