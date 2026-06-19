# Codex Touch Bar Quota Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an independent Swift/AppKit menu bar and Touch Bar app that reads Codex quota data from the local app-server and shows 5-hour and weekly remaining quota.

**Architecture:** Use a small Swift Package executable with focused files for quota models, JSON parsing, app-server stdio JSON-RPC, refresh coordination, and AppKit UI. The app owns one long-lived Codex app-server child process, refreshes every 60 seconds, and only swaps UI state after a fully parsed successful response.

**Tech Stack:** Swift 5.9+, Foundation, AppKit, XCTest, Swift Package Manager, macOS 12+ bundle packaging script.

---

## File Structure

- Create `Package.swift`: Swift Package definition for executable target and tests.
- Create `Sources/CodexQuotaBar/main.swift`: App entry point.
- Create `Sources/CodexQuotaBar/AppDelegate.swift`: App lifecycle, timer, status item, Touch Bar registration, and shutdown.
- Create `Sources/CodexQuotaBar/QuotaModels.swift`: `QuotaWindow`, `QuotaSnapshot`, color state, segment calculations, and formatting helpers.
- Create `Sources/CodexQuotaBar/RateLimitParser.swift`: Parse `account/rateLimits/read` JSON-RPC result into normalized quota rows.
- Create `Sources/CodexQuotaBar/CodexAppServerClient.swift`: Launch Codex app-server over stdio and send JSON-RPC requests.
- Create `Sources/CodexQuotaBar/RateLimitService.swift`: Calls the client and parser.
- Create `Sources/CodexQuotaBar/QuotaStore.swift`: Last successful snapshot plus latest error.
- Create `Sources/CodexQuotaBar/QuotaMenuController.swift`: Status bar title and dropdown menu.
- Create `Sources/CodexQuotaBar/QuotaTouchBarView.swift`: Two-row segmented bar AppKit view.
- Create `Sources/CodexQuotaBar/Info.plist`: App bundle metadata.
- Create `Tests/CodexQuotaBarTests/QuotaModelsTests.swift`: Percentage, color, and segment tests.
- Create `Tests/CodexQuotaBarTests/RateLimitParserTests.swift`: Parser fixture tests.
- Create `Tests/CodexQuotaBarTests/QuotaStoreTests.swift`: Preserve old snapshot on failed refresh.
- Create `Scripts/build-app.sh`: Build `.app` bundle from SwiftPM output.

## Task 1: Swift Package Skeleton

**Files:**
- Create: `Package.swift`
- Create: `Sources/CodexQuotaBar/main.swift`
- Create: `Sources/CodexQuotaBar/Info.plist`
- Create: `Scripts/build-app.sh`

- [ ] **Step 1: Create `Package.swift`**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CodexTouchBarQuota",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "CodexQuotaBar", targets: ["CodexQuotaBar"])
    ],
    targets: [
        .executableTarget(
            name: "CodexQuotaBar",
            path: "Sources/CodexQuotaBar"
        ),
        .testTarget(
            name: "CodexQuotaBarTests",
            dependencies: ["CodexQuotaBar"],
            path: "Tests/CodexQuotaBarTests"
        )
    ]
)
```

- [ ] **Step 2: Create minimal app entry**

```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 3: Create bundle Info.plist**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>CodexQuotaBar</string>
  <key>CFBundleIdentifier</key>
  <string>local.codex.touchbar.quota</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Codex Quota Bar</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>12.0</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
```

- [ ] **Step 4: Create app bundle build script**

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/Codex Quota Bar.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

swift build -c release --package-path "$ROOT"
rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"
cp "$ROOT/.build/release/CodexQuotaBar" "$MACOS/CodexQuotaBar"
cp "$ROOT/Sources/CodexQuotaBar/Info.plist" "$CONTENTS/Info.plist"
echo "APPL????" > "$CONTENTS/PkgInfo"
echo "Built $APP"
```

- [ ] **Step 5: Make script executable and verify build reaches missing type errors**

Run: `chmod +x Scripts/build-app.sh && swift build`

Expected: build fails because `AppDelegate` is not defined yet.

## Task 2: Quota Models

**Files:**
- Create: `Sources/CodexQuotaBar/QuotaModels.swift`
- Create: `Tests/CodexQuotaBarTests/QuotaModelsTests.swift`

- [ ] **Step 1: Write model tests**

