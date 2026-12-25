import AppKit
import SwiftUI
import Combine

/// 小工具的现况：现在看不看得见、画多宽。公式在 `LookMetrics`，这里只接上歌名、资料夹名、薪水这些会变的字
@MainActor
enum TaskbarWidgets {
    /// 播放器没在跑、目前这套内容里没有的资料夹：整颗藏起来，回来了再出现在原来的位置
    static func isVisible(_ kind: LookItem.Kind) -> Bool {
        switch kind {
        case .nowPlaying: return NowPlaying.shared.playerRunning
        case .folder(let id): return Preferences.shared.startFolders.contains { $0.id == id }
        case .apps, .start, .search, .systemStats, .salary, .clock: return true
        }
    }

    /// 估宽（未缩放的 pt），视图按 `m.s(width)` 定宽，和估算一致
    static func width(_ kind: LookItem.Kind, _ m: LookMetrics) -> CGFloat {
        let prefs = Preferences.shared
        let size = m.look.options(for: kind).fontSize
        let track = NowPlaying.shared.track
        var text: CGFloat?
        switch kind {
        case .nowPlaying:
            text = track.map { labelWidth($0.title.isEmpty ? "未在播放" : $0.title, size: size) }
        case .folder(let id):
            text = prefs.startFolders.first { $0.id == id }.map { labelWidth($0.name.isEmpty ? "未命名" : $0.name, size: size) }
        case .salary:
            text = salaryTextWidth(prefs.salary, size: size)
        case .clock:
            text = clockTextWidth(m.look.options(for: kind))
        case .apps, .start, .search, .systemStats:
            break
        }
        return m.widget(kind, text: text, hasTrack: track != nil)
    }

    /// 小工具里的字量出来的宽（未缩放）。+3：字号按缩放取半 pt 时会比等比例略大
    /// （例如 90% 下 10.8 → 11），留一点余量免得刚好量满被截成「…」
    private static func labelWidth(_ text: String, size: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: size, weight: .medium)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width) + 3
    }

    /// 薪水累积器最长时的字宽（未缩放），量法和 `SalaryWidgetView` 画的一致：「本月」小字 + 间距 3 +
    /// 金额（本月最多 = 月薪）等宽数字。不能整串用比例字体量：SF 的「1」很窄，等宽画出来会比估的宽，
    /// 月薪像 11,111 时金额会被截成「…」。+3 余量同 `labelWidth`
    private static func salaryTextWidth(_ c: SalaryConfig, size: CGFloat) -> CGFloat {
        var shown = c
        shown.hideAmount = false
        let amount = SalaryMath.format(Double(max(c.monthlySalary, 0)), shown) as NSString
        let small = NSFont.systemFont(ofSize: size * 10 / 12, weight: .medium)
        let mono = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
        return ceil(("本月" as NSString).size(withAttributes: [.font: small]).width) + 3
            + ceil(amount.size(withAttributes: [.font: mono]).width) + 3
    }

    /// 时钟全年最宽时的字宽（未缩放）。样本有一百多个，量过的记着；系统的语言或时制变了要清掉
    private static func clockTextWidth(_ options: WidgetOptions) -> CGFloat {
        let key = "\(options.fontSize) \(options.showDate) \(options.showWeekday)"
        if let width = clockWidths[key] { return width }
        let font = NSFont.monospacedDigitSystemFont(ofSize: options.fontSize, weight: .medium)
        let width = ClockText.widthSamples(showDate: options.showDate, showWeekday: options.showWeekday,
                                           locale: .autoupdatingCurrent)
            .map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }.max()! + 3
        clockWidths[key] = width
        return width
    }
    private static var clockWidths: [String: CGFloat] = [:]
    static func localeChanged() { clockWidths = [:] }
}

extension LookMetrics {
    /// App 按钮以外的总宽（已缩放）：各元件 + 块与块之间的缝
    @MainActor func fixedWidth(_ pieces: [LookPiece]) -> CGFloat {
        LookLayout.fixedWidth(pieces, gap: gap) { s(TaskbarWidgets.width($0, self)) }
    }

    /// App 按钮区左边的总宽（已缩放）
    @MainActor func leadingWidth(_ pieces: [LookPiece]) -> CGFloat {
        var x: CGFloat = 0
        for piece in pieces {
            for kind in piece.kinds {
                if kind == .apps { return x }
                x += s(TaskbarWidgets.width(kind, self))
            }
            x += gap
        }
        return x
    }
}

