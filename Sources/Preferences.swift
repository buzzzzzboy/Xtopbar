import AppKit
import Combine

/// 顶部热区（鼠标顶到屏幕顶部唤出的那块区域）落在哪块屏。
///
/// 做成三选一而不是写死：多屏下"主显示器"本身就有两种意思 ——
/// 系统意义上的主显示器是**带菜单栏**的那块（`NSScreen.screens[0]`），
/// 而"刘海"只在**内置屏**上，接了外接屏并把外接屏设为主屏时两者并不是一回事。
/// 默认取带菜单栏那块：顶部唤出本来就贴在菜单栏上，而那块屏就是系统主显示器。
enum HotZoneScreen: String, CaseIterable, Identifiable {
    case menuBar      // 系统主显示器（带菜单栏，screens[0]）—— 默认
    case notch        // 有刘海的那块（内置屏）
    case followMouse  // 鼠标所在屏

    var id: String { rawValue }

    var title: String {
        switch self {
        case .menuBar:     return "系統主顯示器（帶選單列）"
        case .notch:       return "內建螢幕（劉海那塊）"
        case .followMouse: return "滑鼠所在螢幕"
        }
    }

    var subtitle: String {
        switch self {
        case .menuBar:
            return "只有帶選單列的那塊螢幕頂部能喚出。把外接螢幕設為主顯示器時，就是外接螢幕 —— 系統裡的「主顯示器」指的是這塊。"
        case .notch:
            return "只有筆電內建螢幕（有劉海那塊）頂部能喚出，內建螢幕以外都不響應。"
        case .followMouse:
            return "滑鼠在哪塊螢幕，就頂哪塊螢幕的頂部喚出。"
        }
    }
}

/// 开始菜单「所有应用」的排序
enum StartMenuSort: String, CaseIterable, Identifiable {
    case name       // 按名称 A–Z（中文按拼音首字母）
    case added      // 最近加入（第一次装上的时间，新的在前）
    case updated    // 最近更新（最近一次安装 / 更新的时间，新的在前）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name:    return "名稱"
        case .added:   return "最近加入"
        case .updated: return "最近更新"
        }
    }
}

/// 开始菜单索引额外扫描的目录（设置「Apps」→「App 來源」里加的）。
/// 内建的那几个目录（见 `AppLibrary.defaultRoots`）不在这里，总是会扫
struct AppSource: Codable, Equatable, Identifiable {
    var id = UUID()
    let path: String
    var enabled = true

    var url: URL { URL(fileURLWithPath: path) }
}

/// 全局偏好：集中管理 UserDefaults 读写，视图与控制器都订阅它。
///
/// 旧实现把 UserDefaults key 散落在 TabBarController 的 getter/setter 里，
/// 而且 `v > 0 ? v : 1.5` 把「不自动隐藏」（0）也读成了 1.5 —— 常驻模式
/// 实际上永远无法生效。这里统一用 `object(forKey:) != nil` 判断是否写过。
@MainActor
final class Preferences: ObservableObject {

    static let shared = Preferences()

    private enum Key {
        static let hideDelay     = "hideDelay"
        /// 旧版的预览开关，只在搬迁成 previewMode 时读（不删：降版还能用）
        static let previewEnabled = "previewEnabled"
        static let previewMode    = "previewMode"
        static let previewSingleWindowApps = "previewSingleWindowApps"
        static let hideMinimized = "hideMinimizedWindows"
        static let glassStyle    = "glassStyle"
        static let idleOpacity   = "idleOpacity"
        static let showStatusItem = "showStatusItem"
        static let barEnabled     = "barEnabled"
        static let animations    = "animationsEnabled"
        static let hotZoneWidth  = "hotZoneWidth"
        static let hotZoneScreen = "hotZoneScreen"
        static let windowSwitcherEnabled = "windowSwitcherEnabled"
        static let hiddenApps    = "hiddenApps"
        static let uiScale       = "uiScale"
        static let autoCheckUpdates = "autoCheckUpdates"
        static let ignoredVersion   = "ignoredVersion"
        static let dockEdge      = "dockEdge"
        static let dockPins      = "dockPins"
        static let startPins     = "startPins"
        static let startFolders  = "startFolders"
        static let taskbarWidgets = "taskbarWidgets"
        static let salaryConfig = "salaryConfig"
        static let startOrder    = "startOrder"
        static let looks         = "looks"
        static let currentLookID = "currentLookID"
        static let contents      = "contents"
        static let currentContentID = "currentContentID"
        static let runningOrder  = "runningTabOrder"
        static let nowPlayingSource = "nowPlayingSource"
        static let recentApps    = "recentApps"
        static let startSearchHotKey = "startSearchHotKey"
        static let webSearchHotKey = "webSearchHotKey"
        static let emojiHotKey   = "emojiHotKey"
        static let emojiDoubleOption = "emojiDoubleOption"
        static let pinchEnabled  = "pinchEnabled"
        static let pinchMinFingers = "pinchMinFingers"
        static let pinchAction   = "pinchAction"
        static let iconOnly      = "iconOnly"
        static let taskbarGrouping = "taskbarGrouping"
        static let groupingOverrides = "groupingOverrides"
        static let windowTitleApps = "windowTitleApps"
        static let onlyWindowedApps = "onlyWindowedApps"
        static let showStartButton = "showStartButton"
        static let showWebSearchButton = "showWebSearchButton"
        static let hideSystemDock = "hideSystemDock"
        static let avoidWindows  = "avoidWindows"
        static let allScreens    = "allScreens"
        static let clickToMinimize = "clickToMinimize"
        static let startMenuSort = "startMenuSort"
        static let appFirstSeen  = "appFirstSeen"
        static let appSources    = "appSources"
        static let searchHiddenApps = "searchHiddenApps"
        static let showHiddenInSearch = "showHiddenInSearch"
        static let savedDockAutohide = "savedSystemDockAutohide"
        static let savedDockDelay    = "savedSystemDockDelay"
    }

