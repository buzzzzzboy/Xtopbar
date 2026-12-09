import AppKit

/// 捏合打開什麼（設定可選，張開手指收起同一個）。rawValue 存進偏好，改名要寫搬遷
enum PinchAction: String, CaseIterable, Identifiable {
    case startMenu
    case startSearch
    case allApps
    case emoji
    case webSearch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .startMenu:   return "開始選單"
        case .startSearch: return "開始選單搜尋頁"
        case .allApps:     return "開始選單所有應用"
        case .emoji:       return "表情符號選擇器"
        case .webSearch:   return "Google 搜尋"
        }
    }
}

/// 觸控板四／五指捏合手勢（移植自 Lunchnpai）：捏合打開設定的面板，張開手指收起。
///
/// - 觸點來自私有的 MultitouchSupport（`MultitouchBridge`），辨識在 `PinchRecognizer`
///   （四指滑動切桌面 / 指揮中心不會被當成捏合）。只在捏到門檻或快速一撥時觸發，
///   不做「跟著手指淡入」，面板播自己原本的開場動畫
/// - 開關關掉時 `stop()` 裝置，完全不收幀；框架載不到時整個功能靜默停用
/// - 系統自己的「顯示應用程式」捏合手勢還開著時，捏合讓位不動作，免得兩個一起跳出來
@MainActor
final class PinchGesture {
    static let shared = PinchGesture()

    /// 框架或符號載不到（私有 API 被改掉）就是 nil
    private let bridge: MultitouchBridge? = MultitouchBridge()
    private var recognizer = PinchRecognizer()
    private weak var fleet: TabBarFleet?

    /// 有些觸控板抬手時不送最後的空白幀，辨識器「一次手勢只觸發一次」的鎖就解不開。
    /// 有手指的幀之後這麼久沒新幀，就補一個空白幀
    private static let watchdogDelay: TimeInterval = 0.15
    private var watchdog: DispatchWorkItem?
    private var lastFrameTime: TimeInterval = 0

    /// 捏合剛打開的面板與時間：打開後 1 秒內切了桌面，代表其實是四指滑動，收回去
    private var openedAction: PinchAction?
    private var openedAt: Date?
    private var observers: [NSObjectProtocol] = []

    var isAvailable: Bool { bridge != nil }

    private init() {}

    func setUp(fleet: TabBarFleet) {
        self.fleet = fleet
        guard let bridge, observers.isEmpty else { return }
        bridge.onFrame = { [weak self] points, time in self?.handle(points, at: time) }
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.spaceDidChange() }
        })
        // 睡眠喚醒後裝置要重新列舉，不然收不到幀
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let bridge = self.bridge, bridge.isRunning else { return }
                bridge.restart()
            }
        })
    }

    /// 偏好變動時即時套用（不需要重啟）
    func apply(enabled: Bool, minFingers: Int) {
        let fingers = minFingers == 5 ? 5 : 4
        recognizer = PinchRecognizer(minFingers: fingers)
        MultitouchBridge.deliveryThreshold = Int32(fingers)
        watchdog?.cancel()
        guard let bridge else { return }
        if enabled { bridge.start() } else { bridge.stop() }
    }

    // MARK: - 幀處理

    private func handle(_ points: [TouchPoint], at time: TimeInterval) {
        watchdog?.cancel()
        watchdog = nil
        lastFrameTime = time
        route(recognizer.track(points, at: time))
        guard !points.isEmpty else { return }
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.watchdog = nil
                self.route(self.recognizer.track([], at: self.lastFrameTime + Self.watchdogDelay))
            }
        }
        watchdog = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.watchdogDelay, execute: item)
    }

    private func route(_ phase: PinchPhase) {
        guard case .ended(let direction, let committed) = phase else { return }
        TTLog("pinch ended \(direction) committed=\(committed) \(recognizer.diagnostics)")
        guard committed else { return }
        perform(direction)
    }

    private func perform(_ direction: PinchDirection) {
        guard let fleet else { return }
        if fleet.isMissionControlActive {
            TTLog("pinch 指揮中心開著，不動作")
            return
        }
        let action = Preferences.shared.pinchAction
        switch direction {
        case .pinchIn:
            if Self.systemPinchGestureEnabled {
                TTLog("pinch 系統的捏合手勢還開著，讓位")
                return
            }
            // 已經開著就不動：捏合只負責打開，不是 toggle
            guard !isOpen(action) else { return }
            open(action)
            openedAction = action
            openedAt = Date()
            TTLog("pinch open \(action.rawValue)")
        case .pinchOut:
            guard isOpen(action) else { return }
            close(action)
            openedAction = nil
            openedAt = nil
            TTLog("pinch close \(action.rawValue)")
        }
    }

    /// 四指滑動切桌面的保險：捏合剛打開面板就切了桌面，那其實是滑動
    private func spaceDidChange() {
        defer { openedAction = nil; openedAt = nil }
        guard let action = openedAction, let at = openedAt, Date().timeIntervalSince(at) < 1.0 else { return }
        TTLog("pinch 打開後馬上切了桌面，當成滑動收回 \(action.rawValue)")
        if isOpen(action) { close(action) }
    }

    // MARK: - 動作（重用既有入口）

    private func isOpen(_ action: PinchAction) -> Bool {
        switch action {
        case .startMenu, .startSearch, .allApps: return fleet?.isStartMenuOpen ?? false
        case .emoji:                   return EmojiPickerController.shared.isVisible
        case .webSearch:               return WebSearchController.shared.isVisible
        }
    }

    private func open(_ action: PinchAction) {
        switch action {
        case .startMenu:   fleet?.toggleStartMenu()
        case .startSearch: fleet?.toggleStartMenu(search: true)
        case .allApps:     fleet?.openStartMenuAllApps()
        case .emoji:       EmojiPickerController.shared.show()
        case .webSearch:   fleet?.toggleWebSearch()
        }
    }

    private func close(_ action: PinchAction) {
        switch action {
        case .startMenu, .startSearch, .allApps: fleet?.closeStartMenus()
        case .emoji:                   EmojiPickerController.shared.close()
        case .webSearch:               WebSearchController.shared.close()
        }
    }

    // MARK: - 系統設定

    /// macOS 自己的捏合手勢（打開系統「應用程式」視窗）還開著。
    /// 內建與藍牙觸控板各存一份，任一份開著就算
    static var systemPinchGestureEnabled: Bool {
        ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"].contains { domain in
            (UserDefaults(suiteName: domain)?.object(forKey: "TrackpadFiveFingerPinchGesture") as? Int ?? 0) != 0
        }
    }

    static func openTrackpadSettings() {
        for url in ["x-apple.systempreferences:com.apple.Trackpad-Settings.extension",
                    "x-apple.systempreferences:com.apple.preference.trackpad"] {
            if let u = URL(string: url), NSWorkspace.shared.open(u) { return }
        }
    }

    // MARK: - 除錯

    /// `--test-pinch`：框架、裝置、系統手勢與偏好的狀態寫進日誌
    func diagnose() {
        let p = Preferences.shared
        TTLog("pinch diagnose available=\(isAvailable) running=\(bridge?.isRunning ?? false) "
            + "devices=\(bridge?.deviceCount ?? 0) systemPinch=\(Self.systemPinchGestureEnabled) "
            + "enabled=\(p.pinchEnabled) minFingers=\(p.pinchMinFingers) action=\(p.pinchAction.rawValue)")
    }
}