extension LookItem.Kind {
    /// 上报命中区域用的 id
    @MainActor var hitID: String {
        switch self {
        case .start:  return AppCatalog.startButtonID
        case .search: return AppCatalog.webSearchButtonID
        default:      return "__widget__" + rawValue
        }
    }
    /// 正在播放两端的切歌键各报一块自己的命中区域
    @MainActor var prevHitID: String { hitID + "__prev" }
    @MainActor var nextHitID: String { hitID + "__next" }
}

/// 点到小工具的哪一块：正在播放两端是上一首 / 下一首，其它都算 `.main`
enum WidgetPart { case main, previous, next }

/// 一颗小工具在条上的外壳：按估宽定宽（和条宽算的是同一个数），自成一块的垫一颗玻璃，
/// 连在别的元件旁边的直接画在那一块的玻璃上。整颗的命中区域用 `hitID` 上报（窗口坐标，同开始按钮）
struct TaskbarWidgetItem: View {
    let kind: LookItem.Kind
    let ownGlass: Bool
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences

    @Environment(\.lookMetrics) private var m

    var body: some View {
        TaskbarWidgetContent(kind: kind, catalog: catalog, prefs: prefs)
            .frame(width: m.s(TaskbarWidgets.width(kind, m)), height: m.barHeight)
            .background {
                if ownGlass { m.backdrop }
            }
            .clipShape(m.shape)
            .contentShape(m.shape)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: TabFramesKey.self,
                                           value: [kind.hitID: geo.frame(in: .named(TabBarView.space))])
                }
            )
    }
}

/// 悬停底：指针一进来立刻亮（不加动画），拖标签时不亮
struct WidgetHover: ViewModifier {
    @ObservedObject var catalog: AppCatalog
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background {
                if hovering && catalog.pointerOverBar && catalog.drag == nil { GlassPill(kind: .hover) }
            }
            .onHover { hovering = $0 }
    }
}

extension View {
    func widgetHover(_ catalog: AppCatalog) -> some View { modifier(WidgetHover(catalog: catalog)) }
}

/// 按种类分派
struct TaskbarWidgetContent: View {
    let kind: LookItem.Kind
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences

    var body: some View {
        switch kind {
        case .apps, .start, .search:
            EmptyView()
        case .clock:
            ClockWidgetView(catalog: catalog)
        case .nowPlaying:
            NowPlayingWidgetView(catalog: catalog, prefs: prefs)
        case .systemStats:
            SystemStatsWidgetView(catalog: catalog, prefs: prefs)
        case .salary:
            SalaryWidgetView(catalog: catalog, prefs: prefs)
        case .folder(let id):
            FolderWidgetView(folderID: id, catalog: catalog, prefs: prefs)
        }
    }
}

/// 资料夹：2×2 迷你图标（同开始菜单的资料夹格），旁边加名字（精简时不加）。不显示数字，和「背景執行」小方块区分
struct FolderWidgetView: View {
    let folderID: UUID
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences

    @Environment(\.lookMetrics) private var m
    private var kind: LookItem.Kind { .folder(folderID) }

    private var folder: StartFolder? { prefs.startFolders.first { $0.id == folderID } }
    private var name: String { folder.map { $0.name.isEmpty ? "未命名" : $0.name } ?? "資料夾" }