    /// `--defaults-suite <名称>`：开发 / 测试时整份设定换到另一个域，不碰使用者真正的设定
    static let suiteName: String? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--defaults-suite"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }()
    private let d = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard

    /// 鼠标离开后多久隐藏。0 = 常驻不隐藏。
    @Published var hideDelay: Double = 0.2 {
        didSet { d.set(hideDelay, forKey: Key.hideDelay) }
    }

    /// 悬停标签时弹不弹窗口缩略预览（关闭 / 只在合并按钮上 / 所有按钮，见 PreviewPolicy）
    @Published var previewMode: PreviewMode = .mergedOnly {
        didSet { d.set(previewMode.rawValue, forKey: Key.previewMode) }
    }

    /// 「只在合併按鈕上」时，单窗口按钮也照弹预览的 App（bundle id → 名字；存名字是为了没在运行时设置里也认得出）。
    /// 删到空也照样存空字典 —— key 在不在是「要不要做 v2.17.0 升级预填」的依据，删 key 会让下次启动又填回来
    @Published var previewSingleWindowApps: [String: String] = [:] {
        didSet { d.set(previewSingleWindowApps, forKey: Key.previewSingleWindowApps) }
    }

    /// 预览里只列「已打开」的窗口，最小化的不列
    @Published var hideMinimizedWindows: Bool = false {
        didSet { d.set(hideMinimizedWindows, forKey: Key.hideMinimized) }
    }

    /// 背景材质
    @Published var glassStyle: GlassStyle = .liquid {
        didSet { d.set(glassStyle.rawValue, forKey: Key.glassStyle) }
    }

    /// 待机（无鼠标悬停）时的不透明度；悬停时固定拉到 1.0
    @Published var idleOpacity: Double = 0.86 {
        didSet { d.set(idleOpacity, forKey: Key.idleOpacity) }
    }

    /// 是否在系统状态栏显示图标
    @Published var showStatusItem: Bool = true {
        didSet { d.set(showStatusItem, forKey: Key.showStatusItem) }
    }

    /// 悬浮条总开关。关掉后鼠标顶到屏幕顶部也不再唤出。
    @Published var barEnabled: Bool = true {
        didSet { d.set(barEnabled, forKey: Key.barEnabled) }
    }

    /// 进出场动画。老机器或远程桌面下可以关掉。
    @Published var animationsEnabled: Bool = true {
        didSet { d.set(animationsEnabled, forKey: Key.animations) }
    }

    /// 唤醒热区宽度（pt，屏幕顶部居中）。默认 120 ≈ 4 个状态栏图标；
    /// 外接屏上嫌误触可调小，嫌难唤出可调大。
    @Published var hotZoneWidth: Double = 120 {
        didSet { d.set(hotZoneWidth, forKey: Key.hotZoneWidth) }
    }

    /// 顶部热区落在哪块屏。
    ///
    /// 默认**带菜单栏的系统主显示器**（`screens[0]`）。多屏时另一块屏顶部不再唤出，
    /// 面板也固定停在主屏顶部。
    /// 注意"系统主显示器"与"刘海屏"在多屏下不是同一块：外接屏被设为主屏时，
    /// 刘海在内置屏上，想顶刘海呼出要显式选「内置屏」。
    @Published var hotZoneScreen: HotZoneScreen = .menuBar {
        didSet { d.set(hotZoneScreen.rawValue, forKey: Key.hotZoneScreen) }
    }

    /// ⌥Tab 视窗切换器：屏幕中央铺开当前桌面所有窗口的缩略图（Windows Alt+Tab 同款）。
    /// 和悬浮条无关，条关了也能用；同样靠 CGEventTap，需要辅助功能权限。
    @Published var windowSwitcherEnabled: Bool = true {
        didSet { d.set(windowSwitcherEnabled, forKey: Key.windowSwitcherEnabled) }
    }

    /// 从悬浮条隐藏的 App（bundle id → 显示名）。只是不出现在标签里，
    /// 不退出也不动它们的窗口；在设置的「已隐藏的 App」里可释放。
    /// 存字典而不是纯 id 集合：App 一旦退出，名字就只能靠这里留档了。
    @Published var hiddenApps: [String: String] = [:] {
        didSet { d.set(hiddenApps, forKey: Key.hiddenApps); noteContentChange() }
    }

    /// 界面整体缩放（悬浮条 + 预览面板）。0.8–1.3：
    /// 再小图标和文字糊成一团，再大预览会顶到屏幕半高，都失去意义。
    /// 缩放的是布局常量本身而不是 scaleEffect 渲染变换 ——
    /// 后者不会改变 GeometryReader 上报的命中区域，点击会错位。
    @Published var uiScale: Double = 1.0 {
        didSet {
            // 双保险钳制：滑杆之外（比如手改 defaults）也别越界
            let clamped = min(max(uiScale, 0.8), 1.3)
            if clamped != uiScale { uiScale = clamped; return }
            d.set(uiScale, forKey: Key.uiScale)
        }
    }


