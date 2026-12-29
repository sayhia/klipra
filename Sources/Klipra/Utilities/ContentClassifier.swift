import CryptoKit
import Foundation

struct ContentClassificationResult: Equatable {
    let type: ClipType
    let normalizedColorHex: String?
}

enum ContentClassifier {
    /// `#123` / `#1024` are far more often issue or PR numbers than colors. Short all-digit hex is treated as a
    /// color only when every digit is the same (`#000`, `#333`, `#0000`), the forms people actually write.
    /// Six- and eight-digit values (`#123456`) and anything with a letter A–F stay colors.
    /// Color tools still parse any value via `ParsedColor.parse`; this only affects how a copied clip is typed.
    static func isLikelyNumberReference(_ text: String) -> Bool {
        guard text.hasPrefix("#") else { return false }
        let body = text.dropFirst()
        guard body.count == 3 || body.count == 4, body.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        return Set(body).count > 1
    }

    static func classifyText(_ rawText: String) -> ContentClassificationResult {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ContentClassificationResult(type: .text, normalizedColorHex: nil)
        }

        // 1. SVG markup
        if isSVG(trimmed) {
            return ContentClassificationResult(type: .svg, normalizedColorHex: nil)
        }

        // 2. Color literal (#HEX, rgb(), hsl())
        if !isLikelyNumberReference(trimmed), let parsedColor = ParsedColor.parse(trimmed) {
            return ContentClassificationResult(type: .color, normalizedColorHex: parsedColor.hexString)
        }

        // 3. Single URL / Link
        if isSingleURL(trimmed) {
            return ContentClassificationResult(type: .link, normalizedColorHex: nil)
        }

        // 4. Code snippet heuristic
        if looksLikeCode(trimmed) {
            return ContentClassificationResult(type: .code, normalizedColorHex: nil)
        }

        return ContentClassificationResult(type: .text, normalizedColorHex: nil)
    }

    static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ text: String) -> String {
        sha256Hex(Data(text.utf8))
    }

    private static func isSVG(_ text: String) -> Bool {
        guard text.first == "<" else { return false }
        let startsWithSVG = text.range(of: "<svg", options: [.caseInsensitive, .anchored]) != nil
        let startsWithXMLSVG = !startsWithSVG
            && text.range(of: "<?xml", options: [.caseInsensitive, .anchored]) != nil
            && text.range(of: "<svg", options: [.caseInsensitive]) != nil
        guard startsWithSVG || startsWithXMLSVG else { return false }
        return text.range(of: "</svg>", options: [.caseInsensitive, .backwards]) != nil
    }

    private static func isSingleURL(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace) else { return false }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "ftp", "mailto", "ssh"].contains(scheme) else {
            return false
        }
        if scheme == "mailto" { return text.contains("@") }
        guard let host = url.host, !host.isEmpty else { return false }
        return host.contains(".") || host.caseInsensitiveCompare("localhost") == .orderedSame || host.contains(":")
    }

    private static let strongCodePrefixes: [String] = [
        "import ", "from ", "func ", "struct ", "class ", "enum ", "protocol ",
        "const ", "let ", "var ", "function ", "export ", "async ", "def ",
        "package ", "public ", "private ", "internal ", "interface ", "type ", "fn ", "use ",
        "#include", "#!/", "curl ", "git ", "docker ", "kubectl ", "terraform ", "brew ",
        "npm ", "pnpm ", "yarn ", "bun ", "node ", "python ", "python3 ", "swift ", "cargo ", "ssh ",
        "FROM ", "query ", "mutation "
    ]
    private static let sqlCodePrefixes: [String] = [
        "SELECT ", "INSERT ", "UPDATE ", "DELETE ", "CREATE TABLE", "ALTER TABLE", "WITH "
    ]
    private static let codeSymbols: [String] = [
        "{", "}", "=>", "->", "==", "!=", "&&", "||", ");", "():", "</", "/>"
    ]
    private static let codeKeywords: [String] = [
        "return ", "guard ", "switch ", "case ", "await ", "try ", "catch ", "elif ", "console.log", "print("
    ]

    private static func looksLikeCode(_ text: String) -> Bool {
        var score = 0
        let sample: Substring = text.utf8.count > 8192 ? text.prefix(8192) : text[...]

        var firstLine: Substring = ""
        var lineCount = 0
        var indentedLines = 0
        var lineStart = sample.startIndex
        let sampleEnd = sample.endIndex
        let maxScannedLines = 80

        while lineStart <= sampleEnd && lineCount < maxScannedLines {
            var lineEnd = lineStart
            while lineEnd < sampleEnd {
                let ch = sample[lineEnd]
                // `isNewline` also matches "\r\n", which Swift treats as a single Character.
                if ch.isNewline {
                    break
                }
                lineEnd = sample.index(after: lineEnd)
            }
            let line = sample[lineStart..<lineEnd]
            if lineCount == 0 {
                firstLine = line
            }
            if indentedLines < 2 && (line.hasPrefix("  ") || line.hasPrefix("\t")) {
                indentedLines += 1
            }
            lineCount += 1
            if lineEnd == sampleEnd {
                break
            }
            lineStart = sample.index(after: lineEnd)
        }

        // Strong single-line code signals
        var trimmedFirstStart = firstLine.startIndex
        while trimmedFirstStart < firstLine.endIndex && firstLine[trimmedFirstStart].isWhitespace {
            trimmedFirstStart = firstLine.index(after: trimmedFirstStart)
        }
        let trimmedFirst = firstLine[trimmedFirstStart...]
        if !trimmedFirst.isEmpty {
            if strongCodePrefixes.contains(where: { trimmedFirst.hasPrefix($0) }) {
                return true
            }
            let upperPrefix = trimmedFirst.prefix(16).uppercased()
            if sqlCodePrefixes.contains(where: { upperPrefix.hasPrefix($0) }) {
                return true
            }
        }

        // JSON object/array check
        if (text.hasPrefix("{") && text.hasSuffix("}")) || (text.hasPrefix("[") && text.hasSuffix("]")) {
            if sample.contains("\":") || sample.contains(": ") {
                return true
            }
        }

        // Multi-line structural signals
        if lineCount >= 2 {
            for sym in codeSymbols where sample.contains(sym) {
                score += 1
                if score >= 3 { return true }
            }

            if indentedLines >= 2 {
                score += 2
                if score >= 3 { return true }
            }

            if codeKeywords.contains(where: { sample.contains($0) }) {
                score += 2
            }
        }

        return score >= 3
    }
}
