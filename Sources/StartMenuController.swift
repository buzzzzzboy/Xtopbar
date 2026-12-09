import AppKit
import SwiftUI
import Combine

/// 开始菜单的界面状态（搜索词 / 键盘选中项 / 是否在看「所有应用」）
@MainActor
final class StartMenuModel: ObservableObject {
    @Published var query = "" {
        didSet {
            if query != oldValue { selection = 0 }
            // 直接打字也进搜索模式；清空搜索词后留在搜索模式看「建議」，Esc 才回首页
            if !query.isEmpty { searching = true }
        }
    }
    /// 搜索模式（Raycast 式列表）：点搜索框或开始打字进入，Esc 退回首页
    @Published var searching = false {
        didSet { if searching != oldValue { selection = 0 } }
    }
    /// 列表里键盘选中的下标（↑↓ 移动，回车打开）
    @Published var selection = 0
    @Published var showAll = false
    /// 正在看的文件夹（nil = 没打开文件夹）
    @Published var openFolder: UUID?
    /// 每次打开 +1，视图据此把焦点重新放回搜索框
    @Published var focusToken = 0
    /// 搜索结果最后一行「網頁」用 Google 搜尋还是 AI Mode（Tab 切换）
    @Published var webMode: WebSearchMode = .google

    /// 搜索结果：以前用相近的词打开过的排最前（见 SearchHistory）
    var results: [LibraryApp] {
        SearchHistory.shared.rerank(AppLibrary.shared.search(query), query: query)
    }

    /// 还没打字时的「建議」：按搜索后打开的记录（frecency）排；
    /// 记录不够 8 个时，用最近切到前台的 App、再用已固定的补上
    var suggestions: [LibraryApp] {
        let library = AppLibrary.shared
        let prefs = Preferences.shared
        var seen = Set<String>()
        // 记录按 LibraryApp.id 存：系统设置面板是「pane:<bundle id>」
        let ids = SearchHistory.shared.ranked() + prefs.recentApps + prefs.startPins.map(\.bundleID)
        return ids.compactMap { id -> LibraryApp? in
            guard seen.insert(id).inserted else { return nil }
            return library.app(bundleID: id) ?? library.settingsPanes.first { $0.id == id }
        }
        .filter { !library.isHiddenFromSearch($0) }
        .prefix(8)
        .map { $0 }
    }

    /// 搜索模式里当前列出的项：有搜索词 = 结果，没有 = 建議
    var listed: [LibraryApp] { query.isEmpty ? suggestions : results }

    /// 有搜索词就在列表最后多一行「網頁」：拿这个词去 Google / AI Mode 搜
    var webURL: URL? { webMode.searchURL(for: query) }
    var hasWebRow: Bool { webURL != nil }

    func reset() {
        query = ""
        searching = false
        selection = 0
        showAll = false
        openFolder = nil
        focusToken &+= 1
    }
}

/// 开始菜单浮层：贴着条上的开始按钮弹出（条在底部就向上弹，在顶部就向下弹）。
///
/// 和主面板 / 预览面板不同，它要接收键盘输入（搜索框），所以打开时 `makeKey`。
/// 面板是 nonactivating 的：变成 key 窗口但**不激活 Xtopbar**，
/// 前台 App 不会失焦（Spotlight / Alfred 同款做法）。
/// 开始菜单的尺寸常量：固定大小，不跟「介面縮放」走（缩放只管悬浮条和窗口预览）。
/// 和 `TTLayout` 同样的写法，换个名字方便以后单独调
enum StartLayout {
    static func s(_ v: CGFloat) -> CGFloat { v }
    static func font(_ v: CGFloat) -> CGFloat { v }
}

@MainActor
final class StartMenuController {

