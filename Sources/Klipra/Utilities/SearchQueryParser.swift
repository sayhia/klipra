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
    var requireOCR: Bool = false
    var requireSecret: Bool = false
    var requireAnyTag: Bool = false
    var dateWindow: SearchDateWindow?
    var requiredTags: [String] = []
    var freeTextTokens: [String] = []
    var excludedTextTokens: [String] = []

    var isEmpty: Bool {
        requiredType == nil
            && excludedTypes.isEmpty
            && requiredAppFragment == nil
            && excludedAppFragments.isEmpty
            && !requirePinned
            && !requireOCR
            && !requireSecret
            && !requireAnyTag
            && dateWindow == nil
            && requiredTags.isEmpty
            && freeTextTokens.isEmpty
            && excludedTextTokens.isEmpty
    }

    func matches(_ item: ClipItem, now: Date = Date()) -> Bool {
        if let requiredType, item.type != requiredType {
            return false
        }
        if excludedTypes.contains(item.type) {
            return false
        }
        if let appFrag = requiredAppFragment {
            guard let app = item.sourceAppName?.lowercased(), app.contains(appFrag) else {
                return false
            }
        }
        if !excludedAppFragments.isEmpty, let app = item.sourceAppName?.lowercased() {
            if excludedAppFragments.contains(where: { app.contains($0) }) {
                return false
            }
        }
        if requirePinned && !item.isPinned {
            return false
        }
        if requireOCR {
            guard let ocr = item.ocrText, !ocr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return false
            }
        }
        if requireSecret {
            guard let text = item.textContent, SensitiveContentDetector.isLikelySecret(text) else {
                return false
            }
        }
        if requireAnyTag && item.tags.isEmpty {
            return false
        }
        if let window = dateWindow {
            let cal = Calendar.current
            let startOfToday = cal.startOfDay(for: now)
            switch window {
            case .today:
                if item.lastUsedAt < startOfToday { return false }
            case .yesterday:
                guard let startOfYesterday = cal.date(byAdding: .day, value: -1, to: startOfToday) else { return false }
                if item.lastUsedAt < startOfYesterday || item.lastUsedAt >= startOfToday { return false }
            case .last7Days:
                guard let startOfWeek = cal.date(byAdding: .day, value: -7, to: now) else { return false }
                if item.lastUsedAt < startOfWeek { return false }
            }
        }
        for tag in requiredTags {
            if !item.tags.contains(where: { $0.lowercased().contains(tag) }) {
                return false
            }
        }
        if !freeTextTokens.isEmpty || !excludedTextTokens.isEmpty {
            let haystack = item.searchableText
            if !freeTextTokens.allSatisfy({ haystack.contains($0) }) {
                return false
            }
            if excludedTextTokens.contains(where: { haystack.contains($0) }) {
                return false
            }
        }
        return true
    }

    static func parse(_ rawQuery: String) -> ParsedSearchQuery {
        var result = ParsedSearchQuery()
        let rawTokens = tokenizePreservingQuotes(rawQuery)

        for entry in rawTokens {
            let token = entry.text
            let lower = token.lowercased()

            // Quoted exact phrase always goes to freeTextTokens (or excluded if prefixed with - before quote)
            if entry.wasQuoted {
                if !lower.isEmpty {
                    if entry.isNegated {
                        result.excludedTextTokens.append(lower)
                    } else {
                        result.freeTextTokens.append(lower)
                    }
                }
                continue
            }

            // Negation tokens: -type:image, -app:xcode, -word
            if lower.hasPrefix("-"), lower.count > 1 {
                let body = String(lower.dropFirst())
                if body.hasPrefix("type:"), let type = mapClipType(String(body.dropFirst(5))) {
                    result.excludedTypes.insert(type)
                    continue
                } else if body.hasPrefix("app:") {
                    let app = String(body.dropFirst(4))
                    if !app.isEmpty {
                        result.excludedAppFragments.append(app)
                        continue
                    }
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
                let tagBody = String(lower.dropFirst())
                if tagBody.contains(where: \.isLetter) {
                    result.requiredTags.append(tagBody)
                    continue
                }
            }
            result.freeTextTokens.append(lower)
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

            // Handle negated quoted phrase: -"foo bar"
            if chars[i] == "-", i + 1 < chars.count, chars[i + 1] == "\"" {
                i += 2
                var buf: [Character] = []
                while i < chars.count && chars[i] != "\"" {
                    buf.append(chars[i])
                    i += 1
                }
                if i < chars.count && chars[i] == "\"" { i += 1 }
                tokens.append(RawToken(text: String(buf), wasQuoted: true, isNegated: true))
                continue
            }

            // Handle quoted phrase: "foo bar"
            if chars[i] == "\"" {
                i += 1
                var buf: [Character] = []
                while i < chars.count && chars[i] != "\"" {
                    buf.append(chars[i])
                    i += 1
                }
                if i < chars.count && chars[i] == "\"" { i += 1 }
                tokens.append(RawToken(text: String(buf), wasQuoted: true, isNegated: false))
                continue
            }

            var buf: [Character] = []
            while i < chars.count && !chars[i].isWhitespace {
                buf.append(chars[i])
                i += 1
            }
            tokens.append(RawToken(text: String(buf), wasQuoted: false, isNegated: false))
        }
        return tokens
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
