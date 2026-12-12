import Foundation

/// Expands dynamic snippet placeholders such as `{{date}}`, `{{time}}`, `{{datetime}}`,
/// `{{iso}}`, `{{uuid}}`, `{{weekday}}`, `{{year}}`, `{{month}}`, `{{day}}`, and `{{timestamp}}`.
enum SnippetTemplateEngine {
    static let supportedTokens: [String] = [
        "{{date}}", "{{date_compact}}", "{{time}}", "{{datetime}}", "{{iso}}",
        "{{uuid}}", "{{uuid_lower}}", "{{short_uuid}}",
        "{{weekday}}", "{{year}}", "{{month}}", "{{day}}",
        "{{tomorrow}}", "{{yesterday}}", "{{timestamp}}"
    ]

    private static func makeFixedFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = format
        return f
    }

    private static let dateFormatter = makeFixedFormatter("yyyy-MM-dd")
    private static let compactDateFormatter = makeFixedFormatter("yyyyMMdd")
    private static let timeFormatter = makeFixedFormatter("HH:mm:ss")

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "EEEE"
        return f
    }()

    private static let yearFormatter = makeFixedFormatter("yyyy")
    private static let monthFormatter = makeFixedFormatter("MM")
    private static let dayFormatter = makeFixedFormatter("dd")

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func containsTemplate(_ text: String) -> Bool {
        guard text.contains("{{"), text.contains("}}") else { return false }
        return supportedTokens.contains(where: { text.range(of: $0, options: .caseInsensitive) != nil })
    }

    static func expand(_ text: String, now: Date = Date(), uuidProvider: () -> String = { UUID().uuidString }) -> String {
        guard text.contains("{{"), text.contains("}}") else { return text }

        var cachedDateStr: String?
        let resolveDate: () -> String = {
            if let cachedDateStr { return cachedDateStr }
            let formatted = dateFormatter.string(from: now)
            cachedDateStr = formatted
            return formatted
        }
        var cachedTimeStr: String?
        let resolveTime: () -> String = {
            if let cachedTimeStr { return cachedTimeStr }
            let formatted = timeFormatter.string(from: now)
            cachedTimeStr = formatted
            return formatted
        }

        var output = text
        output = replaceCaseInsensitive(output, token: "{{date_compact}}", with: compactDateFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{date}}", with: resolveDate())
        output = replaceCaseInsensitive(output, token: "{{time}}", with: resolveTime())
        output = replaceCaseInsensitive(output, token: "{{datetime}}", with: "\(resolveDate()) \(resolveTime())")
        output = replaceCaseInsensitive(output, token: "{{iso}}", with: isoFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{weekday}}", with: weekdayFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{year}}", with: yearFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{month}}", with: monthFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{day}}", with: dayFormatter.string(from: now))
        output = replaceCaseInsensitive(output, token: "{{tomorrow}}", with: {
            let tomorrowDate = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
            return dateFormatter.string(from: tomorrowDate)
        }())
        output = replaceCaseInsensitive(output, token: "{{yesterday}}", with: {
            let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400)
            return dateFormatter.string(from: yesterdayDate)
        }())
        output = replaceCaseInsensitive(output, token: "{{timestamp}}", with: "\(Int(now.timeIntervalSince1970))")

        guard output.contains("{{"), output.contains("}}") else { return output }

        // Generate a fresh UUID for each {{uuid}} / {{uuid_lower}} / {{short_uuid}} occurrence
        while let range = output.range(of: "{{uuid_lower}}", options: .caseInsensitive) {
            output.replaceSubrange(range, with: uuidProvider().lowercased())
        }
        while let range = output.range(of: "{{short_uuid}}", options: .caseInsensitive) {
            let short = uuidProvider().replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
            output.replaceSubrange(range, with: short)
        }
        while let range = output.range(of: "{{uuid}}", options: .caseInsensitive) {
            output.replaceSubrange(range, with: uuidProvider())
        }
        return output
    }

    private static func replaceCaseInsensitive(
        _ source: String,
        token: String,
        with replacement: @autoclosure () -> String
    ) -> String {
        guard source.contains("{{"), source.range(of: token, options: .caseInsensitive) != nil else {
            return source
        }
        return source.replacingOccurrences(of: token, with: replacement(), options: .caseInsensitive)
    }
}
