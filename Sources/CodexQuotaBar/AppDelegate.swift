import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate {
    private let client = CodexAppServerClient()
    private lazy var service = RateLimitService(client: client)
    private let store = QuotaStore()
    private let menuController = QuotaMenuController()
    private let touchBarView = QuotaTouchBarView()
    private var touchBarHostWindow: TouchBarHostWindow?
    private var timer: Timer?
    private var refreshTimeoutWorkItem: DispatchWorkItem?
    private var activeRefreshID: UUID?
    private var isRefreshing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuController.onRefresh = { [weak self] in self?.refresh() }
        menuController.onShowTouchBar = { [weak self] in self?.showTouchBar() }
        menuController.onQuit = { [weak self] in self?.quit() }
        menuController.update(snapshot: nil, error: nil)
        setupTouchBarHost()
        showTouchBar()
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

    private func setupTouchBarHost() {
        let window = TouchBarHostWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.alphaValue = 0.02
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.touchBar = makeTouchBar()
        touchBarHostWindow = window
    }

    private func showTouchBar() {
        guard let touchBarHostWindow else { return }
        NSApp.activate(ignoringOtherApps: true)
        touchBarHostWindow.makeKeyAndOrderFront(nil)
    }

    private func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        let refreshID = UUID()
        activeRefreshID = refreshID
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.activeRefreshID == refreshID else { return }
            self.isRefreshing = false
            self.activeRefreshID = nil
            self.refreshTimeoutWorkItem = nil
            self.store.applyFailure("请求超时")
            self.menuController.update(snapshot: self.store.snapshot, error: self.store.latestError)
            self.touchBarView.update(snapshot: self.store.snapshot)
        }
        refreshTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)

        service.refresh { [weak self] result in
            guard let self else { return }
            guard self.activeRefreshID == refreshID else { return }
            self.refreshTimeoutWorkItem?.cancel()
            self.refreshTimeoutWorkItem = nil
            self.isRefreshing = false
            self.activeRefreshID = nil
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

final class TouchBarHostWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
