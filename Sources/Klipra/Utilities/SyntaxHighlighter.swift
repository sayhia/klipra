import AppKit
import SwiftUI

enum SyntaxHighlighter {
    private final class StringBox: NSObject {
        let value: String
        init(_ value: String) { self.value = value }
    }

    private final class AttributedStringBox: NSObject {
        let value: AttributedString
        init(_ value: AttributedString) { self.value = value }
    }

    private static let languageCache: NSCache<NSString, StringBox> = {
        let cache = NSCache<NSString, StringBox>()
        cache.countLimit = 256
        return cache
    }()

    private static let highlightCache: NSCache<NSString, AttributedStringBox> = {
        let cache = NSCache<NSString, AttributedStringBox>()
        cache.countLimit = 180
        return cache
    }()

    private static let searchHighlightCache: NSCache<NSString, AttributedStringBox> = {
        let cache = NSCache<NSString, AttributedStringBox>()
        cache.countLimit = 180
        return cache
    }()

    private static let commentColor = Color.secondary.opacity(0.75)
    private static let stringColor = Color(hex: "#E11D48") ?? .red
    private static let numberColor = Color(hex: "#D97706") ?? .orange
    private static let keywordColor = Color(hex: "#7C3AED") ?? .purple

    private static func cacheKey(for text: String, prefix: String = "") -> NSString {
        let byteCount = text.utf8.count
        if byteCount <= 4096 {
            return (prefix.isEmpty ? text : "\(prefix)\0\(text)") as NSString
        }
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        let head = text.prefix(48)
        let tail = text.suffix(48)
        return "\(prefix)#\(byteCount)#\(hash)#\(head)#\(tail)" as NSString
    }

    private static func prefixLines(of code: String, maxLines: Int, maxCharacters: Int = 4096) -> String {
        guard maxLines > 0, !code.isEmpty else { return "" }
        var linesSeen = 1
        var charsSeen = 0
        var idx = code.startIndex
        while idx < code.endIndex {
            if code[idx].isNewline {
                if linesSeen >= maxLines { break }
                linesSeen += 1
            }
            charsSeen += 1
            if charsSeen >= maxCharacters {
                idx = code.index(after: idx)
                break
            }
            idx = code.index(after: idx)
        }
        return String(code[..<idx])
    }

    private static let keywords: Set<String> = [
        "import", "func", "struct", "class", "enum", "protocol", "extension", "let", "var",
        "return", "guard", "else", "if", "switch", "case", "default", "for", "while", "in",
        "async", "await", "try", "catch", "throw", "throws", "public", "private", "internal",
        "static", "final", "override", "init", "self", "Self", "nil", "true", "false",
        "const", "function", "export", "from", "type", "interface", "def", "None", "True",
        "False", "SELECT", "FROM", "WHERE", "INSERT", "INTO", "VALUES", "UPDATE", "SET",
        "DELETE", "JOIN", "ORDER", "BY", "GROUP", "LIMIT", "AS", "CREATE", "TABLE",
        "fn", "mut", "pub", "impl", "match", "trait", "use", "mod", "crate"
    ]

    static func detectLanguage(_ code: String) -> String {
        let key = cacheKey(for: code)
        if let cached = languageCache.object(forKey: key) {
            return cached.value
        }
        let detected = computeDetectedLanguage(code)
        languageCache.setObject(StringBox(detected), forKey: key)
        return detected
    }