```swift
import XCTest
@testable import CodexQuotaBar

final class QuotaModelsTests: XCTestCase {
    func testRemainingPercentIsClamped() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 25, resetLabel: "14:20").remainingPercent, 75)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: -10, resetLabel: "14:20").remainingPercent, 100)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 150, resetLabel: "14:20").remainingPercent, 0)
    }

    func testColorStateUsesUsedPercent() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 49.9, resetLabel: "14:20").colorState, .green)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 50, resetLabel: "14:20").colorState, .yellow)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 80, resetLabel: "14:20").colorState, .yellow)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 80.1, resetLabel: "14:20").colorState, .red)
    }

    func testSegmentCountUsesRemainingPercent() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 100, resetLabel: "14:20").filledSegments(total: 10), 0)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 95, resetLabel: "14:20").filledSegments(total: 10), 1)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 38, resetLabel: "14:20").filledSegments(total: 10), 6)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 0, resetLabel: "14:20").filledSegments(total: 10), 10)
    }
}
```

- [ ] **Step 2: Run tests and verify failure**

Run: `swift test --filter QuotaModelsTests`

Expected: FAIL because `QuotaWindow` is not defined.

- [ ] **Step 3: Implement quota models**

```swift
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
```

- [ ] **Step 4: Run model tests**

Run: `swift test --filter QuotaModelsTests`

Expected: PASS.

## Task 3: Rate Limit Parser

**Files:**
- Create: `Sources/CodexQuotaBar/RateLimitParser.swift`
- Create: `Tests/CodexQuotaBarTests/RateLimitParserTests.swift`

- [ ] **Step 1: Write parser tests with tolerant fixture**

```swift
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

        let snapshot = try RateLimitParser(now: Date(timeIntervalSince1970: 1781160000)).parseResultData(json)

        XCTAssertEqual(snapshot.fiveHour.label, "5小时")
        XCTAssertEqual(snapshot.fiveHour.usedPercent, 62.4)
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 38)
        XCTAssertEqual(snapshot.weekly.label, "周限额")
        XCTAssertEqual(snapshot.weekly.usedPercent, 27.2)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 73)
        XCTAssertFalse(snapshot.fiveHour.resetLabel.isEmpty)
        XCTAssertFalse(snapshot.weekly.resetLabel.isEmpty)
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

        let snapshot = try RateLimitParser(now: Date(timeIntervalSince1970: 1781160000)).parseResultData(json)

        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 16)
        XCTAssertEqual(snapshot.fiveHour.colorState, .red)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 49)
        XCTAssertEqual(snapshot.weekly.colorState, .yellow)
    }

    func testThrowsWhenQuotaWindowsAreMissing() {
        let json = #"{"other": true}"#.data(using: .utf8)!
        XCTAssertThrowsError(try RateLimitParser(now: Date()).parseResultData(json))
    }
}
```

- [ ] **Step 2: Run parser tests and verify failure**

Run: `swift test --filter RateLimitParserTests`

Expected: FAIL because `RateLimitParser` is not defined.

- [ ] **Step 3: Implement parser with shape tolerance**

```swift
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
                if let date = ISO8601DateFormatter().date(from: string) {
                    return date
                }
                if let seconds = Double(string) {
                    return seconds > 10_000_000_000 ? Date(timeIntervalSince1970: seconds / 1000) : Date(timeIntervalSince1970: seconds)
                }
            }
        }
        return nil
    }

    private func formatReset(_ date: Date?) -> String {
        guard let date else { return "未知" }
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
}
```

- [ ] **Step 4: Run parser tests**

Run: `swift test --filter RateLimitParserTests`

Expected: PASS.

## Task 4: Store and Service

**Files:**
- Create: `Sources/CodexQuotaBar/QuotaStore.swift`
- Create: `Sources/CodexQuotaBar/RateLimitService.swift`
- Create: `Tests/CodexQuotaBarTests/QuotaStoreTests.swift`

- [ ] **Step 1: Write store tests**

```swift
import XCTest
@testable import CodexQuotaBar

final class QuotaStoreTests: XCTestCase {
    func testFailedRefreshPreservesSnapshot() {
        let store = QuotaStore()
        let snapshot = QuotaSnapshot(
            fiveHour: QuotaWindow(label: "5小时", usedPercent: 40, resetLabel: "14:20"),
            weekly: QuotaWindow(label: "周限额", usedPercent: 20, resetLabel: "周一"),
            updatedAt: Date(timeIntervalSince1970: 100)
        )

        store.applySuccess(snapshot)
        store.applyFailure("更新失败")

        XCTAssertEqual(store.snapshot, snapshot)
        XCTAssertEqual(store.latestError, "更新失败")
    }
}
```

