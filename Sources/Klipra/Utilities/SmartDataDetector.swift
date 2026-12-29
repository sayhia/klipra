import Darwin
import Foundation

struct DecodedTimestamp: Equatable {
    private static let localFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static let utcISOFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    let date: Date
    let isMilliseconds: Bool

    var localFormatted: String {
        Self.localFormatter.string(from: date)
    }

    var iso8601UTC: String {
        Self.utcISOFormatter.string(from: date)
    }
}

struct DecodedJWT: Equatable {
    let headerJSON: String
    let payloadJSON: String
    let algorithm: String?
    let subject: String?
    let expiresAt: Date?

    var isExpired: Bool {
        guard let expiresAt else { return false }
        return expiresAt < Date()
    }
}

struct URLQueryPair: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let value: String
    let isTrackingParam: Bool
}

struct ParsedCurlRequest: Equatable {
    let method: String
    let url: String
    let headerCount: Int
    let hasBody: Bool
}

struct MathEvaluationResult: Equatable {
    let value: Double
    let formatted: String
}

struct TextMetrics: Equatable {
    let characterCount: Int
    let wordCount: Int
    let cjkCharacterCount: Int
    let lineCount: Int
    let byteCount: Int
    let estimatedReadingMinutes: Int

    /// Analyzes text metrics with CJK-aware reading speed (~350 CJK chars/min, ~220 Latin words/min).
    static func analyze(_ text: String) -> TextMetrics {
        let charCount = text.count
        let lineCount = SmartDataDetector.lineCount(of: text)
        let byteCount = text.utf8.count
        var cjkCount = 0
        var words = 0
        var inWord = false
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v)
                || (0x3400...0x4DBF).contains(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v) {
                cjkCount += 1
            }
            if scalar.properties.isWhitespace {
                inWord = false
            } else if !inWord {
                inWord = true
                words += 1
            }
        }
        // Estimate reading minutes for meaningful multi-sentence passages
        let readingScore = (Double(cjkCount) / 350.0) + (Double(max(0, words - cjkCount / 2)) / 220.0)
        let minutes = (words >= 80 || cjkCount >= 160) ? max(1, Int(ceil(readingScore))) : 0
        return TextMetrics(
            characterCount: charCount,
            wordCount: words,
            cjkCharacterCount: cjkCount,
            lineCount: lineCount,
            byteCount: byteCount,
            estimatedReadingMinutes: minutes
        )
    }
}

enum SmartDataDetector {
    struct CardSmartSummary: Equatable {
        let detectedTimestamp: DecodedTimestamp?
        let hasTemplate: Bool
        let hasBase64: Bool
        let detectedCron: String?
        let hasJWT: Bool
        let detectedMath: MathEvaluationResult?
        let detectedCurl: ParsedCurlRequest?

        var hasAnyBadge: Bool {
            detectedTimestamp != nil || hasTemplate || hasBase64 || detectedCron != nil || hasJWT || detectedMath != nil || detectedCurl != nil
        }
    }

    private final class CardSmartSummaryBox: NSObject {
        let value: CardSmartSummary
        init(_ value: CardSmartSummary) { self.value = value }
    }

    private static let cardSummaryCache: NSCache<NSString, CardSmartSummaryBox> = {
        let cache = NSCache<NSString, CardSmartSummaryBox>()
        cache.countLimit = 256
        return cache
    }()

    private static let base64AllowedCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
    private static let urlTrailingTrimCharacters = CharacterSet(charactersIn: ".,;:!?)")
    private static let cronValidCharacters = CharacterSet(charactersIn: "0123456789*/,-")

    /// Counts logical lines (treating CRLF as a single line break) via direct UTF-8 iteration.
    static func lineCount(of text: String) -> Int {
        let utf8 = text.utf8
        var idx = utf8.startIndex
        let end = utf8.endIndex
        guard idx < end else { return 1 }
        var count = 1
        while idx < end {
            let b = utf8[idx]
            idx = utf8.index(after: idx)
            if b == 0x0D {
                count += 1
                if idx < end && utf8[idx] == 0x0A {
                    idx = utf8.index(after: idx)
                }
            } else if b == 0x0A {
                count += 1
            }
        }
        return count
    }

