import AppKit
import SwiftUI

enum SyntaxHighlighter {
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
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            if let data = trimmed.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data, options: [])) != nil {
                return "JSON"
            }
        }
        let upper = trimmed.uppercased()
        if upper.hasPrefix("SELECT ") || upper.hasPrefix("INSERT ") || upper.hasPrefix("UPDATE ") || upper.hasPrefix("DELETE ") || upper.hasPrefix("CREATE TABLE") || upper.hasPrefix("ALTER TABLE") || upper.hasPrefix("WITH ") {
            return "SQL"
        }
        if trimmed.hasPrefix("FROM ") && (trimmed.contains("\nRUN ") || trimmed.contains("\nCOPY ") || trimmed.contains("\nWORKDIR ") || trimmed.contains("\nENV ")) {
            return "Dockerfile"
        }
        if (trimmed.hasPrefix("query ") || trimmed.hasPrefix("mutation ") || trimmed.hasPrefix("subscription ") || trimmed.hasPrefix("fragment ")) && trimmed.contains("{") && trimmed.contains("}") {
            return "GraphQL"
        }
        if trimmed.hasPrefix("[") && trimmed.contains("]\n") && trimmed.contains(" = ") && !trimmed.contains("{") {
            return "TOML"
        }
        if trimmed.hasPrefix("#!/") || trimmed.hasPrefix("curl ") || trimmed.hasPrefix("git ") || trimmed.hasPrefix("docker ") || trimmed.hasPrefix("kubectl ") || trimmed.hasPrefix("terraform ") || trimmed.hasPrefix("brew ") || trimmed.hasPrefix("npm ") || trimmed.hasPrefix("pnpm ") || trimmed.hasPrefix("yarn ") || trimmed.hasPrefix("bun ") || trimmed.hasPrefix("swift ") || trimmed.hasPrefix("cargo ") || trimmed.hasPrefix("ssh ") {
            return "Shell"
        }
        if trimmed.contains("struct ") || trimmed.contains("guard let ") || trimmed.contains("some View") || trimmed.contains("@State") || trimmed.contains("func ") {
            return "Swift"
        }
        if trimmed.contains("def ") && (trimmed.contains(":") || trimmed.contains("import ")) {
            return "Python"
        }
        if trimmed.contains("interface ") || trimmed.contains(": string") || trimmed.contains(": number") {
            return "TypeScript"
        }
        if trimmed.contains("const ") || trimmed.contains("=>") || trimmed.contains("console.log") || trimmed.contains("function ") {
            return "JavaScript"
        }
        if trimmed.contains("<html") || trimmed.contains("<div") || trimmed.contains("</") {
            return "HTML / XML"
        }
        if trimmed.contains("package ") && trimmed.contains("func ") {
            return "Go"
        }
        if trimmed.contains("fn ") && (trimmed.contains("let mut ") || trimmed.contains("impl ") || trimmed.contains("-> Result<")) {
            return "Rust"
        }
        if (trimmed.contains("{") && trimmed.contains("}")) && (trimmed.contains("display:") || trimmed.contains("background:") || trimmed.contains("color:") || trimmed.contains("@media")) {
            return "CSS"
        }
        if trimmed.hasPrefix("---") || (trimmed.contains(":\n") && trimmed.contains("- ") && !trimmed.contains("{")) {
            return "YAML"
        }
        return "Code"
    }

    static func highlightSearchMatches(in text: String, query: String) -> AttributedString {
        var attributed = AttributedString(text)
        let parsed = ParsedSearchQuery.parse(query)
        let tokens = parsed.freeTextTokens.filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return attributed }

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
        return attributed
    }

    private static let commentRegex = try? NSRegularExpression(pattern: #"//[^\n]*|#[^\n]*|--[^\n]*"#, options: [])
    private static let stringRegex = try? NSRegularExpression(pattern: #"\"(?:\\.|[^\"\\])*\"|'(?:\\.|[^'\\])*'"#, options: [])
    private static let numberRegex = try? NSRegularExpression(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [])
    private static let keywordRegex: NSRegularExpression? = {
        let pattern = "\\b(" + keywords.joined(separator: "|") + ")\\b"
        return try? NSRegularExpression(pattern: pattern, options: [])
    }()

    static func highlight(_ code: String, maxLines: Int = 18) -> AttributedString {
        let lines = code.components(separatedBy: .newlines).prefix(maxLines)
        let truncated = lines.joined(separator: "\n")
        var result = AttributedString(truncated)
        result.font = .system(size: 11.5, design: .monospaced)
        result.foregroundColor = Color.primary.opacity(0.92)

        // Use precompiled static NSRegularExpression instances for 120fps scrolling
        applyRegex(commentRegex, color: Color.secondary.opacity(0.75), in: &result, source: truncated)
        applyRegex(stringRegex, color: Color(hex: "#E11D48") ?? .red, in: &result, source: truncated)
        applyRegex(numberRegex, color: Color(hex: "#D97706") ?? .orange, in: &result, source: truncated)
        applyRegex(keywordRegex, color: Color(hex: "#7C3AED") ?? .purple, bold: true, in: &result, source: truncated)

        return result
    }

    private static func applyRegex(
        _ regex: NSRegularExpression?,
        color: Color,
        bold: Bool = false,
        in attributed: inout AttributedString,
        source: String
    ) {
        guard let regex else { return }
        let nsRange = NSRange(source.startIndex..<source.endIndex, in: source)
        let matches = regex.matches(in: source, options: [], range: nsRange)
        for match in matches {
            guard let swiftRange = Range(match.range, in: source),
                  let lower = AttributedString.Index(swiftRange.lowerBound, within: attributed),
                  let upper = AttributedString.Index(swiftRange.upperBound, within: attributed) else {
                continue
            }
            attributed[lower..<upper].foregroundColor = color
            if bold {
                attributed[lower..<upper].font = .system(size: 11.5, weight: .semibold, design: .monospaced)
            }
        }
    }
}
