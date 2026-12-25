import Foundation
import CoreGraphics

// 「长相」：工作列长什么样的一份纯资料，不碰 AppKit，`scripts/test-widgets.sh` 独立编译跑回归。
// 长度都是缩放 100% 时的 pt；换算成实际尺寸在 LookMetrics。

/// 悬浮条 / 预览面板的背景材质。
enum GlassStyle: String, Codable, CaseIterable, Identifiable {
    case liquid
    case frosted
    case solid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .liquid:  return "液態玻璃"
        case .frosted: return "毛玻璃"
        case .solid:   return "純色"
        }
    }

    var subtitle: String {
        switch self {
        case .liquid:  return "macOS 26/27 原生材質，隨系統外觀與「降低透明度」自動調節"
        case .frosted: return "經典 HUD 毛玻璃"
        case .solid:   return "不透明底色，最省 GPU"
        }
    }

    var symbol: String {
        switch self {
        case .liquid:  return "drop.circle"
        case .frosted: return "square.on.square.dashed"
        case .solid:   return "square.fill"
        }
    }
}

/// 工作列按钮怎么合并（同 Windows「合併工作列按鈕」）
enum TaskbarGrouping: String, Codable, CaseIterable, Identifiable {
    /// 默认：每扇窗口一格，条放不下了才把同一个 App 的合成一格
    case whenFull
    /// 每扇窗口一格，放不下就缩窄按钮，再不够就横向滚动
    case never
    /// 一个 App 一格 + 窗口数圆圈（原来的行为）
    case always

    var id: String { rawValue }

    var title: String {
        switch self {
        case .whenFull: return "擠滿時才合併"
        case .never:    return "永不合併"
        case .always:   return "依 App 合併"
        }
    }

    var subtitle: String {
        switch self {
        case .whenFull: return "每扇視窗各一個按鈕（同 Windows Vista），放不下時才把同一個 App 的視窗合併成一格。"
        case .never:    return "每扇視窗各一個按鈕，放不下就縮窄按鈕，再不夠就左右捲動。"
        case .always:   return "一個 App 一格，圖示角落的數字是視窗數。"
        }
    }
}

/// 悬浮条停靠在屏幕哪条边。
///
/// 底部 = macOS Dock 的替代品（鼠标顶到屏幕底边唤出，或常驻）；
/// 顶部 = 早先的顶部切换条（鼠标顶到菜单栏中央唤出）。
enum DockEdge: String, Codable, CaseIterable, Identifiable {
    case top      // 原版顶部切换条
    case bottom   // 默认：Dock 风格

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bottom: return "底部（Dock）"
        case .top:    return "頂部"
        }
    }

    var subtitle: String {
        switch self {
        case .bottom:
            return "停在螢幕底部，可以當 Dock 用；視窗預覽和開始選單向上彈出。不會擋住系統 Dock：Dock 常駐時條停在它上方；建議到「Dock 與開始選單」頁開啟「隱藏系統 Dock」，條就貼著螢幕底部，滑鼠頂到底邊喚出 Dock 時，Dock 會蓋在條上面，照常可以用。"
        case .top:
            return "停在選單列下方，滑鼠頂到螢幕頂部中央喚出。視窗預覽和開始選單向下彈出。"
        }
    }
}

// MARK: - 元件

/// 工作列上的一个元件，和它要不要与左边那个连成一块玻璃
struct LookItem: Codable, Equatable, Identifiable {
    /// 存档里是字串：`apps`、`clock`、`folder:<UUID>`……读到不认得的，解码会失败，由 `Look` 丢掉那一个
    enum Kind: RawRepresentable, Codable, Hashable {
        case apps, start, search, nowPlaying, systemStats, salary, clock
        /// 指向开始菜单的 `StartFolder.id`
        case folder(UUID)

        private static let folderPrefix = "folder:"

        init?(rawValue: String) {
            switch rawValue {
            case "apps":        self = .apps
            case "start":       self = .start
            case "search":      self = .search
            case "nowPlaying":  self = .nowPlaying
            case "systemStats": self = .systemStats
            case "salary":      self = .salary
            case "clock":       self = .clock
            default:
                guard rawValue.hasPrefix(Self.folderPrefix),
                      let id = UUID(uuidString: String(rawValue.dropFirst(Self.folderPrefix.count))) else { return nil }
                self = .folder(id)
            }
        }

