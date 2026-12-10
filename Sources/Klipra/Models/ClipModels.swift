import AppKit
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

    var accentColor: Color {
        switch self {
        case .text: return Color(hex: "#64748B") ?? .gray
        case .link: return Color(hex: "#2563EB") ?? .blue
        case .code: return Color(hex: "#7C3AED") ?? .purple
        case .color: return Color(hex: "#EC4899") ?? .pink
        case .image: return Color(hex: "#10B981") ?? .green
        case .screenshot: return Color(hex: "#F59E0B") ?? .orange
        case .svg: return Color(hex: "#06B6D4") ?? .cyan
        case .file: return Color(hex: "#4F46E5") ?? .indigo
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
            accentHex: "#8B5CF6"
        ),
        ClipCollection(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID(),
            name: "Design",
            icon: "swatchpalette.fill",
            accentHex: "#EC4899"
        ),
        ClipCollection(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID(),
            name: "Links",
            icon: "bookmark.fill",
            accentHex: "#3B82F6"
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

    var displayTitle: String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        switch type {
        case .color:
            return colorHex ?? textContent ?? "Color"
        case .link:
            if let raw = textContent, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
               let host = url.host {
                return host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
            }
            return textContent ?? "Link"
        case .file:
            if let paths = filePaths, !paths.isEmpty {
                let first = URL(fileURLWithPath: paths[0]).lastPathComponent
                return paths.count > 1 ? "\(first) +\(paths.count - 1)" : first
            }
            return "File"
        case .screenshot:
            if let ocrText, !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return String(ocrText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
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
            let firstLine = (textContent ?? "")
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty } ?? "Code Snippet"
            return String(firstLine.prefix(48))
        case .text:
            let firstLine = (textContent ?? "")
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty } ?? "Text Clip"
            return String(firstLine.prefix(48))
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
            filePaths?.map { URL(fileURLWithPath: $0).lastPathComponent }.joined(separator: " ")
        ]
        .compactMap { $0 }
        .joined(separator: "\n")
        .lowercased()
    }

    var relativeTimestamp: String {
        localizedRelativeTimestamp(in: .en)
    }

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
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

enum TimelineHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case ctrlCmdV
    case shiftCmdV
    case optCmdV
    case optSpace

    var id: String { rawValue }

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
    case carousel
    case commandList
    case miniStrip
    case bentoGrid

    var id: String { rawValue }

    var preferredWidth: CGFloat {
        switch self {
        case .carousel: return 788
        case .commandList: return 520
        case .miniStrip: return 700
        case .bentoGrid: return 588
        }
    }

    var baseExpandedHeight: CGFloat {
        switch self {
        case .carousel: return 220
        case .commandList: return 358
        case .miniStrip: return 74
        case .bentoGrid: return 288
        }
    }

    var systemImage: String {
        switch self {
        case .carousel: return "rectangle.split.3x1.fill"
        case .commandList: return "list.bullet.rectangle.portrait.fill"
        case .miniStrip: return "capsule.portrait.tophalf.filled"
        case .bentoGrid: return "square.grid.3x2.fill"
        }
    }

    var next: NotchShelfMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .carousel }
        return all[(idx + 1) % all.count]
    }

    var l10nKey: L10nKey {
        switch self {
        case .carousel: return .notchModeCarousel
        case .commandList: return .notchModeCommandList
        case .miniStrip: return .notchModeMiniStrip
        case .bentoGrid: return .notchModeBentoGrid
        }
    }

    var subtitleL10nKey: L10nKey {
        switch self {
        case .carousel: return .notchModeCarouselDesc
        case .commandList: return .notchModeCommandListDesc
        case .miniStrip: return .notchModeMiniStripDesc
        case .bentoGrid: return .notchModeBentoGridDesc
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

    var id: String { rawValue }

    func expandAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeOut(duration: 0.14)
        }
        switch self {
        case .silky: return .interpolatingSpring(mass: 0.88, stiffness: 265, damping: 23)
        case .snappy: return .spring(response: 0.22, dampingFraction: 0.90)
        case .bouncy: return .interpolatingSpring(mass: 0.80, stiffness: 290, damping: 16.5)
        case .minimal: return .easeOut(duration: 0.14)
        }
    }

    func collapseAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeInOut(duration: 0.12)
        }
        switch self {
        case .silky: return .spring(response: 0.27, dampingFraction: 0.88, blendDuration: 0.05)
        case .snappy: return .spring(response: 0.20, dampingFraction: 0.94)
        case .bouncy: return .spring(response: 0.30, dampingFraction: 0.78)
        case .minimal: return .easeInOut(duration: 0.12)
        }
    }

    func selectionAnimation(reduceMotion: Bool) -> Animation {
        if reduceMotion || self == .minimal {
            return .easeOut(duration: 0.12)
        }
        switch self {
        case .silky: return .spring(response: 0.24, dampingFraction: 0.82)
        case .snappy: return .spring(response: 0.17, dampingFraction: 0.90)
        case .bouncy: return .spring(response: 0.28, dampingFraction: 0.68)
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
    var historyLimit: Int = 500
    var directPasteEnabled: Bool = true
    var pasteAsPlainTextByDefault: Bool = false
    var notchShelfEnabled: Bool = true
    var notchHoverToOpen: Bool = true
    var notchShelfMode: NotchShelfMode = .carousel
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

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? defaults.language
        appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? defaults.appearance
        cardDensity = try container.decodeIfPresent(CardDensity.self, forKey: .cardDensity) ?? defaults.cardDensity
        timelineHotkey = try container.decodeIfPresent(TimelineHotkeyPreset.self, forKey: .timelineHotkey) ?? defaults.timelineHotkey
        notchHotkey = try container.decodeIfPresent(NotchHotkeyPreset.self, forKey: .notchHotkey) ?? defaults.notchHotkey
        historyLimit = try container.decodeIfPresent(Int.self, forKey: .historyLimit) ?? defaults.historyLimit
        directPasteEnabled = try container.decodeIfPresent(Bool.self, forKey: .directPasteEnabled) ?? defaults.directPasteEnabled
        pasteAsPlainTextByDefault = try container.decodeIfPresent(Bool.self, forKey: .pasteAsPlainTextByDefault) ?? defaults.pasteAsPlainTextByDefault
        notchShelfEnabled = try container.decodeIfPresent(Bool.self, forKey: .notchShelfEnabled) ?? defaults.notchShelfEnabled
        notchHoverToOpen = try container.decodeIfPresent(Bool.self, forKey: .notchHoverToOpen) ?? defaults.notchHoverToOpen
        notchShelfMode = try container.decodeIfPresent(NotchShelfMode.self, forKey: .notchShelfMode) ?? defaults.notchShelfMode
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
    }
}