    private let catalog: AppCatalog
    private let model = StartMenuModel()
    private let panel: FloatingPanel
    private var hosting: FirstMouseHostingView<XPStartMenuView>?
    /// 内容的外框（裁掉越界部分）：开关动画时内容在里面上下滑，
    /// 看起来像从条后面升起来 / 缩回去，同 Windows 11
    private let clip = NSView()
    /// 正在播收起动画（面板还在屏上，但对外已经算关了）
    private var closing = false
    /// 每次开 / 关 +1：收起动画播完时若已被重新打开，就别再 orderOut
    private var animationToken = 0
    /// 这次是往上弹（条在下）还是往下弹；收起时按它缩回条那一侧
    private var opensUpward = true
    /// 动画期间每帧重算窗口阴影（系统阴影按窗口当前内容算，不会自己跟着 layer 动画走）
    private var shadowTimer: Timer?
    private var monitors: [Any] = []
    private var resignObserver: NSObjectProtocol?
    private weak var barWindow: NSWindow?
    /// XP「所有程式」/ 資料夾的層疊選單（每層一個面板，比开始菜单高一层）
    private let flyouts = XPFlyoutMenu(library: .shared, prefs: .shared)
    /// 这次弹出时条的位置：层叠选单算可用范围时扣掉
    private var barFrame: NSRect?
    /// XP 右键选单（开始菜单里的项目 / 资料夹 / 空白处 / 正在播放、层叠选单里的项目）
    private let contextMenu = TaskbarMenuController()
    /// 右键时问画面「这一点开哪些项」（画面 onAppear 填好）
    private let context = XPStartMenuContext()

    /// 菜单收起时回调（条据此复位开始按钮的按下态、重新计自动隐藏）
    var onClose: (@MainActor () -> Void)?

    var isVisible: Bool { panel.isVisible && !closing }
    var isSearching: Bool { model.searching }

    /// 菜单开着时展开某个文件夹（工作列资料夹小工具的「在開始選單中編輯」）
    func showFolder(_ id: UUID) {
        model.searching = false
        model.showAll = false
        model.openFolder = id
    }

    /// 菜单开着时切到「所有应用」页（捏合手势可以直接开到这页）
    func showAllApps() {
        model.searching = false
        model.openFolder = nil
        model.showAll = true
    }

    /// 菜单开着时切到搜索页（焦点回搜索框）
    func enterSearch() {
        model.openFolder = nil
        model.showAll = false
        model.searching = true
        model.focusToken &+= 1
        FloatingPanel.handingKeyBack = false
        panel.makeKey()
    }
    var frame: NSRect { panel.frame }

    /// XP 雙欄開始選單（`XPStartMenuView`）的寬（高度見 `xpSize`；480 只是建面板時的初值）
    static var size: CGSize { CGSize(width: StartLayout.s(380), height: StartLayout.s(480)) }

    /// XP 開始選單的大小：寬固定，高跟著已固定 + 最近使用長，最高 `cap`（螢幕可用高 − 工作列高）
    /// XP：選單高度跟著內容長，上限是可用高扣掉條，再扣 `DockGeometry.popupFrame` 跟可用區頂端留的 4pt
    /// （不扣的話頂到上限時選單會被往下推 4pt、壓到條上）
    static func xpCap(visible: CGRect, bar: CGRect) -> CGFloat {
        visible.height - bar.height - 4
    }

    static func xpSize(catalog: AppCatalog, cap: CGFloat) -> CGSize {
        let menu = XPStartMenuView.menuSize(library: .shared, prefs: .shared, catalog: catalog, cap: cap)
        return CGSize(width: size.width, height: menu.height)
    }

    /// 高度上限：給畫面算「最近使用」列幾個
    private let sizing = XPStartMenuSizing()