    /// Computes and memoizes the mutually exclusive smart badge detections shown on compact text cards.
    static func cardSmartSummary(for rawText: String, language: AppLanguage) -> CardSmartSummary {
        let byteCount = rawText.utf8.count
        guard byteCount >= 3 else {
            return CardSmartSummary(
                detectedTimestamp: nil,
                hasTemplate: false,
                hasBase64: false,
                detectedCron: nil,
                hasJWT: false,
                detectedMath: nil,
                detectedCurl: nil
            )
        }
        let shouldCache = byteCount <= 8192
        let key: NSString? = shouldCache ? ("\(language.rawValue)\0\(rawText)" as NSString) : nil
        if let key, let cached = cardSummaryCache.object(forKey: key) {
            return cached.value
        }
        let detectedTimestamp = byteCount <= 32 ? detectUnixTimestamp(rawText) : nil
        let hasTemplate = detectedTimestamp == nil && byteCount <= 16_384 && SnippetTemplateEngine.containsTemplate(rawText)
        let hasBase64 = detectedTimestamp == nil && !hasTemplate && byteCount <= 4160 && decodeBase64Text(rawText) != nil
        let detectedCron = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && byteCount <= 128)
            ? describeCronExpression(rawText, language: language)
            : nil
        let hasJWT = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil && byteCount <= 8192)
            && decodeJWT(rawText) != nil
        let detectedMath = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil && !hasJWT && byteCount <= 160)
            ? evaluateSimpleMath(rawText)
            : nil
        let detectedCurl = (detectedTimestamp == nil && !hasTemplate && !hasBase64 && detectedCron == nil && !hasJWT && detectedMath == nil && byteCount <= 32_768)
            ? parseCurlCommand(rawText)
            : nil
        let summary = CardSmartSummary(
            detectedTimestamp: detectedTimestamp,
            hasTemplate: hasTemplate,
            hasBase64: hasBase64,
            detectedCron: detectedCron,
            hasJWT: hasJWT,
            detectedMath: detectedMath,
            detectedCurl: detectedCurl
        )
        if let key {
            cardSummaryCache.setObject(CardSmartSummaryBox(summary), forKey: key)
        }
        return summary
    }
    private static let trackingParamExact: Set<String> = [
        "fbclid", "gclid", "dclid", "msclkid", "yclid", "twclid",
        "mc_cid", "mc_eid", "igshid", "si", "spm", "ref", "ref_src",
        "ved", "ei", "gs_lcrp", "sourceid", "oq", "sxsrf", "sca_esv"
    ]

    private static let trackingParamPrefixes: [String] = [
        "utm_", "hsa_", "oly_", "_hs", "vero_", "mkt_"
    ]

    static func isTrackingParameter(_ name: String) -> Bool {
        let lower = name.lowercased()
        if trackingParamExact.contains(lower) { return true }
        return trackingParamPrefixes.contains(where: { lower.hasPrefix($0) })
    }

    /// Parses query parameters of a URL, flagging known tracking params.
    static func queryParameters(for rawURL: String) -> [URLQueryPair] {
        guard let components = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let items = components.queryItems, !items.isEmpty else {
            return []
        }
        return items.map { item in
            URLQueryPair(
                name: item.name,
                value: item.value ?? "",
                isTrackingParam: isTrackingParameter(item.name)
            )
        }
    }

    /// Returns a cleaned URL with tracking query parameters stripped, or nil if nothing changed.
    static func stripTrackingParameters(from rawURL: String) -> String? {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let items = components.queryItems, !items.isEmpty else {
            return nil
        }
        let filtered = items.filter { !isTrackingParameter($0.name) }
        guard filtered.count < items.count else { return nil }
        components.queryItems = filtered.isEmpty ? nil : filtered
        return components.string
    }

    private static let domainAccentPalette: [String] = [
        "#2563EB", "#7C3AED", "#0891B2", "#059669", "#D97706", "#DB2777", "#4F46E5", "#DC2626"
    ]

    /// Deterministic pleasant brand hue color for any domain host.
    static func domainAccentHex(for host: String) -> String {
        var hash: UInt64 = 5381
        for byte in host.utf8 {
            let lowered = (byte >= 0x41 && byte <= 0x5A) ? (byte &+ 0x20) : byte
            hash = ((hash << 5) &+ hash) &+ UInt64(lowered)
        }
        return domainAccentPalette[Int(hash % UInt64(domainAccentPalette.count))]
    }

    /// Detects 10-digit (seconds) or 13-digit (milliseconds) Unix timestamps (between 2001 and 2100).
    static func detectUnixTimestamp(_ raw: String) -> DecodedTimestamp? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.allSatisfy(\.isNumber) else { return nil }

        if trimmed.count == 10, let seconds = Double(trimmed),
           seconds >= 978_307_200, seconds <= 4_102_444_800 {
            return DecodedTimestamp(date: Date(timeIntervalSince1970: seconds), isMilliseconds: false)
        }

        if trimmed.count == 13, let millis = Double(trimmed) {
            let seconds = millis / 1000.0
            if seconds >= 978_307_200, seconds <= 4_102_444_800 {
                return DecodedTimestamp(date: Date(timeIntervalSince1970: seconds), isMilliseconds: true)
            }
        }

        return nil
    }

    /// Decodes a JWT (Header.Payload.Signature) into pretty JSON and extracts common claims.
    static func decodeJWT(_ raw: String) -> DecodedJWT? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.range(of: "bearer ", options: [.caseInsensitive, .anchored]) != nil
            ? String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            : trimmed
        guard candidate.hasPrefix("eyJ"), !candidate.contains(where: \.isWhitespace) else {
            return nil
        }
        let segments = candidate.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3, !segments[0].isEmpty, !segments[1].isEmpty else { return nil }

        guard let headerData = decodeBase64URL(String(segments[0])),
              let payloadData = decodeBase64URL(String(segments[1])),
              let headerObj = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any],
              let payloadObj = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
              let headerPrettyData = try? JSONSerialization.data(withJSONObject: headerObj, options: [.prettyPrinted, .sortedKeys]),
              let payloadPrettyData = try? JSONSerialization.data(withJSONObject: payloadObj, options: [.prettyPrinted, .sortedKeys]),
              let headerStr = String(data: headerPrettyData, encoding: .utf8),
              let payloadStr = String(data: payloadPrettyData, encoding: .utf8) else {
            return nil
        }

        let alg = headerObj["alg"] as? String
        let sub = payloadObj["sub"] as? String
        let expDate: Date? = {
            if let expNum = payloadObj["exp"] as? NSNumber,
               CFGetTypeID(expNum) != CFBooleanGetTypeID() {
                let value = expNum.doubleValue
                if value.isFinite {
                    return Date(timeIntervalSince1970: value)
                }
            }
            return nil
        }()

        return DecodedJWT(
            headerJSON: headerStr,
            payloadJSON: payloadStr,
            algorithm: alg,
            subject: sub,
            expiresAt: expDate
        )
    }

    /// Detects printable UTF-8 text encoded in Base64 (minimum 16 chars, valid alphabet, printable result).
    static func decodeBase64Text(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 16, trimmed.count <= 4096,
              !trimmed.contains(" "), !trimmed.contains("\n"),
              !trimmed.hasPrefix("http"), !trimmed.hasPrefix("eyJ"),
              trimmed.count.isMultiple(of: 4) else {
            return nil
        }
        guard trimmed.unicodeScalars.allSatisfy({ base64AllowedCharacters.contains($0) }),
              let data = Data(base64Encoded: trimmed),
              let decoded = String(data: data, encoding: .utf8),
              !decoded.isEmpty else {
            return nil
        }
        // Require mostly printable characters to avoid false positives on random hashes/words
        let printableCount = decoded.unicodeScalars.filter { scalar in
            scalar.value >= 32 || scalar == "\n" || scalar == "\r" || scalar == "\t"
        }.count
        let ratio = Double(printableCount) / Double(max(1, decoded.unicodeScalars.count))
        guard ratio >= 0.95, decoded != trimmed else { return nil }
        return decoded
    }

    private static let markdownLinkRegex = try? NSRegularExpression(
        pattern: #"\[[^\]]+\]\(https?://[^\)]+\)"#,
        options: []
    )

    /// Detects whether text looks like Markdown (headings, bold, lists, code fences, links).
    static func looksLikeMarkdown(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 10 else { return false }
        let sample = trimmed.utf8.count > 8192
            ? String(trimmed.prefix(8192)).replacingOccurrences(of: "\r\n", with: "\n")
            : trimmed.replacingOccurrences(of: "\r\n", with: "\n")
        var signals = 0
        if sample.contains("\n# ") || sample.hasPrefix("# ") || sample.contains("\n## ") || sample.hasPrefix("## ") { return true }
        if sample.contains("```") { return true }
        if sample.contains("**") { signals += 1 }
        if sample.contains("\n- ") || sample.hasPrefix("- ") || sample.contains("\n* ") || sample.hasPrefix("* ") { signals += 1 }
        if signals >= 2 { return true }
        if sample.contains("]("), let regex = markdownLinkRegex {
            let range = NSRange(sample.startIndex..<sample.endIndex, in: sample)
            if regex.firstMatch(in: sample, options: [], range: range) != nil {
                return true
            }
        }
        return false
    }

    // MARK: - Smart Entity Extractors (URLs, Emails, HEX Colors)

    private static let urlExtractRegex = try? NSRegularExpression(
        pattern: #"https?://[^\s<>\"'`\)\]\}，。；]+"#,
        options: [.caseInsensitive]
    )
    private static let emailExtractRegex = try? NSRegularExpression(
        // Bounded local part (RFC 5321 max 64) and domain: the unbounded `+` backtracked quadratically on long
        // runs of these characters without an `@` (3.5 s for a 20K-character base64 token).
        // The lookbehind lets a match start only at the beginning of a run, so positions inside it fail at once.
        pattern: #"(?<![A-Z0-9._%+\-])[A-Z0-9._%+\-]{1,64}@[A-Z0-9.\-]{1,253}\.[A-Z]{2,24}"#,
        options: [.caseInsensitive]
    )
    private static let hexColorExtractRegex = try? NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9])#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8}|[0-9A-Fa-f]{3})(?![0-9A-Fa-f])"#,
        options: []
    )

    static func extractURLs(from text: String) -> [String] {
        var seen = Set<String>()
        var results: [String] = []
        for raw in extractMatches(using: urlExtractRegex, from: text) {
            let cleaned = raw.trimmingCharacters(in: urlTrailingTrimCharacters)
            guard URL(string: cleaned)?.host != nil, seen.insert(cleaned).inserted else { continue }
            results.append(cleaned)
        }
        return results
    }

    static func extractEmails(from text: String) -> [String] {
        extractMatches(using: emailExtractRegex, from: text)
    }

    static func extractHexColors(from text: String) -> [String] {
        extractMatches(using: hexColorExtractRegex, from: text).map { $0.uppercased() }
    }

    /// Entities are only looked for in the first 64K UTF-16 units; previews list a handful at most.
    private static let maxExtractionLength = 65_536

    private static func extractMatches(using regex: NSRegularExpression?, from text: String) -> [String] {
        guard let regex, !text.isEmpty else { return [] }
        let utf16Count = text.utf16.count
        let nsRange = NSRange(location: 0, length: min(utf16Count, maxExtractionLength))
        var seen: Set<String> = []
        var results: [String] = []
        for match in regex.matches(in: text, options: [], range: nsRange) {
            guard let range = Range(match.range, in: text) else { continue }
            let value = String(text[range])
            let key = value.lowercased()
            if seen.insert(key).inserted {
                results.append(value)
            }
        }
        return results
    }

    // MARK: - Cron, UUID & IP Address Detectors

    private static let ipv4Regex = try? NSRegularExpression(
        pattern: #"^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)$"#,
        options: []
    )
    private static let uuidRegex = try? NSRegularExpression(
        pattern: #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"#,
        options: []
    )

    static func detectIPAddress(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 45 else { return nil }
        if let regex = ipv4Regex {
            let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            if regex.firstMatch(in: trimmed, options: [], range: range) != nil {
                return trimmed
            }
        }
        // RFC-compliant IPv6 validation via POSIX inet_pton (rejects timestamps like "12:34:56" or ":::")
        if trimmed.contains(":") {
            var addr6 = in6_addr()
            if trimmed.withCString({ inet_pton(AF_INET6, $0, &addr6) }) == 1 {
                return trimmed
            }
        }
        return nil
    }

    static func detectUUID(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 36, let regex = uuidRegex else { return nil }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        return regex.firstMatch(in: trimmed, options: [], range: range) != nil ? trimmed : nil
    }

    /// Explains standard 5-field Unix cron expressions (e.g. `*/5 * * * *`, `0 9 * * 1-5`, `0 0 * * *`).
    static func describeCronExpression(_ raw: String, language: AppLanguage = .en) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard parts.count == 5 else { return nil }
        guard parts.allSatisfy({ !$0.isEmpty && $0.unicodeScalars.allSatisfy { cronValidCharacters.contains($0) } }) else {
            return nil
        }
        // "2 * 3 * 4" splits into five valid-looking fields but is multiplication: numbers alternating with lone `*`.
        let looksLikeProduct = parts.enumerated().allSatisfy { index, part in
            index.isMultiple(of: 2) ? Int(part) != nil : part == "*"
        }
        if looksLikeProduct { return nil }

        let bounds: [ClosedRange<Int>] = [0...59, 0...23, 1...31, 1...12, 0...7]
        for (field, range) in zip(parts, bounds) {
            guard isValidCronField(field, range: range) else { return nil }
        }

        let (minF, hourF, domF, monF, dowF) = (parts[0], parts[1], parts[2], parts[3], parts[4])
        let resolvedLang = language.resolved

        if minF == "*" && hourF == "*" && domF == "*" && monF == "*" && dowF == "*" {
            switch resolvedLang {
            case .zhHans: return "每分钟执行"
            case .zhHant: return "每分鐘執行"
            case .ja: return "毎分実行"
            default: return "Every minute"
            }
        }
        if minF.hasPrefix("*/"), let step = Int(minF.dropFirst(2)), step > 0,
           hourF == "*", domF == "*", monF == "*", dowF == "*" {
            switch resolvedLang {
            case .zhHans: return "每 \(step) 分钟执行"
            case .zhHant: return "每 \(step) 分鐘執行"
            case .ja: return "\(step)分ごとに実行"
            default: return "Every \(step) minutes"
            }
        }
        if let m = Int(minF), (0...59).contains(m), hourF == "*", domF == "*", monF == "*", dowF == "*" {
            let mm = String(format: "%02d", m)
            switch resolvedLang {
            case .zhHans: return "每小时第 \(mm) 分执行"
            case .zhHant: return "每小時第 \(mm) 分執行"
            case .ja: return "毎時 \(mm)分に実行"
            default: return "Every hour at :\(mm)"
            }
        }
        if let m = Int(minF), (0...59).contains(m),
           hourF.hasPrefix("*/"), let hStep = Int(hourF.dropFirst(2)), hStep > 0,
           domF == "*", monF == "*", dowF == "*" {
            let mm = String(format: "%02d", m)
            if m == 0 {
                switch resolvedLang {
                case .zhHans: return "每 \(hStep) 小时执行"
                case .zhHant: return "每 \(hStep) 小時執行"
                case .ja: return "\(hStep)時間ごとに実行"
                default: return "Every \(hStep) hours"
                }
            } else {
                switch resolvedLang {
                case .zhHans: return "每 \(hStep) 小时第 \(mm) 分执行"
                case .zhHant: return "每 \(hStep) 小時第 \(mm) 分執行"
                case .ja: return "\(hStep)時間ごと :\(mm) に実行"
                default: return "Every \(hStep) hours at :\(mm)"
                }
            }
        }
        if let m = Int(minF), (0...59).contains(m),
           let h = Int(hourF), (0...23).contains(h),
           domF == "*", monF == "*" {
            let hm = String(format: "%02d:%02d", h, m)
            if dowF == "*" {
                switch resolvedLang {
                case .zhHans: return "每天 \(hm) 执行"
                case .zhHant: return "每天 \(hm) 執行"
                case .ja: return "毎日 \(hm) に実行"
                default: return "Daily at \(hm)"
                }
            }
            if dowF == "1-5" {
                switch resolvedLang {
                case .zhHans: return "每个工作日 \(hm) 执行"
                case .zhHant: return "每個工作日 \(hm) 執行"
                case .ja: return "平日 \(hm) に実行"
                default: return "Weekdays at \(hm)"
                }
            }
            if dowF == "0,6" || dowF == "6,0" {
                switch resolvedLang {
                case .zhHans: return "每周末 \(hm) 执行"
                case .zhHant: return "每週末 \(hm) 執行"
                case .ja: return "週末 \(hm) に実行"
                default: return "Weekends at \(hm)"
                }
            }
            switch resolvedLang {
            case .zhHans: return "每周(\(dowF)) \(hm) 执行"
            case .zhHant: return "每週(\(dowF)) \(hm) 執行"
            case .ja: return "毎週(\(dowF)) \(hm) に実行"
            default: return "Weekly (\(dowF)) at \(hm)"
            }
        }
        if let m = Int(minF), (0...59).contains(m),
           let h = Int(hourF), (0...23).contains(h),
           let d = Int(domF), (1...31).contains(d),
           monF == "*", dowF == "*" {
            let hm = String(format: "%02d:%02d", h, m)
            switch resolvedLang {
            case .zhHans: return "每月 \(d) 日 \(hm) 执行"
            case .zhHant: return "每月 \(d) 日 \(hm) 執行"
            case .ja: return "毎月\(d)日 \(hm) に実行"
            default: return "Monthly on day \(d) at \(hm)"
            }
        }
        let hasOperator = parts.contains { $0.contains("*") || $0.contains("/") || $0.contains("-") || $0.contains(",") }
        guard hasOperator else { return nil }
        switch resolvedLang {
        case .zhHans: return "Cron: 分[\(minF)] 时[\(hourF)] 日[\(domF)] 月[\(monF)] 周[\(dowF)]"
        case .zhHant: return "Cron: 分[\(minF)] 時[\(hourF)] 日[\(domF)] 月[\(monF)] 週[\(dowF)]"
        case .ja: return "Cron: 分[\(minF)] 時[\(hourF)] 日[\(domF)] 月[\(monF)] 曜[\(dowF)]"
        default: return "Cron: min[\(minF)] hr[\(hourF)] day[\(domF)] mon[\(monF)] dow[\(dowF)]"
        }
    }

    private static func isValidCronField(_ field: String, range: ClosedRange<Int>) -> Bool {
        for segment in field.split(separator: ",", omittingEmptySubsequences: false) {
            guard !segment.isEmpty else { return false }
            let stepParts = segment.split(separator: "/", omittingEmptySubsequences: false)
            guard stepParts.count <= 2 else { return false }
            if stepParts.count == 2 {
                guard let step = Int(stepParts[1]), step > 0, step <= range.upperBound + 1 else {
                    return false
                }
            }
            let base = stepParts[0]
            if base == "*" { continue }
            let dashParts = base.split(separator: "-", omittingEmptySubsequences: false)
            guard dashParts.count <= 2 else { return false }
            if dashParts.count == 2 {
                guard let a = Int(dashParts[0]), let b = Int(dashParts[1]),
                      range.contains(a), range.contains(b), a <= b else {
                    return false
                }
            } else {
                guard let v = Int(base), range.contains(v) else { return false }
            }
        }
        return true
    }

    private static func decodeBase64URL(_ input: String) -> Data? {
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }

    // MARK: - cURL Request Parser & Safe Math Evaluator

    private static let curlBodyFlags: Set<String> = [
        "-d", "--data", "--data-raw", "--data-binary", "--data-urlencode", "--data-ascii", "--json", "-F", "--form"
    ]
    private static let curlValueSkippingFlags: Set<String> = [
        "-u", "--user", "-A", "--user-agent", "-e", "--referer", "-b", "--cookie", "-c", "--cookie-jar",
        "-o", "--output", "-m", "--max-time", "--connect-timeout", "-x", "--proxy", "--resolve", "--cert", "--key"
    ]

    /// Tokenizes a shell command respecting single/double quotes and backslash escapes so flags inside JSON bodies
    /// or URLs inside `-H 'Origin: ...'` / `-H 'Referer: ...'` are never misparsed as top-level options/targets.
    private static func tokenizeShellCommand(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inToken = false
        var quote: Character? = nil
        let chars = Array(input)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if let activeQuote = quote {
                if activeQuote == "'", ch == "'" {
                    quote = nil
                } else if activeQuote == "\"" {
                    if ch == "\\", i + 1 < chars.count {
                        i += 1
                        current.append(chars[i])
                    } else if ch == "\"" {
                        quote = nil
                    } else {
                        current.append(ch)
                    }
                } else {
                    current.append(ch)
                }
            } else {
                if ch.isWhitespace {
                    if inToken {
                        tokens.append(current)
                        current.removeAll(keepingCapacity: true)
                        inToken = false
                    }
                } else if ch == "'" || ch == "\"" {
                    quote = ch
                    inToken = true
                } else if ch == "\\", i + 1 < chars.count {
                    i += 1
                    current.append(chars[i])
                    inToken = true
                } else {
                    current.append(ch)
                    inToken = true
                }
            }
            i += 1
        }
        if inToken {
            tokens.append(current)
        }
        return tokens
    }

    private static func isValidHTTPURL(_ candidate: String) -> Bool {
        let lower = candidate.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://"),
              URL(string: candidate)?.host != nil else {
            return false
        }
        return true
    }

    /// Parses a `curl ...` shell snippet to extract HTTP method, target URL, header count, and body presence.
    static func parseCurlCommand(_ raw: String) -> ParsedCurlRequest? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: "curl ", options: [.caseInsensitive, .anchored]) != nil
                || trimmed.range(of: "curl\t", options: [.caseInsensitive, .anchored]) != nil else {
            return nil
        }

        // Bound work on huge DevTools cURL dumps while keeping full headers/URL intact.
        let bounded = trimmed.utf8.count > 32_768 ? String(trimmed.prefix(32_768)) : trimmed
        // Collapse line continuations (`\` + newline)
        let flattened = bounded
            .replacingOccurrences(of: "\\\r\n", with: " ")
            .replacingOccurrences(of: "\\\n", with: " ")

        let tokens = tokenizeShellCommand(flattened)
        guard tokens.count >= 2 else { return nil }

        var method: String?
        var targetURL: String?
        var headerCount = 0
        var hasBody = false

        var idx = 1
        while idx < tokens.count {
            let tok = tokens[idx]
            if tok == "-X" || tok == "--request" {
                if idx + 1 < tokens.count {
                    let candidate = tokens[idx + 1]
                    if candidate.allSatisfy(\.isLetter) && !candidate.isEmpty {
                        method = candidate.uppercased()
                    }
                    idx += 2
                    continue
                }
            } else if tok.hasPrefix("-X"), tok.count > 2 {
                let candidate = String(tok.dropFirst(2))
                if candidate.allSatisfy(\.isLetter) {
                    method = candidate.uppercased()
                }
            } else if tok.hasPrefix("--request=") {
                let candidate = String(tok.dropFirst("--request=".count))
                if candidate.allSatisfy(\.isLetter) && !candidate.isEmpty {
                    method = candidate.uppercased()
                }
            } else if tok == "-H" || tok == "--header" {
                headerCount += 1
                idx += 2
                continue
            } else if tok.hasPrefix("-H"), tok.count > 2 {
                headerCount += 1
            } else if tok.hasPrefix("--header=") {
                headerCount += 1
            } else if curlBodyFlags.contains(tok) {
                hasBody = true
                idx += 2
                continue
            } else if tok.hasPrefix("-d") && tok.count > 2
                        || tok.hasPrefix("-F") && tok.count > 2
                        || tok.hasPrefix("--data=")
                        || tok.hasPrefix("--data-raw=")
                        || tok.hasPrefix("--data-binary=")
                        || tok.hasPrefix("--data-urlencode=")
                        || tok.hasPrefix("--json=")
                        || tok.hasPrefix("--form=") {
                hasBody = true
            } else if tok == "--url" {
                if idx + 1 < tokens.count {
                    if targetURL == nil && isValidHTTPURL(tokens[idx + 1]) {
                        targetURL = tokens[idx + 1]
                    }
                    idx += 2
                    continue
                }
            } else if tok.hasPrefix("--url=") {
                let candidate = String(tok.dropFirst("--url=".count))
                if targetURL == nil && isValidHTTPURL(candidate) {
                    targetURL = candidate
                }
            } else if curlValueSkippingFlags.contains(tok) {
                idx += 2
                continue
            } else if !tok.hasPrefix("-") {
                if targetURL == nil && isValidHTTPURL(tok) {
                    targetURL = tok
                }
            }
            idx += 1
        }

        guard let resolvedURL = targetURL else { return nil }
        let resolvedMethod = method ?? (hasBody ? "POST" : "GET")
        return ParsedCurlRequest(
            method: resolvedMethod,
            url: resolvedURL,
            headerCount: headerCount,
            hasBody: hasBody
        )
    }

    private static let mathAllowedCharacters = CharacterSet(charactersIn: "0123456789.+-*/^%() ")

    /// Safely evaluates pure single-line arithmetic expressions (e.g. `(1920 - 240) / 2`, `1024 * 64`, `2^10`).
    /// Never uses NSExpression to guarantee zero runtime exceptions on malformed input.
    static func evaluateSimpleMath(_ raw: String) -> MathEvaluationResult? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
        guard trimmed.count >= 3, trimmed.count <= 96, !trimmed.contains("\n") else { return nil }

        // Must contain at least one binary operator and only arithmetic characters
        guard trimmed.unicodeScalars.allSatisfy({ mathAllowedCharacters.contains($0) }) else { return nil }
        let hasOperator = trimmed.contains(where: { "+-*/^%".contains($0) })
        guard hasOperator else { return nil }
        // Reject date- or phone-like patterns: "2026-12-09", "12/25/2026", "2026/12/09", "555-1234".
        // Only digits joined by one kind of separator, with no spaces or parentheses.
        if !trimmed.contains(" ") && !trimmed.contains("(") {
            for separator: UInt8 in [0x2D, 0x2F] { // "-", "/"
                var separatorCount = 0
                var onlyDigitsAndSeparator = true
                for byte in trimmed.utf8 {
                    if byte == separator {
                        separatorCount += 1
                    } else if byte < 0x30 || byte > 0x39 {
                        onlyDigitsAndSeparator = false
                        break
                    }
                }
                guard onlyDigitsAndSeparator, separatorCount > 0 else { continue }
                if separatorCount >= 2 {
                    return nil
                }
                // A single hyphen is subtraction ("10-3"), except in phone / ZIP+4 shapes like "555-1234".
                if separator == 0x2D {
                    let sides = trimmed.split(separator: "-", omittingEmptySubsequences: false)
                    if sides.count == 2, sides[0].count >= 3, sides[1].count >= 4 {
                        return nil
                    }
                }
            }
        }
        // Reject plain negative numbers (no binary operation)
        if trimmed.hasPrefix("-"), Double(trimmed) != nil {
            return nil
        }

        var parser = SimpleMathParser(trimmed)
        guard let value = parser.parseExpression(),
              parser.isAtEnd,
              parser.operatorCount > 0,
              value.isFinite,
              !value.isNaN else {
            return nil
        }

        let formatted: String
        let rounded = value.rounded()
        if value != 0 && (abs(value) < 1e-6 || abs(value) >= 1e15) {
            formatted = String(format: "%g", value)
        } else if abs(value - rounded) < 1e-9 {
            formatted = String(Int64(rounded))
        } else {
            let str = String(format: "%.6f", value)
            var end = str.endIndex
            while end > str.startIndex && str[str.index(before: end)] == "0" {
                end = str.index(before: end)
            }
            if end > str.startIndex && str[str.index(before: end)] == "." {
                end = str.index(before: end)
            }
            formatted = String(str[..<end])
        }
        return MathEvaluationResult(value: value, formatted: formatted)
    }
}

