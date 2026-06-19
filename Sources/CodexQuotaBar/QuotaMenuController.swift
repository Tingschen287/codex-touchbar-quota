import AppKit

final class QuotaMenuController {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onRefresh: (() -> Void)?
    var onShowTouchBar: (() -> Void)?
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
        menu.addItem(NSMenuItem(title: "显示 Touch Bar", action: #selector(showTouchBar), keyEquivalent: "t"))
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

    @objc private func showTouchBar() {
        onShowTouchBar?()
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
