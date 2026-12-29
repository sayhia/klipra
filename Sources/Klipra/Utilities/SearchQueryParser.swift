import Foundation

enum SearchDateWindow: Equatable {
    case today
    case yesterday
    case last7Days
}

struct ParsedSearchQuery: Equatable {
    var requiredType: ClipType?
    var excludedTypes: Set<ClipType> = []
    var requiredAppFragment: String?
    var excludedAppFragments: [String] = []
    var requirePinned: Bool = false
    var excludePinned: Bool = false
    var requireOCR: Bool = false
    var excludeOCR: Bool = false
    var requireSecret: Bool = false
    var excludeSecret: Bool = false
    var requireAnyTag: Bool = false
    var excludeAnyTag: Bool = false
    var dateWindow: SearchDateWindow?
    var excludedDateWindows: Set<SearchDateWindow> = []
    var requiredTags: [String] = []
    var excludedTags: [String] = []
    var freeTextTokens: [String] = []
    var excludedTextTokens: [String] = []

    private final class CacheBox: NSObject {
        let value: ParsedSearchQuery
        init(_ value: ParsedSearchQuery) { self.value = value }
    }

    private static let parseCache: NSCache<NSString, CacheBox> = {
        let cache = NSCache<NSString, CacheBox>()
        cache.countLimit = 128
        return cache
    }()

    var isEmpty: Bool {
        requiredType == nil
            && excludedTypes.isEmpty
            && requiredAppFragment == nil
            && excludedAppFragments.isEmpty
            && !requirePinned
            && !excludePinned
            && !requireOCR
            && !excludeOCR
            && !requireSecret
            && !excludeSecret
            && !requireAnyTag
            && !excludeAnyTag
            && dateWindow == nil
            && excludedDateWindows.isEmpty
            && requiredTags.isEmpty
            && excludedTags.isEmpty
            && freeTextTokens.isEmpty
            && excludedTextTokens.isEmpty
    }

    /// Precomputed calendar boundaries shared across a single filtering pass.
    struct MatchContext {
        let startOfToday: Date
        let startOfYesterday: Date?
        let startOfWeek: Date?

        init(now: Date = Date(), calendar: Calendar = .current) {
            let today = calendar.startOfDay(for: now)
            self.startOfToday = today
            self.startOfYesterday = calendar.date(byAdding: .day, value: -1, to: today)
            self.startOfWeek = calendar.date(byAdding: .day, value: -7, to: now)
        }
    }

    var hasDateFilter: Bool {
        dateWindow != nil || !excludedDateWindows.isEmpty
    }

    func matches(_ item: ClipItem, now: Date = Date()) -> Bool {
        let context = hasDateFilter ? MatchContext(now: now) : nil
        return matches(item, context: context)
    }

    func matches(_ item: ClipItem, context: MatchContext?) -> Bool {
        if let requiredType, item.type != requiredType {
            return false
        }
        if excludedTypes.contains(item.type) {
            return false
        }
        if let appFrag = requiredAppFragment {
            guard let app = item.sourceAppName,
                  app.range(of: appFrag, options: .caseInsensitive) != nil else {
                return false
            }
        }
        if !excludedAppFragments.isEmpty, let app = item.sourceAppName {
            if excludedAppFragments.contains(where: { app.range(of: $0, options: .caseInsensitive) != nil }) {
                return false
            }
        }
        if requirePinned && !item.isPinned {
            return false
        }
        if excludePinned && item.isPinned {
            return false
        }
        if requireOCR {
            guard let ocr = item.ocrText, ocr.contains(where: { !$0.isWhitespace && !$0.isNewline }) else {
                return false
            }
        }
        if excludeOCR, let ocr = item.ocrText, ocr.contains(where: { !$0.isWhitespace && !$0.isNewline }) {
            return false
        }
        if requireSecret {
            guard let text = item.textContent, SensitiveContentDetector.isLikelySecret(text) else {
                return false
            }
        }
        if excludeSecret, let text = item.textContent, SensitiveContentDetector.isLikelySecret(text) {
            return false
        }
        if requireAnyTag && item.tags.isEmpty {
            return false
        }
        if excludeAnyTag && !item.tags.isEmpty {
            return false
        }
        if let window = dateWindow {
            let bounds = context ?? MatchContext()
            if !Self.itemMatchesDateWindow(item, window: window, bounds: bounds) {
                return false
            }
        }
        if !excludedDateWindows.isEmpty {
            let bounds = context ?? MatchContext()
            for window in excludedDateWindows where Self.itemMatchesDateWindow(item, window: window, bounds: bounds) {
                return false
            }
        }
        for tag in requiredTags {
            if !item.tags.contains(where: { $0.range(of: tag, options: .caseInsensitive) != nil }) {
                return false
            }
        }
        for tag in excludedTags {
            if item.tags.contains(where: { $0.range(of: tag, options: .caseInsensitive) != nil }) {
                return false
            }
        }
        if !freeTextTokens.isEmpty {
            if !freeTextTokens.allSatisfy({ item.containsSearchToken($0) }) {
                return false
            }
        }
        if !excludedTextTokens.isEmpty {
            if excludedTextTokens.contains(where: { item.containsSearchToken($0) }) {
                return false
            }
        }
        return true
    }

