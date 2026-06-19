import Foundation

enum RateLimitParserError: Error, LocalizedError {
    case invalidJSON
    case missingQuotaWindows
    case missingUsedPercent(String)

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "Codex returned invalid JSON."
        case .missingQuotaWindows:
            return "Codex response did not include both quota windows."
        case .missingUsedPercent(let label):
            return "Codex response did not include used percent for \(label)."
        }
    }
}

struct RateLimitParser {
    let now: Date
    var timeZone: TimeZone = .current

    func parseResult(_ result: Any) throws -> QuotaSnapshot {
        guard let object = result as? [String: Any] else {
            throw RateLimitParserError.invalidJSON
        }

        let root = (object["rateLimits"] as? [String: Any]) ?? object
        let fiveRaw = firstObject(in: root, keys: ["fiveHour", "five_hour", "primary", "5h", "short"])
        let weeklyRaw = firstObject(in: root, keys: ["weekly", "week", "secondary", "long"])

        guard let fiveRaw, let weeklyRaw else {
            throw RateLimitParserError.missingQuotaWindows
        }

        let five = try parseWindow(label: "5小时", raw: fiveRaw)
        let weekly = try parseWindow(label: "周限额", raw: weeklyRaw)
        return QuotaSnapshot(fiveHour: five, weekly: weekly, updatedAt: now)
    }

    func parseResultData(_ data: Data) throws -> QuotaSnapshot {
        let value = try JSONSerialization.jsonObject(with: data)
        return try parseResult(value)
    }

    private func firstObject(in root: [String: Any], keys: [String]) -> [String: Any]? {
        for key in keys {
            if let value = root[key] as? [String: Any] {
                return value
            }
        }
        return nil
    }

    private func parseWindow(label: String, raw: [String: Any]) throws -> QuotaWindow {
        guard let usedPercent = number(raw, keys: ["usedPercent", "used_percent", "used", "percentUsed"]) else {
            throw RateLimitParserError.missingUsedPercent(label)
        }
        let resetDate = date(raw, keys: ["resetAt", "reset_at", "resetsAt", "resets_at"])
        return QuotaWindow(label: label, usedPercent: usedPercent, resetLabel: formatReset(resetDate))
    }

    private func number(_ raw: [String: Any], keys: [String]) -> Double? {
        for key in keys {
            if let value = raw[key] as? Double { return value }
            if let value = raw[key] as? Int { return Double(value) }
            if let value = raw[key] as? String, let parsed = Double(value) { return parsed }
        }
        return nil
    }

    private func date(_ raw: [String: Any], keys: [String]) -> Date? {
        for key in keys {
            if let seconds = raw[key] as? Double {
                return seconds > 10_000_000_000 ? Date(timeIntervalSince1970: seconds / 1000) : Date(timeIntervalSince1970: seconds)
            }
            if let seconds = raw[key] as? Int {
                let double = Double(seconds)
                return double > 10_000_000_000 ? Date(timeIntervalSince1970: double / 1000) : Date(timeIntervalSince1970: double)
            }
            if let string = raw[key] as? String {
                if let date = iso8601Formatter(options: [.withInternetDateTime, .withFractionalSeconds]).date(from: string) {
                    return date
                }
                if let date = iso8601Formatter(options: [.withInternetDateTime]).date(from: string) {
                    return date
                }
                if let seconds = Double(string) {
                    return seconds > 10_000_000_000 ? Date(timeIntervalSince1970: seconds / 1000) : Date(timeIntervalSince1970: seconds)
                }
            }
        }
        return nil
    }

    private func iso8601Formatter(options: ISO8601DateFormatter.Options) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = options
        return formatter
    }

    private func formatReset(_ date: Date?) -> String {
        guard let date else { return "未知" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        if calendar.isDate(date, inSameDayAs: now) {
            let formatter = DateFormatter()
            formatter.timeZone = timeZone
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
}