    /// 启动后自动去 GitHub Releases 看一眼有没有新版本（每小时最多一次）
    @Published var autoCheckUpdates: Bool = true {
        didSet { d.set(autoCheckUpdates, forKey: Key.autoCheckUpdates) }
    }

    /// 用户点过「跳过这个版本」的版本号。静默检查时不再为它弹窗，
    /// 手动点「检查更新…」仍然会提示。
    @Published var ignoredVersion: String = "" {
        didSet { d.set(ignoredVersion, forKey: Key.ignoredVersion) }
    }

    /// 悬浮条停靠边。默认顶部（原版外观）；改成底部就能当 Dock 用。
    @Published var dockEdge: DockEdge = .bottom {
        didSet { d.set(dockEdge.rawValue, forKey: Key.dockEdge) }
    }

    /// 固定到任务栏的 App（顺序即显示顺序）。没在运行也常驻在条上，点一下启动。
    @Published var dockPins: [PinnedApp] = [] {
        didSet { Self.save(dockPins, key: Key.dockPins, to: d); noteContentChange() }
    }

    /// 固定到开始菜单的 App（顺序即网格顺序）。和任务栏各管各的，同 Windows。
    @Published var startPins: [PinnedApp] = [] {
        didSet { Self.save(startPins, key: Key.startPins, to: d); noteContentChange() }
    }

    /// 开始菜单「已固定」网格里 App 与文件夹混排的顺序（App 用 bundle id，
    /// 文件夹用 `folder:<uuid>`）。只记「哪一格是文件夹」，App 格按 startPins 的顺序填，
    /// 见 `AppCatalog.startGridKeys`
    @Published var startOrder: [String] = [] {
        didSet { d.set(startOrder, forKey: Key.startOrder); noteContentChange() }
    }

    /// 条上「运行中」那组被用户拖动排过的顺序（bundle id）。
    /// 排过的按这里的先后，没排过的（新开的）接在后面按打开时间排；
    /// App 退出后从这里剔掉，再开时回到最右边（同 Windows 任务栏）。
    @Published var runningOrder: [String] = [] {
        didSet { d.set(runningOrder, forKey: Key.runningOrder) }
    }

    /// 工作列小工具：数组顺序 = 同一个槽里由左到右。默认空，没加过就什么都不变
    @Published var taskbarWidgets: [TaskbarWidget] = [] {
        didSet {
            guard taskbarWidgets != oldValue else { return }
            if let data = try? JSONEncoder().encode(taskbarWidgets) { d.set(data, forKey: Key.taskbarWidgets) }
        }
    }

    /// 薪水累积器小工具的设定（只存在本机）
    @Published var salary = SalaryConfig() {
        didSet {
            guard salary != oldValue else { return }
            if let data = try? JSONEncoder().encode(salary) { d.set(data, forKey: Key.salaryConfig) }
        }
    }

