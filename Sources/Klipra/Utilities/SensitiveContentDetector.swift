import Foundation

enum SensitiveContentDetector {
    private static let connectionURISchemes: [String] = [
        "postgres://", "postgresql://", "mysql://", "mongodb://", "mongodb+srv://", "redis://", "rediss://", "amqp://"
    ]

    private static let knownPrefixes: [String] = [
        "sk-", "sk-ant-", "sk-proj-", "sk_live_", "sk_test_", "rk_live_", "pk_live_", "whsec_",
        "ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_",
        "xoxb-", "xoxp-", "xoxa-", "xoxr-",
        "AIza", "AKIA", "ASIA", "glpat-", "npm_", "hf_",
        "sbp_", "lin_api_", "vercel_", "gsk_", "xai-", "sq0atp-", "sq0csp-"
    ]

    private static let noneSentinel: NSString = ""
    private static let categoryCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 256
        return cache
    }()

    /// Detects common developer secrets (API keys, JWTs, PEM private keys, auth headers, DB URIs) to mask on visual cards.
    static func isLikelySecret(_ text: String) -> Bool {
        secretCategory(text) != nil
    }

    /// Returns a concise, human-readable secret category when `text` looks like a sensitive credential.
    static func secretCategory(_ text: String) -> String? {
        let byteCount = text.utf8.count
        guard byteCount >= 16 else { return nil }
        if byteCount <= 8192 {
            let key = text as NSString
            if let cached = categoryCache.object(forKey: key) {
                return cached.length == 0 ? nil : (cached as String)
            }
            let detected = computeSecretCategory(text)
            categoryCache.setObject((detected as NSString?) ?? noneSentinel, forKey: key)
            return detected
        }
        // Scan bounded prefix for large blobs so PEM/PGP exports with Bag Attributes headers are still caught
        return containsPrivateKeyBlock(text.prefix(65_536)) ? "Private Key" : nil
    }

    /// PEM (`-----BEGIN … PRIVATE KEY-----`) and PGP armor (`-----BEGIN PGP PRIVATE KEY BLOCK-----`).
    private static func containsPrivateKeyBlock<S: StringProtocol>(_ text: S) -> Bool {
        text.contains("-----BEGIN ")
            && (text.contains("PRIVATE KEY-----") || text.contains("PRIVATE KEY BLOCK-----"))
    }

    /// For a single line like `export OPENAI_API_KEY="sk-…";`, `"api_key": "sk-…",`, `GITHUB_TOKEN: ghp_…`
    /// or `Authorization: Bearer eyJ…`, returns the value part so the token checks below can see it.
    private static func assignedValue(in line: String) -> String? {
        var rest = Substring(line.trimmingCharacters(in: .whitespaces))
        if rest.hasPrefix("export ") {
            rest = rest.dropFirst("export ".count)
        }
        guard let sep = rest.firstIndex(where: { $0 == "=" || $0 == ":" }) else { return nil }
        var name = rest[..<sep].trimmingCharacters(in: .whitespaces)
        // Allow quoted JSON/YAML keys such as `"OPENAI_API_KEY": "sk-..."`
        if name.count >= 2, let first = name.first, first == name.last, first == "\"" || first == "'" {
            name = String(name.dropFirst().dropLast())
        }
        // Variable / header names only: letters, digits, `_`, `-`, `.`; rules out URLs (`https:`) via the charset check.
        guard !name.isEmpty, name.count <= 64,
              name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }),
              !rest[rest.index(after: sep)...].hasPrefix("//") else { return nil }
        var value = rest[rest.index(after: sep)...].trimmingCharacters(in: .whitespaces)
        // Strip trailing statement/JSON delimiters (`;`, `,`) BEFORE unwrapping outer quotes.
        while let last = value.last, last == ";" || last == "," {
            value.removeLast()
            value = value.trimmingCharacters(in: .whitespaces)
        }
        if value.count >= 2, let first = value.first, first == value.last, first == "\"" || first == "'" {
            value = String(value.dropFirst().dropLast())
        }
        return value.isEmpty ? nil : value
    }

    private static func hasCaseInsensitivePrefix(_ text: String, _ prefix: String) -> Bool {
        text.range(of: prefix, options: [.caseInsensitive, .anchored]) != nil
    }

    private static func computeSecretCategory(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 16 else { return nil }

        // PEM / PGP Private Key blocks
        if containsPrivateKeyBlock(trimmed) {
            return "Private Key"
        }

        if let category = tokenCategory(trimmed) {
            return category
        }
        if !trimmed.contains(where: \.isNewline) {
            if let value = assignedValue(in: trimmed), value.count >= 16 {
                return tokenCategory(value)
            }
            return nil
        }

        // Multi-line `.env`, JSON, or header blocks: scan up to the first 64 non-empty lines.
        var scanned = 0
        for rawLine in trimmed.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            scanned += 1
            if scanned > 64 { break }
            if let category = tokenCategory(line) {
                return category
            }
            if let value = assignedValue(in: line), value.count >= 16,
               let category = tokenCategory(value) {
                return category
            }
        }
        return nil
    }

    private static func tokenCategory(_ trimmed: String) -> String? {
        guard !trimmed.contains(where: \.isNewline) else { return nil }

        // Single-line token checks
        if !trimmed.contains(" ") {
            // Database / broker connection URI containing credentials (`scheme://user:pass@host`)
            if connectionURISchemes.contains(where: { hasCaseInsensitivePrefix(trimmed, $0) }),
               let atIdx = trimmed.firstIndex(of: "@"),
               let schemeEnd = trimmed.range(of: "://")?.upperBound,
               trimmed[schemeEnd..<atIdx].contains(":") {
                return "Connection URI"
            }

            if knownPrefixes.contains(where: { trimmed.hasPrefix($0) }) && trimmed.count >= 20 {
                return "API Key"
            }

            // JWT structure: three base64url segments starting with eyJ
            if trimmed.hasPrefix("eyJ") {
                let segments = trimmed.split(separator: ".", omittingEmptySubsequences: false)
                if segments.count == 3 && segments.allSatisfy({ $0.count >= 10 }) {
                    return "JWT"
                }
            }
        }

        // Bearer or Basic Authorization header value
        if hasCaseInsensitivePrefix(trimmed, "bearer ") && trimmed.count >= 28 {
            return "Bearer Token"
        }
        if hasCaseInsensitivePrefix(trimmed, "basic ") && trimmed.count >= 24 {
            let payload = trimmed.dropFirst(6).trimmingCharacters(in: .whitespaces)
            if !payload.contains(" "), Data(base64Encoded: payload) != nil {
                return "Basic Auth"
            }
        }

        return nil
    }

    /// Produces a safe masked display string keeping only a tiny prefix & suffix for recognition.
    static func maskedPreview(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if containsPrivateKeyBlock(trimmed) {
            return "-----BEGIN PRIVATE KEY-----\n••••••••••••••••••••••••\n-----END PRIVATE KEY-----"
        }
        guard trimmed.count > 12 else {
            return String(repeating: "•", count: max(8, trimmed.count))
        }
        let prefix = trimmed.prefix(6)
        let suffix = trimmed.suffix(4)
        return "\(prefix)••••••••••••\(suffix)"
    }
}
