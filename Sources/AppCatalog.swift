import AppKit
import ApplicationServices
import Combine
import SwiftUI

/// 一个可点击的标签 = 一个正在运行的 App，或一个固定到任务栏的 App（可能没在运行）
struct AppEntry: Identifiable, Equatable {
    /// App 按钮 / 合并按钮是 bundle id；视窗按钮是「bundle id#窗口编号」（见 `appID`）
    private(set) var id: String
    /// 没在运行的固定项为 0
    let pid: pid_t
    let name: String
    let icon: NSImage
    let category: AppCategory
    /// .app 路径：没在运行时靠它启动 / 固定
    var bundleURL: URL? = nil
    var isRunning: Bool = true
    var isPinned: Bool = false
    /// 启动时间：运行中的 App 按它排（先开的在左，新开的接在右边）
    var launchDate: Date? = nil
    /// 多屏时同一个 App 出现在好几条上：这条（这块屏）上它最前面那扇窗口的标题，
    /// Chrome / Safari 就是当前分页。只出现在一条上时为 nil
    var windowTitle: String? = nil
    /// 按钮上要不要写窗口标题（设置里勾选的 App 才写，见 `Preferences.windowTitleApps`）。
    /// 关着时视窗按钮只写 App 名，多屏也不在名字后面带分页标题
    var showsWindowTitle = true

    /// 这条（这块屏）上它开着几扇窗口（含最小化的）；单条模式下是全部窗口。≥ 2 时图标角落画数字圆圈
    var windowCount: Int = 0

    /// 视窗按钮（「每扇視窗一格」）：这格是哪扇窗口。nil = App 按钮 / 合并按钮
    var window: WindowSample? = nil
    /// 合并按钮：合了几扇窗口（≥ 2）。0 = 不是合并按钮
    var mergedCount: Int = 0
    /// 视窗按钮的宽（未缩放的 pt）：按标题量出来、标题顶到上限就截断。0 = 按内容自己撑
    var buttonWidth: CGFloat = 0
    /// 视窗按钮的标题顶到上限、要截断（这时才按 buttonWidth 定宽；没顶到就让标题按实际宽度画）
    var titleTruncated = false
    /// 视窗按钮上显示的标题：去掉结尾的「 - App 名」，浏览器还去掉设定档那段
    var windowLabel: String = ""
    /// 浏览器有多个设定档时这扇窗口的设定档（按钮上标题前面画一个标签）
    var profile: BrowserProfiles.WindowProfile? = nil
    /// 视窗按钮：这扇是不是它那个 App 眼下最前面的窗口（App 在前台时画前台样式）
    var isFrontWindow = false
    /// 视窗按钮记着它属于哪个 App；其它按钮就是 id
    fileprivate(set) var owner: String? = nil

    /// App 的 bundle id（固定 / 隐藏 / 排序 / 图标缓存都按它）。视窗按钮的 id 带着窗口编号，别直接拿 id 用
    var appID: String { owner ?? id }

    /// 由这个 App 按钮派生出一扇窗口的视窗按钮
    func windowButton(_ w: WindowSample, width: CGFloat = 0) -> AppEntry {
        var copy = self
        copy.id = "\(id)#\(w.windowID)"
        copy.owner = id
        copy.window = w
        copy.buttonWidth = width
        let title = w.title.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.profile = BrowserProfiles.windowProfile(title: title, appName: name, bundleID: id)
        copy.windowLabel = showsWindowTitle
            ? AppEntry.windowLabel(title: copy.profile?.page ?? title, appName: name) : name
        copy.windowCount = 0
        copy.windowTitle = nil
        copy.mergedCount = 0
        return copy
    }

    /// 条上显示的名字：视窗按钮是那扇窗口的标题（没标题就用 App 名）；
    /// 其它带了窗口标题就是「名字 (标题)」，分得清每条上是哪扇窗口
    var displayName: String {
        if window != nil { return windowLabel.isEmpty ? name : windowLabel }
        return AppEntry.label(name: name, windowTitle: windowTitle)
    }

