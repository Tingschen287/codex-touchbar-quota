import AppKit
import Foundation

enum QuotaColorState: Equatable {
    case green
    case yellow
    case red

    var color: NSColor {
        switch self {
        case .green:
            return NSColor(calibratedRed: 0.13, green: 0.77, blue: 0.37, alpha: 1)
        case .yellow:
            return NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1)
        case .red:
            return NSColor(calibratedRed: 0.94, green: 0.27, blue: 0.27, alpha: 1)
        }
    }
}

struct QuotaWindow: Equatable {
    let label: String
    let usedPercent: Double
    let resetLabel: String

    var remainingPercent: Int {
        let remaining = 100.0 - usedPercent
        return Int(min(100, max(0, remaining)).rounded())
    }

    var colorState: QuotaColorState {
        if usedPercent < 50 {
            return .green
        }
        if usedPercent <= 80 {
            return .yellow
        }
        return .red
    }

    func filledSegments(total: Int) -> Int {
        guard total > 0 else { return 0 }
        if remainingPercent <= 0 { return 0 }
        if remainingPercent >= 100 { return total }
        return max(1, min(total - 1, Int((Double(remainingPercent) / 100.0 * Double(total)).rounded())))
    }
}

struct QuotaSnapshot: Equatable {
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let updatedAt: Date

    var menuTitle: String {
        "5h \(fiveHour.remainingPercent)% / W \(weekly.remainingPercent)%"
    }
}