        var rawValue: String {
            switch self {
            case .apps:        return "apps"
            case .start:       return "start"
            case .search:      return "search"
            case .nowPlaying:  return "nowPlaying"
            case .systemStats: return "systemStats"
            case .salary:      return "salary"
            case .clock:       return "clock"
            case .folder(let id): return Self.folderPrefix + id.uuidString
            }
        }

        /// 小工具 = App 按钮区、开始钮、搜索钮以外的
        var isWidget: Bool { self != .apps && self != .start && self != .search }

        var folderID: UUID? {
            if case .folder(let id) = self { return id }
            return nil
        }
    }

    var kind: Kind
    var joinsPrevious = false

    var id: Kind { kind }

    init(kind: Kind, joinsPrevious: Bool = false) {
        self.kind = kind
        self.joinsPrevious = joinsPrevious
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        joinsPrevious = c.value(.joinsPrevious, false)
    }
}

/// sRGB，各 0…1
struct LookColor: Codable, Equatable {
    var r: Double, g: Double, b: Double, a: Double

    func normalized() -> LookColor {
        LookColor(r: r.clamped(0...1), g: g.clamped(0...1), b: b.clamped(0...1), a: a.clamped(0...1))
    }

    /// 垫在字底下时，字该用黑的还是白的
    var needsDarkText: Bool { 0.299 * r + 0.587 * g + 0.114 * b > 0.65 }
}

struct AppButtonOptions: Codable, Equatable {
    var iconSize: Double = 18
    var showNames = true
    var fontSize: Double = 12
    /// 只管视窗按钮；App 按钮和合并按钮的名字不截断
    var windowNameCap: Double = 160
    var spacing: Double = 4
    /// 固定的和执行中的两组之间
    var groupSpacing: Double = 4
    var showBadge = true
    var showRunningDot = false
    var dimMinimized = true
    var showProfileTag = true
    var grouping: TaskbarGrouping = .whenFull

    enum Limits {
        static let iconSize = 14.0...40.0, fontSize = 10.0...17.0, windowNameCap = 60.0...300.0
        static let spacing = 0.0...16.0, groupSpacing = 0.0...24.0
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = AppButtonOptions()
        iconSize = c.value(.iconSize, d.iconSize)
        showNames = c.value(.showNames, d.showNames)
        fontSize = c.value(.fontSize, d.fontSize)
        windowNameCap = c.value(.windowNameCap, d.windowNameCap)
        spacing = c.value(.spacing, d.spacing)
        groupSpacing = c.value(.groupSpacing, d.groupSpacing)
        showBadge = c.value(.showBadge, d.showBadge)
        showRunningDot = c.value(.showRunningDot, d.showRunningDot)
        dimMinimized = c.value(.dimMinimized, d.dimMinimized)
        showProfileTag = c.value(.showProfileTag, d.showProfileTag)
        grouping = c.value(.grouping, d.grouping)
    }

    func normalized() -> AppButtonOptions {
        var o = self
        o.iconSize = iconSize.clamped(Limits.iconSize)
        o.fontSize = fontSize.clamped(Limits.fontSize)
        o.windowNameCap = windowNameCap.clamped(Limits.windowNameCap)
        o.spacing = spacing.clamped(Limits.spacing)
        o.groupSpacing = groupSpacing.clamped(Limits.groupSpacing)
        return o
    }
}

/// 小工具的选项。各种小工具共用一个型别，用不到的栏位放着不管
struct WidgetOptions: Codable, Equatable {
    var compact = false
    var fontSize: Double = 12
    /// 正在播放的歌名最宽
    var titleCap: Double = 140
    /// 时钟
    var showDate = true
    var showWeekday = true

    enum Limits {
        static let fontSize = 10.0...17.0, titleCap = 40.0...240.0
    }