    /// 视窗按钮的标题：窗口标题结尾常带「 - App 名」（Chrome 是「网页 - Google Chrome」），
    /// 按钮前面已经有 App 图标了，去掉省地方。去完是空的就用 App 名
    static func windowLabel(title raw: String, appName: String) -> String {
        var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for sep in [" - ", " — ", " – "] where title.hasSuffix(sep + appName) {
            title = String(title.dropLast(sep.count + appName.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        return title.isEmpty || title == appName ? appName : title
    }

    /// 标题太长截断（加省略号），免得一个标签把条撑得老长
    static func label(name: String, windowTitle: String?, limit: Int = 20) -> String {
        guard let raw = windowTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, raw != name else { return name }
        let title = raw.count > limit ? String(raw.prefix(limit - 1)) + "…" : raw
        return "\(name) (\(title))"
    }

    static func == (lhs: AppEntry, rhs: AppEntry) -> Bool {
        lhs.id == rhs.id && lhs.pid == rhs.pid && lhs.category == rhs.category
            && lhs.isRunning == rhs.isRunning && lhs.isPinned == rhs.isPinned
            && lhs.windowTitle == rhs.windowTitle && lhs.windowCount == rhs.windowCount
            && lhs.window == rhs.window && lhs.mergedCount == rhs.mergedCount
            && lhs.buttonWidth == rhs.buttonWidth && lhs.isFrontWindow == rhs.isFrontWindow
            && lhs.windowLabel == rhs.windowLabel && lhs.profile == rhs.profile && lhs.titleTruncated == rhs.titleTruncated
    }
}

struct AppGroup: Identifiable, Equatable {
    let id: String
    let category: AppCategory
    let entries: [AppEntry]
}

/// 运行中 App 的采集 / 分类 / 排序中心
@MainActor
final class AppCatalog: ObservableObject {

    @Published private(set) var groups: [AppGroup] = []
    @Published private(set) var activePID: pid_t = -1
    @Published private(set) var attentionTabIDs: Set<String> = []
    /// XP 版閃爍的起點：按鈕 id 第一次進 `attentionTabIDs` 的時刻，離開時刪掉；
    /// 一直留在裡面的不更新（每輪 refresh 都重設的話，閃爍會一直從頭來、永遠停不到穩定橘色）。
    /// 不發布：一定比 `attentionTabIDs` 先寫好，畫面跟著那個重畫時讀到的就是新的
    private(set) var attentionStart: [String: Date] = [:]
    /// 「背景執行」资料夹：在跑、但一扇窗口都没有的 App（「只顯示有視窗的 App」关着时才有）。
    /// 不上条，收进跟在条尾巴后面的小资料夹（见 BackgroundFolderController）
    @Published private(set) var backgroundApps: [AppEntry] = []
    /// XP 通知區的 « 鈕展開了沒：展開時 `backgroundApps` 的 16pt 圖示從通知區往左長出來（按鈕區跟著讓位）
    @Published var trayExpanded = false
    /// 面板实际可用宽度（由控制器算好后回填，视图据此布局）
    @Published var barWidth: CGFloat = 600

    /// 条最多能多宽（屏幕可用宽 − 边距 − 资料夹尾巴，已缩放的 pt），由控制器按所在屏回填。
    /// 「擠滿時才合併」按它判断放不放得下；变了就重排一次
    var maxBarWidth: CGFloat = .greatestFiniteMagnitude {
        didSet {
            guard abs(maxBarWidth - oldValue) > 0.5 else { return }
            DispatchQueue.main.async { [weak self] in self?.invalidateLayout() }
        }
    }

    /// 合并方式 / 样式 / 缩放改了：按钮要重新展开，签名对不上也得重建
    func invalidateLayout() {
        lastSignature = ""
        refresh()
        onLayoutNeeded?()
    }

    /// 指针是否停在悬浮条上。
    ///
    /// 蓝色药丸高亮表达的是「这个 App 此刻可以被你点中」，不是「它是前台」。
    /// 常驻的高亮看起来像「已被选中」，切换 App 之后它还留在旧标签上，很容易
    /// 误读成点错了。所以让高亮始终跟随交互：指针离开条面就撤掉，进来再亮起。
    @Published var pointerOverBar = false

    /// 开始菜单开着（开始按钮画按下态）
    @Published var startMenuOpen = false
    /// 标签右键菜单开着：标签的悬停提示先收起来，不然会叠在菜单上
    @Published var tabMenuOpen = false
    /// 正顯示著哪顆按鈕的預覽（沒顯示 = nil，控制器按預覽面板回填）。
    /// XP：群組按鈕在自己的預覽開著時畫按下；預覽開著時不彈黃色提示框
    @Published var previewEntryID: String?

    /// 布局变化回调（由面板控制器消费，用于重新居中 / 调宽）
    var onLayoutNeeded: (@MainActor () -> Void)?

    /// 面板能力出口（自动隐藏配置 / 权限入口）
    weak var host: TabBarHost?

    /// 标签悬停：进入某个标签 / 离开全部标签
    var onTabHover: (@MainActor (AppEntry) -> Void)?
    var onTabHoverEnd: (@MainActor () -> Void)?

    /// 各标签在视图坐标系（原点上左）中的命中区域，由 SwiftUI 上报
    var tabFrames: [String: CGRect] = [:]

    /// 内容实测宽度（含左右 8pt 内边距），由 SwiftUI 上报。
    /// 不用 @Published：它只被控制器读取，发布出去只会引发多余的重绘。
    private(set) var contentWidth: CGFloat = 0

    /// SwiftUI 测量的内容宽度回填入口。
    /// 手算宽度（`preferredWidth`）会漏掉每标签 2pt 的外边距和 `.fixedSize()` 的文字，
    /// 结果面板比内容窄一点点，最右边的标签连高亮一起被圆角切掉。
    /// 量 contentWidth 时的界面缩放
    private var contentWidthScale: CGFloat = 1

    func reportContentWidth(_ width: CGFloat) {
        TTLog("reportContentWidth \(width) (prev \(contentWidth), barWidth \(barWidth))")
        guard !groups.isEmpty, width > 1, abs(width - contentWidth) > 0.5 else { return }
        contentWidth = width
        contentWidthScale = TTLayout.scale
        // 在视图更新过程中回调会触发 "Modifying state during view update"，推到下一轮
        DispatchQueue.main.async { [weak self] in self?.onLayoutNeeded?() }
    }

    private var iconCache: [String: NSImage] = [:]
    private var refreshTimer: Timer?
    private var subscribers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()
    private var lastSignature: String = ""
    private var attentionPIDs: Set<pid_t> = []

    func updateAttention(_ pids: Set<pid_t>) {
        guard pids != attentionPIDs else { return }
        attentionPIDs = pids
        refresh()
    }

    // MARK: - 多屏：这条只管哪块屏

    /// 多屏「各屏一条」时这条管的屏：运行中的 App 只在窗口落在这块屏上时才上条。
    /// nil = 单条模式，不按屏过滤。由 `TabBarFleet` 设。
    var screenScope: ScreenScope? {
        didSet {
            guard screenScope != oldValue else { return }
            lastSignature = ""
            refresh()
            scanWindows()
        }
    }

    /// 这条所在屏的范围（CG 坐标）。点标签切窗口 / 最小化、预览列窗口都只管这块屏上的；
    /// 单条模式为 nil（不分屏）
    var screenRegion: ScreenRegion? {
        screenScope.flatMap { ScreenRegion.of(displayID: $0.displayID) }
    }

    // MARK: - Lifecycle

    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in names {
            let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refresh()
                    self?.scanWindows()
                }
            }
            subscribers.append(token)
        }

        // 兜底轮询：兜住任何漏掉的通知
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
                // 关窗不会发任何 NSWorkspace 通知，"还有没有窗口"只能靠轮询
                self?.scanWindows()
            }
        }
        RunLoop.main.add(refreshTimer!, forMode: .common)

        // 每块屏的条各有一个 catalog，都订阅同一份窗口分布；同步回调，和以前的单回调时序一样
        WindowPresence.shared.changed
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
            .store(in: &cancellables)
        // 浏览器设定档在后台读好了：强制重建一次，右键菜单里才有「開啟設定檔」
        BrowserProfiles.changed
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.lastSignature = ""
                    self?.refresh()
                }
            }
            .store(in: &cancellables)
        refresh()
        scanWindows()
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        cancellables.removeAll()
        let nc = NSWorkspace.shared.notificationCenter
        subscribers.forEach { nc.removeObserver($0) }
        subscribers.removeAll()
    }

    // MARK: - Collection

    /// 后台查一轮各 App 的窗口（有没有 / 在哪块屏 / 几扇 / 标题，结果变了会回调 refresh）。
    /// 图标角落的窗口数圆圈一直要用，所以不再看开关，每轮都查（没有辅助功能权限时 scan 自己会跳过）。
    func scanWindows() {
        let me = ProcessInfo.processInfo.processIdentifier
        let pids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != me }
            .map(\.processIdentifier)
        WindowPresence.shared.scan(pids: pids)
    }

    /// 开始按钮在命中区域表里的保留 id（不会和 bundle id 撞）
    nonisolated static let startButtonID = "__start__"
    nonisolated static let webSearchButtonID = "__web_search__"
    /// 开始按钮右边的分隔线（按住上下拖调大小），命中区域的保留 id
    nonisolated static let resizeHandleID = "__resize__"

    /// 采集：固定项（按固定顺序，合并运行实例）+ 其余运行中的 App。
    ///
    /// 固定项不受「隐藏此 App」影响 —— 固定本身就是"我要它在条上"的明确表态。
    private func collect(attention: Set<pid_t>) -> (pinned: [AppEntry], running: [AppEntry], background: [AppEntry]) {
        let prefs = Preferences.shared
        let running = collectRunning()
        // 各屏一条时按窗口所在屏显示。没窗口或窗口归属还没查到的 App 放主屏。
        let scope = WindowBridge.isTrusted ? screenScope : nil
        let live = Set(NSScreen.screens.compactMap(\.displayID))
        let screensByPID = WindowPresence.shared.screensByPID
        func showsOnScreen(_ entry: AppEntry) -> Bool {
            scope?.admits(screensByPID[entry.pid], live: live) ?? true
        }

        var byID: [String: AppEntry] = [:]
        for e in running {
            // 同一固定项有多个进程时，优先让本屏的注意请求可以直接点击处理。
            if byID[e.id] == nil || (attention.contains(e.pid) && showsOnScreen(e)) {
                byID[e.id] = e
            }
        }

        var pinnedIDs = Set<String>()
        var pinned: [AppEntry] = []
        for pin in prefs.dockPins where !pinnedIDs.contains(pin.bundleID) {
            pinnedIDs.insert(pin.bundleID)
            pinned.append(quickLaunchEntry(for: pin, live: byID[pin.bundleID]))
        }

        // 退出了的 App 从拖动排序里剔掉：再开时回到最右边，而不是"记得"旧位置
        let runningIDs = Set(running.map(\.id))
        if prefs.runningOrder.contains(where: { !runningIDs.contains($0) }) {
            prefs.runningOrder.removeAll { !runningIDs.contains($0) }
        }

        let hidden = prefs.hiddenApps
        // 没窗口的运行中 App 平时不上条（固定项上面已经收走了），有注意请求时暂时显示：
        // 「只显示有窗口的 App」开着就直接不显示，关着就收进条尾巴后面的「背景執行」资料夹
        // 收进资料夹时访达不算：它是桌面本身，没窗口是常态，留在条上（同开始菜单的「背景執行」）
        let windowless = prefs.onlyWindowedApps
            ? WindowPresence.shared.windowless
            : WindowPresence.shared.windowless.subtracting(
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
                    .map(\.processIdentifier))
        // XP：固定项只当快速启动；在跑的固定 App 照样以视窗按钮进按钮区（标上 isPinned，右键菜单才对）
        let candidates = running.filter { e in
            hidden[e.id] == nil && showsOnScreen(e)
        }.map { e -> AppEntry in
            var copy = e
            copy.isPinned = pinnedIDs.contains(e.id)
            return copy
        }
        // 固定项同一套判定：只上窗口所在那（几）块屏的条。没在运行（pid 0）/ 没窗口的
        // 不在任何屏上，admits 只放进主屏那条 —— 每个固定项至少留在主条上，点得到、能启动
        pinned.removeAll { !showsOnScreen($0) }
        let others = candidates.filter { !windowless.contains($0.pid) || attention.contains($0.pid) }
        let background = prefs.onlyWindowedApps ? [] : candidates.filter {
            windowless.contains($0.pid) && !attention.contains($0.pid)
        }
        // 窗口数（图标角落的数字圆圈）：各屏一条数这块屏上的，单条模式数全部。
        // 同一个 App 在好几块屏都有窗口（好几条上都有它）：名字后面再带上这块屏上那扇窗口的分页标题
        let titles = WindowPresence.shared.frontTitles
        let counts = WindowPresence.shared.windowCounts
        let titled = prefs.windowTitleApps
        func labeled(_ e: AppEntry) -> AppEntry {
            guard e.pid > 0 else { return e }
            var copy = e
            copy.showsWindowTitle = titled[e.appID] != nil
            copy.windowCount = ScreenScope.windowCount(counts[e.pid], scope: scope)
            copy.windowTitle = copy.showsWindowTitle
                ? scope?.windowTitle(screensByPID[e.pid], live: live, titles: titles[e.pid]) : nil
            return copy
        }
        return (pinned.map(labeled), others.map(labeled), background)
    }

    /// 固定项的 .app 位置：记下的路径还在就用它，App 被挪走了就按 bundle id 问 LaunchServices
    private func resolvedURL(for pin: PinnedApp) -> URL? {
        if FileManager.default.fileExists(atPath: pin.path) { return pin.url }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: pin.bundleID)
    }

    private func icon(forPin pin: PinnedApp, url: URL?) -> NSImage {
        if let cached = iconCache[pin.bundleID] { return cached }
        let image = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
        image.size = NSSize(width: 32, height: 32)
        iconCache[pin.bundleID] = image
        return image
    }

    private func collectRunning() -> [AppEntry] {
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular else { return false }
            guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
            guard !app.isTerminated else { return false }
            return true
        }

        var entries: [AppEntry] = []
        for app in apps {
            let bid = app.bundleIdentifier ?? app.executableURL?.path ?? "pid-\(app.processIdentifier)"
            // 条上显示的名字跟 macOS 系统语言走（见 AppNames）；
            // 分类仍按系统接口给的名字判定，关键词表是照它写的
            let systemName = app.localizedName ?? bid
            let name = app.bundleURL.flatMap { AppNames.localized(url: $0) } ?? systemName
            let icon: NSImage
            if let cached = iconCache[bid] {
                icon = cached
            } else {
                icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                icon.size = NSSize(width: 32, height: 32)
                iconCache[bid] = icon
            }
            entries.append(AppEntry(
                id: bid,
                pid: app.processIdentifier,
                name: name,
                icon: icon,
                category: AppCategory.classify(name: systemName, bundleID: bid),
                bundleURL: app.bundleURL,
                launchDate: app.launchDate
            ))
        }
        return entries
    }

    /// 按打开时间排：先开的在左，新开的接在最右边（同 Windows 任务栏）。
    /// 顺序只在启动 / 退出 / 拖动时变，点标签切换不会挪位，不会误点。
    /// 用户拖动排过的（`runningOrder`）排在前面按排好的先后，其余接在后面按打开时间。
    /// 拿不到启动时间的（极少见）排最后，再按 pid 兜底保证稳定。
    private func sorted(_ entries: [AppEntry]) -> [AppEntry] {
        var rank: [String: Int] = [:]
        for (i, id) in Preferences.shared.runningOrder.enumerated() where rank[id] == nil { rank[id] = i }
        return entries.sorted { a, b in
            switch (rank[a.id], rank[b.id]) {
            case let (x?, y?) where x != y: return x < y
            case (.some, nil): return true
            case (nil, .some): return false
            default: break
            }
            switch (a.launchDate, b.launchDate) {
            case let (x?, y?) where x != y: return x < y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.pid < b.pid
            }
        }
    }

    /// 固定组（保持用户排的顺序）打头，其余运行中的 App 一组、按打开时间排
    private func group(pinned: [AppEntry], running entries: [AppEntry]) -> [AppGroup] {
        var result: [AppGroup] = []
        if !pinned.isEmpty {
            result.append(AppGroup(id: AppCategory.pinned.rawValue, category: .pinned, entries: pinned))
        }
        if !entries.isEmpty {
            result.append(AppGroup(id: AppCategory.other.rawValue, category: .other, entries: sorted(entries)))
        }
        return result
    }

    // MARK: - 每扇視窗一格

    /// 视窗按钮标题最多多宽（未缩放的 pt），超过就截断 /「永不合併」放不下时最窄压到多少
    nonisolated static let titleCap: CGFloat = 160
    nonisolated static let minTitleCap: CGFloat = 60

    /// App 层的分组 → 条上真正画的按钮：按「工作列按鈕」设定把有窗口的 App 展开成视窗按钮，
    /// 放不下再合并（见 TaskbarLayout）。没有辅助功能权限拿不到单扇窗口，一律按 App 合并
    private func expandWindows(_ base: [AppGroup]) -> [AppGroup] {
        let trusted = WindowBridge.isTrusted
        let prefs = Preferences.shared
        guard trusted else { return base }
        let grouping = prefs.taskbarGrouping
        let overrides = prefs.groupingOverrides
        // 全局按 App 合并、也没有哪个 App 标了永不合并：原样返回，不用展开
        guard grouping != .always || overrides.values.contains(.never) else { return base }
        let scope = screenScope
        let byPID = WindowPresence.shared.windowsByPID
        // 各 App 这块屏上的「前台那扇」：App 的焦点窗口；焦点在别的屏就取这块屏上最前面那扇开着的
        var front: [pid_t: CGWindowID] = [:]
        let slots = base.map { g in
            g.entries.map { e -> TaskbarLayout.Slot in
                guard e.isRunning, e.pid > 0, let placed = byPID[e.pid] else {
                    return TaskbarLayout.Slot(app: e, windows: [])
                }
                let override = overrides[e.appID]
                let here = placed.filter { scope == nil || $0.display == scope!.displayID }.map(\.window)
                front[e.pid] = (here.first { $0.focused && !$0.minimized }
                                ?? here.first { !$0.minimized })?.windowID
                return TaskbarLayout.Slot(app: e, windows: TaskbarLayout.ordered(here), override: override)
            }
        }
        let scale = max(TTLayout.scale, 0.1)
        let expanded = TaskbarLayout.expand(slots, grouping: grouping,
                                            maxWidth: maxBarWidth / scale, metrics: layoutMetrics())
        return zip(base, expanded).map { g, entries in
            AppGroup(id: g.id, category: g.category, entries: entries.map { e in
                guard let w = e.window else { return e }
                var copy = e
                copy.isFrontWindow = front[e.pid] == w.windowID
                return copy
            })
        }
    }

    /// 视窗按钮上设定档标签占的宽（未缩放的 pt）：9pt 半粗体名字 + 左右 5 + 和标题的间距 5，名字最多 60
    nonisolated static func profileTagWidth(_ profile: BrowserProfiles.WindowProfile?) -> CGFloat {
        guard let profile else { return 0 }
        let font = NSFont.systemFont(ofSize: 9, weight: .semibold)
        let text = ceil((profile.name as NSString).size(withAttributes: [.font: font]).width)
        return min(text, profileTagMaxText) + 10 + 5
    }
    nonisolated static let profileTagMaxText: CGFloat = 60

    /// 按钮宽度估算（未缩放的 pt），数字同 `AppTab` 的布局：
    /// 标签 = 左右 9 + 图标 18 + 间距 6 + 文字；没在运行的固定项只放图标（6 + 18 + 6）；
    /// 只显示图标 = 左右 6 + 图标 36。每个按钮外边距 1 + 1，同组相邻按钮之间留 4（见 `Preferences.tabGap`）
    private func layoutMetrics() -> TaskbarLayout.Metrics {
        let prefs = Preferences.shared
        let iconOnly = prefs.iconOnly
        // 24 = 左右内边距；开始 / 搜索两颗圆和条外的小工具连缝一起算，条内两端的小工具也占宽
        let widgets = TaskbarWidgets.current(hasTabs: true)
        let fixed: CGFloat = 24 + TTLayout.leftOuterBaseWidth(widgets)
            + TTLayout.rightOuterBaseWidth(widgets) + TTLayout.innerBaseWidth(widgets)
        if iconOnly {
            return TaskbarLayout.Metrics(titleCap: Self.titleCap, minTitleCap: Self.titleCap,
                                         windowButton: { _, _ in 48 }, buttonPadding: 2,
                                         separator: 0, groupDivider: prefs.groupGap, fixed: fixed,
                                         appButton: { _ in 48 })
        }
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        return TaskbarLayout.Metrics(
            titleCap: Self.titleCap, minTitleCap: Self.minTitleCap,
            windowButton: { b, cap in
                // 左右 9 + 图标 18 + 间距 6 + 标题（顶到上限截断）+ 设定档标签（含和标题的间距）
                let text = ceil((b.displayName as NSString).size(withAttributes: [.font: font]).width)
                return 18 + 18 + 6 + min(text + 1, cap) + Self.profileTagWidth(b.profile)
            },
            buttonPadding: 2, separator: prefs.tabGap, groupDivider: prefs.groupGap, fixed: fixed,
            appButton: { e in
                guard e.isRunning || !e.isPinned else { return 30 }
                let text = ceil((e.displayName as NSString).size(withAttributes: [.font: font]).width)
                return 18 + 18 + 6 + text
            })
    }

    // MARK: - Refresh

    /// 右键菜单开着：暂停重采。菜单内容是 SwiftUI 按视图状态生成的，
    /// groups / activePID 一变整个菜单就被重建，已展开的子菜单会当场收起。
    /// 菜单关掉时控制器会把这个标志放下并补一次 refresh。
    var menuTracking = false

    func refresh() {
        // 拖动排序中也不重采：开拖时拍的快照要和条上的标签对得上，松手会补一次
        guard !menuTracking, drag == nil else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication
        let frontPID = frontmost?.processIdentifier ?? -1
        let attention = attentionPIDs.subtracting([frontPID])

        let collected = collect(attention: attention)
        let newGroups = expandXPWindows(group(pinned: collected.pinned, running: collected.running),
                                        backgroundCount: collected.background.count)
        let newBackground = sorted(collected.background)
        let attentionTabs = Self.attentionTabs(in: newGroups, for: attention)
        // 条上有 Chromium 系浏览器就先在后台把设定档读好（节流，非浏览器直接跳过）
        for g in newGroups { for e in g.entries { BrowserProfiles.prefetch(e.appID) } }

        let signature = newGroups.map { g in
            "\(g.id):" + g.entries.map {
                "\($0.id)#\($0.pid)#\($0.displayName)#\($0.windowCount)#\($0.mergedCount)"
                    + "#\($0.buttonWidth)#\($0.window?.minimized == true)#\($0.isFrontWindow)#\($0.profile?.name ?? "")"
            }.joined(separator: ",")
        }.joined(separator: "|") + "|active:\(frontPID)"
            + "|bg:" + newBackground.map { "\($0.id)#\($0.pid)" }.joined(separator: ",")

        guard signature != lastSignature else {
            setAttentionTabs(attentionTabs)
            return
        }
        lastSignature = signature

        let countChanged = newGroups.map { $0.entries.count } != groups.map { $0.entries.count }
        if newGroups.isEmpty { contentWidth = 0 }
        groups = newGroups
        if newBackground != backgroundApps { backgroundApps = newBackground }
        activePID = frontPID
        setAttentionTabs(attentionTabs)
        // 不经过悬浮条换的前台（点 Dock / 系统 ⌘Tab）也记进「最近使用」
        noteActive(frontPID)

        if countChanged { onLayoutNeeded?() }
    }

    /// Dock 只提供 App 层的注意状态。展开视窗时标在首个未最小化的按钮上。
    private static func attentionTabs(in groups: [AppGroup], for pids: Set<pid_t>) -> Set<String> {
        guard !pids.isEmpty else { return [] }
        var representative: [pid_t: AppEntry] = [:]
        for entry in groups.flatMap(\.entries) where pids.contains(entry.pid) {
            if let first = representative[entry.pid],
               first.window?.minimized != true || entry.window?.minimized == true { continue }
            representative[entry.pid] = entry
        }
        return Set(representative.values.map(\.id))
    }

    // MARK: - Actions

    /// 按住的标签：抬起时没拖动 = 点击，拖动超过阈值 = 拖动排序
    private var pressedEntry: AppEntry?
    private var pressPoint: NSPoint = .zero

    /// 拖动多远才算拖（pt）。小于它的手抖仍然算点击。
    private static let dragThreshold: CGFloat = 4

    /// 鼠标按住标签中（按下还没抬起 / 正在拖）：控制器据此暂停自动隐藏
    var isPressing: Bool {
        pressedEntry != nil || resizeStart != nil
            || pressedTabID == Self.webSearchButtonID || pressedTabID == Self.trayChevronID
    }

    /// 按住（还没拖）的标签 id：Liquid Glass 主题的药丸跟过去、变成放大镜
    @Published private(set) var pressedTabID: String?
    /// 刚点过的标签 id：松手后药丸先停在这里一会儿，等前台高亮跟上
    /// （视窗按钮的前台那扇要等重扫，不停的话药丸会先弹回旧的那扇再滑过来）
    @Published private(set) var releasedTabID: String?
    private var releaseHold: DispatchWorkItem?

    private func setPressedTab(_ id: String?) {
        if pressedTabID != id { pressedTabID = id }
    }

    private func holdReleasedTab(_ id: String?) {
        releaseHold?.cancel()
        releaseHold = nil
        if releasedTabID != id { releasedTabID = id }
        guard id != nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.releasedTabID = nil }
        releaseHold = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// 按住分隔线调大小：按下时指针的屏幕 y 和当时的缩放。
    /// 用屏幕坐标不用窗口坐标 —— 拖动中条在跟着变高、挪位置，窗口坐标会跟着漂
    private var resizeStart: (mouseY: CGFloat, scale: Double)?
    /// 正在拖分隔线（视图据此把线画深）
    @Published private(set) var isResizing = false

    /// 窗口层命中测试入口（point 使用「原点在左上」的坐标系）。
    /// 按下：开始按钮当场开关；标签先记下来，等抬起或拖动再决定是点击还是排序。
    /// 点击在抬起时才执行（同系统 Dock / Windows 任务栏）—— 按下就切 App 的话没法拖。
    func handlePress(at point: NSPoint) -> Bool {
        pressedEntry = nil
        setPressedTab(nil)
        holdReleasedTab(nil)
        endResize()
        if drag != nil { drag = nil }
        if let rect = tabFrames[Self.resizeHandleID], rect.contains(point) {
            resizeStart = (NSEvent.mouseLocation.y, Preferences.shared.uiScale)
            isResizing = true
            host?.dismissPreview()
            return true
        }
        if let rect = tabFrames[Self.startButtonID], rect.contains(point) {
            host?.toggleStartMenu()
            return true
        }
        if let rect = tabFrames[Self.webSearchButtonID], rect.contains(point) {
            // XP：快速啟動列尾的搜尋鈕按住時畫凹下，放開（handleRelease / cancelPress）清掉
            setPressedTab(Self.webSearchButtonID)
            host?.toggleWebSearch()
            return true
        }
        if handleTrayPress(at: point) { return true }
        if let (widget, part) = widgetHit(at: point) {
            host?.pressWidget(widget, part: part)
            return true
        }
        guard let hit = entry(at: point) else { return false }
        pressedEntry = hit
        pressPoint = point
        setPressedTab(hit.id)
        return true
    }

    /// 按住拖动：过了阈值就进入拖动排序，被拖的标签跟着指针走，同组其它标签让位
    func handleDrag(to point: NSPoint) {
        if let start = resizeStart {
            resize(from: start)
            return
        }
        guard let pressed = pressedEntry else { return }
        if drag == nil {
            guard max(abs(point.x - pressPoint.x), abs(point.y - pressPoint.y)) > Self.dragThreshold,
                  let started = TabDrag(entry: pressed, startX: pressPoint.x, groups: groups, frames: tabFrames)
            else { return }
            host?.dismissPreview()
            setPressedTab(nil)
            drag = started
        }
        drag?.move(to: point.x)
    }

    /// 抬起：拖过就落位，没拖就当一次点击
    func handleRelease(at point: NSPoint) {
        if resizeStart != nil {
            endResize()
            return
        }
        let pressed = pressedEntry
        pressedEntry = nil
        setPressedTab(nil)
        if let finished = drag {
            commit(finished)
            return
        }
        guard let pressed else { return }
        holdReleasedTab(pressed.id)
        activate(pressed, fromClick: true)
    }

    /// 兜底：鼠标键其实早就放开了却没收到 mouseUp（面板中途被收起之类），
    /// 按住状态不清掉的话自动隐藏和重采会一直停着。拖到一半的不落位，原样弹回。
    func cancelPress() {
        pressedEntry = nil
        setPressedTab(nil)
        endResize()
        guard drag != nil else { return }
        withAnimation(Preferences.shared.animationsEnabled ? TabDrag.settle : nil) { drag = nil }
        refresh()
    }

    // MARK: - 拖分隔线调大小

    /// 条高跟着指针走（同系统 Dock）：停在底部往上拖变大，停在顶部往下拖变大。
    /// 换算成界面缩放（0.8–1.3，Preferences 那边会钳），取到 1% 免得每个像素都重排一次
    /// 缩放取到「条高是整数 pt」：指针每挪 1pt 条高变 1pt，同时尺寸不带零头、不发糊。
    /// 拖动中只改 `LiveScale`（只有悬浮条重算），松手才写回偏好
    private func resize(from start: (mouseY: CGFloat, scale: Double)) {
        let dy = NSEvent.mouseLocation.y - start.mouseY
        let grow = Preferences.shared.dockEdge == .bottom ? dy : -dy
        let base = Double(TTLayout.barBaseHeight)
        let height = (start.scale * base + Double(grow)).rounded()
        let next = min(max(height / base, 0.8), 1.3)
        NSCursor.resizeUpDown.set()
        let current = LiveScale.shared.value ?? Preferences.shared.uiScale
        if abs(next - current) > 0.0001 { LiveScale.shared.value = next }
    }

    private func endResize() {
        guard resizeStart != nil else { return }
        resizeStart = nil
        isResizing = false
        if let final = LiveScale.shared.value {
            // 先写偏好再清临时值：TTLayout.scale 读到的始终是同一个数，不会闪回旧尺寸
            Preferences.shared.uiScale = final
            LiveScale.shared.value = nil
        }
        NSCursor.arrow.set()
    }

    /// 指標下的 App 按鈕 / 快速啟動項（右鍵選單也用它找對象）
    func entry(at point: NSPoint) -> AppEntry? {
        // XP：按鈕區捲動時，捲出可視區的按鈕命中區域會疊到快速啟動 / 通知區上，只認可視區裡的
        let area = tabFrames[Self.xpButtonAreaID]
        for group in groups {
            for entry in group.entries {
                if let rect = tabFrames[entry.id], rect.contains(point),
                   entry.isQuickLaunch || area?.contains(point) != false { return entry }
            }
        }
        return nil
    }

    // MARK: - 拖动排序

    /// 正在拖的标签（视图据此画位移）
    @Published private(set) var drag: TabDrag?

    /// 某个标签此刻该画的水平位移：被拖的跟着指针，其它的给它让出一格
    func dragOffset(for id: String) -> CGFloat {
        drag?.offset(for: id) ?? 0
    }

    /// 这个按钮是不是正被拖着（拖视窗按钮时同一个 App 的几格一起抬起）
    func isDragging(_ id: String) -> Bool {
        drag?.carries(id) ?? false
    }

    /// 松手落位：固定组改 dockPins，运行中组改 runningOrder，然后带动画重排
    private func commit(_ finished: TabDrag) {
        let ids = finished.reorderedIDs
        let prefs = Preferences.shared
        if finished.target != finished.source {
            if finished.groupID == AppCategory.pinned.rawValue {
                // 多屏各屏一条时这条上只有部分固定项：只在它们原来占的位置里换顺序，
                // 不在这条上的固定项原地不动
                var rest = prefs.dockPins
                var pins: [PinnedApp] = []
                for id in ids {
                    if let i = rest.firstIndex(where: { $0.bundleID == id }) { pins.append(rest.remove(at: i)) }
                }
                let moved = Set(pins.map(\.bundleID))
                var next = pins.makeIterator()
                prefs.dockPins = prefs.dockPins.map { moved.contains($0.bundleID) ? (next.next() ?? $0) : $0 }
            } else {
                // 不在条上的（没窗口 / 已隐藏）保留原来的相对顺序，接在后面
                prefs.runningOrder = ids + prefs.runningOrder.filter { !ids.contains($0) }
            }
            TTLog("drag reorder \(finished.groupID): \(ids)")
        }
        withAnimation(prefs.animationsEnabled ? TabDrag.settle : nil) {
            drag = nil
            // 先排好再撤位移：同一个事务里重排，标签从拖动时的位置滑进新格子
            lastSignature = ""
            refresh()
        }
    }

    /// - fromClick: 鼠标点标签（Windows 任务栏语义：前台 App 再点一下 = 最小化）。
    ///   右键菜单等其它入口只管激活。
    ///
    /// 多屏各屏一条时，点的是哪块屏的条，就切到 / 收起这块屏上的窗口（同 Windows 多工作列）。
    func activate(_ entry: AppEntry, fromClick: Bool = false) {
        if entry.isQuickLaunch {
            activateQuickLaunch(entry)
            return
        }
        if let window = entry.window, entry.pid > 0 {
            activateWindow(window, pid: entry.pid, fromClick: fromClick)
            return
        }
        // 合并按钮：点了弹这个 App 的窗口列表挑一扇（同 Vista），不切换也不收起
        if fromClick, entry.mergedCount >= 2, entry.pid > 0 {
            onMergedClick?(entry)
            return
        }
        guard entry.isRunning, entry.pid > 0 else {
            // 固定了但没在运行：点一下 = 启动（同点 Dock 上没有小圆点的图标）
            if let url = entry.bundleURL { launch(url: url, bundleID: entry.appID) }
            return
        }
        let pid = entry.pid
        let region = fromClick ? screenRegion : nil
        guard fromClick, Preferences.shared.clickToMinimize, WindowBridge.isTrusted else {
            if let region, WindowBridge.isTrusted {
                activate(pid, on: region, restore: false)
            } else {
                activatePID(pid)
            }
            return
        }
        // 点前台 App：把它开着的窗口全部最小化；一个开着的都没有（上次点图标收起来了）
        // 就恢复它们再激活。条是不抢焦点的面板，点它不会改变前台 App，这里读到的就是点之前的前台。
        let isFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        guard isFront else {
            if let region {
                activate(pid, on: region, restore: true)
                return
            }
            // 后台 App：照常立刻激活（切换手感不能等 AX），被点图标收进 Dock 的窗口顺手放回来
            activatePID(pid)
            Task.detached(priority: .userInitiated) { WindowBridge.restoreMinimized(pid: pid) }
            return
        }
        // AX 读写可能卡到超时，挪到后台，别卡住鼠标
        Task.detached(priority: .userInitiated) { [weak self] in
            // 前台 App 正在用的窗口在别的屏：这一下是"切到这块屏上的窗口"，不是收起
            // （这块屏上一扇它的窗口都没有就照原来的收起 / 恢复走）
            if let region, !WindowBridge.focusedWindow(pid: pid, isIn: region),
               WindowBridge.raiseWindow(pid: pid, in: region) {
                return
            }
            if WindowBridge.minimizeOpenWindows(pid: pid, in: region) { return }
            WindowBridge.restoreMinimized(pid: pid)
            if let region, WindowBridge.raiseWindow(pid: pid, in: region) { return }
            await self?.activatePID(pid)
        }
    }

    /// 多屏各屏一条：激活 App 并切到这块屏上它最前面的那扇窗口，**其它屏上它的窗口不动**。
    ///
    /// 不走 activatePID：LaunchServices 激活同点 Dock 图标，会把 App 所有窗口一起拉到最前 ——
    /// Chrome 各设定档是同一个进程，主屏点设定档 A，副屏设定档 B 的窗口也跟着跳上来。
    /// 这块屏上一扇它的窗口都没有，才退回激活整个 App。
    /// - restore: 先把上次点图标收进 Dock 的窗口放回来
    private func activate(_ pid: pid_t, on region: ScreenRegion, restore: Bool) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if app.isHidden { app.unhide() }
        // 乐观更新高亮，同 activatePID
        activePID = pid
        noteActive(pid)
        Task.detached(priority: .userInitiated) { [weak self] in
            if restore { WindowBridge.restoreMinimized(pid: pid) }
            if WindowBridge.raiseWindow(pid: pid, in: region) { return }
            await self?.activatePID(pid)
        }
    }

    /// 合并按钮被点了：控制器弹出这个 App 的窗口列表（预览面板）
    var onMergedClick: (@MainActor (AppEntry) -> Void)?

    /// 点视窗按钮：切到这扇窗口（最小化的顺手放回来）；它已经是前台 App 最前面那扇、
    /// 且开着「點選前景 App 最小化視窗」就只收起这一扇（同 Windows 任务栏）
    private func activateWindow(_ w: WindowSample, pid: pid_t, fromClick: Bool) {
        let isFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        let mayMinimize = fromClick && isFront && !w.minimized && Preferences.shared.clickToMinimize
        if let app = NSRunningApplication(processIdentifier: pid), app.isHidden { app.unhide() }
        // 乐观更新高亮，同 activatePID
        activePID = pid
        noteActive(pid)
        // AX 配对 / 提窗会阻塞几百毫秒，挪到后台；做完马上重扫一轮，前台那扇的高亮才跟得上
        Task.detached(priority: .userInitiated) { [weak self] in
            let cgID: UInt32? = w.windowID < 0xF000_0000 ? w.windowID : nil
            if !(mayMinimize && WindowBridge.minimizeIfCurrent(pid: pid, axIndex: nil, frame: w.frame,
                                                               title: w.title, cgID: cgID)) {
                WindowBridge.focusWindow(pid: pid, axIndex: nil, frame: w.frame, title: w.title, cgID: cgID)
            }
            await self?.scanWindows()
        }
    }

    /// 某个 App 的合并例外（右键「視窗按鈕」）：nil / .whenFull = 跟随全局设定
    func groupingOverride(for appID: String) -> TaskbarGrouping? {
        Preferences.shared.groupingOverrides[appID]
    }

    func setGroupingOverride(_ mode: TaskbarGrouping?, for appID: String) {
        var map = Preferences.shared.groupingOverrides
        map[appID] = mode == .whenFull ? nil : mode
        Preferences.shared.groupingOverrides = map
        TTLog("grouping override \(appID) → \(mode?.rawValue ?? "跟隨")")
    }

    /// 这个 App 的按钮上写不写窗口标题（右键「顯示視窗名稱」/ 设置 → Dock 勾选）
    func showsWindowTitle(for appID: String) -> Bool {
        Preferences.shared.windowTitleApps[appID] != nil
    }

    func setShowsWindowTitle(_ on: Bool, for entry: AppEntry) {
        var map = Preferences.shared.windowTitleApps
        map[entry.appID] = on ? entry.name : nil
        Preferences.shared.windowTitleApps = map
    }

    /// 「只在合併按鈕上」时，这个 App 的单窗口按钮要不要也弹预览（右键菜单 / 设置页那张清单）
    func previewsSingleWindow(for appID: String) -> Bool {
        Preferences.shared.previewSingleWindowApps[appID] != nil
    }

    func setPreviewsSingleWindow(_ on: Bool, for entry: AppEntry) {
        var map = Preferences.shared.previewSingleWindowApps
        map[entry.appID] = on ? entry.name : nil
        Preferences.shared.previewSingleWindowApps = map
    }

    /// 关掉视窗按钮那扇窗口（右键菜单）
    func closeWindow(_ entry: AppEntry) {
        guard let w = entry.window, entry.pid > 0 else { return }
        let pid = entry.pid
        Task.detached(priority: .userInitiated) { [weak self] in
            WindowBridge.closeWindow(pid: pid, axIndex: nil, frame: w.frame, title: w.title)
            await self?.scanWindows()
        }
    }

    /// 启动 / 激活一个 .app（开始菜单和没在运行的固定项共用）
    func launch(url: URL, bundleID: String?) {
        if let bundleID { Preferences.shared.noteRecent(bundleID) }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        TTLog("launch \(url.path)")
        // 启动完成后 didLaunchApplication 通知会触发 refresh，小圆点自己会亮
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { TTLog("launch error=\(error)") }
        }
    }

    /// 按 pid 激活（点标签走这条路径）。
    func activatePID(_ pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else {
            return
        }
        if app.isHidden { app.unhide() }

        // 乐观更新：点谁就把高亮挪到谁身上，不用等 1.2s 的兜底轮询
        // 去读 frontmostApplication 回来（读不到时高亮会僵在旧标签上）。
        // 真激活失败也无所谓，下一轮 refresh 会用真实前台值纠正。
        activePID = pid
        noteActive(pid)

        // 走 LaunchServices 路径（等价于点击 Dock 图标）。
        // 裸的 NSRunningApplication.activate() 在 macOS 14+ 从非激活 App 调用常被忽略。
        guard let url = app.bundleURL else {
            forceActivate(app)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { [weak self] _, error in
            DispatchQueue.main.async {
                if error != nil {
                    TTLog("openApplication error=\(String(describing: error)) → fallback AX")
                    self?.forceActivate(app)
                }
            }
        }
    }

    /// 上次记进「最近使用」的前台 App：同一个 App 连着来不重复记
    private var lastActivePID: pid_t = 0

    /// 前台换了（refresh 读到的真实前台 / 主动激活）：记进开始菜单的「最近使用」
    func noteActive(_ pid: pid_t) {
        guard pid > 0, pid != lastActivePID else { return }
        lastActivePID = pid
        if let bid = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
           bid != Bundle.main.bundleIdentifier {
            Preferences.shared.noteRecent(bid)
        }
    }

    /// 兜底：AX frontmost + activate()
    private func forceActivate(_ app: NSRunningApplication) {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.2)
        AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        app.activate()
    }

    /// 退出 App（右键菜单）。先礼貌 terminate，5 秒后还在就强杀。
    func terminate(_ entry: AppEntry) {
        terminate(pid: entry.pid, name: entry.name)
    }

    func terminate(pid: pid_t, name: String) {
        guard pid > 0, let app = NSRunningApplication(processIdentifier: pid) else { return }
        TTLog("terminate \(name) pid=\(pid)")
        app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            if let still = NSRunningApplication(processIdentifier: pid), !still.isTerminated {
                TTLog("terminate timeout → forceTerminate \(name)")
                still.forceTerminate()
            }
        }
    }

    /// 从标签里隐藏 App（右键菜单）。只记 bundle id，collect() 会过滤掉；
    /// 释放入口在设置 → 悬浮条 → 已隐藏的 App。
    func hide(_ entry: AppEntry) {
        let bid = entry.appID
        // 没有 bundle id 的进程（路径/pid 兜底 key）存不下稳定标识，隐藏不了
        guard !bid.contains("/"), !bid.hasPrefix("pid-") else {
            TTLog("hide skipped: no bundle id for \(entry.name)")
            return
        }
        var hidden = Preferences.shared.hiddenApps
        hidden[bid] = entry.name
        Preferences.shared.hiddenApps = hidden
        TTLog("hide \(entry.name) (\(bid))")
    }

    // MARK: - 固定（任务栏 / 开始菜单）

    /// 能不能固定：得有稳定的 bundle id 和 .app 路径（同 hide 的判断）
    private func pinnedApp(for entry: AppEntry) -> PinnedApp? {
        let bid = entry.appID
        guard !bid.contains("/"), !bid.hasPrefix("pid-"),
              let url = entry.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid)
        else {
            TTLog("pin skipped: no bundle id / url for \(entry.name)")
            return nil
        }
        return PinnedApp(bundleID: bid, path: url.path, name: entry.name)
    }

    func isDockPinned(_ id: String) -> Bool {
        Preferences.shared.dockPins.contains { $0.bundleID == id }
    }

    func isStartPinned(_ id: String) -> Bool {
        Preferences.shared.startPins.contains { $0.bundleID == id }
    }

    func pinToDock(_ entry: AppEntry) {
        guard let pin = pinnedApp(for: entry) else { return }
        pinToDock(pin)
    }

    func pinToDock(_ pin: PinnedApp) {
        let prefs = Preferences.shared
        guard !isDockPinned(pin.bundleID) else { return }
        // 固定 = 明确要它在条上，顺手从「已隐藏」里放出来
        if prefs.hiddenApps[pin.bundleID] != nil {
            var hidden = prefs.hiddenApps
            hidden.removeValue(forKey: pin.bundleID)
            prefs.hiddenApps = hidden
        }
        prefs.dockPins.append(pin)
        TTLog("pinToDock \(pin.name)")
        refresh()
    }

    func unpinFromDock(_ id: String) {
        Preferences.shared.dockPins.removeAll { $0.bundleID == id }
        refresh()
    }

    /// 固定项左右挪一格（右键「向左移 / 向右移」、设置里的上下箭头）
    func moveDockPin(_ id: String, by offset: Int) {
        var pins = Preferences.shared.dockPins
        guard let i = pins.firstIndex(where: { $0.bundleID == id }) else { return }
        let j = i + offset
        guard pins.indices.contains(j) else { return }
        pins.swapAt(i, j)
        Preferences.shared.dockPins = pins
        refresh()
    }

    func pinToStart(_ entry: AppEntry) {
        guard let pin = pinnedApp(for: entry) else { return }
        pinToStart(pin)
    }

    func pinToStart(_ pin: PinnedApp) {
        guard !isStartPinned(pin.bundleID) else { return }
        Preferences.shared.startPins.append(pin)
    }

    func unpinFromStart(_ id: String) {
        Preferences.shared.startPins.removeAll { $0.bundleID == id }
    }

    /// 已固定网格里文件夹格子的 key
    nonisolated static func startFolderKey(_ id: UUID) -> String { "folder:\(id.uuidString)" }

    /// 已固定网格的统一顺序：App 格是 bundle id，文件夹格是 `startFolderKey`。
    ///
    /// `startOrder` 只决定「第几格是文件夹、第几格是 App」，App 格按 `startPins` 的顺序依次填 ——
    /// 这样设置里给固定项排序照样生效。没记进顺序的新固定项 / 新文件夹排在最后。
    func startGridKeys() -> [String] {
        let prefs = Preferences.shared
        let pinIDs = prefs.startPins.map(\.bundleID)
        let folderKeys = prefs.startFolders.map { Self.startFolderKey($0.id) }
        let live = Set(pinIDs).union(folderKeys)
        let folderSet = Set(folderKeys)

        var seen = Set<String>()
        var slots: [String] = []
        for key in prefs.startOrder + pinIDs + folderKeys where live.contains(key) && !seen.contains(key) {
            seen.insert(key)
            slots.append(key)
        }
        var pins = pinIDs.makeIterator()
        return slots.map { folderSet.contains($0) ? $0 : (pins.next() ?? $0) }
    }

    /// 已固定网格里拖动排序（App 和文件夹混排）：把 `key` 挪到 `targetKey` 所在的位置
    func moveStartGridItem(_ key: String, to targetKey: String) {
        var keys = startGridKeys()
        guard key != targetKey,
              let i = keys.firstIndex(of: key),
              let j = keys.firstIndex(of: targetKey) else { return }
        keys.insert(keys.remove(at: i), at: j)
        let prefs = Preferences.shared
        prefs.startOrder = keys
        // startPins 跟着排成同样的相对顺序（设置页的列表也就一致了）
        let rank = Dictionary(keys.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        prefs.startPins.sort { (rank[$0.bundleID] ?? .max) < (rank[$1.bundleID] ?? .max) }
    }

    // MARK: - 开始菜单文件夹

    /// 新建文件夹（可顺手放进一个 App），返回它的 id。名字重了就加序号：新資料夾 2、3…
    @discardableResult
    func createStartFolder(with pin: PinnedApp? = nil) -> UUID {
        let names = Set(Preferences.shared.startFolders.map(\.name))
        var name = "新資料夾"
        var n = 2
        while names.contains(name) { name = "新資料夾 \(n)"; n += 1 }
        let folder = StartFolder(name: name, apps: pin.map { [$0] } ?? [])
        Preferences.shared.startFolders.append(folder)
        return folder.id
    }

    func deleteStartFolder(_ folderID: UUID) {
        let prefs = Preferences.shared
        prefs.startFolders.removeAll { $0.id == folderID }
        // 工作列上对应的资料夹小工具一起拿掉，不留点了没反应的空壳
        prefs.taskbarWidgets = TaskbarWidgetList.pruned(prefs.taskbarWidgets,
                                                        existingFolders: Set(prefs.startFolders.map(\.id)))
    }

    /// 指针落在哪颗小工具的哪一块：先比正在播放两端的上一首 / 下一首，没中才算整颗
    func widgetHit(at point: NSPoint) -> (TaskbarWidget, WidgetPart)? {
        for widget in Preferences.shared.taskbarWidgets {
            if tabFrames[widget.prevHitID]?.contains(point) == true { return (widget, .previous) }
            if tabFrames[widget.nextHitID]?.contains(point) == true { return (widget, .next) }
        }
        for widget in Preferences.shared.taskbarWidgets where tabFrames[widget.hitID]?.contains(point) == true {
            return (widget, .main)
        }
        return nil
    }

    // MARK: 工作列小工具（改完偏好，TabBarController 订阅 `taskbarWidgets` 重排）

    func addTaskbarWidget(_ kind: TaskbarWidget.Kind, slot: TaskbarWidgetSlot) {
        let prefs = Preferences.shared
        guard TaskbarWidgetList.canAdd(kind, to: prefs.taskbarWidgets) else { return }
        prefs.taskbarWidgets.append(TaskbarWidget(kind: kind, slot: slot))
    }

    func moveTaskbarWidget(_ id: UUID, to slot: TaskbarWidgetSlot) {
        let prefs = Preferences.shared
        prefs.taskbarWidgets = TaskbarWidgetList.moving(id, to: slot, in: prefs.taskbarWidgets)
    }

    func shiftTaskbarWidget(_ id: UUID, by offset: Int) {
        let prefs = Preferences.shared
        prefs.taskbarWidgets = TaskbarWidgetList.shifting(id, by: offset, in: prefs.taskbarWidgets)
    }

    func removeTaskbarWidget(_ id: UUID) {
        Preferences.shared.taskbarWidgets.removeAll { $0.id == id }
    }

    func renameStartFolder(_ folderID: UUID, to name: String) {
        guard let i = Preferences.shared.startFolders.firstIndex(where: { $0.id == folderID }) else { return }
        Preferences.shared.startFolders[i].name = name
    }

    func folderContains(_ folderID: UUID, _ id: String) -> Bool {
        Preferences.shared.startFolders.first { $0.id == folderID }?.apps.contains { $0.bundleID == id } ?? false
    }

    func addToStartFolder(_ folderID: UUID, _ pin: PinnedApp) {
        guard let i = Preferences.shared.startFolders.firstIndex(where: { $0.id == folderID }),
              !Preferences.shared.startFolders[i].apps.contains(where: { $0.bundleID == pin.bundleID })
        else { return }
        Preferences.shared.startFolders[i].apps.append(pin)
    }

    func removeFromStartFolder(_ folderID: UUID, _ id: String) {
        guard let i = Preferences.shared.startFolders.firstIndex(where: { $0.id == folderID }) else { return }
        Preferences.shared.startFolders[i].apps.removeAll { $0.bundleID == id }
    }

    /// 文件夹里拖动排序：把 `id` 挪到 `targetID` 所在的位置
    func moveInStartFolder(_ folderID: UUID, _ id: String, to targetID: String) {
        guard let f = Preferences.shared.startFolders.firstIndex(where: { $0.id == folderID }) else { return }
        var apps = Preferences.shared.startFolders[f].apps
        guard id != targetID,
              let i = apps.firstIndex(where: { $0.bundleID == id }),
              let j = apps.firstIndex(where: { $0.bundleID == targetID }) else { return }
        apps.insert(apps.remove(at: i), at: j)
        Preferences.shared.startFolders[f].apps = apps
    }

    // MARK: - Sizing

    /// 面板理想宽度（首帧兜底）：内容实测 + 内边距，上限交给控制器按屏幕裁。
    /// 内容宽度上报到位后就以实测为准。
    var preferredWidth: CGFloat {
        let prefs = Preferences.shared
        if groups.isEmpty {
            // 只剩条外的东西（开始 / 搜索圆、小工具）：一颗接一颗，最外那道缝不留
            let widgets = TaskbarWidgets.current(hasTabs: false)
            let total = TTLayout.leftOuterWidth(widgets) + TTLayout.rightOuterWidth(widgets)
            return total > 0 ? total - TTLayout.detachedStartGap : 0
        }
        let widgets = TaskbarWidgets.current(hasTabs: true)
        // 实测只量滚动内容里的标签：条外的圆、小工具和条内两端的小工具另外加
        let outside = TTLayout.leftOuterWidth(widgets) + TTLayout.rightOuterWidth(widgets)
            + TTLayout.innerWidth(widgets)
        // 实测宽度是按量的那一刻的缩放量的；拖分隔线调大小时缩放每拍都在变，
        // 先按比例估一个，实测值下一拍就到 —— 不然条宽总慢一拍，一抽一抽的
        // 拆出去的开始 / 搜索按钮不在量的内容里，另外加上
        guard contentWidth <= 1 else {
            return (contentWidth * TTLayout.scale / contentWidthScale).rounded(.up) + outside
        }
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let iconOnly = prefs.iconOnly
        let gap = prefs.tabGap
        // 24 = 左右内边距；条外 / 条内两端的东西最后按缩放后的宽另外加
        var total: CGFloat = 24
        for (index, group) in groups.enumerated() {
            if index > 0 { total += prefs.groupGap }
            for entry in group.entries {
                if iconOnly {
                    total += 36 + 12 + 2
                } else if entry.buttonWidth > 0 {
                    total += entry.buttonWidth + 2 + gap
                } else {
                    let textWidth = min((entry.displayName as NSString).size(withAttributes: [.font: font]).width, 108)
                    total += 18 + 6 + ceil(textWidth) + 18 + 2 + gap
                }
            }
        }
        return total * TTLayout.scale + outside
    }
}

