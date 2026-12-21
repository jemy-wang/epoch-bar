import Foundation

public enum TimestampUnit: String, CaseIterable, Equatable, Sendable {
    case seconds = "秒"
    case milliseconds = "毫秒"
    case microseconds = "微秒"
    case nanoseconds = "纳秒"

    public var hasSubsecondPrecision: Bool { self != .seconds }

    public var multiplier: Double {
        switch self {
        case .seconds: return 1
        case .milliseconds: return 1_000
        case .microseconds: return 1_000_000
        case .nanoseconds: return 1_000_000_000
        }
    }
}

public struct DateParts: Equatable, Sendable {
    public var year, month, day, hour, minute, second: Int

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
        self.second = second
    }
}

public struct ParsedTimestamp: Equatable, Sendable {
    public let rawToken: String
    public let date: Date
    public let unit: TimestampUnit
    public let hasFractionalSeconds: Bool

    public init(rawToken: String, date: Date, unit: TimestampUnit, hasFractionalSeconds: Bool) {
        self.rawToken = rawToken
        self.date = date
        self.unit = unit
        self.hasFractionalSeconds = hasFractionalSeconds
    }

    public func formattedLocal(timeZone: TimeZone = TimestampParser.defaultUTCPlus8) -> String {
        TimestampParser.formatDate(
            date,
            timeZone: timeZone,
            includeMillis: unit.hasSubsecondPrecision || hasFractionalSeconds
        )
    }

    public func formattedUTC() -> String {
        formattedLocal(timeZone: TimestampParser.utcTimeZone)
    }

    public func timeZoneLabel(timeZone: TimeZone = TimestampParser.defaultUTCPlus8) -> String {
        TimestampParser.formatTimeZoneOffset(timeZone, for: date)
    }

    public func dateParts(timeZone: TimeZone = TimestampParser.defaultUTCPlus8) -> DateParts {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return DateParts(
            year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1,
            hour: c.hour ?? 0, minute: c.minute ?? 0, second: c.second ?? 0
        )
    }
}

public enum TimestampParser {
    public static let defaultUTCPlus8 = TimeZone(secondsFromGMT: 8 * 3600)!
    public static let utcTimeZone = TimeZone(secondsFromGMT: 0)!

    // Reasonable bounds: 1973-03-03 to 2286-11-20 (avoids false positives on years/small numbers)
    private static let minSeconds: Double = 100_000_000
    private static let maxSeconds: Double = 9_999_999_999
    private static let wrapperChars = CharacterSet(charactersIn: "\"'`()[]{}<>,;:")
    // Matches standalone 10-digit (optional float), 13/16/19-digit tokens; avoids 8-digit dates & 11-digit phones.
    private static let extractRegex = try! NSRegularExpression(
        pattern: #"(?<![0-9.])(\d{10}(?:\.\d{1,9})?|\d{13}|\d{16}|\d{19})(?![0-9.])"#
    )

    /// Parses a Unix timestamp from an exact string or extracts the first valid timestamp token from short text.
    public static func parse(_ input: String) -> ParsedTimestamp? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 1000 else { return nil }