    /// 开始菜单「已固定」网格里的文件夹
    @Published var startFolders: [StartFolder] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(startFolders) { d.set(data, forKey: Key.startFolders) }
            noteContentChange()
        }
    }

    /// 开始菜单底栏「现正播放」显示哪个播放器
    @Published var nowPlayingSource: NowPlayingSource = .auto {
        didSet { d.set(nowPlayingSource.rawValue, forKey: Key.nowPlayingSource) }
    }

    /// 最近使用的 App（bundle id，最新在前，最多 8 个）：开始菜单「最近使用」
    @Published var recentApps: [String] = [] {
        didSet { d.set(recentApps, forKey: Key.recentApps) }
    }

    /// 全局快捷键：直接打开开始菜单的搜索页（再按一次收起）。nil = 不用快捷键
    @Published var startSearchHotKey: HotKey? = .defaultSearch {
        didSet {
            // 清除也要存（空 data），不然下次启动又回到预设
            d.set(startSearchHotKey.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Key.startSearchHotKey)
        }
    }

    @Published var webSearchHotKey: HotKey? = .defaultWebSearch {
        didSet {
            d.set(webSearchHotKey.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Key.webSearchHotKey)
        }
    }

    /// 全局快捷键：打开表情符號選擇器（再按一次收起）。nil = 不用快捷键
    @Published var emojiHotKey: HotKey? = .defaultEmoji {
        didSet {
            d.set(emojiHotKey.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Key.emojiHotKey)
        }
    }

    /// 连按两下 ⌥ 也能打开表情符號選擇器（需要辅助使用权限）
    @Published var emojiDoubleOption: Bool = true {
        didSet { d.set(emojiDoubleOption, forKey: Key.emojiDoubleOption) }
    }

    /// 触控板四／五指捏合（PinchGesture）。系统自己的捏合手势还开着时会让位，见设定页的提示
    @Published var pinchEnabled: Bool = true {
        didSet { d.set(pinchEnabled, forKey: Key.pinchEnabled) }
    }

    /// 至少几根手指才算捏合：4 = 四指或五指，5 = 只认五指
    @Published var pinchMinFingers: Int = 4 {
        didSet { d.set(pinchMinFingers, forKey: Key.pinchMinFingers) }
    }

    /// 捏合打开什么（张开手指收起同一个）
    @Published var pinchAction: PinchAction = .startMenu {
        didSet { d.set(pinchAction.rawValue, forKey: Key.pinchAction) }
    }

    /// 只显示图标（Dock 风格大图标，名字放到悬停提示里）。关掉 = 图标 + 名称的标签。
    @Published var iconOnly: Bool = false {
        didSet { d.set(iconOnly, forKey: Key.iconOnly) }
    }

    /// 同组相邻两个按钮之间的距离（未缩放的 pt）。同 iOS tab bar，标签之间不画分隔线
    var tabGap: CGFloat { 4 }

    /// 两组（固定 / 运行中）之间的距离（未缩放的 pt），同 `tabGap`
    var groupGap: CGFloat { 4 }

    /// 工作列按钮的合并方式。图标 + 名称、只显示图标两种样式都照它走；没有辅助功能权限时一律按 App 合并
    @Published var taskbarGrouping: TaskbarGrouping = .whenFull {
        didSet { d.set(taskbarGrouping.rawValue, forKey: Key.taskbarGrouping) }
    }

    /// 个别 App 的合并例外（bundle id → `.always` 一律合并 / `.never` 永不合并）。
    /// 不在表里 = 跟随 `taskbarGrouping`。右键标签「視窗按鈕」改，设置 → Dock 里改回
    @Published var groupingOverrides: [String: TaskbarGrouping] = [:] {
        didSet { d.set(groupingOverrides.mapValues(\.rawValue), forKey: Key.groupingOverrides) }
    }

    /// 视窗按钮上显示窗口标题的 App（bundle id → 名字；存名字是为了没在运行时设置里也认得出）。
    /// 不在表里 = 按钮上只写 App 名（默认）。设置 → Dock 勾选，或右键标签「顯示視窗名稱」
    @Published var windowTitleApps: [String: String] = [:] {
        didSet { d.set(windowTitleApps, forKey: Key.windowTitleApps) }
    }

    /// 条最左边显示开始按钮（Windows 风格开始菜单）。默认关：保持原版外观。
    @Published var showStartButton: Bool = true {
        didSet { d.set(showStartButton, forKey: Key.showStartButton) }
    }

    @Published var showWebSearchButton: Bool = true {
        didSet { d.set(showWebSearchButton, forKey: Key.showWebSearchButton) }
    }

    /// 只显示有窗口的 App：运行中但一个窗口都没有的（关完窗口还挂着的 Safari、访达…）不上条。
    /// 最小化的窗口也算窗口；固定到任务栏的不受影响。需要辅助功能权限，没有时不过滤。
    @Published var onlyWindowedApps: Bool = true {
        didSet { d.set(onlyWindowedApps, forKey: Key.onlyWindowedApps) }
    }

    /// 隐藏系统 Dock（把系统 Dock 设成自动隐藏 + 超长延迟，关掉时还原）
    @Published var hideSystemDock: Bool = false {
        didSet { d.set(hideSystemDock, forKey: Key.hideSystemDock) }
    }

    /// 不挡窗口（Windows 任务栏同款）：条常驻，并把盖到条上的窗口挪开 / 缩短，
    /// 让出条占的那一条带状区域；有 App 全屏时条自动藏起来。需要辅助功能权限。
    /// 默认开：条当任务栏用时"盖住窗口底部"是最常见的抱怨；想要原版的藏起来 + 顶边唤出就关掉它。
    @Published var avoidWindows: Bool = true {
        didSet { d.set(avoidWindows, forKey: Key.avoidWindows) }
    }

    /// 在所有屏幕上显示：接了多块屏时每块屏一条，每条只放窗口在那块屏上的 App
    /// （固定项每条都有），不挡窗口 / 全屏让位 / 边缘唤出也各屏各管。
    /// 关掉 = 只在「唤出所在屏幕」那一块上显示一条（原来的行为）。只有一块屏时没有区别。
    @Published var allScreens: Bool = true {
        didSet { d.set(allScreens, forKey: Key.allScreens) }
    }

    /// 点前台 App 的标签 = 把它的窗口全部最小化；再点一次（或点预览）恢复。同 Windows 任务栏。
    @Published var clickToMinimize: Bool = true {
        didSet { d.set(clickToMinimize, forKey: Key.clickToMinimize) }
    }

    /// 开始菜单「所有应用」的排序方式
    @Published var startMenuSort: StartMenuSort = .name {
        didSet { d.set(startMenuSort.rawValue, forKey: Key.startMenuSort) }
    }

    /// 开始菜单索引额外扫描的目录（每个有自己的开关）。变了 AppLibrary 会立刻重扫
    @Published var appSources: [AppSource] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(appSources) { d.set(data, forKey: Key.appSources) }
        }
    }

    /// 从开始菜单搜索里隐藏的 App（bundle id → 显示名）。和 `hiddenApps`（从悬浮条隐藏）是两份：
    /// 这里只是搜索结果 / 建議里不列，「所有應用」里照样有（从那里右键可以取消隐藏）
    @Published var searchHiddenApps: [String: String] = [:] {
        didSet { d.set(searchHiddenApps, forKey: Key.searchHiddenApps) }
    }

    /// 搜索时也列出 `searchHiddenApps` 里的 App
    @Published var showHiddenInSearch: Bool = false {
        didSet { d.set(showHiddenInSearch, forKey: Key.showHiddenInSearch) }
    }

    /// 每个 App 第一次被开始菜单索引看到的时间（bundle id → 秒），「最近加入」排序用。
    /// 不发布：只有索引扫描在读写，变了也不需要重绘任何东西。
    var appFirstSeen: [String: Double] {
        get { d.dictionary(forKey: Key.appFirstSeen) as? [String: Double] ?? [:] }
        set { d.set(newValue, forKey: Key.appFirstSeen) }
    }

    /// 开启「隐藏系统 Dock」之前系统 Dock 的原值，关掉时照原样写回。
    /// nil = 那个 key 原本就没写过（还原时删掉而不是写一个值进去）。
    var savedDockAutohide: Bool? {
        get { d.object(forKey: Key.savedDockAutohide) as? Bool }
        set { d.set(newValue, forKey: Key.savedDockAutohide) }
    }
    var savedDockDelay: Double? {
        get { d.object(forKey: Key.savedDockDelay) as? Double }
        set { d.set(newValue, forKey: Key.savedDockDelay) }
    }
    /// 原值有没有存过（区分"存过、原本就没写"和"还没存"）
    var hasSavedSystemDock: Bool {
        get { d.bool(forKey: "savedSystemDockValid") }
        set { d.set(newValue, forKey: "savedSystemDockValid") }
    }

    // MARK: - 长相与内容

    /// 还在 init 里：载入时的赋值也会走 didSet，这时候不能回写
    private var isLoaded = false

    /// 存起来的每一套长相。改它一律走 `editLooks` / `editLook`
    @Published private(set) var lookLibrary = LookLibrary(looks: [], currentID: nil) {
        didSet { if isLoaded, lookLibrary != oldValue { saveLooks() } }
    }

    /// 存起来的每一套内容。现在这套的五个栏位（`dockPins`、`startPins`、`startOrder`、`startFolders`、
    /// `hiddenApps`）照旧直接改，这里会跟着更新；换套、增删走 `editContents`
    @Published private(set) var contentLibrary = ContentLibrary(sets: [], currentID: nil, working: ContentSet(name: "平常")) {
        didSet {
            guard isLoaded, contentLibrary != oldValue else { return }
            saveContents()
            // 资料夹从所有内容里都消失了，才把工作列上对应的小工具清掉。不算使用者改长相，不记复原
            guard !oldValue.folderIDs.isSubset(of: contentLibrary.folderIDs) else { return }
            lookLibrary = pruned(lookLibrary)
        }
    }

    /// 现在该画的长相：拖动中是临时的那份
    var look: Look { LiveLook.shared.value ?? lookLibrary.current }

    /// 复原记录。只在设定窗口开着时记，关掉就清空
    @Published private(set) var lookHistory = LookHistory()
    var tracksLookHistory = false {
        didSet { if !tracksLookHistory { lookHistory.clear() } }
    }

    func editLooks(_ body: (inout LookLibrary) -> Void) {
        // 拖到一半的先存回它自己那套，不然会跟着跑到新选的那套
        LiveLook.shared.commit()
        changeLooks(body)
    }

    func editLook(_ body: (inout Look) -> Void) { editLooks { $0.update(body) } }

    /// 只给 `LiveLook.commit` 用
    func saveLive(_ look: Look) { changeLooks { $0.replace(look) } }

    private func changeLooks(_ body: (inout LookLibrary) -> Void) {
        let before = lookLibrary
        var next = before
        body(&next)
        next = pruned(next)
        guard next != before else { return }
        if tracksLookHistory { lookHistory.record(before) }
        lookLibrary = next
    }

    func undoLooks() {
        LiveLook.shared.commit()
        if let previous = lookHistory.undo(from: lookLibrary) { lookLibrary = pruned(previous) }
    }

    func redoLooks() {
        LiveLook.shared.commit()
        if let next = lookHistory.redo(from: lookLibrary) { lookLibrary = pruned(next) }
    }

    private func pruned(_ library: LookLibrary) -> LookLibrary {
        var library = library
        library.pruneFolders(existing: contentLibrary.folderIDs)
        return library
    }

    func selectContent(_ id: UUID) { editContents { $0.select(id) } }

    /// 换套、增删、改名。现在这套换了的话五个栏位整组换掉，换的期间不回写，免得把一半新一半旧存进去
    func editContents(_ body: (inout ContentLibrary) -> Void) {
        var next = contentLibrary
        body(&next)
        guard next != contentLibrary else { return }
        isSwitchingContent = true
        let set = next.current
        if dockPins != set.dockPins { dockPins = set.dockPins }
        if startPins != set.startPins { startPins = set.startPins }
        if startFolders != set.startFolders { startFolders = set.startFolders }
        if startOrder != set.startOrder { startOrder = set.startOrder }
        if hiddenApps != set.hiddenApps { hiddenApps = set.hiddenApps }
        isSwitchingContent = false
        contentLibrary = next
    }

    private var isSwitchingContent = false

    /// 五个栏位现在的样子
    private var workingContent: ContentSet {
        ContentSet(name: "平常", dockPins: dockPins, startPins: startPins, startOrder: startOrder,
                   startFolders: startFolders, hiddenApps: hiddenApps)
    }

    private func noteContentChange() {
        guard isLoaded, !isSwitchingContent else { return }
        contentLibrary.updateCurrent { $0 = $0.taking(workingContent) }
    }

    private func saveLooks() {
        if let data = try? JSONEncoder().encode(lookLibrary.looks) { d.set(data, forKey: Key.looks) }
        d.set(lookLibrary.currentID.uuidString, forKey: Key.currentLookID)
    }

    private func saveContents() {
        if let data = try? JSONEncoder().encode(contentLibrary.sets) { d.set(data, forKey: Key.contents) }
        d.set(contentLibrary.currentID.uuidString, forKey: Key.currentContentID)
    }

    /// 旧栏位都读完之后才呼叫：第一次启动新版要拿它们组成第一套
    private func loadLooksAndContents() {
        func list<T: Decodable>(_ key: String) -> [T] {
            guard let data = d.data(forKey: key) else { return [] }
            return ((try? JSONDecoder().decode([Lossy<T>].self, from: data)) ?? []).compactMap(\.value)
        }
        func id(_ key: String) -> UUID? { d.string(forKey: key).flatMap(UUID.init(uuidString:)) }

        contentLibrary = ContentLibrary(sets: list(Key.contents), currentID: id(Key.currentContentID), working: workingContent)
        if d.object(forKey: Key.looks) == nil {
            lookLibrary = pruned(LookMigration.library(from: LegacyLook(
                edge: dockEdge, scale: uiScale, glassStyle: glassStyle, idleOpacity: idleOpacity, grouping: taskbarGrouping,
                iconOnly: iconOnly, showStart: showStartButton, showSearch: showWebSearchButton, widgets: taskbarWidgets)))
        } else {
            let looks: [Look] = list(Key.looks)
            if looks.isEmpty { TTLog("長相資料讀不出來，改用「平常」範本") }
            lookLibrary = pruned(LookLibrary(looks: looks, currentID: id(Key.currentLookID)))
        }
        isLoaded = true
        saveLooks()
        saveContents()
    }

    /// 最近使用记一笔（去重、置顶、截断）
    func noteRecent(_ bundleID: String) {
        guard !bundleID.isEmpty, recentApps.first != bundleID else { return }
        var next = recentApps
        next.removeAll { $0 == bundleID }
        next.insert(bundleID, at: 0)
        if next.count > 8 { next.removeLast(next.count - 8) }
        recentApps = next
    }

    private static func save(_ pins: [PinnedApp], key: String, to d: UserDefaults) {
        if let data = try? JSONEncoder().encode(pins) { d.set(data, forKey: key) }
    }

    private static func load(_ key: String, from d: UserDefaults) -> [PinnedApp]? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([PinnedApp].self, from: data)
    }

    /// 改名前叫 TopTab（bundle id `com.zxwzz.toptab`），设置存在旧的偏好域里。
    /// 第一次以 Xtopbar 启动时把旧设置（固定项、隐藏列表、各种开关）搬过来，只搬一次，
    /// 新域里已经有的 key 不覆盖。非沙盒 App 可以直接读别的域。
    private static func migrateLegacyDefaults(_ d: UserDefaults) {
        let flag = "migratedFromTopTab"
        guard !d.bool(forKey: flag) else { return }
        d.set(true, forKey: flag)
        guard let old = d.persistentDomain(forName: "com.zxwzz.toptab") else { return }
        for (key, value) in old where d.object(forKey: key) == nil {
            d.set(value, forKey: key)
        }
    }

    private init() {
        // 停靠边默认从顶部改成了底部。老用户没动过这个设置时偏好里没有这个 key，
        // 不补一下更新后条会自己跑到底部 —— 用 TopTab 迁移标记认老用户（第一次启动就会写）
        // 开始按钮同理：默认从关改成开，老用户没动过的保持关
        if d.object(forKey: "migratedFromTopTab") != nil {
            if d.object(forKey: Key.dockEdge) == nil { d.set(DockEdge.top.rawValue, forKey: Key.dockEdge) }
            if d.object(forKey: Key.showStartButton) == nil { d.set(false, forKey: Key.showStartButton) }
        }
        Self.migrateLegacyDefaults(d)
        if d.object(forKey: Key.hideDelay) != nil { hideDelay = d.double(forKey: Key.hideDelay) }
        // 必须在下面写 previewMode 之前定：「previewMode 写过、清单 key 没写过」只会出现在刚跑过 v2.17.0
        // （例外还写死在程序里的那版）—— 因为从这版起每次启动都会把清单写回去（didSet），哪怕是空的
        previewSingleWindowApps = PreviewPolicy.loadSingleWindowApps(
            stored: d.dictionary(forKey: Key.previewSingleWindowApps) as? [String: String],
            hasModeKey: d.object(forKey: Key.previewMode) != nil,
            defaultBrowserID: { BrowserProfiles.defaultBrowserID() },
            name: { id in   // 没装的 App 不收
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
                return AppNames.localized(url: url) ?? FileManager.default.displayName(atPath: url.path)
            })
        let legacyPreview = d.object(forKey: Key.previewEnabled) != nil ? d.bool(forKey: Key.previewEnabled) : nil
        previewMode = PreviewPolicy.resolvedMode(stored: d.string(forKey: Key.previewMode), legacyEnabled: legacyPreview)
        if d.object(forKey: Key.hideMinimized) != nil { hideMinimizedWindows = d.bool(forKey: Key.hideMinimized) }
        if let raw = d.string(forKey: Key.glassStyle), let s = GlassStyle(rawValue: raw) { glassStyle = s }
        // 经典主题（连同它的圆角 / 分隔线设置）已移除，清掉旧版留下的值
        for key in ["barTheme", "barCornerRadius", "tabDividers"] { d.removeObject(forKey: key) }
        if d.object(forKey: Key.idleOpacity) != nil { idleOpacity = d.double(forKey: Key.idleOpacity) }
        if d.object(forKey: Key.showStatusItem) != nil { showStatusItem = d.bool(forKey: Key.showStatusItem) }
        if d.object(forKey: Key.barEnabled) != nil { barEnabled = d.bool(forKey: Key.barEnabled) }
        if d.object(forKey: Key.animations) != nil { animationsEnabled = d.bool(forKey: Key.animations) }
        if d.object(forKey: Key.hotZoneWidth) != nil { hotZoneWidth = d.double(forKey: Key.hotZoneWidth) }
        if let raw = d.string(forKey: Key.hotZoneScreen), let s = HotZoneScreen(rawValue: raw) { hotZoneScreen = s }
        // ⌘Tab 叫出已移除：清掉旧版留下的开关
        d.removeObject(forKey: "cmdTabEnabled")
        if d.object(forKey: Key.windowSwitcherEnabled) != nil {
            windowSwitcherEnabled = d.bool(forKey: Key.windowSwitcherEnabled)
        }
        if let map = d.dictionary(forKey: Key.hiddenApps) as? [String: String] { hiddenApps = map }
        if d.object(forKey: Key.uiScale) != nil { uiScale = min(max(d.double(forKey: Key.uiScale), 0.8), 1.3) }
        if d.object(forKey: Key.autoCheckUpdates) != nil { autoCheckUpdates = d.bool(forKey: Key.autoCheckUpdates) }
        ignoredVersion = d.string(forKey: Key.ignoredVersion) ?? ""
        if let raw = d.string(forKey: Key.dockEdge), let e = DockEdge(rawValue: raw) { dockEdge = e }
        if let pins = Self.load(Key.dockPins, from: d) { dockPins = pins }
        if let pins = Self.load(Key.startPins, from: d) { startPins = pins }
        if let data = d.data(forKey: Key.startFolders),
           let folders = try? JSONDecoder().decode([StartFolder].self, from: data) { startFolders = folders }
        if let data = d.data(forKey: Key.taskbarWidgets),
           let widgets = try? JSONDecoder().decode([TaskbarWidget].self, from: data) {
            // 资料夹可能在别处被删了：指向不存在资料夹的小工具顺手清掉
            taskbarWidgets = TaskbarWidgetList.pruned(widgets, existingFolders: Set(startFolders.map(\.id)))
        }
        if let data = d.data(forKey: Key.salaryConfig),
           let config = try? JSONDecoder().decode(SalaryConfig.self, from: data) { salary = config }
        if let raw = d.string(forKey: Key.nowPlayingSource),
           let s = NowPlayingSource(rawValue: raw) { nowPlayingSource = s }
        if let list = d.stringArray(forKey: Key.recentApps) { recentApps = list }
        if let data = d.data(forKey: Key.startSearchHotKey) {
            startSearchHotKey = data.isEmpty ? nil : (try? JSONDecoder().decode(HotKey.self, from: data)) ?? .defaultSearch
        }
        if let data = d.data(forKey: Key.webSearchHotKey) {
            webSearchHotKey = data.isEmpty ? nil : (try? JSONDecoder().decode(HotKey.self, from: data)) ?? .defaultWebSearch
        }
        if d.object(forKey: Key.emojiDoubleOption) != nil { emojiDoubleOption = d.bool(forKey: Key.emojiDoubleOption) }
        if d.object(forKey: Key.pinchEnabled) != nil { pinchEnabled = d.bool(forKey: Key.pinchEnabled) }
        if d.object(forKey: Key.pinchMinFingers) != nil { pinchMinFingers = d.integer(forKey: Key.pinchMinFingers) == 5 ? 5 : 4 }
        if let raw = d.string(forKey: Key.pinchAction), let a = PinchAction(rawValue: raw) { pinchAction = a }
        if let data = d.data(forKey: Key.emojiHotKey) {
            emojiHotKey = data.isEmpty ? nil : (try? JSONDecoder().decode(HotKey.self, from: data)) ?? .defaultEmoji
        }
        if let list = d.stringArray(forKey: Key.startOrder) { startOrder = list }
        if let list = d.stringArray(forKey: Key.runningOrder) { runningOrder = list }
        if d.object(forKey: Key.iconOnly) != nil { iconOnly = d.bool(forKey: Key.iconOnly) }
        if let raw = d.string(forKey: Key.taskbarGrouping), let v = TaskbarGrouping(rawValue: raw) { taskbarGrouping = v }
        if let map = d.dictionary(forKey: Key.groupingOverrides) as? [String: String] {
            groupingOverrides = map.compactMapValues { TaskbarGrouping(rawValue: $0) }.filter { $0.value != .whenFull }
        }
        if let map = d.dictionary(forKey: Key.windowTitleApps) as? [String: String] { windowTitleApps = map }
        if d.object(forKey: Key.showStartButton) != nil { showStartButton = d.bool(forKey: Key.showStartButton) }
        if d.object(forKey: Key.showWebSearchButton) != nil { showWebSearchButton = d.bool(forKey: Key.showWebSearchButton) }
        if d.object(forKey: Key.onlyWindowedApps) != nil { onlyWindowedApps = d.bool(forKey: Key.onlyWindowedApps) }
        if d.object(forKey: Key.hideSystemDock) != nil { hideSystemDock = d.bool(forKey: Key.hideSystemDock) }
        if d.object(forKey: Key.avoidWindows) != nil { avoidWindows = d.bool(forKey: Key.avoidWindows) }
        if d.object(forKey: Key.allScreens) != nil { allScreens = d.bool(forKey: Key.allScreens) }
        if d.object(forKey: Key.clickToMinimize) != nil { clickToMinimize = d.bool(forKey: Key.clickToMinimize) }
        if let raw = d.string(forKey: Key.startMenuSort), let s = StartMenuSort(rawValue: raw) { startMenuSort = s }
        if let data = d.data(forKey: Key.appSources),
           let list = try? JSONDecoder().decode([AppSource].self, from: data) { appSources = list }
        if let map = d.dictionary(forKey: Key.searchHiddenApps) as? [String: String] { searchHiddenApps = map }
        if d.object(forKey: Key.showHiddenInSearch) != nil { showHiddenInSearch = d.bool(forKey: Key.showHiddenInSearch) }
        loadLooksAndContents()
    }

    /// 自动隐藏延迟的可选档位（秒）；0 表示常驻
    static let delayOptions: [(label: String, value: Double)] = [
        ("0.2 秒（預設）", 0.2),
        ("0.4 秒（快）", 0.4),
        ("0.8 秒", 0.8),
        ("1.5 秒", 1.5),
        ("3 秒", 3.0),
        ("4 秒", 4.0),
        ("不自動隱藏", 0.0)
    ]
}