/// 一次拖动排序的状态。开拖那一刻把同组标签的位置拍个快照，之后全按快照算 ——
/// 拖动中标签带着位移，实时上报的命中区域会跟着动，拿它算落点会自己追自己。
/// 只在组内排：固定组和运行中组之间不互相拖（跨组 = 固定 / 取消固定，交给右键菜单）。
///
/// 排序以 App 为单位：同一个 App 展开成的几个视窗按钮是相邻的一整块，拖其中哪个都是整块一起走，
/// 下面的 id / ids 都是 App 的 bundle id（`appID`），每块的位置是它几个按钮的并集。
struct TabDrag: Equatable {
    let id: String
    let groupID: String
    /// 同组各块（App）开拖时的顺序与位置（窗口坐标，原点上左）
    let ids: [String]
    let frames: [CGRect]
    /// 按钮 id → 它属于哪块（App）
    let unitOf: [String: String]
    let source: Int
    let startX: CGFloat
    /// 被拖标签跟着指针的位移（已夹在组的两端之内）
    private(set) var dx: CGFloat = 0
    /// 松手会落到的下标
    private(set) var target: Int

    /// 让位 / 落位共用一条弹簧：重排时布局位移和 offset 归零同步走，被让位的标签才不会抖
    static let settle = Animation.spring(response: 0.26, dampingFraction: 0.82)

