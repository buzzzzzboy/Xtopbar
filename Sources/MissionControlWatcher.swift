import AppKit
import ApplicationServices

/// 调度中心（Mission Control）开没开。系统没有公开的 API，两路一起看：
///
/// 1. 轮询：Dock 有一张 layer 20、盖满整块屏幕的窗口在屏上，**而且** Dock 的无障碍树最上层
///    多出 `mc` / `appexpose` 那一组，才算开着（判断在 `MissionControlDetection`）。只看窗口会误判：
///    自动隐藏的 Dock 露出来（App 要求注意在弹跳）也是同一张窗口。
///    macOS 27 起下面的无障碍通知挂得上却不再发，只能靠这一路；约 7Hz 轮询，
///    一次 `CGWindowListCopyWindowInfo` 不到 1ms，也不需要屏幕录制权限（不读窗口标题），
///    Dock 藏着的时候到这里就停，不会去问无障碍树。
/// 2. 无障碍通知：Dock 进程的私有通知 `AXExposeShowAllWindows`（调度中心）、
///    `AXExposeShowFrontWindows`（App Exposé）、`AXExposeShowDesktop`（显示桌面）、
///    `AXExposeExit`（退出），yabai 等窗口管理器都靠它。旧系统上比轮询快一点。
///    需要辅助功能权限；没权限时收不到。
///
/// Dock 会重启（「隐藏系统 Dock」开关就会重启它一次），重启后 pid 变了，
/// 旧的观察者全部作废 —— 所以盯着 Dock 的启动通知重新挂，再用低频轮询兜底。
@MainActor
final class MissionControlWatcher {

    /// 进入 / 退出调度中心（含 App Exposé）
    var onChange: ((Bool) -> Void)?
    private(set) var isActive = false

    private static let dockBundleID = "com.apple.dock"
    /// 这几条算「进入」；显示桌面不算 —— 那时窗口被推开了，条正好用得上
    private static let showNotifications = ["AXExposeShowAllWindows", "AXExposeShowFrontWindows"]
    private static let otherNotifications = ["AXExposeShowDesktop", "AXExposeExit"]

    /// 轮询在主线程上问 Dock，Dock 卡住时别跟着等（系统默认要等 6 秒）
    private static let dockTimeout: Float = 0.1

    private var observer: AXObserver?
    private var dockElement: AXUIElement?
    private var dockPID: pid_t = 0
    private var retryTimer: Timer?
    private var pollTimer: Timer?
    /// 上一轮轮询看到的状态：只在它变化时才动，免得和无障碍通知那一路互相打架
    private var overlaySeen = false
    private var workspaceTokens: [NSObjectProtocol] = []
    /// 退出通知万一丢了，条会一直藏着：调度中心里点窗口 / 切 App 必然会退出它，
    /// 所以看到前台 App 变化后稍等一下还没收到退出，就当已经退出
    private var staleCheck: DispatchWorkItem?