private struct SimpleMathParser {
    private let chars: [Character]
    private var idx: Int = 0
    private var depth: Int = 0
    private let maxDepth: Int = 32
    private(set) var operatorCount: Int = 0

    init(_ input: String) {
        self.chars = Array(input)
    }

    var isAtEnd: Bool {
        var j = idx
        while j < chars.count && chars[j] == " " { j += 1 }
        return j >= chars.count
    }

    private mutating func skipSpaces() {
        while idx < chars.count && chars[idx] == " " { idx += 1 }
    }

    mutating func parseExpression() -> Double? {
        guard var lhs = parseTerm() else { return nil }
        while true {
            skipSpaces()
            guard idx < chars.count else { break }
            let op = chars[idx]
            if op == "+" || op == "-" {
                idx += 1
                operatorCount += 1
                guard let rhs = parseTerm() else { return nil }
                lhs = (op == "+") ? (lhs + rhs) : (lhs - rhs)
            } else {
                break
            }
        }
        return lhs
    }

    private mutating func parseTerm() -> Double? {
        guard var lhs = parseUnary() else { return nil }
        while true {
            skipSpaces()
            guard idx < chars.count else { break }
            let op = chars[idx]
            if op == "*" || op == "/" || op == "%" {
                idx += 1
                operatorCount += 1
                guard let rhs = parseUnary() else { return nil }
                if op == "*" {
                    lhs *= rhs
                } else if op == "/" {
                    guard abs(rhs) > 1e-12 else { return nil }
                    lhs /= rhs
                } else {
                    guard abs(rhs) > 1e-12 else { return nil }
                    lhs = lhs.truncatingRemainder(dividingBy: rhs)
                }
            } else {
                break
            }
        }
        return lhs
    }