    init?(entry: AppEntry, startX: CGFloat, groups: [AppGroup], frames: [String: CGRect]) {
        guard let group = groups.first(where: { $0.entries.contains { $0.id == entry.id } }) else { return nil }
        var ids: [String] = []
        var rects: [CGRect] = []
        var unitOf: [String: String] = [:]
        for e in group.entries {
            guard let rect = frames[e.id] else { return nil }
            unitOf[e.id] = e.appID
            if ids.last == e.appID {
                rects[rects.count - 1] = rects[rects.count - 1].union(rect)
            } else {
                ids.append(e.appID)
                rects.append(rect)
            }
        }
        guard let source = ids.firstIndex(of: entry.appID) else { return nil }
        self.id = entry.appID
        self.groupID = group.id
        self.ids = ids
        self.frames = rects
        self.unitOf = unitOf
        self.source = source
        self.startX = startX
        self.target = source
    }

    /// 被拖标签占的一格（自身宽度 + 到邻居的间隙 / 分隔线）：其它标签让位就挪这么多
    var step: CGFloat {
        let f = frames[source]
        if source + 1 < frames.count { return frames[source + 1].minX - f.minX }
        if source > 0 { return f.maxX - frames[source - 1].maxX }
        return f.width
    }

    mutating func move(to x: CGFloat) {
        guard let first = frames.first, let last = frames.last else { return }
        let f = frames[source]
        dx = min(max(x - startX, first.minX - f.minX), last.maxX - f.maxX)
        // 落点 = 被拖标签的前沿越过了几个邻居的中线（往右看右边沿，往左看左边沿）。
        // 不能拿中心比：位移夹在组两端之内，宽标签拖到头中心也过不了窄标签的中线，到不了末位。
        let passedRight = frames.indices.filter { $0 > source && f.maxX + dx > frames[$0].midX }.count
        let passedLeft = frames.indices.filter { $0 < source && f.minX + dx < frames[$0].midX }.count
        target = source + passedRight - passedLeft
    }

