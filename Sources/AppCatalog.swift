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
    /// 「背景執行」资料夹：在跑、但一扇窗口都没有的 App（「只顯示有視窗的 App」关着时才有）。
    /// 不上条，收进跟在条尾巴后面的小资料夹（见 BackgroundFolderController）
    @Published private(set) var backgroundApps: [AppEntry] = []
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

    // MARK: - 示范内容（见 BarDemo）

    /// 有值 = 这份 catalog 只画固定的示范内容：不采集执行中的 App，按钮照样按现在的设定展开
    private var demo: (slots: [[TaskbarLayout.Slot]], activePID: pid_t, attention: Set<pid_t>)?

    func showDemo(slots: [[TaskbarLayout.Slot]], activePID: pid_t, attention: Set<pid_t>) {
        demo = (slots, activePID, attention)
        refresh()
    }

    private func refreshDemo() {
        guard let demo else { return }
        let m = metrics
        let expanded = TaskbarLayout.expand(demo.slots, grouping: m.look.apps.grouping,
                                            maxWidth: maxWidth(m), metrics: layoutMetrics(m))
        let newGroups = expanded.enumerated().map { i, entries in
            let category: AppCategory = i == 0 ? .pinned : .other
            return AppGroup(id: category.rawValue, category: category, entries: entries)
        }
        if newGroups != groups { groups = newGroups }
        if activePID != demo.activePID { activePID = demo.activePID }
        let attention = Self.attentionTabs(in: groups, for: demo.attention)
        if attention != attentionTabIDs { attentionTabIDs = attention }
        let hidden = hiddenReasons(m)
        if preview != nil, preview?.hidden != hidden { preview?.hidden = hidden }
    }

    // MARK: - 设定页的预览（见 LookPreview）

    struct Preview: Equatable {
        /// 太宽时整条等比缩小
        var scale: CGFloat = 1
        /// 拖动中的暂时排列；nil = 照长相
        var items: [LookItem]?
        var lifted: LookItem.Kind?
        /// 此刻工作列上看不见的元件和原因
        var hidden: [LookItem.Kind: HiddenReason] = [:]
    }

    /// 有值 = 这份 catalog 画的是预览：长相里的元件全部画出来，看不见的变淡
    @Published var preview: Preview?

    /// 这条该用的尺寸。预览 = 现在的长相 + 暂时排列，再整条缩小
    var metrics: LookMetrics {
        guard let preview else { return .current }
        var look = previewLook
        look.scale *= preview.scale
        return LookMetrics(look)
    }

    private var previewLook: Look {
        var look = Preferences.shared.look
        if let items = preview?.items { look.items = items }
        return look
    }

    /// 预览的正在播放用示范曲目，不跟真的播放器走
    var nowPlaying: NowPlaying { preview == nil ? .shared : .demo }

    /// 算出缩小多少才放得进去。用估的宽不用量的：量的会跟着缩放变，两边会互相追
    func fitPreview(into available: CGFloat) {
        let natural = LookMetrics(previewLook)
        let width = estimatedContentWidth(natural) + fixedWidth(pieces(), natural)
        // 尺寸取半 pt，缩小后会比等比例略宽，留 3% 余量
        let scale = width <= available ? 1 : available / width * 0.97
        if preview?.scale != scale { preview?.scale = scale }
    }

    private func hiddenReasons(_ m: LookMetrics) -> [LookItem.Kind: HiddenReason] {
        let dropped = droppedKinds(m, hasTabs: !groups.isEmpty)
        var reasons: [LookItem.Kind: HiddenReason] = [:]
        for kind in m.look.items.map(\.kind) {
            if !TaskbarWidgets.isVisible(kind) { reasons[kind] = kind == .nowPlaying ? .noPlayer : .noFolder }
            else if dropped.contains(kind) { reasons[kind] = .noRoom }
        }
        return reasons
    }

    /// 条上限换成未缩放的 pt。预览缩小只是画小一点，放不放得下照原尺寸算
    private func maxWidth(_ m: LookMetrics) -> CGFloat { maxBarWidth / m.scale * (preview?.scale ?? 1) }

    // MARK: - 元件的宽度（已缩放）

    func widgetWidth(_ kind: LookItem.Kind, _ m: LookMetrics) -> CGFloat {
        m.s(TaskbarWidgets.width(kind, m, track: nowPlaying.track))
    }

    /// App 按钮以外的总宽：各元件 + 块与块之间的缝
    func fixedWidth(_ pieces: [LookPiece], _ m: LookMetrics) -> CGFloat {
        LookLayout.fixedWidth(pieces, gap: m.gap) { widgetWidth($0, m) }
    }

    /// App 按钮区左边的总宽
    func leadingWidth(_ pieces: [LookPiece], _ m: LookMetrics) -> CGFloat {
        var x: CGFloat = 0
        for piece in pieces {
            for kind in piece.kinds {
                if kind == .apps { return x }
                x += widgetWidth(kind, m)
            }
            x += m.gap
        }
        return x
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
    /// 量 contentWidth 时的尺寸
    private var contentWidthMetrics: LookMetrics?

    /// - Parameter metrics: 这个宽度是照哪份尺寸画出来的。宽没变、尺寸变了也要记：
    ///   不然之后一直拿旧尺寸换算（见 `preferredWidth`），条会比内容窄
    func reportContentWidth(_ width: CGFloat, metrics: LookMetrics) {
        TTLog("reportContentWidth \(width) (prev \(contentWidth), barWidth \(barWidth))")
        guard !groups.isEmpty, width > 1, abs(width - contentWidth) > 0.5 || metrics != contentWidthMetrics else { return }
        contentWidth = width
        contentWidthMetrics = metrics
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
            if let live = byID[pin.bundleID] {
                pinned.append(AppEntry(id: live.id, pid: live.pid, name: live.name, icon: live.icon,
                                       category: .pinned,
                                       bundleURL: live.bundleURL ?? resolvedURL(for: pin),
                                       isRunning: true, isPinned: true))
            } else {
                let url = resolvedURL(for: pin)
                pinned.append(AppEntry(id: pin.bundleID, pid: 0,
                                       name: url.flatMap { AppNames.localized(url: $0) } ?? pin.name,
                                       icon: icon(forPin: pin, url: url),
                                       category: .pinned, bundleURL: url,
                                       isRunning: false, isPinned: true))
            }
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
        let candidates = running.filter { e in
            !pinnedIDs.contains(e.id) && hidden[e.id] == nil && showsOnScreen(e)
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

    /// 「永不合併」放不下时，视窗按钮的标题最窄压到多少（未缩放的 pt）
    nonisolated static let minTitleCap: CGFloat = 60

    /// App 层的分组 → 条上真正画的按钮：按「工作列按鈕」设定把有窗口的 App 展开成视窗按钮，
    /// 放不下再合并（见 TaskbarLayout）。没有辅助功能权限拿不到单扇窗口，一律按 App 合并
    private func expandWindows(_ base: [AppGroup]) -> [AppGroup] {
        let trusted = WindowBridge.isTrusted
        let prefs = Preferences.shared
        guard trusted else { return base }
        let m = LookMetrics.current
        let grouping = m.look.apps.grouping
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
        let expanded = TaskbarLayout.expand(slots, grouping: grouping,
                                            maxWidth: maxWidth(m), metrics: layoutMetrics(m))
        return zip(base, expanded).map { g, entries in
            AppGroup(id: g.id, category: g.category, entries: entries.map { e in
                guard let w = e.window else { return e }
                var copy = e
                copy.isFrontWindow = front[e.pid] == w.windowID
                return copy
            })
        }
    }

    /// 视窗按钮上设定档标签占的宽（未缩放的 pt）：半粗体名字（字级 12 时 9pt）+ 左右 5 + 和标题的间距 5，名字最多 60
    nonisolated static func profileTagWidth(_ profile: BrowserProfiles.WindowProfile?, fontSize: CGFloat) -> CGFloat {
        guard let profile else { return 0 }
        let font = NSFont.systemFont(ofSize: 9 * fontSize / 12, weight: .semibold)
        let text = ceil((profile.name as NSString).size(withAttributes: [.font: font]).width)
        return min(text, profileTagMaxText) + 10 + 5
    }
    nonisolated static let profileTagMaxText: CGFloat = 60

    // MARK: - 元件

    /// 条上有没有东西可画。每条每秒要问 60 次（见 `TabBarController.tick`），所以不走 `pieces()`：
    /// 那边会量每个小工具的字
    var hasContent: Bool {
        !groups.isEmpty || Preferences.shared.look.items.contains { $0.kind != .apps && TaskbarWidgets.isVisible($0.kind) }
    }

    /// 这条上此刻要画的一块块玻璃：看不见的、放不下的都滤掉了
    func pieces() -> [LookPiece] {
        let m = metrics
        // 预览一律全部画出来：不然加了看不见，也点不到、移不掉
        if preview != nil { return LookLayout.pieces(m.look.items, isVisible: { _ in true }, hasTabs: !groups.isEmpty) }
        return pieces(m, hasTabs: !groups.isEmpty)
    }

    private func droppedKinds(_ m: LookMetrics, hasTabs: Bool) -> Set<LookItem.Kind> {
        LookLayout.dropped(m.look.items, isVisible: TaskbarWidgets.isVisible, hasTabs: hasTabs,
                           gap: m.look.gap, minTabs: m.minTabs, maxWidth: maxWidth(m),
                           width: { TaskbarWidgets.width($0, m, track: nowPlaying.track) })
    }

    private func pieces(_ m: LookMetrics, hasTabs: Bool) -> [LookPiece] {
        let dropped = droppedKinds(m, hasTabs: hasTabs)
        return LookLayout.pieces(m.look.items, isVisible: { TaskbarWidgets.isVisible($0) && !dropped.contains($0) },
                                 hasTabs: hasTabs)
    }

    /// 按钮宽度估算（未缩放的 pt），公式在 `LookMetrics`，和 `AppTab` 画的同一份数字。
    /// 每个按钮外边距 1 + 1；`fixed` 里的 24 = 左右内边距，加上其他元件和缝
    func layoutMetrics(_ m: LookMetrics) -> TaskbarLayout.Metrics {
        let apps = m.look.apps
        let font = NSFont.systemFont(ofSize: apps.fontSize, weight: .medium)
        // 展开时同一个名字会问很多次（试上限、挑合并），量过的记着
        var measured: [String: CGFloat] = [:]
        func text(_ e: AppEntry) -> CGFloat {
            let name = e.displayName
            if let width = measured[name] { return width }
            let width = ceil((name as NSString).size(withAttributes: [.font: font]).width)
            measured[name] = width
            return width
        }
        return TaskbarLayout.Metrics(
            titleCap: apps.windowNameCap, minTitleCap: min(Self.minTitleCap, apps.windowNameCap),
            windowButton: { b, cap in
                m.windowButton(text: text(b), cap: cap, profileTag: Self.profileTagWidth(b.profile, fontSize: apps.fontSize))
            },
            buttonPadding: 2, separator: apps.spacing, groupDivider: apps.groupSpacing,
            fixed: 24 + LookLayout.fixedWidth(pieces(m, hasTabs: true), gap: m.look.gap) {
                TaskbarWidgets.width($0, m, track: nowPlaying.track)
            },
            appButton: { m.appButton(text: text($0), idlePinned: !$0.isRunning && $0.isPinned) })
    }

    // MARK: - Refresh

    /// 右键菜单开着：暂停重采。菜单内容是 SwiftUI 按视图状态生成的，
    /// groups / activePID 一变整个菜单就被重建，已展开的子菜单会当场收起。
    /// 菜单关掉时控制器会把这个标志放下并补一次 refresh。
    var menuTracking = false

    func refresh() {
        guard demo == nil else { return refreshDemo() }
        // 拖动排序中也不重采：开拖时拍的快照要和条上的标签对得上，松手会补一次
        guard !menuTracking, drag == nil else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication
        let frontPID = frontmost?.processIdentifier ?? -1
        let attention = attentionPIDs.subtracting([frontPID])

        let collected = collect(attention: attention)
        collectedGroups = group(pinned: collected.pinned, running: collected.running)
        let newGroups = expandWindows(collectedGroups)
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
            if attentionTabs != attentionTabIDs { attentionTabIDs = attentionTabs }
            return
        }
        lastSignature = signature

        let countChanged = newGroups.map { $0.entries.count } != groups.map { $0.entries.count }
        if newGroups.isEmpty { contentWidth = 0 }
        groups = newGroups
        if newBackground != backgroundApps { backgroundApps = newBackground }
        activePID = frontPID
        if attentionTabs != attentionTabIDs { attentionTabIDs = attentionTabs }
        // 不经过悬浮条换的前台（点 Dock / 系统 ⌘Tab）也记进「最近使用」
        noteActive(frontPID)

        if countChanged { onLayoutNeeded?() }
    }

    /// 上次采集到的 App 层分组（还没展开成视窗按钮）
    private var collectedGroups: [AppGroup] = []

    /// 只有尺寸变了（拖滑杆、拖把手）：用上次采集的结果重新展开按钮，不重新查执行中的 App
    func reexpand() {
        guard demo == nil else { return refreshDemo() }
        guard drag == nil else { return }
        let expanded = expandWindows(collectedGroups)
        guard expanded != groups else { return }
        groups = expanded
        lastSignature = ""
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
    var isPressing: Bool { pressedEntry != nil || resizeStart != nil }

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
            host?.toggleStartSearch()
            return true
        }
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
    /// 拖动中只改 `LiveLook`（只有工作列重算），松手才写回偏好
    private func resize(from start: (mouseY: CGFloat, scale: Double)) {
        let dy = NSEvent.mouseLocation.y - start.mouseY
        let grow = Preferences.shared.dockEdge == .bottom ? dy : -dy
        let base = Double(LookMetrics.current.barBaseHeight)
        let height = (start.scale * base + Double(grow)).rounded()
        let next = min(max(height / base, 0.8), 1.3)
        NSCursor.resizeUpDown.set()
        if abs(next - Preferences.shared.uiScale) > 0.0001 { LiveLook.shared.edit { $0.scale = next } }
    }

    private func endResize() {
        guard resizeStart != nil else { return }
        resizeStart = nil
        isResizing = false
        LiveLook.shared.commit()
        NSCursor.arrow.set()
    }

    private func entry(at point: NSPoint) -> AppEntry? {
        for group in groups {
            for entry in group.entries {
                if let rect = tabFrames[entry.id], rect.contains(point) { return entry }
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

    /// 工作列上对应的资料夹小工具由 `Preferences` 处理：别套内容还有这个资料夹就留着
    func deleteStartFolder(_ folderID: UUID) {
        Preferences.shared.startFolders.removeAll { $0.id == folderID }
    }

    /// 指针落在哪颗小工具的哪一块：先比正在播放两端的上一首 / 下一首，没中才算整颗
    func widgetHit(at point: NSPoint) -> (LookItem.Kind, WidgetPart)? {
        if tabFrames[LookItem.Kind.nowPlaying.prevHitID]?.contains(point) == true { return (.nowPlaying, .previous) }
        if tabFrames[LookItem.Kind.nowPlaying.nextHitID]?.contains(point) == true { return (.nowPlaying, .next) }
        return Preferences.shared.look.items.map(\.kind)
            .first { $0.isWidget && tabFrames[$0.hitID]?.contains(point) == true }
            .map { ($0, .main) }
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

    /// 面板理想宽度：App 按钮以实测为准，其他元件和缝另外加（实测只量滚动内容）。上限交给控制器按屏幕裁
    var preferredWidth: CGFloat {
        let m = metrics
        let outside = fixedWidth(pieces(), m)
        guard !groups.isEmpty else { return outside }
        // 还没量到：先估一个
        guard contentWidth > 1, let measured = contentWidthMetrics else {
            return estimatedContentWidth(m, button: { $0.buttonWidth > 0 ? $0.buttonWidth : nil }) + outside
        }
        guard m != measured else { return contentWidth.rounded(.up) + outside }
        // 拖滑杆、拖把手时尺寸每拍都在变，实测值要下一拍才到：先按估算的比例换算，
        // 不然条宽总慢一拍，一抽一抽的
        let ratio = estimatedContentWidth(m) / estimatedContentWidth(measured)
        return (contentWidth * ratio).rounded(.up) + outside
    }

    /// 现在这些按钮用某份尺寸画，滚动内容估多宽（已缩放）
    /// - Parameter button: 已经知道宽度的按钮；nil = 照公式估
    private func estimatedContentWidth(_ m: LookMetrics, button: (AppEntry) -> CGFloat? = { _ in nil }) -> CGFloat {
        let metrics = layoutMetrics(m)
        var total: CGFloat = 24
        for (index, group) in groups.enumerated() {
            if index > 0 { total += metrics.groupDivider }
            total += metrics.separator * CGFloat(max(group.entries.count - 1, 0))
            for entry in group.entries {
                total += metrics.buttonPadding + (button(entry) ?? (entry.window == nil
                    ? metrics.appButton(entry) : metrics.windowButton(entry, metrics.titleCap)))
            }
        }
        return total * m.scale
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