        let unwrapped = trimmed.trimmingCharacters(in: wrapperChars).trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = parseExactToken(unwrapped, allowShortRange: true) {
            return exact
        }

        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        for match in extractRegex.matches(in: trimmed, range: nsRange) {
            guard let range = Range(match.range(at: 1), in: trimmed) else { continue }
            if let parsed = parseExactToken(String(trimmed[range]), allowShortRange: false) {
                return parsed
            }
        }
        return nil
    }

    /// Parses manually edited input in the interactive editor (also allows small Unix timestamps like 0).
    public static func parseEditable(_ input: String, fallbackUnit: TimestampUnit) -> ParsedTimestamp? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let exact = parseExactToken(trimmed, allowShortRange: true) {
            return exact
        }
        if trimmed.allSatisfy(\.isNumber), let raw = Double(trimmed) {
            let secs = raw / fallbackUnit.multiplier
            guard secs >= 0, secs <= maxSeconds else { return nil }
            return ParsedTimestamp(rawToken: trimmed, date: Date(timeIntervalSince1970: secs), unit: fallbackUnit, hasFractionalSeconds: false)
        }
        return nil
    }

    /// Strictly builds a Date without silent calendar overflow (e.g., rejects Feb 30 or non-leap Feb 29).
    public static func date(from parts: DateParts, timeZone: TimeZone = defaultUTCPlus8) -> Date? {
        guard (1970...2286).contains(parts.year),
              (1...12).contains(parts.month),
              (1...31).contains(parts.day),
              (0...23).contains(parts.hour),
              (0...59).contains(parts.minute),
              (0...59).contains(parts.second) else { return nil }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = DateComponents(
            calendar: cal, timeZone: timeZone,
            year: parts.year, month: parts.month, day: parts.day,
            hour: parts.hour, minute: parts.minute, second: parts.second
        )
        guard let date = cal.date(from: comps) else { return nil }

        let v = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard v.year == parts.year, v.month == parts.month, v.day == parts.day,
              v.hour == parts.hour, v.minute == parts.minute, v.second == parts.second else { return nil }

        let ts = date.timeIntervalSince1970
        return (ts >= 0 && ts <= maxSeconds) ? date : nil
    }

    public static func formatTimestamp(date: Date, unit: TimestampUnit) -> String {
        let secs = date.timeIntervalSince1970
        if unit == .nanoseconds {
            let whole = Int64(floor(secs))
            let subNanos = Int64(((secs - Double(whole)) * 1_000_000_000.0).rounded())
            return String(whole * 1_000_000_000 + subNanos)
        }
        return String(Int64((secs * unit.multiplier).rounded()))
    }

    public static func formatDate(_ date: Date, timeZone: TimeZone = defaultUTCPlus8, includeMillis: Bool = false) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = timeZone
        fmt.dateFormat = includeMillis ? "yyyy-MM-dd HH:mm:ss.SSS" : "yyyy-MM-dd HH:mm:ss"
        return fmt.string(from: date)
    }

    public static func currentParsed(unit: TimestampUnit = .seconds, date: Date = Date()) -> ParsedTimestamp {
        let targetDate = unit == .seconds ? Date(timeIntervalSince1970: floor(date.timeIntervalSince1970)) : date
        return ParsedTimestamp(
            rawToken: formatTimestamp(date: targetDate, unit: unit),
            date: targetDate,
            unit: unit,
            hasFractionalSeconds: false
        )
    }

    public static func currentSecondsString(date: Date = Date()) -> String {
        String(Int64(date.timeIntervalSince1970))
    }

    public static func currentMillisecondsString(date: Date = Date()) -> String {
        String(Int64((date.timeIntervalSince1970 * 1_000.0).rounded(.towardZero)))
    }

    /// Parses timezone offsets like "UTC+8", "UTC-5", "UTC+5:30", "+8", "-4", "UTC", "0".
    public static func parseTimeZone(_ input: String) -> TimeZone? {
        var body = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !body.isEmpty else { return nil }
        if body == "UTC" || body == "GMT" || body == "Z" { return utcTimeZone }

        for prefix in ["UTC", "GMT"] where body.hasPrefix(prefix) {
            body = String(body.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        guard !body.isEmpty else { return utcTimeZone }

        let sign: Int
        if body.hasPrefix("+") {
            sign = 1; body.removeFirst()
        } else if body.hasPrefix("-") {
            sign = -1; body.removeFirst()
        } else {
            sign = 1
        }
        guard !body.isEmpty else { return nil }

        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              parts[0].allSatisfy(\.isNumber),
              let hours = Int(parts[0]) else { return nil }

        var minutes = 0
        if parts.count == 2 {
            guard parts[1].count == 2, parts[1].allSatisfy(\.isNumber),
                  let m = Int(parts[1]), (0...59).contains(m) else { return nil }
            minutes = m
        }

        let offset = sign * (hours * 3600 + minutes * 60)
        return (-12 * 3600 ... 14 * 3600).contains(offset) ? TimeZone(secondsFromGMT: offset) : nil
    }

    public static func formatTimeZoneOffset(_ timeZone: TimeZone, for date: Date = Date()) -> String {
        let offset = timeZone.secondsFromGMT(for: date)
        let hours = offset / 3600
        let minutes = abs(offset % 3600) / 60
        if minutes == 0 {
            return hours >= 0 ? "UTC+\(hours)" : "UTC\(hours)"
        }
        return String(format: "UTC%@%d:%02d", offset >= 0 ? "+" : "-", abs(hours), minutes)
    }

    private static func parseExactToken(_ token: String, allowShortRange: Bool) -> ParsedTimestamp? {
        guard !token.isEmpty else { return nil }

        if token.contains(".") {
            let parts = token.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  (allowShortRange ? (9...10) : (10...10)).contains(parts[0].count),
                  parts[0].allSatisfy(\.isNumber),
                  (1...9).contains(parts[1].count),
                  parts[1].allSatisfy(\.isNumber),
                  let secs = Double(token),
                  (minSeconds...maxSeconds).contains(secs) else { return nil }
            return ParsedTimestamp(rawToken: token, date: Date(timeIntervalSince1970: secs), unit: .seconds, hasFractionalSeconds: true)
        }

        guard token.allSatisfy(\.isNumber), let raw = Double(token) else { return nil }
        let unit: TimestampUnit
        switch (token.count, allowShortRange) {
        case (10, _), (9, true): unit = .seconds
        case (13, _), (12, true): unit = .milliseconds
        case (16, _), (15, true): unit = .microseconds
        case (19, _), (18, true): unit = .nanoseconds
        default: return nil
        }

        let secs = raw / unit.multiplier
        guard (minSeconds...maxSeconds).contains(secs) else { return nil }
        return ParsedTimestamp(rawToken: token, date: Date(timeIntervalSince1970: secs), unit: unit, hasFractionalSeconds: false)
    }
}