    /// 这个按钮在不在被拖的那块里
    func carries(_ entryID: String) -> Bool { unitOf[entryID] == id }

    /// 按钮（entry id）此刻的位移：被拖那块里的都跟着指针，其它块让位
    func offset(for entryID: String) -> CGFloat {
        guard let unit = unitOf[entryID] else { return 0 }
        if unit == self.id { return dx }
        guard let i = ids.firstIndex(of: unit) else { return 0 }
        if source < i && i <= target { return -step }
        if target <= i && i < source { return step }
        return 0
    }

    var reorderedIDs: [String] {
        var result = ids
        result.remove(at: source)
        result.insert(id, at: target)
        return result
    }
}

// MARK: - XP 版：快速啟動 + 按鈕區

extension AppEntry {
    /// 快速啟動列上的捷徑（id 帶 `AppCatalog.quickLaunchPrefix`）。`appID` 仍是 bundle id
    var isQuickLaunch: Bool { id.hasPrefix(AppCatalog.quickLaunchPrefix) }
}

extension AppCatalog {
    /// 快速啟動項的 id 前綴：同一個 App 固定了又在跑時，快速啟動圖示和按鈕區的按鈕各有一個
    /// 命中區域（`tabFrames` 的 key），不能撞
    nonisolated static let quickLaunchPrefix = "ql:"
    /// 按鈕區可視範圍（捲動的那段）在命中區域表裡的保留 id：只拿來夾按鈕的命中，本身不可點
    nonisolated static let xpButtonAreaID = "__xp_buttons__"

