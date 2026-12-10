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
            let parts = text
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            return parts.joined(separator: " ")
        case .sortLines:
            let lines = text.components(separatedBy: .newlines)
            return lines.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: "\n")
        case .deduplicateLines:
            var seen = Set<String>()
            let result = text.components(separatedBy: .newlines).filter { seen.insert($0).inserted }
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
            return text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
        case .urlDecode:
            return text.removingPercentEncoding ?? text
        case .base64Encode:
            return Data(text.utf8).base64EncodedString()
        case .base64Decode:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = Data(base64Encoded: trimmed),
                  let decoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            return decoded
        case .stripMarkdown:
            return stripMarkdownSyntax(text)
        case .escapeJSON:
            guard let data = try? JSONEncoder().encode(text),
                  let encoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            return encoded
        case .unescapeJSON:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let wrapped = (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) ? trimmed : "\"\(trimmed)\""
            guard let data = wrapped.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(String.self, from: data) else {
                return nil
            }
            return decoded
        case .slugify:
            let lowered = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).lowercased()
            let parts = lowered.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            return parts.joined(separator: "-")
        case .reverseLines:
            return text.components(separatedBy: .newlines).reversed().joined(separator: "\n")
        case .numberLines:
            return text.components(separatedBy: .newlines)
                .enumerated()
                .map { "\($0.offset + 1). \($0.element)" }
                .joined(separator: "\n")
        case .removeEmptyLines:
            return text.components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .joined(separator: "\n")
        case .sha256Hash:
            return ContentClassifier.sha256Hex(text)
        }
    }

    private static func stripMarkdownSyntax(_ input: String) -> String {
        var result = input
        // Remove code fences while keeping inner code
        result = result.replacingOccurrences(of: #"```[a-zA-Z0-9_-]*\n?"#, with: "", options: .regularExpression)
        // Convert markdown links [label](url) -> label
        result = result.replacingOccurrences(of: #"!?\[([^\]]+)\]\([^\)]+\)"#, with: "$1", options: .regularExpression)
        // Strip heading markers and blockquotes at start of lines
        result = result.replacingOccurrences(of: #"(?m)^\s{0,3}(?:#{1,6}\s+|>\s+|[-*+]\s+)"#, with: "", options: .regularExpression)
        // Strip bold/italic/inline code markers
        result = result.replacingOccurrences(of: #"[*_~`]+"#, with: "", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func identifierWords(from input: String) -> [String] {
        // Insert spaces before camelCase transitions, then split on non-alphanumeric separators
        var expanded = ""
        var prevWasLowerOrDigit = false
        for ch in input {
            if ch.isUppercase && prevWasLowerOrDigit {
                expanded.append(" ")
            }
            expanded.append(ch)
            prevWasLowerOrDigit = ch.isLowercase || ch.isNumber
        }
        return expanded
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