    /// `^` binds tighter than unary minus, as in standard math notation: `-2^2` = -4.
    /// The exponent goes through `parseUnary`, so `2^-1` and right-associative `2^3^2` still work.
    private mutating func parsePower() -> Double? {
        guard var base = parsePrimary() else { return nil }
        skipSpaces()
        if idx < chars.count && chars[idx] == "^" {
            idx += 1
            operatorCount += 1
            guard let exp = parseUnary() else { return nil }
            base = pow(base, exp)
        }
        return base
    }

    private mutating func parseUnary() -> Double? {
        skipSpaces()
        guard idx < chars.count else { return nil }
        if chars[idx] == "+" {
            idx += 1
            return parseUnary()
        }
        if chars[idx] == "-" {
            idx += 1
            guard let val = parseUnary() else { return nil }
            return -val
        }
        return parsePower()
    }

    private mutating func parsePrimary() -> Double? {
        skipSpaces()
        guard idx < chars.count else { return nil }
        if chars[idx] == "(" {
            guard depth < maxDepth else { return nil }
            depth += 1
            defer { depth -= 1 }
            idx += 1
            guard let inner = parseExpression() else { return nil }
            skipSpaces()
            guard idx < chars.count && chars[idx] == ")" else { return nil }
            idx += 1
            return inner
        }
        let start = idx
        var hasDot = false
        while idx < chars.count {
            let c = chars[idx]
            if c.isNumber {
                idx += 1
            } else if c == "." && !hasDot {
                hasDot = true
                idx += 1
            } else {
                break
            }
        }
        guard idx > start else { return nil }
        return Double(String(chars[start..<idx]))
    }
}
