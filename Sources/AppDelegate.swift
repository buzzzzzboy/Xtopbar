import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let catalog = AppCatalog()
    private var fleet: TabBarFleet?
    private var statusItem: StatusItemController?
    private var windowSwitcher: WindowSwitcherController?
    private var cancellables = Set<AnyCancellable>()
    /// 用户在确认框里点了取消、把开关弹回去时置位，免得弹回本身又触发一次确认
    private var revertingDockToggle = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 不占 Dock、不进 Cmd+Tab，纯悬浮条 + 菜单栏图标
        NSApp.setActivationPolicy(.accessory)
        BackgroundCursor.enable()

        // 开始菜单的「所有应用」索引：启动就在后台扫一遍，第一次打开菜单时已经就绪
        AppLibrary.shared.refreshIfStale(maxAge: 0)

        catalog.start()
        // 一条或多条（「在所有螢幕上顯示」+ 多块屏时每块屏一条）；下面的调试入口都走主条
        let fleet = TabBarFleet(catalog: catalog)
        self.fleet = fleet
        fleet.start()
        let controller = fleet.primary

        // ⌥Tab 视窗切换器：和悬浮条互不依赖，自己装钩子
        let switcher = WindowSwitcherController()
        windowSwitcher = switcher
        switcher.start()

        // 菜单栏图标。由 Preferences.showStatusItem 控制显隐。
        statusItem = StatusItemController(prefs: .shared, fleet: fleet)

        // 「隐藏系统 Dock」开关：改动时确认 → 写 com.apple.dock → 重启 Dock。
        // 启动时不动（dropFirst）：开着的就一直开着，不用每次启动都重启 Dock。
        // 只有从早先版本升上来、Dock 还被 1000 秒延迟锁着叫不出来的，改回一次
        SystemDock.migrateLegacyDelay()
        Preferences.shared.$hideSystemDock
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] hide in
                guard let self else { return }
                if self.revertingDockToggle { self.revertingDockToggle = false; return }
                if SystemDock.confirm(hide: hide) {
                    SystemDock.apply(hide: hide)
                } else {
                    self.revertingDockToggle = true
                    Preferences.shared.hideSystemDock = !hide
                }
            }
            .store(in: &cancellables)

        // 全局快捷键（预设 ⌥Space）：直接打开开始菜单的搜索页。设置里改了就重新注册
        Preferences.shared.$startSearchHotKey
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { key in
                if let key {
                    GlobalHotKeys.shared.register(id: 1, key) { fleet.toggleStartMenu(search: true) }
                } else {
                    GlobalHotKeys.shared.unregister(id: 1)
                }
            }
            .store(in: &cancellables)

        // 表情符號選擇器的全局快捷键（预设 ⌃⌘E）
        Preferences.shared.$emojiHotKey
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { key in
                if let key {
                    GlobalHotKeys.shared.register(id: 2, key) { EmojiPickerController.shared.toggle() }
                } else {
                    GlobalHotKeys.shared.unregister(id: 2)
                }
            }
            .store(in: &cancellables)

        Preferences.shared.$webSearchHotKey
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { key in
                if let key {
                    GlobalHotKeys.shared.register(id: 3, key) { fleet.toggleWebSearch() }
                } else {
                    GlobalHotKeys.shared.unregister(id: 3)
                }
            }
            .store(in: &cancellables)

        // 连按两下 ⌥ 也打开表情符號選擇器
        DoubleTapModifier.shared.onDoubleTap = {
            MainActor.assumeIsolated { EmojiPickerController.shared.toggle() }
        }
        Preferences.shared.$emojiDoubleOption
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { on in DoubleTapModifier.shared.setEnabled(on) }
            .store(in: &cancellables)

        // 触控板四／五指捏合：打开设定的面板，张开手指收起。开关 / 手指数改了即时套用
        PinchGesture.shared.setUp(fleet: fleet)
        Preferences.shared.$pinchEnabled
            .combineLatest(Preferences.shared.$pinchMinFingers)
            .removeDuplicates { $0 == $1 }
            .receive(on: RunLoop.main)
            .sink { enabled, fingers in PinchGesture.shared.apply(enabled: enabled, minFingers: fingers) }
            .store(in: &cancellables)

        // 表情 / 符号资料和选择器界面趁空闲先备好，第一次按快捷键不用等
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            EmojiPickerController.warmUp()
        }

        // 调试用：`--emoji` 启动后直接弹表情符號選擇器
        if CommandLine.arguments.contains("--emoji") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                EmojiPickerController.shared.show()
            }
        }

        // 调试用：`--start-menu` 启动后直接弹开始菜单
        if CommandLine.arguments.contains("--start-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                fleet.toggleStartMenu()
            }
        }

        // 调试用：`--start-menu-all` 启动后直接把开始菜单开在「所有应用」页（捏合手势同一个入口）
        if CommandLine.arguments.contains("--start-menu-all") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                fleet.openStartMenuAllApps()
            }
        }

        // 调试用：`--test-pinch` 把捏合手势的框架 / 装置 / 系统手势 / 偏好状态写进日志
        if CommandLine.arguments.contains("--test-pinch") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                PinchGesture.shared.diagnose()
            }
        }

        // 调试用：`--test-pins` 打印固定 / 运行分组与两种停靠边的几何
        if CommandLine.arguments.contains("--test-pins") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                controller.diagnosePins()
            }
            // XP 分组（快速启动 / 按钮区）：等条画好、命中区域报上来再查
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [catalog] in
                catalog.diagnoseXPGrouping()
            }
            // XP 閃爍起點：借一個按鈕當「需要注意」走兩次 refresh，看起點有沒有被重設
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [catalog] in
                catalog.diagnoseXPAttention()
            }
            // XP 通知區：估寬和實際畫出來的命中區域對不對得上
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [catalog] in
                catalog.diagnoseXPTray()
            }
        }

        // 调试用：`--xp-tray-expanded` 启动后直接把通知区的 « 展开（不用滑鼠就能截展开的样子）
        if CommandLine.arguments.contains("--xp-tray-expanded") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [catalog] in
                catalog.trayExpanded = true
                catalog.invalidateLayout()
            }
        }

        // 调试用：`--xp-context-menu button|quick|bar|start` 启动后直接开一个 XP 右键菜单（不用滑鼠就能截图）
        if let i = CommandLine.arguments.firstIndex(of: "--xp-context-menu") {
            let kind = CommandLine.arguments.indices.contains(i + 1) ? CommandLine.arguments[i + 1] : "button"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                controller.debugOpenContextMenu(kind)
            }
        }

        // 调试用：`--xp-preview [bundleID]` 启动后直接弹一个多窗口 App 的 XP 预览并固定住，
        // 轮流套上 hover / 按下 / 关闭钮各状态（不用滑鼠就能截图；日志有「xp preview debug state=」）
        if let i = CommandLine.arguments.firstIndex(of: "--xp-preview") {
            let next = CommandLine.arguments.indices.contains(i + 1) ? CommandLine.arguments[i + 1] : nil
            let bundleID = next.flatMap { $0.hasPrefix("-") ? nil : $0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                controller.debugShowPreview(bundleID: bundleID)
            }
        }

        // 调试用：`--xp-live-prefs` 启动后轮流改「介面縮放」「工作列按鈕」再改回来（日志「livePrefs」），验证设置即时生效
        if CommandLine.arguments.contains("--xp-live-prefs") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                controller.debugLivePrefs()
            }
        }

        // 调试用：`--xp-folder-popup` 启动后直接打开 XP 资料夹弹窗（不用滑鼠就能截图）
        if CommandLine.arguments.contains("--xp-folder-popup") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                controller.debugOpenFolderWidget()
            }
        }

        // 调试用：`--xp-web-search [google|ai] [查询字]` 启动后直接打开 XP 搜索浮窗、选好页签
        if let i = CommandLine.arguments.firstIndex(of: "--xp-web-search") {
            let args = CommandLine.arguments.dropFirst(i + 1).prefix { !$0.hasPrefix("-") }
            let mode: WebSearchMode = args.first == "ai" ? .googleAI : .google
            let query = args.dropFirst().joined(separator: " ")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                WebSearchController.shared.debugShow(mode: mode, query: query)
            }
        }

        // 调试用：`--xp-gallery` 开一个窗口把 XP 共用元件的每个状态并排画出来，截图对照设计附录
        if CommandLine.arguments.contains("--xp-gallery") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                XPGallery.show()
            }
        }

        // 调试用：`open Xtopbar.app --args --settings` 直接拉起设置窗口
        //（`--settings appearance` 等：直接开到那一页，page 名同 SettingsPage 的 rawValue）
        if let i = CommandLine.arguments.firstIndex(of: "--settings") {
            let page = CommandLine.arguments.dropFirst(i + 1).first.flatMap(SettingsPage.init(rawValue:))
            // 延后一拍：applicationDidFinishLaunching 期间窗口还没法正确上屏
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if let page { SettingsWindowController.shared.show(page: page) } else { SettingsWindowController.shared.show() }
            }
        }

        // 调试用：验证 SMAppService 注册是否被系统接受（自签名 App 可能被拒）
        if CommandLine.arguments.contains("--test-login") {
            TTLog("LaunchAtLogin 測試前：\(LaunchAtLogin.statusDescription)")
            let on = LaunchAtLogin.set(true)
            TTLog("register → \(on ?? "ok")，status=\(LaunchAtLogin.statusDescription)")
            let off = LaunchAtLogin.set(false)
            TTLog("unregister → \(off ?? "ok")，status=\(LaunchAtLogin.statusDescription)")
        }

        // 调试用：`--test-switcher` 把 ⌥Tab 切换器的格子排版 / 键盘移动样例和当前窗口写进日志
        if CommandLine.arguments.contains("--test-switcher") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                switcher.diagnose()
            }
        }

        // 调试用：`--xp-switcher` 不按 ⌥Tab 直接把 XP ⌥Tab 面板叫出來（選第 2 張 → 3 秒後選最後一張 → 再 3 秒收起，
        // 不切換視窗），給被動截圖用；日誌有「switcher select … via debug」「switcher frames」
        if CommandLine.arguments.contains("--xp-switcher") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                switcher.debugShow()
            }
        }

        // 调试用：`--test-player-control` 走开始菜单 / 小工具同一条路按 Spotify 的播放，1.5 秒后再按一次
        //（放一下又停回来），结果看日志的 playerControl 行 + Spotify 的状态通知
        if CommandLine.arguments.contains("--test-player-control") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                PlayerControl.send(.playPause, toBundleID: MediaPlayer.spotify.bundleID)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    PlayerControl.send(.playPause, toBundleID: MediaPlayer.spotify.bundleID)
                }
            }
        }

        // 在线更新：启动 3 秒后静默看一眼 GitHub Releases（不需要任何自建服务器），
        // 之后常驻期间每小时、睡眠唤醒后各再看一次。没有新版本就什么都不做，有新版本才弹窗。
        if CommandLine.arguments.contains("--update-install") {
            // 调试用：跳过弹窗，直接把新版本装上，验证整条更新链路
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                Updater.shared.checkAndInstallAutomatically()
            }
        } else if CommandLine.arguments.contains("--check-update") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                Updater.shared.check(silent: false)
            }
        } else {
            Updater.shared.startAutomaticChecks()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        catalog.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// 让 Xtopbar 在后台也能换光标（悬停分隔线时显示上下箭头）。
/// Xtopbar 是不抢焦点的 accessory App，几乎永远不在前台；系统默认只理会前台 App 的
/// NSCursor.set()。打开 WindowServer 连接的 "SetsCursorInBackground" 属性就不受这个限制
/// （私有 API，Hammerspoon 等工具同样这么做；符号找不到就什么都不做）。
enum BackgroundCursor {
    private typealias DefaultConnection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    static func enable() {
        guard let handle = dlopen(nil, RTLD_NOW),
              let connSym = dlsym(handle, "_CGSDefaultConnection"),
              let setSym = dlsym(handle, "CGSSetConnectionProperty") else { return }
        let conn = unsafeBitCast(connSym, to: DefaultConnection.self)()
        let set = unsafeBitCast(setSym, to: SetProperty.self)
        let err = set(conn, conn, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        TTLog("SetsCursorInBackground err=\(err)")
    }
}
