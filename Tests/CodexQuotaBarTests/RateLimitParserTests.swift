import XCTest
@testable import CodexQuotaBar

final class RateLimitParserTests: XCTestCase {
    func testParsesKnownQuotaShape() throws {
        let json = """
        {
          "primary": {
            "used_percent": 62.4,
            "resets_at": "2026-06-11T14:20:00Z"
          },
          "secondary": {
            "used_percent": 27.2,
            "resets_at": "2026-06-15T00:00:00Z"
          }
        }
        """.data(using: .utf8)!

        let snapshot = try RateLimitParser(
            now: Date(timeIntervalSince1970: 1781160000),
            timeZone: TimeZone(secondsFromGMT: 0)!
        ).parseResultData(json)

        XCTAssertEqual(snapshot.fiveHour.label, "5小时")
        XCTAssertEqual(snapshot.fiveHour.usedPercent, 62.4)
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 38)
        XCTAssertEqual(snapshot.weekly.label, "周限额")
        XCTAssertEqual(snapshot.weekly.usedPercent, 27.2)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 73)
        XCTAssertEqual(snapshot.fiveHour.resetLabel, "14:20")
        XCTAssertEqual(snapshot.weekly.resetLabel, "周一")
    }

    func testParsesCamelCaseQuotaShape() throws {
        let json = """
        {
          "rateLimits": {
            "fiveHour": {
              "usedPercent": 84,
              "resetAt": 1781160000000
            },
            "weekly": {
              "usedPercent": 51,
              "resetAt": 1781496000000
            }
          }
        }
        """.data(using: .utf8)!

        let snapshot = try RateLimitParser(
            now: Date(timeIntervalSince1970: 1781160000),
            timeZone: TimeZone(secondsFromGMT: 0)!
        ).parseResultData(json)

        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 16)
        XCTAssertEqual(snapshot.fiveHour.colorState, .red)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 49)
        XCTAssertEqual(snapshot.weekly.colorState, .yellow)
    }

    func testParsesFractionalSecondISO8601ResetTimestamp() throws {
        let json = """
        {
          "primary": {
            "used_percent": 12,
            "resets_at": "2026-06-11T14:20:00.123Z"
          },
          "secondary": {
            "used_percent": 34,
            "resets_at": "2026-06-15T00:00:00Z"
          }
        }
        """.data(using: .utf8)!

        let snapshot = try RateLimitParser(
            now: Date(timeIntervalSince1970: 1781160000),
            timeZone: TimeZone(secondsFromGMT: 0)!
        ).parseResultData(json)

        XCTAssertEqual(snapshot.fiveHour.resetLabel, "14:20")
        XCTAssertNotEqual(snapshot.fiveHour.resetLabel, "未知")
    }

    func testThrowsWhenQuotaWindowsAreMissing() {
        let json = #"{"other": true}"#.data(using: .utf8)!
        XCTAssertThrowsError(try RateLimitParser(now: Date()).parseResultData(json))
    }
}