- [ ] **Step 2: Run store tests and verify failure**

Run: `swift test --filter QuotaStoreTests`

Expected: FAIL because `QuotaStore` is not defined.

- [ ] **Step 3: Implement store and service**

`Sources/CodexQuotaBar/QuotaStore.swift`:

```swift
import Foundation

final class QuotaStore {
    private(set) var snapshot: QuotaSnapshot?
    private(set) var latestError: String?

    func applySuccess(_ snapshot: QuotaSnapshot) {
        self.snapshot = snapshot
        latestError = nil
    }

    func applyFailure(_ message: String) {
        latestError = message
    }
}
```

`Sources/CodexQuotaBar/RateLimitService.swift`:

```swift
import Foundation

protocol RateLimitClient {
    func readRateLimits(completion: @escaping (Result<Any, Error>) -> Void)
}

final class RateLimitService {
    private let client: RateLimitClient

    init(client: RateLimitClient) {
        self.client = client
    }

    func refresh(completion: @escaping (Result<QuotaSnapshot, Error>) -> Void) {
        client.readRateLimits { result in
            switch result {
            case .success(let value):
                do {
                    let snapshot = try RateLimitParser(now: Date()).parseResult(value)
                    completion(.success(snapshot))
                } catch {
                    completion(.failure(error))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}
```

- [ ] **Step 4: Run store tests**

Run: `swift test --filter QuotaStoreTests`

Expected: PASS.

## Task 5: Codex App-Server JSON-RPC Client

**Files:**
- Create: `Sources/CodexQuotaBar/CodexAppServerClient.swift`

- [ ] **Step 1: Implement app-server client**

```swift
import Foundation

enum CodexAppServerError: Error, LocalizedError {
    case launchFailed
    case stdinUnavailable
    case stdoutUnavailable
    case invalidResponse
    case rpcError(String)

    var errorDescription: String? {
        switch self {
        case .launchFailed:
            return "无法启动 Codex app-server。"
        case .stdinUnavailable:
            return "Codex app-server stdin 不可用。"
        case .stdoutUnavailable:
            return "Codex app-server stdout 不可用。"
        case .invalidResponse:
            return "Codex app-server 返回了无法解析的响应。"
        case .rpcError(let message):
            return message
        }
    }
}

final class CodexAppServerClient: RateLimitClient {
    private let executableURL = URL(fileURLWithPath: "/Applications/Codex.app/Contents/Resources/codex")
    private let queue = DispatchQueue(label: "local.codex.quota.appserver")
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var nextID = 1
    private var pending: [Int: (Result<Any, Error>) -> Void] = [:]
    private var buffer = Data()

    func readRateLimits(completion: @escaping (Result<Any, Error>) -> Void) {
        send(method: "account/rateLimits/read", params: [:], completion: completion)
    }

    func shutdown() {
        queue.async {
            self.output?.readabilityHandler = nil
            if let process = self.process, process.isRunning {
                process.terminate()
            }
            self.process = nil
            self.input = nil
            self.output = nil
            self.pending.removeAll()
        }
    }

    private func send(method: String, params: [String: Any], completion: @escaping (Result<Any, Error>) -> Void) {
        queue.async {
            do {
                try self.ensureRunning()
                let id = self.nextID
                self.nextID += 1
                self.pending[id] = completion
                let request: [String: Any] = [
                    "jsonrpc": "2.0",
                    "id": id,
                    "method": method,
                    "params": params
                ]
                let data = try JSONSerialization.data(withJSONObject: request)
                guard let newline = "\n".data(using: .utf8) else { throw CodexAppServerError.invalidResponse }
                guard let input = self.input else { throw CodexAppServerError.stdinUnavailable }
                input.write(data)
                input.write(newline)
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }

    private func ensureRunning() throws {
        if let process, process.isRunning {
            return
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["app-server", "--listen", "stdio://"]

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            throw CodexAppServerError.launchFailed
        }

        self.process = process
        self.input = stdinPipe.fileHandleForWriting
        self.output = stdoutPipe.fileHandleForReading
        self.output?.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.queue.async {
                self?.consume(data)
            }
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newlineRange = buffer.firstRange(of: Data([0x0A])) {
            let line = buffer.subdata(in: buffer.startIndex..<newlineRange.lowerBound)
            buffer.removeSubrange(buffer.startIndex...newlineRange.lowerBound)
            handleLine(line)
        }
    }

    private func handleLine(_ line: Data) {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let id = object["id"] as? Int,
              let completion = pending.removeValue(forKey: id)
        else {
            return
        }

        if let error = object["error"] as? [String: Any] {
            let message = (error["message"] as? String) ?? "Codex JSON-RPC error."
            DispatchQueue.main.async {
                completion(.failure(CodexAppServerError.rpcError(message)))
            }
            return
        }

        guard let result = object["result"] else {
            DispatchQueue.main.async {
                completion(.failure(CodexAppServerError.invalidResponse))
            }
            return
        }

        DispatchQueue.main.async {
            completion(.success(result))
        }
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`