    func start() {
        attach()
        let nc = NSWorkspace.shared.notificationCenter
        workspaceTokens.append(nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            MainActor.assumeIsolated {
                guard bundleID == MissionControlWatcher.dockBundleID else { return }
                // Dock 刚起来时无障碍树还没建好，晚一点再挂
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self?.attach() }
            }
        })
        workspaceTokens.append(nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleStaleCheck() }
        })

        // 兜底：权限是后来才给的、Dock 换了 pid 没收到启动通知……5 秒看一眼
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.attach() }
        }
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer

        // 调度中心的进场动画约 0.3s，0.15s 一轮足够让条和它一起淡出
        let poll = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollOverlay() }
        }
        RunLoop.main.add(poll, forMode: .common)
        pollTimer = poll
    }

    private func pollOverlay() {
        let seen = missionControlOnScreen()
        guard seen != overlaySeen else { return }
        overlaySeen = seen
        TTLog("MissionControl: 輪詢看到\(seen ? "開啟" : "關閉")")
        setActive(seen)
    }

    private func missionControlOnScreen() -> Bool {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let windows = list.compactMap { w -> MissionControlDetection.Window? in
            guard let owner = w[kCGWindowOwnerName as String] as? String,
                  owner == "Dock" || owner == "WindowManager",
                  let layer = w[kCGWindowLayer as String] as? Int,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict)
            else { return nil }
            return .init(owner: owner, layer: layer, size: bounds.size)
        }
        let screens = NSScreen.screens.map { $0.frame.size }
        // Dock 藏着的时候（绝大多数时间）不用再问 Dock
        guard MissionControlDetection.dockCoversScreen(windows, screens: screens) else { return false }
        return MissionControlDetection.isActive(
            dockIdentifiers: dockIdentifiers(), windows: windows, screens: screens)
    }

    /// Dock 无障碍树最上层各元素的 AXIdentifier；问不到回 nil
    private func dockIdentifiers() -> [String]? {
        guard let element = dockElement else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let children = value as? [AXUIElement] else { return nil }
        var ids: [String] = []
        for child in children {
            AXUIElementSetMessagingTimeout(child, Self.dockTimeout)
            var id: CFTypeRef?
            // 超时 ≠ 没有 identifier（Dock 条自己那一项就没有）：当成没有的话，
            // 调度中心开着时 Dock 卡一下条就会闪回来
            if AXUIElementCopyAttributeValue(child, kAXIdentifierAttribute as CFString, &id) == .cannotComplete {
                return nil
            }
            if let id = id as? String { ids.append(id) }
        }
        return ids
    }

    /// 挂到当前的 Dock 进程上（已经挂在同一个 pid 上就什么都不做）
    private func attach() {
        guard WindowBridge.isTrusted,
              let dock = NSRunningApplication.runningApplications(
                withBundleIdentifier: Self.dockBundleID).first(where: { !$0.isTerminated })
        else { return }
        let pid = dock.processIdentifier
        guard observer == nil || pid != dockPID else { return }
        detach()

        var created: AXObserver?
        guard AXObserverCreate(pid, missionControlCallback, &created) == .success,
              let obs = created else {
            TTLog("MissionControl: AXObserverCreate 失敗 pid=\(pid)")
            return
        }
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, Self.dockTimeout)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        var added: [String] = []
        for name in Self.showNotifications + Self.otherNotifications {
            if AXObserverAddNotification(obs, element, name as CFString, refcon) == .success {
                added.append(name)
            }
        }
        guard !added.isEmpty else {
            TTLog("MissionControl: Dock 不接受通知（多半還沒起來），稍後重試")
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        observer = obs
        dockElement = element
        dockPID = pid
        TTLog("MissionControl: 已掛到 Dock pid=\(pid) 通知=\(added)")
    }

    private func detach() {
        if let obs = observer {
            if let element = dockElement {
                for name in Self.showNotifications + Self.otherNotifications {
                    AXObserverRemoveNotification(obs, element, name as CFString)
                }
            }
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        }
        observer = nil
        dockElement = nil
        dockPID = 0
    }

    fileprivate func handle(_ notification: String) {
        TTLog("MissionControl: \(notification)")
        setActive(Self.showNotifications.contains(notification))
    }

    private func scheduleStaleCheck() {
        guard isActive else { return }
        staleCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in
            // 轮询还看得到，说明确实还没退出
            guard let self, self.isActive, !self.overlaySeen else { return }
            TTLog("MissionControl: 前景已切換但沒等到退出通知，按已退出處理")
            self.setActive(false)
        }
        staleCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func setActive(_ active: Bool) {
        staleCheck?.cancel()
        guard active != isActive else { return }
        isActive = active
        onChange?(active)
    }
}

/// AXObserver 的 C 回调：不能捕获上下文，靠 refcon 找回 watcher。
/// 观察者挂在主线程 runloop 上，所以回调就在主线程。
private func missionControlCallback(_ observer: AXObserver, _ element: AXUIElement,
                                    _ notification: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let watcher = Unmanaged<MissionControlWatcher>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    MainActor.assumeIsolated { watcher.handle(name) }
}
