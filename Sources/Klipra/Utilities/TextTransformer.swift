import Foundation

enum TextTransformKind: String, CaseIterable, Identifiable {
    case uppercase
    case lowercase
    case titleCase
    case camelCase
    case snakeCase
    case kebabCase
    case trim
    case singleLine
    case sortLines
    case deduplicateLines
    case prettyJSON
    case minifyJSON
    case urlEncode
    case urlDecode
    case base64Encode
    case base64Decode
    case stripMarkdown
    case escapeJSON
    case unescapeJSON
    case slugify
    case reverseLines
    case numberLines
    case removeEmptyLines
    case sha256Hash

    var id: String { rawValue }

    enum Group: CaseIterable {
        case casing
        case lines
        case developer
    }

    var group: Group {
        switch self {
        case .uppercase, .lowercase, .titleCase, .camelCase, .snakeCase, .kebabCase:
            return .casing
        case .trim, .singleLine, .sortLines, .deduplicateLines, .stripMarkdown, .reverseLines, .numberLines, .removeEmptyLines:
            return .lines
        case .prettyJSON, .minifyJSON, .urlEncode, .urlDecode, .base64Encode, .base64Decode, .escapeJSON, .unescapeJSON, .slugify, .sha256Hash:
            return .developer
        }
    }

    var l10nKey: L10nKey {
        switch self {
        case .uppercase: return .transformUppercase
        case .lowercase: return .transformLowercase
        case .titleCase: return .transformTitleCase
        case .camelCase: return .transformCamelCase
        case .snakeCase: return .transformSnakeCase
        case .kebabCase: return .transformKebabCase
        case .trim: return .transformTrim
        case .singleLine: return .transformSingleLine
        case .sortLines: return .transformSortLines
        case .deduplicateLines: return .transformDeduplicateLines
        case .prettyJSON: return .transformPrettyJSON
        case .minifyJSON: return .transformMinifyJSON
        case .urlEncode: return .transformURLEncode
        case .urlDecode: return .transformURLDecode
        case .base64Encode: return .transformBase64Encode
        case .base64Decode: return .transformBase64Decode
        case .stripMarkdown: return .transformStripMarkdown
        case .escapeJSON: return .transformEscapeJSON
        case .unescapeJSON: return .transformUnescapeJSON
        case .slugify: return .transformSlugify
        case .reverseLines: return .transformReverseLines
        case .numberLines: return .transformNumberLines
        case .removeEmptyLines: return .transformRemoveEmptyLines
        case .sha256Hash: return .transformSHA256
        }
    }
}

enum TextTransformer {
    private static let jsonStringEncoder = JSONEncoder()
    private static let jsonStringDecoder = JSONDecoder()
    private static let nonAlphanumericSet = CharacterSet.alphanumerics.inverted