Expected: build still fails until `AppDelegate` exists, but client file compiles without syntax errors once the app target is otherwise complete.

## Task 6: AppKit Menu and Touch Bar UI

**Files:**
- Create: `Sources/CodexQuotaBar/QuotaTouchBarView.swift`
- Create: `Sources/CodexQuotaBar/QuotaMenuController.swift`
- Create: `Sources/CodexQuotaBar/AppDelegate.swift`

- [ ] **Step 1: Implement Touch Bar quota view**

```swift
import AppKit

final class QuotaTouchBarView: NSView {
    private let stack = NSStackView()
    private var snapshot: QuotaSnapshot?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        build()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        build()
    }

    func update(snapshot: QuotaSnapshot?) {
        self.snapshot = snapshot
        render()
    }

    private func build() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.14, alpha: 1).cgColor
        layer?.cornerRadius = 8

        stack.orientation = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
            widthAnchor.constraint(equalToConstant: 540),
            heightAnchor.constraint(equalToConstant: 62)
        ])

        render()
    }

    private func render() {
        stack.arrangedSubviews.forEach { view in
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        guard let snapshot else {
            let label = NSTextField(labelWithString: "Codex 额度不可用")
            label.textColor = .secondaryLabelColor
            label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
            stack.addArrangedSubview(label)
            return
        }

        stack.addArrangedSubview(row(snapshot.fiveHour))
        stack.addArrangedSubview(row(snapshot.weekly))
    }

    private func row(_ quota: QuotaWindow) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10

        let title = NSTextField(labelWithString: quota.label)
        title.textColor = .white
        title.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        title.widthAnchor.constraint(equalToConstant: 54).isActive = true

        let segments = segmentedBar(quota)
        let detail = NSTextField(labelWithString: "\(quota.remainingPercent)% · \(quota.resetLabel)")
        detail.textColor = NSColor(calibratedWhite: 0.82, alpha: 1)
        detail.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        detail.alignment = .right
        detail.widthAnchor.constraint(equalToConstant: 96).isActive = true

        row.addArrangedSubview(title)
        row.addArrangedSubview(segments)
        row.addArrangedSubview(detail)
        return row
    }

    private func segmentedBar(_ quota: QuotaWindow) -> NSView {
        let bar = NSStackView()
        bar.orientation = .horizontal
        bar.spacing = 3
        bar.distribution = .fillEqually
        bar.heightAnchor.constraint(equalToConstant: 16).isActive = true
        let filled = quota.filledSegments(total: 10)
        for index in 0..<10 {
            let segment = NSView()
            segment.wantsLayer = true
            segment.layer?.cornerRadius = 3
            segment.layer?.backgroundColor = index < filled
                ? quota.colorState.color.cgColor
                : NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.32, alpha: 1).cgColor
            bar.addArrangedSubview(segment)
        }
        return bar
    }
}
```

- [ ] **Step 2: Implement menu controller**