    static func parse(_ rawQuery: String) -> ParsedSearchQuery {
        guard !rawQuery.isEmpty else { return ParsedSearchQuery() }
        let shouldCache = rawQuery.utf8.count <= 512
        let key: NSString? = shouldCache ? (rawQuery as NSString) : nil
        if let key, let cached = parseCache.object(forKey: key) {
            return cached.value
        }
        var result = ParsedSearchQuery()
        let rawTokens = tokenizePreservingQuotes(rawQuery)

        for entry in rawTokens {
            let token = entry.text
            let rawLower = token.lowercased()

            // Quoted exact phrase always goes to freeTextTokens (or excluded if prefixed with - before quote),
            // preserving literal characters such as full-width colons.
            if entry.wasQuoted {
                if !rawLower.isEmpty {
                    if entry.isNegated {
                        result.excludedTextTokens.append(rawLower)
                    } else {
                        result.freeTextTokens.append(rawLower)
                    }
                }
                continue
            }

            let lower = normalizeOperatorColon(rawLower)

            // Negation tokens: -type:image, -app:xcode, -tag:draft, -#draft, -is:pinned, -is:secret, -is:today, -word
            if lower.hasPrefix("-"), lower.count > 1 {
                let body = String(lower.dropFirst())
                if body.hasPrefix("type:"), let type = mapClipType(String(body.dropFirst(5))) {
                    result.excludedTypes.insert(type)
                    continue
                } else if body.hasPrefix("app:") {
                    let app = String(body.dropFirst(4))
                    if !app.isEmpty {
                        result.excludedAppFragments.append(app)
                    } else {
                        result.excludedTextTokens.append(body)
                    }
                    continue
                } else if body.hasPrefix("tag:") {
                    let tag = ClipItem.normalizeTag(String(body.dropFirst(4)))
                    if !tag.isEmpty {
                        if !result.excludedTags.contains(tag) {
                            result.excludedTags.append(tag)
                        }
                    } else {
                        result.excludedTextTokens.append(body)
                    }
                    continue
                } else if body.hasPrefix("#"), body.count > 1, ParsedColor.parse(body) == nil {
                    let tag = ClipItem.normalizeTag(String(body.dropFirst()))
                    if tag.contains(where: \.isLetter) {
                        if !result.excludedTags.contains(tag) {
                            result.excludedTags.append(tag)
                        }
                    } else {
                        result.excludedTextTokens.append(body)
                    }
                    continue
                } else if body == "is:pinned" || body == "is:pin" {
                    result.excludePinned = true
                    continue
                } else if body == "has:ocr" || body == "is:ocr" {
                    result.excludeOCR = true
                    continue
                } else if body == "is:secret" || body == "is:sensitive" {
                    result.excludeSecret = true
                    continue
                } else if body == "has:tag" || body == "has:tags" {
                    result.excludeAnyTag = true
                    continue
                } else if body == "is:today" {
                    result.excludedDateWindows.insert(.today)
                    continue
                } else if body == "is:yesterday" {
                    result.excludedDateWindows.insert(.yesterday)
                    continue
                } else if body == "is:week" || body == "is:7d" {
                    result.excludedDateWindows.insert(.last7Days)
                    continue
                } else {
                    result.excludedTextTokens.append(body)
                    continue
                }
            }

            if lower.hasPrefix("type:") {
                let value = String(lower.dropFirst(5))
                if let type = mapClipType(value) {
                    result.requiredType = type
                    continue
                }
            } else if lower.hasPrefix("app:") {
                let value = String(lower.dropFirst(4))
                if !value.isEmpty {
                    result.requiredAppFragment = value
                    continue
                }
            } else if lower.hasPrefix("tag:") {
                let value = ClipItem.normalizeTag(String(lower.dropFirst(4)))
                if !value.isEmpty {
                    if !result.requiredTags.contains(value) {
                        result.requiredTags.append(value)
                    }
                    continue
                }
            } else if lower == "is:pinned" || lower == "is:pin" {
                result.requirePinned = true
                continue
            } else if lower == "has:ocr" || lower == "is:ocr" {
                result.requireOCR = true
                continue
            } else if lower == "is:secret" || lower == "is:sensitive" {
                result.requireSecret = true
                continue
            } else if lower == "has:tag" || lower == "has:tags" {
                result.requireAnyTag = true
                continue
            } else if lower == "is:today" {
                result.dateWindow = .today
                continue
            } else if lower == "is:yesterday" {
                result.dateWindow = .yesterday
                continue
            } else if lower == "is:week" || lower == "is:7d" {
                result.dateWindow = .last7Days
                continue
            } else if lower.hasPrefix("#"), lower.count > 1, ParsedColor.parse(token) == nil {
                let tagBody = ClipItem.normalizeTag(String(lower.dropFirst()))
                if tagBody.contains(where: \.isLetter) {
                    if !result.requiredTags.contains(tagBody) {
                        result.requiredTags.append(tagBody)
                    }
                    continue
                }
            }
            result.freeTextTokens.append(lower)
        }
        if let key {
            parseCache.setObject(CacheBox(result), forKey: key)
        }
        return result
    }