    private static func computeDetectedLanguage(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.utf8.count <= 262_144,
           (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            if let data = trimmed.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data, options: [])) != nil {
                return "JSON"
            }
        }
        // Normalize CRLF -> LF on a bounded prefix so newline-anchored heuristics work identically on Windows line endings.
        let sample = trimmed.utf8.count > 8192
            ? String(trimmed.prefix(8192)).replacingOccurrences(of: "\r\n", with: "\n")
            : trimmed.replacingOccurrences(of: "\r\n", with: "\n")

        let upper = sample.prefix(24).uppercased()
        if upper.hasPrefix("SELECT ") || upper.hasPrefix("INSERT ") || upper.hasPrefix("UPDATE ") || upper.hasPrefix("DELETE ") || upper.hasPrefix("CREATE TABLE") || upper.hasPrefix("ALTER TABLE") || upper.hasPrefix("WITH ") {
            return "SQL"
        }
        if sample.hasPrefix("FROM ") && (sample.contains("\nRUN ") || sample.contains("\nCOPY ") || sample.contains("\nWORKDIR ") || sample.contains("\nENV ")) {
            return "Dockerfile"
        }
        if (sample.hasPrefix("query ") || sample.hasPrefix("mutation ") || sample.hasPrefix("subscription ") || sample.hasPrefix("fragment ")) && sample.contains("{") && sample.contains("}") {
            return "GraphQL"
        }
        if sample.hasPrefix("[") && sample.contains("]\n") && sample.contains(" = ") && !sample.contains("{") {
            return "TOML"
        }
        if sample.hasPrefix("#!/") {
            let firstLine = sample.prefix(while: { !$0.isNewline }).lowercased()
            if firstLine.contains("python") { return "Python" }
            if firstLine.contains("node") || firstLine.contains("deno") || firstLine.contains("bun") { return "JavaScript" }
            if firstLine.contains("ruby") { return "Ruby" }
            return "Shell"
        }
        if sample.hasPrefix("curl ") || sample.hasPrefix("git ") || sample.hasPrefix("docker ") || sample.hasPrefix("kubectl ") || sample.hasPrefix("terraform ") || sample.hasPrefix("brew ") || sample.hasPrefix("npm ") || sample.hasPrefix("pnpm ") || sample.hasPrefix("yarn ") || sample.hasPrefix("bun ") || sample.hasPrefix("swift ") || sample.hasPrefix("cargo ") || sample.hasPrefix("ssh ") {
            return "Shell"
        }
        // Go and Rust first: their markers (`func `, `struct `) would otherwise match the broader Swift check.
        if sample.contains("package ") && sample.contains("func ") {
            return "Go"
        }
        if sample.contains("fn ") && (sample.contains("let mut ") || sample.contains("impl ") || sample.contains("-> Result<") || sample.contains("pub fn ") || sample.contains("fn main(") || sample.contains("println!(")) {
            return "Rust"
        }
        if sample.contains("struct ") || sample.contains("guard let ") || sample.contains("some View") || sample.contains("@State") || sample.contains("func ") {
            return "Swift"
        }
        if sample.contains("def ") && (sample.contains(":") || sample.contains("import ")) {
            return "Python"
        }
        if sample.contains("interface ") || sample.contains(": string") || sample.contains(": number") {
            return "TypeScript"
        }
        if sample.contains("const ") || sample.contains("=>") || sample.contains("console.log") || sample.contains("function ") {
            return "JavaScript"
        }
        if sample.contains("<html") || sample.contains("<div") || sample.contains("</") {
            return "HTML / XML"
        }
        if (sample.contains("{") && sample.contains("}")) && (sample.contains("display:") || sample.contains("background:") || sample.contains("color:") || sample.contains("@media")) {
            return "CSS"
        }
        if sample.hasPrefix("---") || (sample.contains(":\n") && sample.contains("- ") && !sample.contains("{")) {
            return "YAML"
        }
        return "Code"
    }

    static func highlightSearchMatches(in text: String, query: String) -> AttributedString {
        guard !query.isEmpty, !text.isEmpty else { return AttributedString(text) }
        let shouldCache = text.utf8.count <= 4096
        let key: NSString? = shouldCache ? cacheKey(for: text, prefix: query) : nil
        if let key, let cached = searchHighlightCache.object(forKey: key) {
            return cached.value
        }
        var attributed = AttributedString(text)
        let parsed = ParsedSearchQuery.parse(query)
        let tokens = parsed.freeTextTokens.filter { !$0.isEmpty }
        guard !tokens.isEmpty else {
            if let key { searchHighlightCache.setObject(AttributedStringBox(attributed), forKey: key) }
            return attributed
        }

        let nsText = text as NSString
        for token in tokens {
            var searchRange = NSRange(location: 0, length: nsText.length)
            while searchRange.location < nsText.length {
                let found = nsText.range(of: token, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
                if found.location == NSNotFound { break }
                if let swiftRange = Range(found, in: text),
                   let lower = AttributedString.Index(swiftRange.lowerBound, within: attributed),
                   let upper = AttributedString.Index(swiftRange.upperBound, within: attributed) {
                    attributed[lower..<upper].backgroundColor = Color.yellow.opacity(0.36)
                    attributed[lower..<upper].foregroundColor = .primary
                }
                let nextLoc = found.location + max(1, found.length)
                searchRange = NSRange(location: nextLoc, length: nsText.length - nextLoc)
            }
        }
        if let key {
            searchHighlightCache.setObject(AttributedStringBox(attributed), forKey: key)
        }
        return attributed
    }

    private static let regularMonoFont: Font = .system(size: 11.5, design: .monospaced)
    private static let boldMonoFont: Font = .system(size: 11.5, weight: .semibold, design: .monospaced)
    /// Single-pass combined tokenizer ordered strings -> comments -> keywords -> numbers so keywords
    /// and digits inside strings or comments keep their literal styling and URLs inside strings stay intact.
    private static let tokenRegex: NSRegularExpression? = {
        let escapedKeywords = keywords
            .sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: "|")
        let pattern = #"("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|(//[^\n]*|#[^\n]*|(?:^|(?<=\s))--(?:[ \t][^\n]*)?(?=\n|$))|(\b(?:"#
            + escapedKeywords
            + #")\b)|(\b\d+(?:\.\d+)?\b)"#
        return try? NSRegularExpression(pattern: pattern, options: [])
    }()

    static func highlight(_ code: String, maxLines: Int = 18) -> AttributedString {
        let truncated = prefixLines(of: code, maxLines: maxLines)
        let key = cacheKey(for: truncated, prefix: "L\(maxLines)")
        if let cached = highlightCache.object(forKey: key) {
            return cached.value
        }
        var result = AttributedString(truncated)
        result.font = regularMonoFont
        result.foregroundColor = Color.primary.opacity(0.92)

        if let tokenRegex, !truncated.isEmpty {
            let nsRange = NSRange(truncated.startIndex..<truncated.endIndex, in: truncated)
            tokenRegex.enumerateMatches(in: truncated, options: [], range: nsRange) { match, _, _ in
                guard let match,
                      let swiftRange = Range(match.range, in: truncated),
                      let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
                      let upper = AttributedString.Index(swiftRange.upperBound, within: result) else {
                    return
                }
                if match.range(at: 1).location != NSNotFound {
                    result[lower..<upper].foregroundColor = stringColor
                } else if match.range(at: 2).location != NSNotFound {
                    result[lower..<upper].foregroundColor = commentColor
                } else if match.range(at: 3).location != NSNotFound {
                    result[lower..<upper].foregroundColor = keywordColor
                    result[lower..<upper].font = boldMonoFont
                } else if match.range(at: 4).location != NSNotFound {
                    result[lower..<upper].foregroundColor = numberColor
                }
            }
        }

        highlightCache.setObject(AttributedStringBox(result), forKey: key)
        return result
    }
}