```swift
import AppKit

final class QuotaMenuController {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onRefresh: (() -> Void)?
    var onQuit: (() -> Void)?

    private let menu = NSMenu()
    private let fiveItem = NSMenuItem(title: "5小时: --", action: nil, keyEquivalent: "")
    private let weeklyItem = NSMenuItem(title: "周限额: --", action: nil, keyEquivalent: "")
    private let updatedItem = NSMenuItem(title: "尚未更新", action: nil, keyEquivalent: "")
    private let errorItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    init() {
        statusItem.button?.title = "Codex --"
        statusItem.menu = menu
        menu.addItem(fiveItem)
        menu.addItem(weeklyItem)
        menu.addItem(updatedItem)
        menu.addItem(errorItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "立即刷新", action: #selector(refresh), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))
        for item in menu.items {
            item.target = self
        }
        errorItem.isHidden = true
    }

    func update(snapshot: QuotaSnapshot?, error: String?) {
        if let snapshot {
            statusItem.button?.title = snapshot.menuTitle
            fiveItem.title = "5小时: 剩余 \(snapshot.fiveHour.remainingPercent)% · \(snapshot.fiveHour.resetLabel) 重置"
            weeklyItem.title = "周限额: 剩余 \(snapshot.weekly.remainingPercent)% · \(snapshot.weekly.resetLabel) 重置"
            updatedItem.title = "上次更新: \(format(snapshot.updatedAt))"
        } else {
            statusItem.button?.title = "Codex --"
            fiveItem.title = "5小时: --"
            weeklyItem.title = "周限额: --"
            updatedItem.title = "尚未更新"
        }

        if let error, !error.isEmpty {
            errorItem.title = "更新失败: \(error)"
            errorItem.isHidden = false
        } else {
            errorItem.isHidden = true
        }
    }

    @objc private func refresh() {
        onRefresh?()
    }

    @objc private func quit() {
        onQuit?()
    }

    private func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}
```

- [ ] **Step 3: Implement AppDelegate**

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate {
    private let client = CodexAppServerClient()
    private lazy var service = RateLimitService(client: client)
    private let store = QuotaStore()
    private let menuController = QuotaMenuController()
    private let touchBarView = QuotaTouchBarView()
    private var timer: Timer?
    private var isRefreshing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuController.onRefresh = { [weak self] in self?.refresh() }
        menuController.onQuit = { [weak self] in self?.quit() }
        menuController.update(snapshot: nil, error: nil)
        NSApp.touchBar = makeTouchBar()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        client.shutdown()
    }

    func makeTouchBar() -> NSTouchBar {
        let touchBar = NSTouchBar()
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [.quotaView]
        return touchBar
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard identifier == .quotaView else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = touchBarView
        return item
    }

    private func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        service.refresh { [weak self] result in
            guard let self else { return }
            self.isRefreshing = false
            switch result {
            case .success(let snapshot):
                self.store.applySuccess(snapshot)
            case .failure(let error):
                self.store.applyFailure(error.localizedDescription)
            }
            self.menuController.update(snapshot: self.store.snapshot, error: self.store.latestError)
            self.touchBarView.update(snapshot: self.store.snapshot)
        }
    }

    private func quit() {
        NSApp.terminate(nil)
    }
}

extension NSTouchBarItem.Identifier {
    static let quotaView = NSTouchBarItem.Identifier("local.codex.touchbar.quota.view")
}
```

- [ ] **Step 4: Build**

Run: `swift build`

Expected: PASS.

## Task 7: Package and Manual Verification

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Create README**

```markdown
# Codex Touch Bar Quota

Small macOS menu bar and Touch Bar app for local Codex quota status.

## Build

```sh
Scripts/build-app.sh
```

The script creates:

```text
Codex Quota Bar.app
```

## Run

Open the app bundle or run:

```sh
open "Codex Quota Bar.app"
```

The app starts `/Applications/Codex.app/Contents/Resources/codex app-server --listen stdio://` and calls `account/rateLimits/read`.

## Behavior

- Refreshes on launch and every 60 seconds.
- Menu has a manual refresh action.
- Old quota data stays visible until a complete new response is parsed.
- Failed refreshes preserve the previous data and show an error in the menu.
- The UI displays remaining percent.
- Bar color uses used percent: green below 50, yellow from 50 through 80, red above 80.
```

- [ ] **Step 2: Run full tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 3: Build app bundle**

Run: `Scripts/build-app.sh`

Expected: command prints `Built /Users/mac/dev/codex-touchbar-quota/Codex Quota Bar.app`.

- [ ] **Step 4: Launch app for manual verification**

Run: `open "Codex Quota Bar.app"`

Expected:
- A menu bar item appears.
- Menu opens and shows quota rows or a clear unavailable/error state.
- `立即刷新` triggers a refresh without clearing existing data.
- `退出` quits the app.

## Self-Review

- Spec coverage: project location, JSON-RPC app-server, 5-hour and weekly rows, remaining percentage calculation, used-percentage colors, 60-second refresh, manual refresh, failure preservation, menu bar UI, Touch Bar UI, and packaging are covered.
- Placeholder scan: no unfinished marker phrases are present.
- Type consistency: `QuotaWindow`, `QuotaSnapshot`, `QuotaStore`, `RateLimitParser`, `RateLimitService`, `CodexAppServerClient`, `QuotaMenuController`, `QuotaTouchBarView`, and `AppDelegate` names are used consistently.
