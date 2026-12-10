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

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let compactDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEEE"
        return f
    }()

    private static let yearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy"
        return f
    }()

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd"
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func containsTemplate(_ text: String) -> Bool {
        let lower = text.lowercased()
        return supportedTokens.contains(where: { lower.contains($0) })
    }

    static func expand(_ text: String, now: Date = Date(), uuidProvider: () -> String = { UUID().uuidString }) -> String {
        guard containsTemplate(text) else { return text }

        let dateStr = dateFormatter.string(from: now)
        let compactDateStr = compactDateFormatter.string(from: now)
        let timeStr = timeFormatter.string(from: now)
        let dateTimeStr = "\(dateStr) \(timeStr)"
        let isoStr = isoFormatter.string(from: now)
        let weekdayStr = weekdayFormatter.string(from: now)
        let yearStr = yearFormatter.string(from: now)
        let monthStr = monthFormatter.string(from: now)
        let dayStr = dayFormatter.string(from: now)
        let cal = Calendar.current
        let tomorrowDate = cal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        let yesterdayDate = cal.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400)
        let tomorrowStr = dateFormatter.string(from: tomorrowDate)
        let yesterdayStr = dateFormatter.string(from: yesterdayDate)
        let timestampStr = "\(Int(now.timeIntervalSince1970))"

        var output = text
        output = replaceCaseInsensitive(output, token: "{{date_compact}}", with: compactDateStr)
        output = replaceCaseInsensitive(output, token: "{{date}}", with: dateStr)
        output = replaceCaseInsensitive(output, token: "{{time}}", with: timeStr)
        output = replaceCaseInsensitive(output, token: "{{datetime}}", with: dateTimeStr)
        output = replaceCaseInsensitive(output, token: "{{iso}}", with: isoStr)
        output = replaceCaseInsensitive(output, token: "{{weekday}}", with: weekdayStr)
        output = replaceCaseInsensitive(output, token: "{{year}}", with: yearStr)
        output = replaceCaseInsensitive(output, token: "{{month}}", with: monthStr)
        output = replaceCaseInsensitive(output, token: "{{day}}", with: dayStr)
        output = replaceCaseInsensitive(output, token: "{{tomorrow}}", with: tomorrowStr)
        output = replaceCaseInsensitive(output, token: "{{yesterday}}", with: yesterdayStr)
        output = replaceCaseInsensitive(output, token: "{{timestamp}}", with: timestampStr)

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

    private static func replaceCaseInsensitive(_ source: String, token: String, with replacement: String) -> String {
        source.replacingOccurrences(of: token, with: replacement, options: .caseInsensitive)
    }
}
