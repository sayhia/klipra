import CryptoKit
import Foundation

struct ContentClassificationResult: Equatable {
    let type: ClipType
    let normalizedColorHex: String?
}

enum ContentClassifier {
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
        if let parsedColor = ParsedColor.parse(trimmed) {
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
        let lower = text.lowercased()
        return (lower.hasPrefix("<svg") || (lower.hasPrefix("<?xml") && lower.contains("<svg")))
            && lower.contains("</svg>")
    }

    private static func isSingleURL(_ text: String) -> Bool {
        guard !text.contains("\n"), !text.contains(" ") else { return false }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "ftp", "mailto", "ssh"].contains(scheme) else {
            return false
        }
        if scheme == "mailto" { return text.contains("@") }
        guard let host = url.host, !host.isEmpty else { return false }
        return host.contains(".") || host == "localhost" || host.contains(":")
    }

    private static func looksLikeCode(_ text: String) -> Bool {
        var score = 0
        let lines = text.components(separatedBy: .newlines)

        // Strong single-line code signals
        let strongPrefixes = [
            "import ", "from ", "func ", "struct ", "class ", "enum ", "protocol ",
            "const ", "let ", "var ", "function ", "export ", "async ", "def ",
            "package ", "public ", "private ", "internal ", "interface ", "type ", "fn ", "use ",
            "#include", "#!/", "curl ", "git ", "docker ", "kubectl ", "terraform ", "brew ",
            "npm ", "pnpm ", "yarn ", "bun ", "node ", "python ", "python3 ", "swift ", "cargo ", "ssh ",
            "FROM ", "query ", "mutation "
        ]
        let sqlPrefixes = ["SELECT ", "INSERT ", "UPDATE ", "DELETE ", "CREATE TABLE", "ALTER TABLE", "WITH "]
        if let first = lines.first?.trimmingCharacters(in: .whitespaces) {
            if strongPrefixes.contains(where: { first.hasPrefix($0) }) {
                score += 3
            } else {
                let upperFirst = first.uppercased()
                if sqlPrefixes.contains(where: { upperFirst.hasPrefix($0) }) {
                    score += 3
                }
            }
        }

        // JSON object/array check
        if (text.hasPrefix("{") && text.hasSuffix("}")) || (text.hasPrefix("[") && text.hasSuffix("]")) {
            if text.contains("\":") || text.contains(": ") {
                score += 3
            }
        }

        // Multi-line structural signals
        if lines.count >= 2 {
            let symbols = ["{", "}", "=>", "->", "==", "!=", "&&", "||", ");", "():", "</", "/>"]
            for sym in symbols where text.contains(sym) {
                score += 1
            }

            let indentedLines = lines.filter { $0.hasPrefix("  ") || $0.hasPrefix("\t") }.count
            if indentedLines >= 2 {
                score += 2
            }

            let codeKeywords = ["return ", "guard ", "switch ", "case ", "await ", "try ", "catch ", "elif ", "console.log", "print("]
            if codeKeywords.contains(where: { text.contains($0) }) {
                score += 2
            }
        }

        return score >= 3
    }
}