    /// 快速啟動項：只當捷徑，不帶執行狀態（pid 0、isRunning false）——
    /// 在跑的固定 App 另外以視窗按鈕出現在按鈕區，提醒 / 預覽 / 前台高亮都歸那邊。
    /// `owner` 設成 bundle id，`appID` 照舊是 bundle id（拖曳寫 dockPins、右鍵取消固定都不用改）
    func quickLaunchEntry(for pin: PinnedApp, live: AppEntry?) -> AppEntry {
        let url = resolvedURL(for: pin) ?? live?.bundleURL
        var entry = AppEntry(id: Self.quickLaunchPrefix + pin.bundleID, pid: 0,
                             name: live?.name ?? url.flatMap { AppNames.localized(url: $0) } ?? pin.name,
                             icon: live?.icon ?? icon(forPin: pin, url: url),
                             category: .pinned, bundleURL: url, isRunning: false, isPinned: true)
        entry.owner = pin.bundleID
        return entry
    }

    /// 點快速啟動圖示：同點 Dock 圖示 —— 在跑就叫到前面（沒視窗會開一扇），沒在跑就啟動。
    /// 不走按鈕區的「點前景 App 最小化」
    func activateQuickLaunch(_ entry: AppEntry) {
        guard let url = entry.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.appID)
        else {
            TTLog("quickLaunch \(entry.appID): 找不到 .app")
            return
        }
        launch(url: url, bundleID: entry.appID)
    }

    /// XP 版的展開：快速啟動組原樣返回（不展開視窗）；按鈕區那組照 XP 演算法展開
    /// （先等寬縮窄、縮到最小才合併，見 `TaskbarLayout.expandXP`）。
    /// 沒有輔助使用權限拿不到單扇視窗：每個 App 一顆按鈕，寬度照樣算
    func expandXPWindows(_ base: [AppGroup], backgroundCount: Int) -> [AppGroup] {
        let prefs = Preferences.shared
        let overrides = prefs.groupingOverrides
        let scope = screenScope
        let byPID = WindowBridge.isTrusted ? WindowPresence.shared.windowsByPID : [:]
        let quickLaunchCount = base.first { $0.category == .pinned }?.entries.count ?? 0
        let available = xpAvailableWidth(quickLaunchCount: quickLaunchCount, backgroundCount: backgroundCount)
        // 各 App 這塊屏上的「前台那扇」：同 expandWindows
        var front: [pid_t: CGWindowID] = [:]
        return base.map { g in
            guard g.category != .pinned else { return g }
            let slots = g.entries.map { e -> TaskbarLayout.Slot in
                let override = overrides[e.appID]
                guard e.isRunning, e.pid > 0, let placed = byPID[e.pid] else {
                    return TaskbarLayout.Slot(app: e, windows: [], override: override)
                }
                let here = placed.filter { scope == nil || $0.display == scope!.displayID }.map(\.window)
                front[e.pid] = (here.first { $0.focused && !$0.minimized }
                                ?? here.first { !$0.minimized })?.windowID
                return TaskbarLayout.Slot(app: e, windows: TaskbarLayout.ordered(here), override: override)
            }
            let entries = TaskbarLayout.expandXP(slots, grouping: prefs.taskbarGrouping, available: available)
            return AppGroup(id: g.id, category: g.category, entries: entries.map { e in
                guard let w = e.window else { return e }
                var copy = e
                copy.isFrontWindow = front[e.pid] == w.windowID
                return copy
            })
        }
    }

    // MARK: 需要注意的閃爍起點

    /// 換一份需要注意的按鈕：先維護 `attentionStart` 再發布 `attentionTabIDs`
    func setAttentionTabs(_ tabs: Set<String>) {
        let next = Self.nextAttentionStart(attentionStart, ids: tabs, now: Date())
        if next != attentionStart {
            for (id, t) in next where attentionStart[id] == nil { TTLog("attentionStart \(id) 起點 \(t.timeIntervalSince1970)") }
            for id in attentionStart.keys where next[id] == nil { TTLog("attentionStart \(id) 清除") }
            attentionStart = next
        }
        if tabs != attentionTabIDs { attentionTabIDs = tabs }
    }

    /// 新進來的記現在、還在的保留原時間、離開的刪掉（純函數，`--test-pins` 驗）
    nonisolated static func nextAttentionStart(_ previous: [String: Date], ids: Set<String>,
                                               now: Date) -> [String: Date] {
        var next: [String: Date] = [:]
        for id in ids { next[id] = previous[id] ?? now }
        return next
    }

    /// 按鈕區可用寬（未縮放的 pt）= 條上限寬 − 開始鈕 − 快速啟動列 − 快速啟動後面的小工具 − 通知區 − 條兩端
    func xpAvailableWidth(quickLaunchCount: Int, backgroundCount: Int) -> CGFloat {
        let scale = max(TTLayout.scale, 0.1)
        return maxBarWidth / scale - XPValues.startButtonWidth
            - Self.xpQuickLaunchWidth(itemCount: quickLaunchCount) - xpLeadingWidgetsWidth
            - xpTrayWidth(backgroundCount: backgroundCount) - XPValues.barSidePadding
    }

    /// 快速啟動列寬（未縮放）= 項數 × 格寬 + 尾端網頁搜尋鈕一格（設定關掉搜尋鈕就不算）+ 左右留白
    /// （左右留白一律算：沒有快速啟動項時就是開始鈕和按鈕區之間的縫）
    nonisolated static func xpQuickLaunchWidth(itemCount: Int, webSearch: Bool) -> CGFloat {
        CGFloat(itemCount + (webSearch ? 1 : 0)) * XPValues.quickLaunchCellWidth + XPValues.quickLaunchPadding * 2
    }

    static func xpQuickLaunchWidth(itemCount: Int) -> CGFloat {
        xpQuickLaunchWidth(itemCount: itemCount, webSearch: Preferences.shared.showWebSearchButton)
    }

    /// 這條快速啟動列的寬（未縮放），供工作列畫面 / 控制器算可用寬
    var xpQuickLaunchWidth: CGFloat {
        Self.xpQuickLaunchWidth(itemCount: groups.first { $0.category == .pinned }?.entries.count ?? 0)
    }

    /// 某一區（快速啟動後面 / 通知區）要畫的小工具，畫面與估寬共用這一份
    static func xpWidgets(in zone: XPWidgetZone) -> [TaskbarWidget] {
        XPTrayLayout.widgets(TaskbarWidgets.current(hasTabs: true), in: zone)
    }

    /// 一區小工具佔的寬（未縮放）：每顆估寬 + 後面一道 `trayIconSpacing`
    static func xpWidgetsWidth(_ widgets: [TaskbarWidget]) -> CGFloat {
        widgets.reduce(0) { $0 + TaskbarWidgets.baseWidth($1) + XPValues.trayIconSpacing }
    }

    /// 快速啟動列後面的小工具（主版「開始按鈕左邊」「開始與搜尋之間」「搜尋右邊」「工作列開頭」四格）佔的寬
    var xpLeadingWidgetsWidth: CGFloat { Self.xpWidgetsWidth(Self.xpWidgets(in: .afterQuickLaunch)) }

    /// 通知區寬（未縮放）：左緣兩條線 + 左右內距 + « 鈕（有背景 App 時）+ 展開的背景 App 圖示
    /// + 通知區小工具（主版「工作列結尾」「工作列右邊」）+ 時鐘。畫法見 `XPTray`，兩邊要一起改
    var xpTrayWidth: CGFloat { xpTrayWidth(backgroundCount: backgroundApps.count) }

    func xpTrayWidth(backgroundCount: Int) -> CGFloat {
        let step = XPValues.trayIconSize + XPValues.trayIconSpacing
        let chevron = backgroundCount > 0 ? XPValues.trayChevronSize + XPValues.trayIconSpacing : 0
        let icons = trayExpanded ? CGFloat(backgroundCount) * step : 0
        return XPValues.trayBasePadding + chevron + icons
            + Self.xpWidgetsWidth(Self.xpWidgets(in: .tray)) + Self.xpClockWidth
    }

    /// 時鐘估寬：最寬的「下午 00:00」用畫的那個字型（Tahoma 11 + 中文 cascade）量
    static var xpClockWidth: CGFloat {
        let font = XPFont.nsFont(family: XPValues.latinFontFamily, size: XPValues.uiFontSize, bold: false)
        return ceil(("下午 00:00" as NSString).size(withAttributes: [.font: font]).width)
    }

    // MARK: 通知區（« 背景 App、時鐘）

    /// 通知區 « 鈕、時鐘在命中區域表裡的保留 id；背景 App 圖示是 `bg:<pid>`
    nonisolated static let trayChevronID = "__xp_tray__"
    nonisolated static let clockID = "__xp_clock__"
    nonisolated static let backgroundPrefix = "bg:"
    nonisolated static func backgroundID(_ pid: pid_t) -> String { backgroundPrefix + "\(pid)" }

    /// 指標下的背景 App 圖示（« 展開時才有命中區域）
    func backgroundEntry(at point: NSPoint) -> AppEntry? {
        guard trayExpanded else { return nil }
        return backgroundApps.first { tabFrames[Self.backgroundID($0.pid)]?.contains(point) == true }
    }

    /// 通知區的按下：« → 展開 / 收合；背景 App 圖示 → 叫到前面；時鐘單擊不做事、雙擊開「日期與時間」。
    /// 命中就吃掉這次按下（回 true）
    func handleTrayPress(at point: NSPoint) -> Bool {
        if !backgroundApps.isEmpty, tabFrames[Self.trayChevronID]?.contains(point) == true {
            setPressedTab(Self.trayChevronID)
            host?.toggleTray()
            return true
        }
        if let bg = backgroundEntry(at: point) {
            TTLog("tray 背景 App \(bg.appID) pid=\(bg.pid) → activatePID")
            activatePID(bg.pid)
            return true
        }
        if tabFrames[Self.clockID]?.contains(point) == true {
            if NSApp.currentEvent?.clickCount == 2 {
                TTLog("tray 時鐘雙擊 → 日期與時間")
                if let url = URL(string: "x-apple.systempreferences:com.apple.Date-Time-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
            return true
        }
        return false
    }

    /// 調試自檢（`--test-pins`）：通知區估寬（`xpTrayWidth`）和畫出來的命中區域對得上
    func diagnoseXPTray() {
        let scale = TTLayout.scale
        let ids = tabFrames.keys.filter {
            $0 == Self.trayChevronID || $0 == Self.clockID || $0.hasPrefix(Self.backgroundPrefix)
        } + Self.xpWidgets(in: .tray).map(\.hitID)
        TTLog("自檢 XP 通知區：條寬 \(barWidth)、估寬 \(xpTrayWidth)×\(scale)、展開 \(trayExpanded)、"
              + "背景 App \(backgroundApps.map(\.appID))")
        guard let area = tabFrames[Self.xpButtonAreaID], let clock = tabFrames[Self.clockID] else {
            TTLog("  trayFramesReported：缺按鈕區或時鐘的命中區域 → FAIL")
            return
        }
        // 按鈕區右緣就是通知區左緣：條寬 − 估寬（取到半 pt）
        let edgeOK = abs(area.maxX - (barWidth - xpTrayWidth * scale)) <= 1
        TTLog("  trayStartsWhereButtonsEnd：按鈕區右緣 \(area.maxX) → \(edgeOK ? "PASS" : "FAIL")")
        let clockOK = abs(clock.maxX + TTLayout.s(XPValues.traySidePadding) - barWidth) <= 1.5
        TTLog("  clockEndsAtRightPadding：時鐘右緣 \(clock.maxX) → \(clockOK ? "PASS" : "FAIL")")
        // 通知區裡每個東西都落在通知區（左緣兩條線之後）裡，沒被擠出左邊
        let inside = ids.allSatisfy { (tabFrames[$0]?.minX ?? -1) >= area.maxX + XPValues.trayEdgeWidth - 0.5 }
        TTLog("  trayItemsFitInside \(ids.count) 個 → \(inside ? "PASS" : "FAIL")")
        let chevronOK = backgroundApps.isEmpty == (tabFrames[Self.trayChevronID] == nil)
        let bgOK = backgroundApps.allSatisfy { (tabFrames[Self.backgroundID($0.pid)] != nil) == trayExpanded }
        TTLog("  chevronOnlyWithBackgroundApps → \(chevronOK ? "PASS" : "FAIL")；"
              + "backgroundIconsFollowExpanded → \(bgOK ? "PASS" : "FAIL")")
    }

    /// 調試自檢（`--test-pins`）：閃爍起點在需要注意期間不被 refresh 重設
    func diagnoseXPAttention() {
        // 1. 純函數
        let t0 = Date(timeIntervalSince1970: 1_000_000), t1 = t0.addingTimeInterval(1), t2 = t0.addingTimeInterval(2)
        let a = Self.nextAttentionStart([:], ids: ["A"], now: t0)
        let b = Self.nextAttentionStart(a, ids: ["A", "B"], now: t1)
        let c = Self.nextAttentionStart(b, ids: ["B"], now: t2)
        let pureOK = b["A"] == t0 && b["B"] == t1 && c["A"] == nil && c["B"] == t1
        TTLog("自檢 XP 閃爍：nextAttentionStart 新進記時、留著不變、離開刪除 → \(pureOK ? "PASS" : "FAIL")")

        // 2. 實際走 refresh：借一個在跑、不在前台的按鈕當「需要注意」，連續兩次 refresh 起點不變，解除後刪掉
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        guard let target = groups.first(where: { $0.category == .other })?.entries
                .first(where: { $0.pid > 0 && $0.pid != front }) else {
            TTLog("  flashStartIsKeptWhileAttentionPersists：按鈕區沒有不在前台的 App → SKIP")
            return
        }
        let saved = attentionPIDs
        updateAttention(saved.union([target.pid]))
        guard let id = attentionTabIDs.first(where: { id in
            groups.flatMap(\.entries).contains { $0.id == id && $0.pid == target.pid }
        }), let first = attentionStart[id] else {
            TTLog("  flashStartIsKeptWhileAttentionPersists：\(target.appID) 沒進 attentionTabIDs → FAIL")
            updateAttention(saved)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.lastSignature = ""
            self.refresh()
            let second = self.attentionStart[id]
            self.refresh()
            let third = self.attentionStart[id]
            let kept = second == first && third == first && self.attentionTabIDs.contains(id)
            TTLog("  flashStartIsKeptWhileAttentionPersists \(id)：起點 \(first.timeIntervalSince1970)，"
                  + "兩次 refresh 後 \(second?.timeIntervalSince1970 ?? -1) / \(third?.timeIntervalSince1970 ?? -1)"
                  + " → \(kept ? "PASS" : "FAIL")")
            self.updateAttention(saved)
            let cleared = self.attentionStart[id] == nil && !self.attentionTabIDs.contains(id)
            TTLog("  flashStartClearedWhenAttentionEnds \(id) → \(cleared ? "PASS" : "FAIL")")
        }
    }

    /// 調試自檢（`--test-pins`）：XP 分組的三件事寫進日誌
    func diagnoseXPGrouping() {
        lastSignature = ""
        refresh()
        let quick = groups.first { $0.category == .pinned }?.entries ?? []
        let buttons = groups.first { $0.category == .other }?.entries ?? []
        TTLog("自檢 XP 分組：quickLaunch \(quick.map(\.id))")
        TTLog("  expandXP 按鈕區（可用 \(Int(xpAvailableWidth(quickLaunchCount: quick.count, backgroundCount: backgroundApps.count)))，"
              + "快速啟動 \(Int(xpQuickLaunchWidth))，通知區 \(Int(xpTrayWidth))）："
              + buttons.map { "\($0.id)@\(Int($0.buttonWidth))" + ($0.mergedCount > 0 ? "×\($0.mergedCount)" : "") }
                .joined(separator: " "))

        // 1. 固定且在跑的 App：快速啟動 id 帶 ql:、按鈕區不帶，命中區域各自命中自己
        func mid(_ r: CGRect?) -> NSPoint? { r.map { NSPoint(x: $0.midX, y: $0.midY) } }
        let buttonApps = Set(buttons.map(\.appID))
        let both = quick.filter { buttonApps.contains($0.appID) }
        if both.isEmpty {
            TTLog("  quickLaunchIDsAreDistinct：沒有「固定且在按鈕區」的 App，無從比對 → SKIP")
        }
        for q in both {
            let bs = buttons.filter { $0.appID == q.appID }
            let idsOK = q.id == Self.quickLaunchPrefix + q.appID && q.isQuickLaunch
                && bs.allSatisfy { !$0.isQuickLaunch && $0.id != q.id }
            let qHit = mid(tabFrames[q.id]).flatMap { entry(at: $0) }
            let bHits = bs.map { b in mid(tabFrames[b.id]).flatMap { entry(at: $0) }?.id }
            let framesOK = tabFrames[q.id] != nil && qHit?.id == q.id
                && zip(bs, bHits).allSatisfy { $0.id == $1 }
            TTLog("  quickLaunchIDsAreDistinct \(q.appID)：快速啟動 \(q.id) 命中 \(qHit?.id ?? "nil")"
                  + "（isQuickLaunch=\(qHit?.isQuickLaunch == true) → 啟動 / 叫到前面），"
                  + "按鈕區 \(bs.map(\.id)) 命中 \(bHits.map { $0 ?? "nil" })"
                  + "（window=\(bs.allSatisfy { $0.window != nil || $0.mergedCount > 0 })）"
                  + " → \(idsOK && framesOK ? "PASS" : "FAIL")")
        }

        // 2. 按鈕區含在跑的固定 App，照開啟時間排（沒有拖過的話）
        var units: [AppEntry] = []
        for b in buttons where units.last?.appID != b.appID { units.append(b) }
        let pinnedRunning = units.filter(\.isPinned).map(\.appID)
        let expectPinned = Set(quick.map(\.appID)).intersection(Set(collectRunning().map(\.id)))
        let orderOK = sorted(units).map(\.appID) == units.map(\.appID)
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        TTLog("  quickLaunch 按鈕區含在跑的固定 App：\(pinnedRunning)（固定且在跑 \(expectPinned.sorted())）；"
              + "順序 \(units.map { "\($0.name)@\($0.launchDate.map(df.string) ?? "?")" })"
              + "（runningOrder \(Preferences.shared.runningOrder)）→ \(orderOK && !pinnedRunning.isEmpty ? "PASS" : "FAIL")")

        // 3. expandXP 樣例：3 個 App、視窗 1 / 4 / 2、可用 300 → 合併 4 扇的那格、寬 72
        let icon = NSImage()
        func app(_ id: String, _ pid: pid_t) -> AppEntry { AppEntry(id: id, pid: pid, name: id, icon: icon, category: .other) }
        func wins(_ ids: [CGWindowID]) -> [WindowSample] {
            ids.map { WindowSample(windowID: $0, frame: .zero, title: "w\($0)", minimized: false) }
        }
        let sample = [TaskbarLayout.Slot(app: app("A", 1), windows: wins([1])),
                      TaskbarLayout.Slot(app: app("B", 2), windows: wins([2, 3, 4, 5])),
                      TaskbarLayout.Slot(app: app("C", 3), windows: wins([6, 7]))]
        func show(_ g: TaskbarGrouping, _ available: CGFloat, _ slots: [TaskbarLayout.Slot] = sample) -> String {
            TaskbarLayout.expandXP(slots, grouping: g, available: available).map { e in
                (e.mergedCount > 0 ? "\(e.appID)×\(e.mergedCount)" : e.window.map { "\(e.appID)#\($0.windowID)" } ?? e.appID)
                    + "@\(Int(e.buttonWidth))"
            }.joined(separator: " ")
        }
        let got = show(.whenFull, 300)
        let want = "A#1@72 B×4@72 C#6@72 C#7@72"
        TTLog("  expandXP 擠滿才合併 可用 300：\(got)（期望 \(want)）→ \(got == want ? "PASS" : "FAIL")")
        TTLog("  expandXP 擠滿才合併 可用 2000：\(show(.whenFull, 2000))（期望 7 顆全展開 @160）")
        TTLog("  expandXP 永不合併 可用 300：\(show(.never, 300))（期望 7 顆全展開 @60，交給捲動）")
        TTLog("  expandXP 依 App 合併 可用 300：\(show(.always, 300))（期望 A B C @98）")
        let withOverrides = [TaskbarLayout.Slot(app: app("A", 1), windows: wins([1])),
                             TaskbarLayout.Slot(app: app("B", 2), windows: wins([2, 3, 4, 5]), override: .never),
                             TaskbarLayout.Slot(app: app("C", 3), windows: wins([6, 7]), override: .always)]
        TTLog("  expandXP 例外 擠滿才合併 可用 300：\(show(.whenFull, 300, withOverrides))"
              + "（期望 A#1 B#2..B#5 C，B 永不合併、C 一律合併，寬 60）")
        TTLog("  expandXP 例外 依 App 合併 可用 300：\(show(.always, 300, withOverrides))"
              + "（期望 A B#2..B#5 C，B 照樣展開，寬 60）")
    }
}
