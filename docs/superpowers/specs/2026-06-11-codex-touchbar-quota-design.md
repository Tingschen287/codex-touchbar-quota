# Codex Touch Bar Quota Design

## Goal

Build a small macOS menu bar and Touch Bar app in Swift/AppKit that shows local Codex quota status without scraping web pages. The app reads quota data from the local Codex app-server process:

```sh
/Applications/Codex.app/Contents/Resources/codex app-server --listen stdio://
```

It calls JSON-RPC method `account/rateLimits/read`, then displays the 5-hour quota and weekly quota as compact two-row segmented battery bars.

## Project Location

The app will be an independent project at:

```text
/Users/mac/dev/codex-touchbar-quota
```

It will not be merged into the existing Codex Launcher app because this app has a separate lifecycle and responsibility: it is a resident quota monitor with Touch Bar UI and app-server communication.

## Product Behavior

On launch, the app starts or connects to a managed Codex app-server child process using stdio. It immediately requests quota data, then refreshes automatically every 60 seconds.

The app also exposes a manual refresh action from the menu bar menu.

During refresh, the UI keeps showing the previous successful values. The UI is replaced only after a complete new response is received and parsed successfully.

If refresh fails, the app keeps the last successful quota data visible. The menu shows an update failure status and the last successful update time.

## Data Model

The app normalizes the JSON-RPC response into two quota rows:

- `5小时`
- `周限额`

Each row contains:

- `usedPercent`: the raw used percentage from Codex.
- `remainingPercent`: calculated as `100 - usedPercent`, clamped to `0...100`.
- `resetTime`: a formatted reset label suitable for compact display.

The UI displays `remainingPercent`, not `usedPercent`.

The color state is based on `usedPercent`:

- `< 50`: green
- `50...80`: yellow
- `> 80`: red

This means red represents high usage and low remaining quota, even though the visible number is the remaining percentage.

## UI Design

The Touch Bar uses the selected two-row compact layout:

```text
5小时   [segmented battery bar]   62% · 14:20
周限额  [segmented battery bar]   73% · 周一
```

Each quota row has:

- Left label with fixed width.
- Middle 10-segment battery bar.
- Right compact status text with remaining percentage and reset time.

Filled segment count is based on `remainingPercent`, rounded to the nearest visible segment while preserving empty and full states.

The menu bar title uses a short summary so it does not become too wide, for example:

```text
5h 62% / W 73%
```

The menu contains:

- Expanded 5-hour quota text.
- Expanded weekly quota text.
- Last successful update time.
- Failure status when the latest refresh failed.
- Refresh Now.
- Quit.

## Architecture

The implementation will use a small AppKit structure:

- `AppDelegate`: owns app lifecycle, status item, Touch Bar registration, timers, and shutdown.
- `CodexAppServerClient`: launches `/Applications/Codex.app/Contents/Resources/codex app-server --listen stdio://`, manages stdin/stdout, JSON-RPC request IDs, and response dispatch.
- `RateLimitService`: calls `account/rateLimits/read` and maps the response into normalized quota rows.
- `QuotaStore`: holds the last successful snapshot and latest refresh error.
- `QuotaTouchBarView`: renders the two-row segmented battery UI.
- `QuotaMenuController`: renders and updates the menu bar title and dropdown menu.

The app-server process is long-lived while the app runs. If it exits unexpectedly, the next refresh may restart it.

## JSON-RPC Behavior

Requests are sent over stdio as JSON-RPC 2.0 objects with an incrementing numeric ID.

The client treats a request as successful only when:

- A response with the matching ID is received.
- The response has no JSON-RPC error.
- Both expected quota windows can be parsed.

Only successful parsed snapshots replace UI state.

## Error Handling

Failure cases include:

- Codex binary is missing.
- app-server fails to launch.
- JSON-RPC returns an error.
- Response shape is unexpected.
- Request times out.

For all refresh failures, the app keeps the last successful UI state. The menu reports the latest failure and keeps the last successful update timestamp visible.

If there has never been a successful refresh, the Touch Bar and menu show a compact unavailable state until data is available.

## Testing

Testing focuses on behavior with low UI risk and higher parsing/lifecycle risk:

- Unit-test percentage conversion and color threshold logic.
- Unit-test response parsing with representative JSON-RPC response fixtures.
- Unit-test failed refresh behavior: old snapshot is preserved.
- Manually verify the app can launch, show a menu bar item, render Touch Bar content, refresh, and quit cleanly.

Because Touch Bar availability varies by Mac model and macOS settings, the visual verification includes checking the menu UI even when the Touch Bar cannot be physically rendered.