/// 共享布局度量：设计基准值（1.0 档）× 界面缩放。
///
/// 拖分隔线调大小期间的临时缩放。
///
/// 不直接改 `Preferences.uiScale`：Preferences 是一个大 ObservableObject，改它会让
/// 所有观察它的视图（每条悬浮条、藏着的开始菜单、设定窗口）整个重算，外加每拍写一次
/// UserDefaults —— 跟手的时候根本跟不上。拖动中只有悬浮条观察这个小对象，松手再写回偏好。
@MainActor
final class LiveScale: ObservableObject {
    static let shared = LiveScale()
    /// nil = 没在拖，用偏好里的缩放
    @Published var value: Double?
}

/// 缩放乘在**布局常量本身**上，而不是给视图套 `scaleEffect` ——
/// scaleEffect 只是渲染变换，GeometryReader 上报的命中区域仍是未缩放坐标，
/// 窗口层拿它做点击判定会错位（预览卡片、标签都是窗口层命中）。
///
/// 视图侧无需显式传参：TabBarView / PreviewView 都 @ObservedObject prefs，
/// uiScale 变化触发 body 重算，这里读到的就是新值。
enum TTLayout {
    /// 拖分隔线调大小时用临时缩放（`LiveScale`），松手才写回偏好
    @MainActor static var scale: CGFloat { CGFloat(LiveScale.shared.value ?? Preferences.shared.uiScale) }

