import Foundation

enum SensitiveContentDetector {
    private static let connectionURISchemes: [String] = [
        "postgres://", "postgresql://", "mysql://", "mongodb://", "mongodb+srv://", "redis://", "rediss://", "amqp://"
    ]

    /// Detects common developer secrets (API keys, JWTs, PEM private keys, auth headers, DB URIs) to mask on visual cards.
    static func isLikelySecret(_ text: String) -> Bool {
        secretCategory(text) != nil
    }

    /// Returns a concise, human-readable secret category when `text` looks like a sensitive credential.
    static func secretCategory(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 16 else { return nil }

        // PEM Private Key blocks
        if trimmed.contains("-----BEGIN ") && trimmed.contains("PRIVATE KEY-----") {
            return "Private Key"
        }

        // Single-line token checks
        if !trimmed.contains("\n") && !trimmed.contains(" ") {
            // Database / broker connection URI containing credentials (`scheme://user:pass@host`)
            let lower = trimmed.lowercased()
            if connectionURISchemes.contains(where: { lower.hasPrefix($0) }),
               let atIdx = trimmed.firstIndex(of: "@"),
               let schemeEnd = trimmed.range(of: "://")?.upperBound,
               trimmed[schemeEnd..<atIdx].contains(":") {
                return "Connection URI"
            }

            let knownPrefixes = [
                "sk-", "sk-ant-", "sk-proj-", "sk_live_", "sk_test_", "rk_live_", "pk_live_", "whsec_",
                "ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_",
                "xoxb-", "xoxp-", "xoxa-", "xoxr-",
                "AIza", "AKIA", "ASIA", "glpat-", "npm_", "hf_",
                "sbp_", "lin_api_", "vercel_", "gsk_", "xai-", "sq0atp-", "sq0csp-"
            ]
            if knownPrefixes.contains(where: { trimmed.hasPrefix($0) }) && trimmed.count >= 20 {
                return "API Key"
            }

            // JWT structure: three base64url segments starting with eyJ
            if trimmed.hasPrefix("eyJ") {
                let segments = trimmed.split(separator: ".")
                if segments.count == 3 && segments.allSatisfy({ $0.count >= 10 }) {
                    return "JWT"
                }
            }
        }

        // Bearer or Basic Authorization header value
        if !trimmed.contains("\n") {
            let lower = trimmed.lowercased()
            if lower.hasPrefix("bearer ") && trimmed.count >= 28 {
                return "Bearer Token"
            }
            if lower.hasPrefix("basic ") && trimmed.count >= 24 {
                let payload = trimmed.dropFirst(6).trimmingCharacters(in: .whitespaces)
                if !payload.contains(" "), Data(base64Encoded: payload) != nil {
                    return "Basic Auth"
                }
            }
        }

        return nil
    }

    /// Produces a safe masked display string keeping only a tiny prefix & suffix for recognition.
    static func maskedPreview(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("PRIVATE KEY-----") {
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