    var body: some View {
        let compact = m.look.options(for: kind).compact
        let side = m.barHeight * (compact ? 0.62 : 0.6)
        let spacing = m.s(2)
        let icons = (folder.map(FolderWidgetCard.apps(in:)) ?? []).prefix(4).map { AppLibrary.shared.icon(for: $0.url) }
        HStack(spacing: m.s(6)) {
            FolderIconSquare(icons: Array(icons), mini: (side - spacing * 3) / 2, spacing: spacing,
                             side: side, cornerRadius: m.s(7))
            if !compact {
                Text(name)
                    .font(.system(size: m.font(12, for: kind), weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, m.s(compact ? 0 : 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetHover(catalog)
        .help(name)
    }
}

/// 正在播放：`⏮ │ 封面 + 歌名 + ▶︎ │ ⏭`。中间整块就是播放 / 暂停键（指针一进来立刻亮），
/// 两端各一颗切歌键，各自上报命中区域（先于整颗判断）
struct NowPlayingWidgetView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    @ObservedObject var nowPlaying = NowPlaying.shared

    @Environment(\.lookMetrics) private var m
    private let kind = LookItem.Kind.nowPlaying
    private var compact: Bool { m.look.options(for: kind).compact }

    private var player: MediaPlayer? { nowPlaying.player ?? prefs.nowPlayingSource.player }
    private var hasTrack: Bool { nowPlaying.track != nil }

    var body: some View {
        Group {
            if hasTrack {
                HStack(spacing: 0) {
                    skipKey("backward.fill", id: kind.prevHitID)
                    playArea
                    skipKey("forward.fill", id: kind.nextHitID)
                }
            } else {
                // 没有曲目：缩成「播放器图标 + ▶」一小颗，整颗都是播放键，不画用不到的切歌键
                playArea
            }
        }
        .foregroundStyle(.primary)
    }

    /// 中间的播放 / 暂停区：封面 + 歌名 + ▶。整颗的宽度按歌名量出来的宽定（见 `TaskbarWidgets.width`）
    private var playArea: some View {
        HStack(spacing: m.s(6)) {
            cover
            if hasTrack && !compact {
                Text(title)
                    .font(.system(size: m.font(12, for: kind), weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Image(systemName: nowPlaying.track?.playing == true ? "pause.fill" : "play.fill")
                .font(.system(size: m.font(12, for: kind), weight: .semibold))
                .frame(width: m.s(m.playIconSize))
        }
        .padding(.horizontal, m.s(8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetHover(catalog)
        .help(help)
    }

    private var title: String {
        if let t = nowPlaying.track, !t.title.isEmpty { return t.title }
        return "未在播放"
    }

    private var help: String {
        guard let t = nowPlaying.track else { return player.map { "\($0.title)：未在播放" } ?? "正在播放" }
        return t.artist.isEmpty ? t.title : "\(t.title) — \(t.artist)"
    }

    @ViewBuilder
    private var cover: some View {
        let size = m.s(m.coverSize(hasTrack: hasTrack))
        Group {
            if let art = nowPlaying.artwork {
                Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else if let url = player?.appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().interpolation(.high)
            } else {
                Image(systemName: "music.note").foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: compact ? m.compact(8) : m.s(4), style: .continuous))
    }

    /// 切歌键：半个条高宽、整条高（只在有曲目时画）
    private func skipKey(_ symbol: String, id: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: m.font(10, for: kind), weight: .semibold))
            .frame(width: m.barHeight / 2, height: m.barHeight)
            .widgetHover(catalog)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: TabFramesKey.self,
                                           value: [id: geo.frame(in: .named(TabBarView.space))])
                }
            )
    }
}

/// CPU／記憶體：两组「标签 + 百分比」上排、迷你横条下排；精简时两条竖条，数字进悬停提示。
/// 超过 80% 用系统橘，不闪。显示着才取样（onAppear / onDisappear 引用计数）
struct SystemStatsWidgetView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    @ObservedObject var stats = SystemStats.shared

    @Environment(\.lookMetrics) private var m
    private let kind = LookItem.Kind.systemStats

    var body: some View {
        Group {
            if m.look.options(for: kind).compact {
                HStack(spacing: m.compact(5)) {
                    verticalBar(stats.cpu)
                    verticalBar(stats.memory)
                }
            } else {
                HStack(spacing: m.s(10)) {
                    group("CPU", stats.cpu)
                    group("記憶體", stats.memory)
                }
                .padding(.horizontal, m.s(8))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetHover(catalog)
        .help("CPU \(percent(stats.cpu))　記憶體 \(percent(stats.memory))　按一下開啟「活動監視器」")
        .onAppear { stats.retain() }
        .onDisappear { stats.release() }
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    private func tint(_ v: Double) -> AnyShapeStyle {
        v >= SystemStatsMath.warningThreshold ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.primary)
    }

    private func group(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: m.s(3)) {
            HStack(spacing: m.s(4)) {
                Text(label)
                    .font(.system(size: m.font(10, for: kind), weight: .medium))
                    .foregroundStyle(.secondary)
                Text(percent(value))
                    .font(.system(size: m.font(10.5, for: kind), weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint(value))
                    // 定宽：数字位数变了整组也不跳
                    .frame(width: m.font(28, for: kind), alignment: .trailing)
            }
            Capsule().fill(.primary.opacity(0.12))
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule().fill(tint(value).opacity(value >= SystemStatsMath.warningThreshold ? 1 : 0.7))
                            .frame(width: max(geo.size.width * value, m.s(3)))
                    }
                }
                .frame(height: m.s(3))
        }
        .fixedSize()
    }

    private func verticalBar(_ value: Double) -> some View {
        let height = m.compact(26)
        return Capsule().fill(.primary.opacity(0.12))
            .overlay(alignment: .bottom) {
                Capsule().fill(tint(value).opacity(value >= SystemStatsMath.warningThreshold ? 1 : 0.7))
                    .frame(height: max(height * value, m.compact(4)))
            }
            .frame(width: m.compact(7), height: height)
    }
}

/// 薪水累积器的时钟：有小工具在显示（引用计数 > 0）才跑。累积中每秒走一次，
/// 其它时候（午休、下班、非上班日）只在下一个时间边界醒一次；唤醒、改设定立刻重算
@MainActor
final class SalaryTicker: ObservableObject {
    static let shared = SalaryTicker()

    @Published private(set) var now = Date()

    private var users = 0
    private var timer: Timer?
    private var observers: [Any] = []
    private var salaryWatch: AnyCancellable?

    private init() {}

    func retain() {
        users += 1
        guard users == 1 else { return }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            })
        salaryWatch = Preferences.shared.$salary.dropFirst().receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.tick() }
        tick()
    }

