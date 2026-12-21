import Foundation
import TimestampCore

var passed = 0
var failed = 0

func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: StaticString = #file, line: UInt = #line) {
    if condition() {
        passed += 1
    } else {
        failed += 1
        fputs("FAIL [\(file):\(line)]: \(message)\n", stderr)
    }
}

func runTests() {
    let utcPlus8 = TimeZone(secondsFromGMT: 8 * 3600)!
    let utc = TimeZone(secondsFromGMT: 0)!

    // 1. 10-digit seconds
    if let parsed = TimestampParser.parse("1700000000") {
        expect(parsed.unit == .seconds, "10-digit unit should be seconds")
        expect(parsed.rawToken == "1700000000", "rawToken should match")
        expect(!parsed.hasFractionalSeconds, "integer seconds should not have fractional flag")
        expect(parsed.formattedUTC() == "2023-11-14 22:13:20", "UTC format mismatch: \(parsed.formattedUTC())")
        expect(parsed.formattedLocal(timeZone: utcPlus8) == "2023-11-15 06:13:20", "UTC+8 format mismatch")
        expect(parsed.timeZoneLabel(timeZone: utcPlus8) == "UTC+8", "timezone label mismatch")
        let parts = parsed.dateParts(timeZone: utcPlus8)
        expect(parts == DateParts(year: 2023, month: 11, day: 15, hour: 6, minute: 13, second: 20), "dateParts mismatch")
    } else {
        expect(false, "Failed to parse 10-digit timestamp")
    }

    // 2. 13-digit milliseconds
    if let parsed = TimestampParser.parse("1700000000456") {
        expect(parsed.unit == .milliseconds, "13-digit unit should be milliseconds")
        expect(parsed.formattedUTC() == "2023-11-14 22:13:20.456", "ms UTC format mismatch")
        expect(parsed.formattedLocal(timeZone: utcPlus8) == "2023-11-15 06:13:20.456", "ms UTC+8 format mismatch")
    } else {
        expect(false, "Failed to parse 13-digit timestamp")
    }

    // 3. 16-digit microseconds
    if let parsed = TimestampParser.parse("1700000000456000") {
        expect(parsed.unit == .microseconds, "16-digit unit should be microseconds")
        expect(parsed.formattedUTC() == "2023-11-14 22:13:20.456", "µs UTC format mismatch")
    } else {
        expect(false, "Failed to parse 16-digit timestamp")
    }

    // 4. 19-digit nanoseconds
    if let parsed = TimestampParser.parse("1700000000456000000") {
        expect(parsed.unit == .nanoseconds, "19-digit unit should be nanoseconds")
        expect(parsed.formattedUTC() == "2023-11-14 22:13:20.456", "ns UTC format mismatch")
    } else {
        expect(false, "Failed to parse 19-digit timestamp")
    }

    // 5. Fractional seconds
    if let parsed = TimestampParser.parse("1700000000.789") {
        expect(parsed.unit == .seconds, "fractional unit should be seconds")
        expect(parsed.hasFractionalSeconds, "fractional flag should be true")
        expect(parsed.formattedUTC() == "2023-11-14 22:13:20.789", "fractional UTC mismatch")
    } else {
        expect(false, "Failed to parse fractional timestamp")
    }

    // 6. Wrapped and embedded timestamps
    if let jsonSnippet = TimestampParser.parse(#"  "created_at": 1700000000, "#) {
        expect(jsonSnippet.rawToken == "1700000000", "JSON snippet rawToken mismatch")
        expect(jsonSnippet.unit == .seconds, "JSON snippet unit mismatch")
    } else {
        expect(false, "Failed to parse JSON snippet")
    }

    if let querySnippet = TimestampParser.parse("ts=1700000000123&foo=bar") {
        expect(querySnippet.rawToken == "1700000000123", "query snippet rawToken mismatch")
        expect(querySnippet.unit == .milliseconds, "query snippet unit mismatch")
    } else {
        expect(false, "Failed to parse query snippet")
    }

    if let quoted = TimestampParser.parse("'1700000000'") {
        expect(quoted.rawToken == "1700000000", "quoted rawToken mismatch")
    } else {
        expect(false, "Failed to parse quoted timestamp")
    }

    // 7. Rejects non-timestamps
    let invalidInputs = ["", "   ", "2026", "20261221", "13800138000", "hello world", "12345678901234567890", "tel: 13800138000"]
    for input in invalidInputs {
        expect(TimestampParser.parse(input) == nil, "Should reject invalid input: '\(input)'")
    }

    // 8. 9-digit exact timestamp
    if let parsed = TimestampParser.parse("900000000") {
        expect(parsed.unit == .seconds, "9-digit unit should be seconds")
        expect(parsed.formattedUTC() == "1998-07-09 16:00:00", "9-digit UTC mismatch")
    } else {
        expect(false, "Failed to parse 9-digit timestamp")
    }

    // 9. Bidirectional date parts -> timestamp formatting
    let parts = DateParts(year: 2023, month: 11, day: 15, hour: 6, minute: 13, second: 20)
    if let reconstructed = TimestampParser.date(from: parts, timeZone: utcPlus8) {
        expect(TimestampParser.formatTimestamp(date: reconstructed, unit: .seconds) == "1700000000", "reconstructed seconds mismatch")
        expect(TimestampParser.formatTimestamp(date: reconstructed, unit: .milliseconds) == "1700000000000", "reconstructed ms mismatch")
        expect(TimestampParser.formatTimestamp(date: reconstructed, unit: .microseconds) == "1700000000000000", "reconstructed µs mismatch")
        expect(TimestampParser.formatTimestamp(date: reconstructed, unit: .nanoseconds) == "1700000000000000000", "reconstructed ns mismatch")
    } else {
        expect(false, "Failed to reconstruct date from valid DateParts")
    }

    // 10. Strict date parts validation (leap years & invalid dates)
    expect(TimestampParser.date(from: DateParts(year: 2024, month: 2, day: 29, hour: 0, minute: 0, second: 0), timeZone: utc) != nil, "2024-02-29 leap year should be valid")
    expect(TimestampParser.date(from: DateParts(year: 2023, month: 2, day: 29, hour: 0, minute: 0, second: 0), timeZone: utc) == nil, "2023-02-29 non-leap year should be invalid")
    expect(TimestampParser.date(from: DateParts(year: 2023, month: 2, day: 30, hour: 0, minute: 0, second: 0), timeZone: utc) == nil, "Feb 30 should be invalid")
    expect(TimestampParser.date(from: DateParts(year: 2023, month: 13, day: 1, hour: 0, minute: 0, second: 0), timeZone: utc) == nil, "Month 13 should be invalid")
    expect(TimestampParser.date(from: DateParts(year: 2023, month: 1, day: 1, hour: 24, minute: 0, second: 0), timeZone: utc) == nil, "Hour 24 should be invalid")

    // 11. Editable parser supports small timestamps like 0
    if let zero = TimestampParser.parseEditable("0", fallbackUnit: .seconds) {
        expect(zero.formattedUTC() == "1970-01-01 00:00:00", "epoch 0 UTC mismatch")
    } else {
        expect(false, "parseEditable should accept 0")
    }

    // 12. TimeZone offset parsing & formatting
    expect(TimestampParser.parseTimeZone("UTC+8")?.secondsFromGMT() == 8 * 3600, "UTC+8 parse failed")
    expect(TimestampParser.parseTimeZone("utc-5")?.secondsFromGMT() == -5 * 3600, "utc-5 parse failed")
    expect(TimestampParser.parseTimeZone("UTC+5:30")?.secondsFromGMT() == 5 * 3600 + 1800, "UTC+5:30 parse failed")
    expect(TimestampParser.parseTimeZone("UTC")?.secondsFromGMT() == 0, "UTC parse failed")
    expect(TimestampParser.parseTimeZone("+0")?.secondsFromGMT() == 0, "+0 parse failed")
    expect(TimestampParser.parseTimeZone("-8")?.secondsFromGMT() == -8 * 3600, "-8 parse failed")
    expect(TimestampParser.parseTimeZone("UTC+15") == nil, "UTC+15 should be out of range")
    expect(TimestampParser.parseTimeZone("UTC-13") == nil, "UTC-13 should be out of range")
    expect(TimestampParser.parseTimeZone("abc") == nil, "abc should fail timezone parse")
    expect(TimestampParser.formatTimeZoneOffset(utcPlus8) == "UTC+8", "formatTimeZoneOffset UTC+8 mismatch")
    expect(TimestampParser.formatTimeZoneOffset(utc) == "UTC+0", "formatTimeZoneOffset UTC+0 mismatch")

    print("TimestampCoreTests: \(passed) passed, \(failed) failed")
    if failed > 0 {
        exit(1)
    }
}

runTests()