    init(compact: Bool = false, fontSize: Double = 12, titleCap: Double = 140,
         showDate: Bool = true, showWeekday: Bool = true) {
        self.compact = compact
        self.fontSize = fontSize
        self.titleCap = titleCap
        self.showDate = showDate
        self.showWeekday = showWeekday
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = WidgetOptions()
        compact = c.value(.compact, d.compact)
        fontSize = c.value(.fontSize, d.fontSize)
        titleCap = c.value(.titleCap, d.titleCap)
        showDate = c.value(.showDate, d.showDate)
        showWeekday = c.value(.showWeekday, d.showWeekday)
    }

    func normalized() -> WidgetOptions {
        var o = self
        o.fontSize = fontSize.clamped(Limits.fontSize)
        o.titleCap = titleCap.clamped(Limits.titleCap)
        return o
    }
}

/// 三套范本。只规定尺寸和样式，不规定放了什么（见 `Look.applying`）
enum LookTemplate: String, Codable, CaseIterable, Identifiable {
    case plain, compact, largeIcons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plain:      return "平常"
        case .compact:    return "精簡"
        case .largeIcons: return "大圖示"
        }
    }
}

// MARK: - 长相

struct Look: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = LookTemplate.plain.title
    /// 从哪个范本来的：「还原」回到它；nil = 没有可还原的
    var template: LookTemplate?

    // 整条
    var edge: DockEdge = .bottom
    var scale: Double = 1
    var height: Double = 42
    /// 1 = 膠囊
    var cornerFraction: Double = 1
    /// 元件（一块块玻璃）之间
    var gap: Double = 10
    var glassStyle: GlassStyle = .liquid
    /// nil = 不上色
    var barTint: LookColor?
    /// nil = 跟深浅色走
    var inkColor: LookColor?
    /// 视窗数圆圈、需要注意的圆点；nil = 原来的颜色
    var accentColor: LookColor?
    var idleOpacity: Double = 0.86

    // 元件
    var items: [LookItem] = [LookItem(kind: .start), LookItem(kind: .search), LookItem(kind: .apps)]
    var apps = AppButtonOptions()
    /// SF Symbol 名；nil = Logo
    var startSymbol: String?
    var startIconSize: Double = 17
    var searchIconSize: Double = 16
    /// 还没单独调过的小工具用这份
    var widgetDefaults = WidgetOptions()
    /// 单独调过的，key = `LookItem.Kind.rawValue`。和位置分开存：移除再加回来，选项还在
    var widgets: [String: WidgetOptions] = [:]

    enum Limits {
        static let scale = 0.8...1.3, height = 34.0...66.0, cornerFraction = 0.0...1.0, gap = 4.0...24.0
        static let idleOpacity = 0.4...1.0, roundIcon = 12.0...34.0
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = Look()
        var look = d
        look.id = c.value(.id, d.id)
        look.name = c.value(.name, d.name)
        look.template = c.value(.template, nil)
        look.edge = c.value(.edge, d.edge)
        look.scale = c.value(.scale, d.scale)
        look.height = c.value(.height, d.height)
        look.cornerFraction = c.value(.cornerFraction, d.cornerFraction)
        look.gap = c.value(.gap, d.gap)
        look.glassStyle = c.value(.glassStyle, d.glassStyle)
        look.barTint = c.value(.barTint, nil)
        look.inkColor = c.value(.inkColor, nil)
        look.accentColor = c.value(.accentColor, nil)
        look.idleOpacity = c.value(.idleOpacity, d.idleOpacity)
        if let items = try? c.decode([Lossy<LookItem>].self, forKey: .items) { look.items = items.compactMap(\.value) }
        look.apps = c.value(.apps, d.apps)
        look.startSymbol = c.value(.startSymbol, nil)
        look.startIconSize = c.value(.startIconSize, d.startIconSize)
        look.searchIconSize = c.value(.searchIconSize, d.searchIconSize)
        look.widgetDefaults = c.value(.widgetDefaults, d.widgetDefaults)
        if let widgets = try? c.decode([String: Lossy<WidgetOptions>].self, forKey: .widgets) {
            look.widgets = widgets.compactMapValues(\.value)
        }
        self = look.normalized()
    }

    static func make(_ t: LookTemplate, name: String? = nil) -> Look {
        var look = Look().applying(t)
        look.name = name ?? t.title
        return look
    }

    func options(for kind: LookItem.Kind) -> WidgetOptions { widgets[kind.rawValue] ?? widgetDefaults }

    /// 从 `old` 变成现在这份时，开着的开始菜单要不要收：换了一套、或整条的样子变了才收。
    /// 只动元件排列和小工具选项的不收 —— 在开始菜单里「放到工作列」、删资料夹，菜单不该自己关掉
    func closesStartMenu(from old: Look) -> Bool {
        var old = old
        (old.name, old.template) = (name, template)
        (old.items, old.widgets, old.widgetDefaults) = (items, widgets, widgetDefaults)
        return self != old
    }

    func contains(_ kind: LookItem.Kind) -> Bool { items.contains { $0.kind == kind } }

    /// 套上范本：只动高度、圆角、间距、App 按钮的样式（合并方式除外）、开始／搜索图标大小、小工具的精简与字级。
    /// 放了什么、顺序、停靠、缩放、材质、颜色都不动
    func applying(_ t: LookTemplate) -> Look {
        var look = self
        look.template = t
        var apps = AppButtonOptions()
        let widget: (compact: Bool, fontSize: Double)
        switch t {
        case .plain:
            (look.height, look.cornerFraction, look.gap) = (42, 1, 10)
            (look.startIconSize, look.searchIconSize) = (17, 16)
            widget = (false, 12)
        case .compact:
            (look.height, look.cornerFraction, look.gap) = (34, 0.45, 5)
            (look.startIconSize, look.searchIconSize) = (14, 13)
            (apps.iconSize, apps.fontSize, apps.spacing) = (16, 11, 1)
            apps.showBadge = false
            widget = (true, 11)
        case .largeIcons:
            (look.height, look.cornerFraction, look.gap) = (58, 1, 10)
            (look.startIconSize, look.searchIconSize) = (24, 21)
            (apps.iconSize, apps.spacing) = (36, 0)
            (apps.showNames, apps.showRunningDot) = (false, true)
            widget = (true, 12)
        }
        apps.grouping = self.apps.grouping
        look.apps = apps
        func restyle(_ options: inout WidgetOptions) { (options.compact, options.fontSize) = widget }
        restyle(&look.widgetDefaults)
        for key in look.widgets.keys { restyle(&look.widgets[key]!) }
        return look
    }

    func resetToTemplate() -> Look { template.map(applying) ?? self }

    /// 数值夹进范围；App 按钮区恰好一个；重复的元件只留第一个；第一个元件左边没东西可连
    func normalized() -> Look {
        var look = self
        look.scale = scale.clamped(Limits.scale)
        look.height = height.clamped(Limits.height)
        look.cornerFraction = cornerFraction.clamped(Limits.cornerFraction)
        look.gap = gap.clamped(Limits.gap)
        look.idleOpacity = idleOpacity.clamped(Limits.idleOpacity)
        look.barTint = barTint?.normalized()
        look.inkColor = inkColor?.normalized()
        look.accentColor = accentColor?.normalized()
        look.startIconSize = startIconSize.clamped(Limits.roundIcon)
        look.searchIconSize = searchIconSize.clamped(Limits.roundIcon)
        look.apps = apps.normalized()
        look.widgetDefaults = widgetDefaults.normalized()
        look.widgets = widgets.mapValues { $0.normalized() }
        var seen: Set<LookItem.Kind> = []
        look.items = items.filter { seen.insert($0.kind).inserted }
        if !look.contains(.apps) { look.items.append(LookItem(kind: .apps)) }
        look.items[0].joinsPrevious = false
        return look
    }
}

// MARK: - 解码小工具

/// 解不出来就是 nil，不让整个阵列 / 字典跟着失败
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

extension KeyedDecodingContainer {
    /// 缺了、型别不对、认不得：都用预设值，不影响其他栏位
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }

    func value<T: Decodable>(_ key: Key, _ fallback: T?) -> T? {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

extension Double {
    func clamped(_ range: ClosedRange<Double>) -> Double { min(max(self, range.lowerBound), range.upperBound) }
}