    /// 缩放一个长度，对齐到半 pt（Retina 的一个像素）：非 100% 缩放时
    /// 长度带零头会让图标和文字落在半像素上，整条发糊
    @MainActor static func s(_ v: CGFloat) -> CGFloat { (v * scale * 2).rounded() / 2 }

    /// 悬浮条高度：Dock 风格（只显示图标）用大图标，标签风格保持原来的 42pt
    @MainActor static var barHeight: CGFloat { s(barBaseHeight) }

    /// 未缩放的条高（拖分隔线调大小时按它换算缩放比例）
    @MainActor static var barBaseHeight: CGFloat { Preferences.shared.iconOnly ? 58 : 42 }

    /// 悬浮条一律胶囊，和里面的玻璃药丸同心
    @MainActor static var barCornerRadius: CGFloat { barHeight / 2 }

    /// 开始按钮拆在条外，左边单独一颗圆形玻璃（同 iOS tab bar 旁边那颗搜索钮）
    @MainActor static var detachedStart: Bool { Preferences.shared.showStartButton }

    /// 拆出去的开始按钮和条之间的缝（未缩放的 pt）。缝本身就是调大小的把手
    static let detachedStartBaseGap: CGFloat = 10

    @MainActor static var detachedStartGap: CGFloat { s(detachedStartBaseGap) }

    /// 搜索按钮也拆在条外，单独一颗圆形玻璃，排在开始按钮右边
    @MainActor static var detachedSearch: Bool { Preferences.shared.showWebSearchButton }

    /// 条左边拆出去的圆有几颗（开始 / 搜索）
    @MainActor static var detachedCount: Int {
        (detachedStart ? 1 : 0) + (detachedSearch ? 1 : 0)
    }

    /// 拆出去的圆连各自右边的缝一共占多宽：圆的直径 = 条高。没拆 = 0
    @MainActor static var detachedStartWidth: CGFloat {
        CGFloat(detachedCount) * (barHeight + detachedStartGap)
    }

    /// 同上，未缩放的 pt
    @MainActor static var detachedStartBaseWidth: CGFloat {
        CGFloat(detachedCount) * (barBaseHeight + detachedStartBaseGap)
    }

    /// 缩放一个字号（取半 pt 对齐，避免奇奇怪怪的亚像素位置）
    @MainActor static func font(_ v: CGFloat) -> CGFloat { (v * scale * 2).rounded() / 2 }
}