    func release() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        timer?.invalidate()
        timer = nil
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        salaryWatch = nil
    }

    private func tick() {
        now = Date()
        timer?.invalidate()
        let config = Preferences.shared.salary
        let accruing = SalaryMath.isAccruing(config, at: now, calendar: .current)
        let fire = accruing ? now.addingTimeInterval(1)
                            : SalaryMath.nextBoundary(config, after: now, calendar: .current)
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = accruing ? 0.1 : 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// 薪水累积器：`💰 NT$1,284.37`（本月模式前面加「本月」小字），金额等宽数字、紧贴图标；
/// 宽度按月薪估（见 `TaskbarWidgets.width`），数字跳动不变宽。精简时只画图标
struct SalaryWidgetView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    @ObservedObject var ticker = SalaryTicker.shared

    @Environment(\.lookMetrics) private var m
    private let kind = LookItem.Kind.salary

    var body: some View {
        let c = prefs.salary
        let compact = m.look.options(for: kind).compact
        let side = m.barHeight * 0.5
        HStack(spacing: m.s(6)) {
            Image(systemName: "dollarsign.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: side, height: side)
                .foregroundStyle(.green)
            if !compact {
                HStack(spacing: m.s(3)) {
                    if c.monthlySalary <= 0 {
                        Text("設定月薪")
                            .font(.system(size: m.font(12, for: kind), weight: .medium))
                            .foregroundStyle(.secondary)
                    } else {
                        if c.showMonth {
                            Text("本月")
                                .font(.system(size: m.font(10, for: kind), weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Text(SalaryMath.format(amount(c), c))
                            .font(.system(size: m.font(12, for: kind), weight: .medium).monospacedDigit())
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, m.s(compact ? 0 : 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetHover(catalog)
        .help(tooltip(c))
        .onAppear { ticker.retain() }
        .onDisappear { ticker.release() }
    }

    private func amount(_ c: SalaryConfig) -> Double {
        c.showMonth ? SalaryMath.earnedMonth(c, at: ticker.now, calendar: .current)
                    : SalaryMath.earnedToday(c, at: ticker.now, calendar: .current)
    }

    private func tooltip(_ c: SalaryConfig) -> String {
        if c.monthlySalary <= 0 { return "薪水累積器　在右鍵選單的「薪資設定…」填入月薪" }
        if c.hideAmount { return "薪水累積器　按一下切換今天／本月" }
        let today = SalaryMath.format(SalaryMath.earnedToday(c, at: ticker.now, calendar: .current), c)
        let month = SalaryMath.format(SalaryMath.earnedMonth(c, at: ticker.now, calendar: .current), c)
        return "今天 \(today)　本月 \(month)　按一下切換"
    }
}

/// 时钟的钟：有时钟在显示（引用计数 > 0）才跑，每分钟整醒一次；唤醒、改系统时间、换时区或语言立刻重算
@MainActor
final class ClockTicker: ObservableObject {
    static let shared = ClockTicker()

    @Published private(set) var now = Date()

    private var users = 0
    private var timer: Timer?
    private var changes: AnyCancellable?

    private init() {}

    func retain() {
        users += 1
        guard users == 1 else { return }
        let center = NotificationCenter.default
        changes = Publishers.Merge4(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification),
                                    center.publisher(for: .NSSystemClockDidChange),
                                    center.publisher(for: .NSSystemTimeZoneDidChange),
                                    center.publisher(for: NSLocale.currentLocaleDidChangeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.tick() }
        tick()
    }

    func release() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        timer?.invalidate()
        timer = nil
        changes = nil
    }

    private func tick() {
        now = Date()
        timer?.invalidate()
        let t = Timer(fire: ClockText.nextMinute(after: now), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// 时钟：日期、星期可以各自关掉，时间跟系统的 12 / 24 小时制。宽度按全年最宽的那个估，不会每分钟变
struct ClockWidgetView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var ticker = ClockTicker.shared

    @Environment(\.lookMetrics) private var m

    var body: some View {
        let options = m.look.options(for: .clock)
        Text(ClockText.string(ticker.now, showDate: options.showDate, showWeekday: options.showWeekday,
                              locale: .autoupdatingCurrent, timeZone: .autoupdatingCurrent))
            .font(.system(size: m.font(12, for: .clock), weight: .medium).monospacedDigit())
            .lineLimit(1)
            .padding(.horizontal, m.s(8))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .widgetHover(catalog)
            .help("按一下開啟「行事曆」")
            .onAppear { ticker.retain() }
            .onDisappear { ticker.release() }
    }
}

/// 小工具的右键菜单（同标签右键的自绘菜单）：正在播放多一项开启播放器；共用左右移 / 设定 / 移除
@MainActor
enum TaskbarWidgetMenu {
    static func items(for kind: LookItem.Kind, catalog: AppCatalog) -> [TaskbarMenuItem] {
        var items: [TaskbarMenuItem] = []
        if kind == .salary {
            let prefs = Preferences.shared
            items.append(TaskbarMenuItem(title: "隱藏金額", checked: prefs.salary.hideAmount) {
                prefs.salary.hideAmount.toggle()
            })
            items.append(TaskbarMenuItem(title: "薪資設定…", symbol: "dollarsign.circle") {
                SettingsWindowController.shared.show(page: .look, selecting: kind)
            })
            items.append(.separator)
        }
        if kind == .nowPlaying {
            let np = NowPlaying.shared
            if let player = np.player ?? Preferences.shared.nowPlayingSource.player {
                items.append(TaskbarMenuItem(title: "開啟 \(player == .music ? "音樂" : player.title)",
                                             symbol: "arrow.up.forward.app") { np.openPlayer() })
                items.append(.separator)
            }
        }
        // 和画面上看得见的那个邻居换位置：中间夹着藏起来的元件时，不会按了没反应
        let shown = catalog.pieces().flatMap(\.kinds)
        let index = shown.firstIndex(of: kind)
        items.append(move("往左移", symbol: "arrow.left", kind, past: index.flatMap { $0 > 0 ? shown[$0 - 1] : nil }))
        items.append(move("往右移", symbol: "arrow.right", kind,
                          past: index.flatMap { $0 + 1 < shown.count ? shown[$0 + 1] : nil }))
        items.append(TaskbarMenuItem(title: "在設定中調整…", symbol: "gearshape") {
            SettingsWindowController.shared.show(page: .look, selecting: kind)
        })
        items.append(.separator)
        items.append(TaskbarMenuItem(title: "從工作列移除", symbol: "minus.circle") {
            Preferences.shared.editLook { $0.items = LookEditing.remove(kind, from: $0.items) }
        })
        return items
    }

    /// - Parameter neighbour: nil = 已经到头，变灰不能按
    private static func move(_ title: String, symbol: String, _ kind: LookItem.Kind,
                             past neighbour: LookItem.Kind?) -> TaskbarMenuItem {
        TaskbarMenuItem(title: title, symbol: symbol, dimmed: neighbour == nil, action: neighbour.map { neighbour in
            {
                Preferences.shared.editLook { look in
                    guard let target = look.items.firstIndex(where: { $0.kind == neighbour }) else { return }
                    look.items = LookEditing.move(kind, to: target, in: look.items)
                }
            }
        })
    }
}
