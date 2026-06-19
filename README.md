# Codex Touch Bar Quota

English | [中文](#中文)

Codex Touch Bar Quota is a small macOS Swift/AppKit menu bar and Touch Bar utility for monitoring local Codex account rate limits. It talks to the local Codex app-server, reads `account/rateLimits/read`, and displays the 5-hour and weekly quota as compact segmented battery bars.

## Features

- Native macOS menu bar app built with Swift/AppKit.
- Touch Bar display with two compact quota rows:
  - 5-hour quota
  - weekly quota
- Shows remaining percentage and reset time.
- Calculates remaining quota as `100 - usedPercent`.
- Colors bars by used percentage:
  - green: below 50%
  - yellow: 50% through 80%
  - red: above 80%
- Refreshes on launch and every 60 seconds.
- Includes a manual refresh action in the menu bar menu.
- Keeps the previous successful values visible until a complete new response is parsed.
- Preserves old data and shows an error when refresh fails.

## Requirements

- macOS with Touch Bar support.
- Swift toolchain / Command Line Tools.
- A local Codex executable that supports app-server.

The app tries these Codex executable paths in order:

```text
/Applications/Codex.app/Contents/Resources/codex
/usr/local/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/bin/codex
/usr/local/bin/codex
/opt/homebrew/bin/codex
```

It starts:

```sh
codex app-server --listen stdio://
```

Then it initializes the app-server connection and calls:

```text
account/rateLimits/read
```

## Build

```sh
Scripts/build-app.sh
```

The script creates:

```text
Codex Quota Bar.app
```

The build script uses `swift build --disable-sandbox` and stores the Clang module cache under `.build/clang-cache` so it works in restricted local environments.

## Run

```sh
open "Codex Quota Bar.app"
```

The app is a menu bar utility, so it does not open a normal app window. Use the menu bar item to:

- show the Touch Bar content
- refresh immediately
- quit the app

## Touch Bar Notes

macOS only shows Touch Bar content from the current foreground app. This app uses a small hidden host panel so it can become the active responder and present its Touch Bar item.

If the Touch Bar changes after switching to another app, click the menu bar item and choose:

```text
显示 Touch Bar
```

## Debugging Layout

The Touch Bar layout constants are in:

```text
Sources/CodexQuotaBar/QuotaTouchBarView.swift
```

Key values:

```swift
enum QuotaTouchBarLayout {
    static let width: CGFloat = 520
    static let height: CGFloat = 30
    static let verticalPadding: CGFloat = 2
    static let horizontalPadding: CGFloat = 8
    static let rowSpacing: CGFloat = 2
    static let rowHeight: CGFloat = 12
    static let segmentHeight: CGFloat = 7
}
```

If the Touch Bar content appears clipped, try reducing `height`, `verticalPadding`, `rowHeight`, or `segmentHeight`, then rebuild and reopen the app.

## Testing

```sh
swift test
```

On some local Command Line Tools setups, XCTest may be unavailable and fail with:

```text
no such module 'XCTest'
```

The app build does not depend on XCTest:

```sh
swift build --disable-sandbox
```

---

## 中文

Codex Touch Bar Quota 是一个使用 Swift/AppKit 编写的 macOS 菜单栏 + Touch Bar 小工具，用于查看本机 Codex 账号额度。它调用本机 Codex app-server 的 `account/rateLimits/read`，并用紧凑的分段电量条显示 5 小时额度和周额度。

## 功能

- 原生 macOS 菜单栏应用，使用 Swift/AppKit 实现。
- Touch Bar 两行额度显示：
  - 5 小时额度
  - 周额度
- 显示剩余百分比和重置时间。
- 剩余额度按 `100 - usedPercent` 计算。
- 分段条颜色按已使用百分比显示：
  - 绿色：低于 50%
  - 黄色：50% 到 80%
  - 红色：高于 80%
- 启动时刷新，并每 60 秒自动刷新。
- 菜单栏菜单支持手动立即刷新。
- 刷新时旧数据会继续显示，直到完整的新数据解析成功后才替换。
- 刷新失败时保留旧数据，并在菜单里显示错误。

## 环境要求

- 支持 Touch Bar 的 macOS。
- Swift 工具链 / Command Line Tools。
- 本机安装了支持 app-server 的 Codex 可执行文件。

应用会按顺序尝试这些 Codex 路径：

```text
/Applications/Codex.app/Contents/Resources/codex
/usr/local/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/bin/codex
/usr/local/bin/codex
/opt/homebrew/bin/codex
```

它会启动：

```sh
codex app-server --listen stdio://
```

然后初始化 app-server 连接，并调用：

```text
account/rateLimits/read
```

## 构建

```sh
Scripts/build-app.sh
```

脚本会生成：

```text
Codex Quota Bar.app
```

构建脚本使用 `swift build --disable-sandbox`，并把 Clang module cache 放在 `.build/clang-cache`，方便在受限的本机环境里构建。

## 运行

```sh
open "Codex Quota Bar.app"
```

这是菜单栏应用，不会打开普通窗口。可以通过菜单栏入口：

- 显示 Touch Bar
- 立即刷新
- 退出应用

## Touch Bar 说明

macOS 只会显示当前前台 App 提供的 Touch Bar 内容。这个应用通过一个很小的隐藏 host panel 让自己成为当前 responder，从而显示自己的 Touch Bar item。

如果你切换到其它 App 后 Touch Bar 内容变了，可以点击菜单栏入口并选择：

```text
显示 Touch Bar
```

## 调试显示布局

Touch Bar 布局常量在：

```text
Sources/CodexQuotaBar/QuotaTouchBarView.swift
```

关键值：

```swift
enum QuotaTouchBarLayout {
    static let width: CGFloat = 520
    static let height: CGFloat = 30
    static let verticalPadding: CGFloat = 2
    static let horizontalPadding: CGFloat = 8
    static let rowSpacing: CGFloat = 2
    static let rowHeight: CGFloat = 12
    static let segmentHeight: CGFloat = 7
}
```

如果 Touch Bar 内容被裁剪，可以尝试调小 `height`、`verticalPadding`、`rowHeight` 或 `segmentHeight`，然后重新构建并打开应用。

## 测试

```sh
swift test
```

部分本机 Command Line Tools 环境可能无法导入 XCTest，并报错：

```text
no such module 'XCTest'
```

应用构建不依赖 XCTest：

```sh
swift build --disable-sandbox
```