    private struct RawToken {
        let text: String
        let wasQuoted: Bool
        let isNegated: Bool
    }

    private static func tokenizePreservingQuotes(_ raw: String) -> [RawToken] {
        var tokens: [RawToken] = []
        let chars = Array(raw)
        var i = 0
        while i < chars.count {
            while i < chars.count && chars[i].isWhitespace { i += 1 }
            guard i < chars.count else { break }

            // Handle negated quoted phrase: -"foo bar" or -“foo bar”
            if chars[i] == "-", i + 1 < chars.count, isOpeningQuote(chars[i + 1]) {
                let opener = chars[i + 1]
                i += 2
                var buf: [Character] = []
                while i < chars.count && !isClosingQuote(chars[i], matching: opener) {
                    buf.append(chars[i])
                    i += 1
                }
                if i < chars.count && isClosingQuote(chars[i], matching: opener) { i += 1 }
                tokens.append(RawToken(text: String(buf), wasQuoted: true, isNegated: true))
                continue
            }

            // Handle quoted phrase: "foo bar" or “foo bar”
            if isOpeningQuote(chars[i]) {
                let opener = chars[i]
                i += 1
                var buf: [Character] = []
                while i < chars.count && !isClosingQuote(chars[i], matching: opener) {
                    buf.append(chars[i])
                    i += 1
                }
                if i < chars.count && isClosingQuote(chars[i], matching: opener) { i += 1 }
                tokens.append(RawToken(text: String(buf), wasQuoted: true, isNegated: false))
                continue
            }

            var buf: [Character] = []
            while i < chars.count && !chars[i].isWhitespace {
                // Support quoted values after operator prefixes like `app:"Google Chrome"` or `-app:"Visual Studio Code"`
                if isOpeningQuote(chars[i]), let last = buf.last, last == ":" || last == "：" {
                    let opener = chars[i]
                    i += 1
                    while i < chars.count && !isClosingQuote(chars[i], matching: opener) {
                        buf.append(chars[i])
                        i += 1
                    }
                    if i < chars.count && isClosingQuote(chars[i], matching: opener) { i += 1 }
                    continue
                }
                buf.append(chars[i])
                i += 1
            }
            tokens.append(RawToken(text: String(buf), wasQuoted: false, isNegated: false))
        }
        return tokens
    }

    private static func itemMatchesDateWindow(_ item: ClipItem, window: SearchDateWindow, bounds: MatchContext) -> Bool {
        switch window {
        case .today:
            return item.lastUsedAt >= bounds.startOfToday
        case .yesterday:
            guard let startOfYesterday = bounds.startOfYesterday else { return false }
            return item.lastUsedAt >= startOfYesterday && item.lastUsedAt < bounds.startOfToday
        case .last7Days:
            guard let startOfWeek = bounds.startOfWeek else { return false }
            return item.lastUsedAt >= startOfWeek
        }
    }

    private static func isOpeningQuote(_ ch: Character) -> Bool {
        ch == "\"" || ch == "\u{201C}"
    }

    private static func isClosingQuote(_ ch: Character, matching opener: Character) -> Bool {
        opener == "\"" ? ch == "\"" : (ch == "\u{201D}" || ch == "\u{201C}" || ch == "\"")
    }

    private static func normalizeOperatorColon(_ token: String) -> String {
        guard token.contains("：") else { return token }
        let prefixes = ["type：", "app：", "tag：", "is：", "has：", "-type：", "-app：", "-tag：", "-is：", "-has："]
        for prefix in prefixes where token.hasPrefix(prefix) {
            return prefix.replacingOccurrences(of: "：", with: ":") + token.dropFirst(prefix.count)
        }
        return token
    }

    private static func mapClipType(_ value: String) -> ClipType? {
        switch value {
        case "text", "txt": return .text
        case "link", "links", "url": return .link
        case "code", "snippet": return .code
        case "color", "colors", "hex": return .color
        case "image", "images", "img", "photo": return .image
        case "screenshot", "screenshots", "shot": return .screenshot
        case "svg", "vector": return .svg
        case "file", "files": return .file
        default: return nil
        }
    }
}