    init(catalog: AppCatalog) {
        self.catalog = catalog
        let size = StartMenuController.size
        panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: size))
        // 比主面板高一层：两者贴在一起时菜单的阴影压在条上，而不是反过来
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

        let view = XPStartMenuView(
            model: model,
            library: AppLibrary.shared,
            prefs: Preferences.shared,
            catalog: catalog,
            onLaunch: { [weak self] app in self?.launch(app) },
            onOpenProfile: { [weak self] app, profile in
                self?.close()
                Preferences.shared.noteRecent(app.bundleID)
                BrowserProfiles.open(profile, bundleID: app.bundleID, appURL: app.url)
            },
            onOpenWeb: { [weak self] in self?.openWeb() },
            onWebSearch: { [weak self] in
                guard let self else { return }
                let screen = self.panel.screen
                self.close(animated: false)
                WebSearchController.shared.show(on: screen)
            },
            onSettings: { [weak self] in
                self?.close()
                SettingsWindowController.shared.show()
            },
            onDismiss: { [weak self] in self?.close() },
            onFlyout: { [weak self] kind, anchor in self?.flyoutChanged(kind, anchor: anchor) },
            context: context,
            sizing: sizing,
            onResize: { [weak self] height in self?.resize(height: height) }
        )
        let host = FirstMouseHostingView(rootView: view)
        // XP：大小由 show / 重算高度時 setFrame 定，hosting view 不回寫視窗最小 / 最大尺寸（見 XPTooltipCenter）
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        clip.frame = NSRect(origin: .zero, size: size)
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true
        clip.addSubview(host)
        // 收着时内容保持透明：窗口 orderFront 比开场动画早一帧上屏，那一帧不能是完整菜单
        host.alphaValue = 0
        panel.contentView = clip
        hosting = host
        flyouts.onLaunch = { [weak self] app in self?.launch(app) }
        wireContextMenu()
    }

    // MARK: - 右键选单（XP）

    /// 右键在窗口层判（同条）：面板上的点交给画面按各列上报的位置找出是哪一列，
    /// 有项目就开 XP 选单；没有（搜索框、改名框）就照常落到系统的文字右键选单
    private func wireContextMenu() {
        panel.onRightPress = { [weak self] location in
            guard let self, self.isVisible else { return false }
            let point = CGPoint(x: location.x, y: self.panel.frame.height - location.y)
            guard let items = self.context.items?(point) else { return false }
            self.showContextMenu(items, at: NSEvent.mouseLocation)
            return true
        }
        flyouts.onContextMenu = { [weak self] item in
            guard let self, self.isVisible else { return }
            let items: [TaskbarMenuItem]?
            switch item.kind {
            case .app(let app): items = self.context.appItems?(app)
            case .folder(let folder): items = self.context.folderItems?(folder)
            case .empty: items = nil
            }
            guard let items else { return }
            self.showContextMenu(items, at: NSEvent.mouseLocation)
        }
        // 选单收起时 key 还给开始菜单（搜索框、Esc 照常）；开始菜单已经收了就不接
        contextMenu.returnKey = { [weak self] in
            guard let self, self.isVisible else { return false }
            self.panel.makeKey()
            return true
        }
        // 选单开着时 ⌘Tab / 点到别的 App：开始菜单失去 key 那一下被放过了（见 resignObserver），这里补收
        contextMenu.onClose = { [weak self] in
            guard let self, !self.contextMenu.lastCloseReturnedKey else { return }
            DispatchQueue.main.async { if self.isVisible { self.close() } }
        }
    }

    private func showContextMenu(_ items: [TaskbarMenuItem], at point: NSPoint) {
        contextMenu.show(items: items, anchor: NSRect(origin: point, size: .zero),
                         barFrame: barFrame ?? panel.frame, at: point)
    }

    /// 调试（`--xp-context-menu start`）：在第一个已固定项目上开右键选单（不用滑鼠也能截）
    func debugOpenContextMenu() {
        guard isVisible, let p = context.debugRowPoint?(), let items = context.items?(p) else {
            TTLog("XP start 右键调试：没有可用的列")
            return
        }
        let screen = NSPoint(x: panel.frame.minX + p.x, y: panel.frame.maxY - p.y)
        showContextMenu(items, at: screen)
    }

    /// 开始菜单里的「所有程式」/ 资料夹列要飞出（或收起）层叠选单
    private func flyoutChanged(_ kind: XPFlyoutKind?, anchor: CGRect) {
        guard let kind else { flyouts.closeAll(); return }
        guard isVisible else { return }
        // 各列位置还没量到（刚打开就被捏合手势切到所有程式）：贴着整个菜单的右缘飞出
        var anchor = anchor
        if anchor.isEmpty {
            let f = panel.frame
            let top = NSScreen.screens.first?.frame.maxY ?? 0
            anchor = CGRect(x: f.minX, y: top - f.maxY, width: f.width, height: f.height)
        }
        flyouts.open(kind, anchor: anchor, barFrame: barFrame)
    }

    // MARK: - 显示 / 收起

    /// - Parameters:
    ///   - anchorInScreen: 开始按钮在屏幕坐标里的位置（菜单左边缘对齐它）
    ///   - barFrame: 主面板 frame（决定向上还是向下弹）
    ///   - barWindow: 主面板窗口 —— 在它上面的点击不算"点外面"，
    ///     否则点开始按钮关菜单会先被外部点击关掉、再被按钮重新打开
    ///   - search: 直接开在搜索页（全局快捷键）
    func show(anchorInScreen: NSRect, barFrame: NSRect, barWindow: NSWindow, search: Bool = false) {
        self.barWindow = barWindow
        self.barFrame = barFrame
        AppLibrary.shared.refreshIfStale()
        NowPlaying.shared.menuDidOpen()
        model.reset()
        model.searching = search
        // 刚收起又马上打开：交还键盘的那段时间还没过，先结束它，不然面板拿不到 key
        FloatingPanel.handingKeyBack = false

        let screen = NSScreen.screens.first { $0.frame.intersects(barFrame) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let cap = Self.xpCap(visible: screen.visibleFrame, bar: barFrame)
        sizing.cap = cap
        let size = StartMenuController.xpSize(catalog: catalog, cap: cap)
        // XP：選單直接貼在開始鈕上（不留縫），左緣跟開始鈕對齊（開始鈕貼齊螢幕左緣）
        var target = DockGeometry.popupFrame(size: size, anchorX: anchorInScreen.minX,
                                             alignLeft: true, barFrame: barFrame,
                                             visible: screen.visibleFrame, gap: 0)
        target.origin.x = max(screen.frame.minX, min(anchorInScreen.minX, screen.frame.maxX - size.width))

        let upward = DockGeometry.opensUpward(barFrame: barFrame, visible: screen.visibleFrame)
        opensUpward = upward
        animationToken &+= 1
        closing = false
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        panel.setFrame(target, display: false)
        guard let host = hosting else { return }
        // 面板先換好大小再擺內容：高度每次開都可能不同，先設 host 會被自動縮放再加一次差值
        host.frame = NSRect(origin: .zero, size: size)
        host.alphaValue = 1
        // 收起动画播到一半又打开：从当前位置接着往回升，不先跳到底
        let midway = host.layer?.animation(forKey: Self.slideKey) != nil ? host.layer?.presentation() : nil
        host.layer?.removeAnimation(forKey: Self.slideKey)
        if let slide = slideDistance, let layer = host.layer {
            panel.makeKeyAndOrderFront(nil)
            trackShadow()
            let token = animationToken
            // 从条那一侧滑进来：条在下 → 内容先压在下面（y 往下），往上升；条在上反过来。
            // 直接给 layer 加显式动画：NSView.animator() 取的起点是还没提交的旧位置，开场会不动
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.animationToken == token else { return }
                    self.stopTrackingShadow()
                }
            }
            // Windows 11 的减速曲线：起步快、收尾很缓
            Self.addSlide(to: layer, fromY: midway?.transform.m42 ?? (upward ? -slide : slide), toY: 0,
                          fromAlpha: midway?.opacity ?? 0, toAlpha: 1,
                          duration: 0.3, timing: CAMediaTimingFunction(controlPoints: 0.1, 0.9, 0.2, 1))
            CATransaction.commit()
        } else {
            stopTrackingShadow()
            panel.makeKeyAndOrderFront(nil)
        }
        installMonitors()
        TTLog("startMenu show frame=\(target) upward=\(upward) apps=\(AppLibrary.shared.apps.count)")
    }

    /// 开着时内容变了（新增资料夹、拖进资料夹、取消固定…）：照新高度重摆，下缘贴着条往上长
    private func resize(height: CGFloat) {
        guard isVisible, abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        if !opensUpward { frame.origin.y = frame.maxY - height }
        frame.size.height = height
        panel.setFrame(frame, display: true)
        TTLog("startMenu resize height=\(Int(height))")
    }

    /// - Parameter animated: 调度中心 / 设置变更这类"整个场景要换"的场合传 false，直接消失
    func close(animated: Bool = true) {
        contextMenu.close(returnKey: false)
        flyouts.closeAll()
        guard isVisible else {
            // 收起动画播到一半又要求立刻关：直接收尾
            if closing, !animated { finishClose() }
            return
        }
        removeMonitors()
        onClose?()
        guard animated, let slide = slideDistance, let host = hosting, host.layer != nil else {
            finishClose()
            return
        }
        closing = true
        animationToken &+= 1
        let token = animationToken
        // 缩回去的途中不接点击，免得点到正在消失的格子
        panel.ignoresMouseEvents = true
        trackShadow()
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.animationToken == token else { return }
                self.finishClose()
            }
        }
        // 加速曲线：起步慢、越走越快，干脆地收回条里。
        // 从当前实际位置起步：开场动画还没播完就关，也不会先跳回原位
        let now = host.layer?.presentation()
        Self.addSlide(to: host.layer, fromY: now?.transform.m42 ?? 0, toY: opensUpward ? -slide : slide,
                      fromAlpha: now?.opacity ?? 1, toAlpha: 0,
                      duration: 0.18, timing: CAMediaTimingFunction(controlPoints: 0.7, 0, 0.84, 0))
        CATransaction.commit()
    }

    private func finishClose() {
        closing = false
        // 键盘交还前台 App（刚打开的 App），别让 key 落到悬浮条上
        panel.orderOutHandingKeyBack()
        panel.ignoresMouseEvents = false
        stopTrackingShadow()
        hosting?.alphaValue = 0  // 见 init
        hosting?.layer?.removeAnimation(forKey: Self.slideKey)
    }

    private static let slideKey = "startMenuSlide"

    private func trackShadow() {
        shadowTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel.invalidateShadow() }
        }
        // common 模式：拖着窗口 / 菜单跟踪时也照样跑
        RunLoop.main.add(timer, forMode: .common)
        shadowTimer = timer
    }

    private func stopTrackingShadow() {
        shadowTimer?.invalidate()
        shadowTimer = nil
        panel.invalidateShadow()
    }

    /// 上下滑 + 淡入淡出。动画停在终点（fillMode forwards），模型值不动，
    /// 下次开 / 关先移除它复位
    private static func addSlide(to layer: CALayer?, fromY: CGFloat, toY: CGFloat,
                                 fromAlpha: Float, toAlpha: Float,
                                 duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        guard let layer else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.y")
        slide.fromValue = fromY
        slide.toValue = toY
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = fromAlpha
        fade.toValue = toAlpha
        let group = CAAnimationGroup()
        group.animations = [slide, fade]
        group.duration = duration
        group.timingFunction = timing
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: slideKey)
    }

    /// 开关动画的滑动距离。nil = 不播动画，直接出现 / 消失。
    /// XP 版：开始选单一律不滑、不淡（规格：除右键 / 层叠选单淡入 0.15s 外不加动画）
    private var slideDistance: CGFloat? { nil }

    private func openWeb() {
        guard let url = model.webURL else { return }
        if NSWorkspace.shared.open(url) { close() } else { NSSound.beep() }
    }

    private func launch(_ app: LibraryApp) {
        // 搜索模式里打开的才记（首页网格 / 所有应用里点开的不算）
        if model.searching { SearchHistory.shared.record(id: app.id, query: model.query) }
        close()
        if app.isSettingsPane { SettingsPanes.open(app); return }
        catalog.launch(url: app.url, bundleID: app.bundleID)
    }

    // MARK: - 键盘 / 点外面收起

    private func installMonitors() {
        removeMonitors()

        // 键盘：Esc 收起；有搜索词时 ↑↓ 选、回车打开。
        // 不用 SwiftUI onKeyPress：焦点在搜索框里时 ↑↓ 会先被文本框吃掉（挪光标）。
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            // assumeIsolated 只能带出 Sendable 的值，所以回传"吃不吃"而不是事件本身
            let swallow = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                return self.handleKey(event.keyCode, inPanel: event.window === self.panel)
            }
            return swallow ? nil : event
        }) { monitors.append(m) }

        // 点到自己 App 的其它窗口（条本身除外，见 show 的注释）
        if let m = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let w = event.window
                    // 右键菜单是独立的弹出窗口，点菜单项不算点外面
                    let isMenu = (w?.level.rawValue ?? 0) >= NSWindow.Level.popUpMenu.rawValue
                    // 层叠选单（所有程式 / 资料夹）是开始菜单的一部分
                    if w !== self.panel, w !== self.barWindow, !isMenu, !self.flyouts.owns(w) { self.close() }
                }
                return event
            }) { monitors.append(m) }

        // 点到别的 App（桌面、其它窗口）
        if let m = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
                DispatchQueue.main.async { self?.close() }
            }) { monitors.append(m) }

        // 焦点被别的窗口拿走（比如 ⌘Tab 到别处）
        // 开自己的 XP 右键选单（它要接 key 处理 Esc / 方向键）不算
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.contextMenu.isVisible else { return }
                self.close()
            }
        }
    }

    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
    }

    /// 返回 true = 吃掉这个按键
    private func handleKey(_ keyCode: UInt16, inPanel: Bool) -> Bool {
        guard panel.isVisible, inPanel else { return false }
        // 输入法正在组字（注音 / 拼音的候选还没确认）：按键全归输入法 ——
        // 回车是确认选字、Esc 是取消组字、↑↓ 是挑候选，一个都不能截
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() { return false }
        switch keyCode {
        case 53: // Esc：有搜索词先清空，再退出搜索模式，再按一次收起
            if flyouts.closeDeepest() {
                // 层叠选单的子层（所有程式里的资料夹）：一次只收一层，同 XP
            } else if !model.query.isEmpty {
                model.query = ""
            } else if model.searching {
                model.searching = false
            } else if model.showAll {
                model.showAll = false
            } else if model.openFolder != nil {
                model.openFolder = nil
            } else {
                close()
            }
            return true
        case 125, 126: // ↓ ↑
            guard model.searching else { return false }
            let count = model.listed.count + (model.hasWebRow ? 1 : 0)
            guard count > 0 else { return true }
            let step = keyCode == 125 ? 1 : -1
            model.selection = min(max(model.selection + step, 0), count - 1)
            return true
        case 36, 76: // 回车：只在搜索模式截（打开选中项），其它时候放行给文本框（如文件夹改名）
            guard model.searching else { return false }
            let results = model.listed
            if results.indices.contains(model.selection) {
                launch(results[model.selection])
            } else if model.selection == results.count, model.hasWebRow {
                openWeb()
            }
            return true
        case 48: // Tab：有「網頁」那一行时切换 Google 搜尋 / AI Mode
            guard model.searching, model.hasWebRow else { return false }
            model.webMode = model.webMode == .google ? .googleAI : .google
            return true
        default:
            return false
        }
    }
}