    private static func splitLines(_ text: String) -> [Substring] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    private static func trimmingHorizontalWhitespace(_ line: Substring) -> Substring {
        var start = line.startIndex
        var end = line.endIndex
        while start < end, line[start].isWhitespace, !line[start].isNewline {
            start = line.index(after: start)
        }
        while end > start {
            let prev = line.index(before: end)
            guard line[prev].isWhitespace, !line[prev].isNewline else { break }
            end = prev
        }
        return line[start..<end]
    }
    static func transform(_ text: String, kind: TextTransformKind) -> String? {
        switch kind {
        case .uppercase:
            return text.uppercased()
        case .lowercase:
            return text.lowercased()
        case .titleCase:
            return text.localizedCapitalized
        case .camelCase:
            let words = identifierWords(from: text)
            guard let first = words.first else { return text }
            return ([first.lowercased()] + words.dropFirst().map { $0.capitalized }).joined()
        case .snakeCase:
            return identifierWords(from: text).map { $0.lowercased() }.joined(separator: "_")
        case .kebabCase:
            return identifierWords(from: text).map { $0.lowercased() }.joined(separator: "-")
        case .trim:
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .singleLine:
            var parts: [Substring] = []
            for line in splitLines(text) {
                let trimmed = trimmingHorizontalWhitespace(line)
                if !trimmed.isEmpty {
                    parts.append(trimmed)
                }
            }
            return parts.joined(separator: " ")
        case .sortLines:
            let lines = splitLines(text)
            return lines.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: "\n")
        case .deduplicateLines:
            var seen = Set<Substring>()
            let result = splitLines(text).filter { seen.insert($0).inserted }
            return result.joined(separator: "\n")
        case .prettyJSON:
            guard let data = text.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: []),
                  let prettyData = try? JSONSerialization.data(
                      withJSONObject: object,
                      options: [.prettyPrinted, .sortedKeys]
                  ),
                  let pretty = String(data: prettyData, encoding: .utf8) else {
                return nil
            }
            return pretty
        case .minifyJSON:
            guard let data = text.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: []),
                  let compactData = try? JSONSerialization.data(withJSONObject: object, options: []),
                  let compact = String(data: compactData, encoding: .utf8) else {
                return nil
            }
            return compact
        case .urlEncode:
            // Component encoding: only RFC 3986 unreserved characters stay literal, so `& = + ? /` are escaped too.
            return text.addingPercentEncoding(withAllowedCharacters: Self.urlUnreservedCharacters) ?? text
        case .urlDecode:
            return text.removingPercentEncoding ?? text
        case .base64Encode:
            return Data(text.utf8).base64EncodedString()
        case .base64Decode:
            // Drop all whitespace, including the line breaks of wrapped (MIME / PEM-style) Base64.
            let compact = String(text.filter { !$0.isWhitespace })
            guard let data = Data(base64Encoded: compact),
                  let decoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            return decoded
        case .stripMarkdown:
            return stripMarkdownSyntax(text)
        case .escapeJSON:
            guard let data = try? jsonStringEncoder.encode(text),
                  let encoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            return encoded
        case .unescapeJSON:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let wrapped = (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) ? trimmed : "\"\(trimmed)\""
            guard let data = wrapped.data(using: .utf8),
                  let decoded = try? jsonStringDecoder.decode(String.self, from: data) else {
                return nil
            }
            return decoded
        case .slugify:
            let lowered = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).lowercased()
            let parts = lowered.components(separatedBy: nonAlphanumericSet).filter { !$0.isEmpty }
            return parts.joined(separator: "-")
        case .reverseLines:
            return splitLines(text).reversed().joined(separator: "\n")
        case .numberLines:
            return splitLines(text)
                .enumerated()
                .map { "\($0.offset + 1). \($0.element)" }
                .joined(separator: "\n")
        case .removeEmptyLines:
            return splitLines(text)
                .filter { !trimmingHorizontalWhitespace($0).isEmpty }
                .joined(separator: "\n")
        case .sha256Hash:
            return ContentClassifier.sha256Hex(text)
        }
    }

    private static let markdownFenceLineRegex = try? NSRegularExpression(pattern: #"^\s{0,3}```[^\r\n]*$"#, options: [])
    private static let markdownLinkRegex = try? NSRegularExpression(pattern: #"!?\[([^\]]*)\]\([^\)]+\)"#, options: [])
    private static let markdownLinePrefixRegex = try? NSRegularExpression(pattern: #"^\s{0,3}(?:#{1,6}\s+|>\s+|[-*+]\s+)"#, options: [.anchorsMatchLines])
    private static let urlUnreservedCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
    /// Paired markers only (`**b**`, `_i_`, `~~s~~`, `` `c` ``), so `snake_case` names and URLs survive.
    /// `_`/`__` must sit on word boundaries, matching how Markdown treats intraword underscores.
    private static let markdownEmphasisRegex = try? NSRegularExpression(
        pattern: #"(\*\*|~~|\*|`)(?=\S)(.+?)(?<=\S)\1|(?<![A-Za-z0-9])(__|_)(?=\S)(.+?)(?<=\S)\3(?![A-Za-z0-9])"#,
        options: []
    )

    private static func replacingMatches(
        of regex: NSRegularExpression?,
        in input: String,
        with template: String
    ) -> String {
        guard let regex else { return input }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: template)
    }

    private static func stripMarkdownSyntax(_ input: String) -> String {
        // Walk line by line so fenced code blocks keep their inner `#` / `-` / `>` lines untouched while fence markers are removed.
        let lines = splitLines(input)
        var outLines: [String] = []
        outLines.reserveCapacity(lines.count)
        var inFence = false

        for rawLine in lines {
            let line = String(rawLine)
            if let fenceRegex = markdownFenceLineRegex {
                let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
                if fenceRegex.firstMatch(in: line, options: [], range: nsRange) != nil {
                    inFence.toggle()
                    continue
                }
            }
            if inFence {
                outLines.append(line)
            } else {
                var cleaned = replacingMatches(of: markdownLinkRegex, in: line, with: "$1")
                cleaned = replacingMatches(of: markdownLinePrefixRegex, in: cleaned, with: "")
                // Run up to 3 passes for nested emphasis (`***bold italic***`, `**bold _italic_**`).
                for _ in 0..<3 {
                    let next = replacingMatches(of: markdownEmphasisRegex, in: cleaned, with: "$2$4")
                    if next == cleaned { break }
                    cleaned = next
                }
                outLines.append(cleaned)
            }
        }
        return outLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func identifierWords(from input: String) -> [String] {
        // Insert spaces at lower/digit -> Upper and ACRONYM -> Word boundaries, then split on separators
        let chars = Array(input)
        var expanded = ""
        expanded.reserveCapacity(chars.count + 8)
        for i in chars.indices {
            let ch = chars[i]
            if i > 0, ch.isUppercase {
                let prev = chars[i - 1]
                let nextIsLower = (i + 1 < chars.count) && chars[i + 1].isLowercase
                if prev.isLowercase || prev.isNumber || (prev.isUppercase && nextIsLower) {
                    expanded.append(" ")
                }
            }
            expanded.append(ch)
        }
        return expanded
            .components(separatedBy: nonAlphanumericSet)
            .filter { !$0.isEmpty }
    }
}
